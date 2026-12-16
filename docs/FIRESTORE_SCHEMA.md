# Firestore schema

All data lives in one Firestore database (Spark plan). Access is decided by
[`firestore.rules`](../firestore.rules), never by the API key.

**Two kinds of account:**
- **Admin/owner**: has a doc in `admins/{uid}`.
- **Rental phone (device account)**: has a doc in `devices/{uid}`. The document id **is** the phone's Auth uid.

**Golden rule: one writer per field.**
- The admin writes commands, billing and the ledger.
- Each phone is the only writer of its own live state.
- Nothing is written per second. A countdown is stored once as `remainingSeconds` + `anchorAt`, and every screen
  extrapolates it locally.

```
meta/owner                      one-time owner claim
admins/{uid}                    admin accounts
settings/global                 master PIN (plain) + rate          admin only
settings/devicePin              salt + hash of master PIN          phones read (offline unlock)
settings/protection             salt + hash of protection password phones read (remove protection)
devices/{deviceId}              one rental phone (meta + live state)
  └─ commands/{cmdId}           admin → this phone only
deviceSecrets/{deviceId}        this phone's owner PINs (plain)    admin read, phone add-only
deviceLogins/{deviceId}         this phone's sign-in (for the QR)  admin only
renters/{renterId}              renter profile + total_utang + saved_seconds
sessions/{sessionId}            billing record per rental
events/{eventId}                append-only ledger (analytics)
```

---

## `meta/owner`
| Field | Type | Notes |
|---|---|---|
| `uid` | string | The first account that ran *First-time owner setup*. |
| `createdAt` | timestamp | |

Can be **created once** and never updated or deleted. It is created in the same batch as `admins/{uid}`.

## `admins/{uid}`
| Field | Type | Notes |
|---|---|---|
| `uid`, `email` | string | |
| `role` | `'owner'` | |
| `createdAt` | timestamp | |

If this doc exists, the account is an admin. A signed-in account with neither an `admins` nor a `devices` doc
sees "no access".

## `settings/global` (admins only)
| Field | Type | Notes |
|---|---|---|
| `masterPin` | string | 4–8 digits, plain text so the owner can **show/hide** it. Default `1234`: change it. |
| `ratePerHour` | number | `10` (₱10 = 1 hour) |
| `updatedAt` | timestamp | |

## `settings/devicePin` (admins write, phones read)
| Field | Type | Notes |
|---|---|---|
| `salt` | string | random hex |
| `hash` | string | `hex(sha256("$salt:$masterPin"))` |

Phones cache this hash so the master PIN works **offline**. The plain PIN never reaches a phone.

## `settings/protection` (admins write, phones read)
| Field | Type | Notes |
|---|---|---|
| `salt` | string | random hex |
| `hash` | string | `hex(sha256("$salt:$protectionPassword"))` |

The **protection password** removes a phone's anti-uninstall / anti-factory-reset protection (on the phone: Owner →
Remove protection). The plain password is in `settings/global.protectionPassword` (admins only). Phones cache only this
hash, so it works offline. Until it exists, phones accept the master PIN instead.

## `devices/{deviceId}`
**Admin-written metadata:**

| Field | Type | Notes |
|---|---|---|
| `label`, `email`, `model`, `notes` | string | |
| `createdAt`, `createdBy` | | |
| `lastCommand` | `{id, type, issuedAt}` | Written in the same batch as each command. |

**Phone-written live state:** a phone may change **only** these keys on its own doc.

| Field | Type | Notes |
|---|---|---|
| `status` | `AVAILABLE` \| `ACTIVE` \| `PAUSED` \| `LOCKED` | |
| `remainingSeconds` | number | Remaining time at `anchorAt` |
| `anchorAt` | server timestamp | Live countdown = `remainingSeconds − (now − anchorAt)` while ACTIVE |
| `sessionId`, `renterId`, `renterName` | string \| null | |
| `isTestSession` | bool | ₱0 "Test Unit - 1 Min", excluded from analytics |
| `alarmActive` | bool | |
| `lockReason` | `EXPIRED` \| `REMOTE` \| null | |
| `lastAckCommandId` | string | A command is **pending** while `lastCommand.id != lastAckCommandId` |
| `lastSyncAt` | timestamp | |
| `platform` | `android` \| `web` | |
| `deviceOwner`, `appVersion`, `protections` | | Anti-tamper report (map of protection → bool) |
| `unlockSetup` | `{method:'PIN', status, label, requestedAt, configuredAt}` | An "Add PIN" request; see *Owner PINs* below |
| `unlockPins` | map `pinId → {label, salt, hash, createdAt}` | 1–10 owner PINs; the phone verifies against these offline |

### `devices/{deviceId}/commands/{cmdId}`
| Field | Type | Notes |
|---|---|---|
| `type` | `START` `EXTEND` `PAUSE` `RESUME` `LOCK` `UNLOCK_END` `SILENCE` `TEST_ALARM` | |
| `issuedAt`, `issuedBy` | | |
| `seconds` / `addSeconds` | number | START / EXTEND |
| `sessionId`, `renterId`, `renterName`, `isTestSession` | | START |
| `saveTime` | bool | UNLOCK_END: give the time left back to the renter's saved time (missing = `true`) |
| `processed` | bool | Created `false`. The phone sets it to `true` (the **only** fields it may touch: `processed`, `processedAt`, `result`). |

A phone listens to **its own** sub-collection only, so a command can never reach another phone. Offline
commands wait in the queue and run in issue order when the phone reconnects. Applied ids are remembered
locally, so a command is never applied twice.

## `deviceSecrets/{deviceId}`: per-phone owner PINs
| Field | Type | Notes |
|---|---|---|
| `deviceId` | string | must equal the doc id |
| `pins` | map `pinId → {label, pin, updatedAt}` | plain PINs, so the owner can reveal them in the admin (**Show**) |

- **Read:** admins only.
- **Write by the phone:** only while `devices/{id}.unlockSetup.status == 'REQUESTED'`, and **add only**: it can
  never change or remove an existing entry. At most 10 entries. The same add-only rule applies to
  `devices/{id}.unlockPins`.
- **Remove:** admins only (🗑 in Devices). This deletes the entry from both `unlockPins` and `pins`.

**Owner PIN flow (repeat once per person):**
1. **Admin:** Devices → *Add PIN* → name it → *PIN*. This sets
   `unlockSetup = {method:'PIN', status:'REQUESTED', label}`. It is allowed only while the unit is `AVAILABLE`.
2. **Phone:** the phone must be signed in to its device account. It opens *New owner PIN: <label>* by itself.
   If the unit already has PINs, it asks for one of them (or the master PIN) first.
3. **One batch on save:**
   - `devices/{id}`: `unlockSetup.status = 'CONFIGURED'`, plus a new `unlockPins.<pinId>` with label, salt and hash.
   - `deviceSecrets/{id}`: a new `pins.<pinId>` with label and the plain `pin` (merged, so other PINs stay).
4. **From then on:** a locked or expired phone opens with **any** of its PINs or the master PIN, and the same
   PINs are required to sign the unit out.

Fingerprint is not offered for rental phones. Android only keeps fingerprints while a system screen lock is set,
and that lock would stop the renter from using the phone.

## `deviceLogins/{deviceId}`: sign-in QR for a phone
| Field | Type | Notes |
|---|---|---|
| `email` | string | the phone's device account |
| `password` | string | its password, so the admin can show the sign-in QR again later |
| `updatedAt` | timestamp | |

- **Read and write:** admins only. Phones and renters can never read it.
- **Written** when the admin creates the phone (*Add phone* on the web, *Create and show QR* in the app), or once
  through **Sign-in QR** for phones made before QR sign-in. The admin checks the password against Firebase Auth
  first, so a wrong password never becomes a QR.
- **Deleted** with the device (web *Remove*).
- **QR content:** `{"app":"loyxky","v":1,"email":"…","password":"…"}`. The phone's login screen has
  **Scan QR to sign in**, which reads it and signs in. Treat a printed or photographed QR like the password itself.

## `renters/{renterId}`
| Field | Type | Notes |
|---|---|---|
| `name`, `contact`, `idNotes` | string | |
| `total_utang` | number | Running unpaid balance (₱) |
| `saved_seconds` | number | Paid time not used yet. Missing on renters made before it existed (= 0) |
| `createdAt`, `updatedAt` | timestamp | |

A phone can read **its current renter only**. When the owner extends on the phone as *Unpaid*, the phone may
**only increase** `total_utang`.

**Saved time ("time follows the renter").** Buying time for a renter who is not on a phone adds it to
`saved_seconds` (`TIME_PURCHASE`). *Start session* moves **all** of it onto the phone (`START.seconds` = saved +
bought now; the admin decrements `saved_seconds`), and charges only the time bought now. When the session ends
(*End session* by the admin or by the owner on the phone, even offline), **the phone** adds the time that was left
back to `saved_seconds` (`TIME_SAVED`), because it runs the clock. The rules let a phone only **raise**
`saved_seconds` of its current renter, and never by more than the `remainingSeconds` it last reported. That
write shares a batch with the state write that ends the session, so `get()` still sees the renter on the phone.
Walk-ins and test sessions have no saved time.

## `sessions/{sessionId}`
| Field | Type | Notes |
|---|---|---|
| `deviceId`, `deviceLabel`, `renterId`, `renterName` | | |
| `isTestSession` | bool | |
| `status` | `ACTIVE` \| `ENDED` | |
| `startedAt`, `endedAt`, `lockedAt` | timestamp | |
| `purchasedSeconds` | number | Time bought for this session (start + extends) |
| `savedSecondsUsed` | number | Saved time it started with |
| `savedSecondsReturned` | number | Time left at the end, given back to the renter (set by the phone) |
| `amountTotal`, `amountPaid`, `amountUnpaid` | number | ₱ |

## `events/{eventId}`: append-only ledger
| Field | Type | Notes |
|---|---|---|
| `type` | `SESSION_START` `SESSION_PAUSE` `SESSION_RESUME` `SESSION_EXTEND` `DEVICE_LOCK` `DEVICE_UNLOCK` `UTANG_PAYMENT` `TEST_MODE_RUN` `TIME_PURCHASE` `TIME_SAVED` | The **only** events ever written |
| `at` | server timestamp | |
| `dayKey` | `YYYY-MM-DD` (local) | Cheap per-day analytics |
| `actor` | `admin` \| `device` | Phones may only create `actor == 'device'` events for themselves |
| `deviceId`, `deviceLabel`, `renterId`, `renterName`, `sessionId` | | |
| `seconds`, `amount`, `paid` | | |
| `isTestSession` | bool | Excluded from analytics |
| `note` | string? | |

No one can update or delete events.

**When each event is written:**

| Event | Written by | When |
|---|---|---|
| `SESSION_START` | admin | Start session (Paid/Unpaid). `seconds` = time **bought** now; saved time it used is in `note` |
| `TIME_PURCHASE` | admin | Time added to a renter's saved time (no phone). Counted as sold time in analytics |
| `TIME_SAVED` | phone | A session ended with time left: moved back to the renter's saved time (₱0) |
| `TEST_MODE_RUN` | admin | "Test Unit - 1 Min" (₱0) |
| `SESSION_PAUSE` / `SESSION_RESUME` | admin, or phone (owner on device) | |
| `SESSION_EXTEND` | admin, or phone (owner on device) | Extend, or Extend & Continue |
| `DEVICE_LOCK` | phone (auto, at 0:00) or admin (remote lock) | |
| `DEVICE_UNLOCK` | admin, or phone (owner on device) | End session |
| `UTANG_PAYMENT` | admin | Pay Utang |
