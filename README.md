# LOYXKY: Smart Device Rental

A system for running a cellphone rental shop. It manages rentals and can lock rented phones remotely. It works
offline and resists tampering, and it runs entirely on free tiers: **Firebase Spark + Vercel Hobby = ₱0/month**.

| Part | Stack | Folder |
|---|---|---|
| Admin web app, plus Browser Unit Mode for iPhones/tablets | React · Vite · TypeScript · Tailwind · Framer Motion · Recharts | [`web/`](web/) |
| Android app (admin mode **and** rental-phone mode) | Flutter + Kotlin (Device Owner, kiosk, foreground service) | [`mobile/`](mobile/) |
| Database and security | Cloud Firestore + security rules (no Cloud Functions, no Storage) | [`firestore.rules`](firestore.rules) |

## Guides
1. [Firebase setup, step by step](docs/FIREBASE_SETUP.md): project, rules, `.env`, Vercel, APK build, key hardening.
2. [Rental phone setup (Device Owner)](docs/DEVICE_OWNER_SETUP.md): adb, protections, owner PINs, testing.
3. [Firestore schema](docs/FIRESTORE_SCHEMA.md): every collection, who writes each field, event meanings.

## Quick start
```bash
# Web: fill web/.env first (see the Firebase guide, Step 6)
cd web
npm install
npm run dev            # http://localhost:5173

# Android: fill mobile/env/firebase.json first (Step 10)
cd mobile
flutter pub get
flutter run --dart-define-from-file=env/firebase.json
flutter build apk --release --dart-define-from-file=env/firebase.json
```

## How it works
```
 Admin (web / owner's phone)                       Rental phone (Android, Device Owner)
 ───────────────────────────                       ────────────────────────────────────
 one batch per action:                             Kotlin RentalEngine = source of truth
   devices/{id}/commands/{cmd}  ───────────────▶   applies command, counts down on
   devices/{id}.lastCommand                        elapsedRealtime (offline, reboot-safe)
   sessions / renters / events                     ACKs: processed=true, lastAckCommandId
                                ◀───────────────   publishes status + remainingSeconds + anchorAt
 live countdown = remainingSeconds − (now − anchorAt)     (on events only, never per second)
```

- **No per-second writes.** Firestore only stores these events: `SESSION_START`, `SESSION_PAUSE`,
  `SESSION_RESUME`, `SESSION_EXTEND`, `DEVICE_LOCK`, `DEVICE_UNLOCK`, `UTANG_PAYMENT`, `TEST_MODE_RUN`.
- **Offline-first.** Both apps use Firestore's persistent cache. An action taken offline shows *"saved offline,
  will sync"* and syncs automatically when the connection returns. A phone keeps counting, reminding, locking
  and alarming with no internet at all.
- **Pricing.** ₱10 = 1 hour, billed per minute and rounded up. "Test Unit - 1 Min" is ₱0 and excluded from
  analytics.

## Owner PINs (per phone, one or more)
Rental phones have **no** screen lock, so each phone gets its own owner-only PINs. A phone can hold **up to 10**,
for example one for you and one per staff member:

1. Admin → **Devices** → a unit → **Add PIN** → give it a name (e.g. "Staff - Ana") → **PIN**.
2. That phone, signed in to its device account, opens **New owner PIN** by itself. You type the PIN there.
   If the phone already has PINs, one of them (or the master PIN) is asked first.
3. From then on, **any** of that phone's PINs (or the master PIN as a backup) is needed to **unlock** the phone
   when it is locked or out of time, to open the owner controls, and to **sign the unit out**.
4. Remove a PIN with 🗑 next to it in Devices. The phone drops it the next time it is online.

The PINs work offline, because the phone keeps a salted SHA-256 of each. The plain PINs are stored in
`deviceSecrets/{id}`, which only admins can read; tap **Show** in Devices to see them.

**Fingerprint** is shown but disabled for rental phones. Android can only enroll a fingerprint after a system
screen lock is set, and that lock would stop the renter from using the phone. Fingerprint/face is used on the
**owner's** phone instead, to protect revealing PINs.

## The 8 anti-cheat protections (Android, Device Owner)
| # | Protection | How | Where |
|---|---|---|---|
| 1 | Offline immunity | Native engine + local state; Firestore offline queue | `RentalEngine.kt`, `RentalStore.kt`, `device_controller.dart` |
| 2 | Clock tampering | Countdown on `SystemClock.elapsedRealtime()`; `DISALLOW_CONFIG_DATE_TIME` + auto time | `RentalEngine.kt`, `KioskManager.kt` |
| 3 | Force-stop / clear-data / uninstall | `setUserControlDisabledPackages` (or `DISALLOW_APPS_CONTROL`) + `setUninstallBlocked`; START_STICKY foreground service | `KioskManager.kt`, `RentalService.kt` |
| 4 | Reboot persistence | `BOOT_COMPLETED` receiver; boot-count reconcile of the remaining time | `Receivers.kt`, `RentalEngine.reconcileBoot` |
| 5 | Safe-mode block | `DISALLOW_SAFE_BOOT` | `KioskManager.kt` |
| 6 | Factory-reset block | `DISALLOW_FACTORY_RESET` | `KioskManager.kt` |
| 7 | Kiosk lock | `setLockTaskPackages` + `LOCK_TASK_FEATURE_NONE`; lock screen launched in lock-task mode | `KioskManager.kt`, `RentalController.launchLockScreen` |
| 8 | Max alarm volume | `STREAM_ALARM` forced to max (ContentObserver + every tick); volume-down/mute swallowed; DND bypass | `AlarmController.kt`, `MainActivity.dispatchKeyEvent` |

Also:
- The sticky notification is re-posted if swiped away.
- Exact wake-ups use `setExactAndAllowWhileIdle`.
- Bisaya reminders play at 10 and 5 minutes left.
- At 0:00 a looping *"Bayad, bayad, bayad, bayad!"* starts (`bayad-bisaya.mp3`, with TTS as fallback).

**Web limits.** A browser cannot do any of the 8 protections. Browser Unit Mode is a **soft lock**: a
full-screen overlay that the user can leave by closing the tab. *Settings → Capabilities* in the web admin has
the full comparison table. Use Android Device Owner phones for real rentals.

## Free-tier (Spark) compliance
- No Cloud Functions, no Cloud Storage, no Blaze. Sounds and the logo are bundled in the apps.
- Device accounts are created from the admin app through a secondary Firebase app (`SecondaryWorker`), so
  no Admin SDK or server is needed.
- Writes come only from discrete events, about 15–20 per complete rental. The countdown itself never writes.

## Keeping keys out of the code
- Firebase config lives only in `web/.env`, Vercel env vars and `mobile/env/firebase.json`. All of these are
  git-ignored, as are `google-services.json`, `key.properties`, `*.jks` and service-account files.
- Production web builds ship **no source maps**.
- **Security rules** are what protect the data, not the key. Lock the API keys to your domain and APK as described
  in [FIREBASE_SETUP.md › Part D](docs/FIREBASE_SETUP.md#part-d-hide-and-lock-down-the-keys).

## Known issue: APK build fails with "PKIX path building failed"
This happens when Gradle cannot download from Maven because something on the PC inspects HTTPS traffic
(antivirus web shield, or a corporate proxy). Java does not trust that tool's certificate. Either:

- **Option A:** turn off HTTPS/SSL scanning in the antivirus while building; or
- **Option B:** export the antivirus/proxy root certificate (`.cer`) and import it into the JDK that Gradle uses:
  ```bash
  keytool -importcert -alias local-https-inspection -file root.cer -cacerts -storepass changeit
  ```
  To find that JDK, run `flutter doctor -v`; the path is on the "Java binary at:" line.

Then run `flutter build apk --release --dart-define-from-file=env/firebase.json` again.

## Folder structure
```
LOYXKY_RENTAL/
├─ firestore.rules · firestore.indexes.json · firebase.json · .gitignore
├─ docs/       FIREBASE_SETUP.md · DEVICE_OWNER_SETUP.md · FIRESTORE_SCHEMA.md
├─ web/        vercel.json · .env (yours) · .env.example
│  └─ src/
│     ├─ lib/         firebase · actions (admin) · deviceSync (unit) · engine · alarm · pin · pricing · live · types
│     ├─ hooks/       useFirestore · useAuthRole · useAdminData · useNow
│     ├─ components/  Splash · Layout · DeviceCard · DeviceActions · LockedAlerts · ui
│     └─ pages/       Login · Dashboard · Renters · Devices · Settings · Analytics · UnitScreen
└─ mobile/     pubspec.yaml · env/firebase.json (yours) · assets/{images,sounds}
   ├─ lib/
   │  ├─ core/     theme · pricing · pin · models · native (channels) · audio · local_notifs · owner_auth
   │  ├─ admin/    admin_home · dashboard_page · session_sheets · admin_actions · admin_data
   │  ├─ device/   device_home · device_controller · device_sync
   │  └─ widgets/  splash · common
   └─ android/app/src/main/kotlin/app/loyxky/rental/
        RentalEngine · RentalStore · RentalController · RentalService · Notifier · AlarmController
        KioskManager · Receivers · NativeBridge · LoyxkyApplication · MainActivity
```
