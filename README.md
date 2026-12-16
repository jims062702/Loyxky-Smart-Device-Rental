<div align="center">

<img src="mobile/assets/images/logo.png" alt="Logo" width="120" />

# LOYXKY

**SMART DEVICE RENTAL**

Cellphone rental management with a remote device lock.<br />
Offline-first, tamper-resistant, and runs on free tiers for **₱0 a month**.<br />
On Android the app installs as **HULAM KO!**

<p>
  <img src="https://img.shields.io/badge/Android-8.0%2B-3DDC84?logo=android&logoColor=white" alt="Android 8.0+" />
  <img src="https://img.shields.io/badge/Web-Vercel-000000?logo=vercel&logoColor=white" alt="Web on Vercel" />
  <img src="https://img.shields.io/badge/Firebase-Spark%20plan-FFCA28?logo=firebase&logoColor=black" alt="Firebase Spark plan" />
  <img src="https://img.shields.io/badge/Monthly%20cost-%E2%82%B10-2DD4BF" alt="Monthly cost: ₱0" />
  <img src="https://img.shields.io/badge/Offline-first-0EA5E9" alt="Offline-first" />
</p>

<a href="#-tech-stack">
  <img src="https://skillicons.dev/icons?i=react,ts,vite,tailwind,firebase,flutter,dart,kotlin,vercel" alt="React, TypeScript, Vite, Tailwind CSS, Firebase, Flutter, Dart, Kotlin, Vercel" />
</a>

<p>
  <a href="#-features">Features</a> ·
  <a href="#-tech-stack">Tech stack</a> ·
  <a href="#-how-it-works">How it works</a> ·
  <a href="#-getting-started">Getting started</a> ·
  <a href="#-anti-cheat-protections">Anti-cheat</a> ·
  <a href="#-security">Security</a> ·
  <a href="#-documentation">Docs</a>
</p>

</div>

---

## ✨ Features

<table>
<tr>
<td width="50%" valign="top">

### ⏱️ Rental sessions
- **₱10 = 1 hour**, billed per minute
- Start as **Paid** or **Unpaid**, with the renter's previous balance shown
- **Saved time per renter**: unused time is kept for their next rental
- **Walk-in** sessions with no renter (paid upfront)
- Pause, resume, extend, and **Extend & continue** on a locked phone
- **End session**: the phone locks, and a renter keeps the time that was left
- **1-minute test** (₱0, not counted in analytics)

</td>
<td width="50%" valign="top">

### 🔒 Lock & alarm
- The phone stays locked until the owner starts a session
- Auto-lock at 0:00 into a kiosk lock screen
- Looping *"Bayad, bayad, bayad, bayad!"* alarm at max volume
- Bisaya voice reminders at 10 and 5 minutes left
- Time left stays on screen while a session is paused
- Live countdown notification on rental phones only, which comes back if swiped away
- Remote lock from the admin

</td>
</tr>
<tr>
<td valign="top">

### 👥 Renters, saved time & utang
- Renter profiles with a running unpaid balance (`total_utang`); edit or delete them from the web or the mobile admin
- **Saved time**: paid time a renter has not used. *Start session* puts all of it on the phone; *End session*
  gives back what is left, even when the owner ends it offline on the phone
- **Add time** to a renter any time (paid or utang): saved for later, or straight onto the phone they are using
- A renter with no saved time must buy time (paid or utang) to start
- **Pay Utang**, recorded in the ledger
- Locked and expired phones listed first on the dashboard

</td>
<td valign="top">

### 🔑 Owner control
- **Sign in a rental phone by scanning a QR code**: no typing emails or passwords
- **One or more owner PINs per phone** (up to 10, e.g. owner + staff)
- The same PINs unlock the phone **and** sign the unit out
- A master PIN as backup; every PIN works offline
- **Pause / Resume / End session on the phone itself** (after the owner PIN), which works with no internet
- **Owner mode**: use a rental phone yourself for 15 minutes, then it locks again
- **Test alarm**: 5 seconds at max volume, then it stops by itself
- A **protection password** that you can change any time: the only way to uninstall HULAM KO! or reset a rental phone
- Fingerprint/face on the owner's phone before PINs are revealed
- **Hand-over ready**: the admin can change their sign-in email and password (web and mobile). The new email takes effect once its confirmation link is opened

</td>
</tr>
<tr>
<td valign="top">

### 📊 Analytics
- Cash collected vs. unpaid utang, per day
- Hours sold (time added to saved time counts once, when bought), and hours per phone
- Highest utang balances and outstanding totals

</td>
<td valign="top">

### 📶 Offline-first
- Phones count down, remind, lock and sound the alarm with no internet
- Admin actions made offline are queued and sync automatically
- Survives reboots, force-stop attempts and clock changes

</td>
</tr>
</table>

## 🧰 Tech stack

### Web app: admin dashboard + Browser Unit Mode

| | Technology | Version | Used for |
|:-:|---|---|---|
| <img src="https://cdn.jsdelivr.net/gh/devicons/devicon@latest/icons/react/react-original.svg" width="28" alt="React" /> | **React** | 18.3 | User interface |
| <img src="https://cdn.jsdelivr.net/gh/devicons/devicon@latest/icons/typescript/typescript-original.svg" width="28" alt="TypeScript" /> | **TypeScript** | 5.6 | Type-safe code (strict mode) |
| <img src="https://cdn.jsdelivr.net/gh/devicons/devicon@latest/icons/vitejs/vitejs-original.svg" width="28" alt="Vite" /> | **Vite** | 5.4 | Dev server and production build |
| <img src="https://cdn.jsdelivr.net/gh/devicons/devicon@latest/icons/tailwindcss/tailwindcss-original.svg" width="28" alt="Tailwind CSS" /> | **Tailwind CSS** | 3.4 | Styling |
| <img src="https://cdn.simpleicons.org/framer" width="28" alt="Framer Motion" /> | **Framer Motion** | 11 | Splash and UI animations |
| <img src="https://github.com/recharts.png?size=56" width="28" alt="Recharts" /> | **Recharts** | 2.15 | Analytics charts |
| <img src="https://cdn.jsdelivr.net/gh/devicons/devicon@latest/icons/reactrouter/reactrouter-original.svg" width="28" alt="React Router" /> | **React Router** | 6.28 | Page routing |
| <img src="https://cdn.simpleicons.org/lucide" width="28" alt="Lucide" /> | **Lucide** | 0.468 | Icons |
| <img src="https://api.iconify.design/lucide/qr-code.svg?color=%23888888" width="28" alt="QR code" /> | **qrcode.react** | 4.2 | Sign-in QR for rental phones |
| <img src="https://cdn.simpleicons.org/googlefonts" width="28" alt="Inter" /> | **Inter** | 5.3 | Typeface (bundled, no font CDN) |
| <img src="https://cdn.jsdelivr.net/gh/devicons/devicon@latest/icons/firebase/firebase-original.svg" width="28" alt="Firebase" /> | **Firebase JS SDK** | 11 | Auth + Firestore with offline cache |
| <picture><source media="(prefers-color-scheme: dark)" srcset="https://cdn.simpleicons.org/vercel/white" /><img src="https://cdn.simpleicons.org/vercel/black" width="28" alt="Vercel" /></picture> | **Vercel** | Hobby | Hosting (free) |

### Android app (HULAM KO!): admin mode + rental-phone mode

| | Technology | Version | Used for |
|:-:|---|---|---|
| <img src="https://cdn.jsdelivr.net/gh/devicons/devicon@latest/icons/flutter/flutter-original.svg" width="28" alt="Flutter" /> | **Flutter** | Dart SDK 3.14 | App UI: dashboard, lock screen, owner panel |
| <img src="https://cdn.jsdelivr.net/gh/devicons/devicon@latest/icons/dart/dart-original.svg" width="28" alt="Dart" /> | **Dart** | 3.14 | App logic, Firestore sync |
| <img src="https://cdn.jsdelivr.net/gh/devicons/devicon@latest/icons/kotlin/kotlin-original.svg" width="28" alt="Kotlin" /> | **Kotlin** | 2.4 | Native rental engine, kiosk, alarm, foreground service |
| <img src="https://cdn.jsdelivr.net/gh/devicons/devicon@latest/icons/android/android-original.svg" width="28" alt="Android" /> | **Android** | minSdk 26 | Device Owner, Lock Task, AlarmManager, boot receiver |
| <img src="https://cdn.jsdelivr.net/gh/devicons/devicon@latest/icons/firebase/firebase-original.svg" width="28" alt="Firebase" /> | **FlutterFire** | core 5.3 · auth 7.2 · firestore 7.3 | Auth + Firestore with offline persistence |
| <img src="https://cdn.jsdelivr.net/gh/devicons/devicon@latest/icons/gradle/gradle-original.svg" width="28" alt="Gradle" /> | **Gradle** | AGP 9.3 | Android build |

<details>
<summary><b>Flutter packages</b></summary>

| Package | Version | Used for |
|---|---|---|
| `flutter_local_notifications` | 23.2 | Reminders and "unit locked" alerts |
| `local_auth` | 3.0 | Fingerprint/face on the owner's phone |
| `audioplayers` | 6.8 | Alarm sound |
| `flutter_tts` | 4.2 | Bisaya voice reminders (alarm fallback) |
| `shared_preferences` | 2.5 | Local state and PIN hash cache |
| `crypto` | 3.0 | Salted SHA-256 for PINs |
| `mobile_scanner` | 7.5 | Scan the sign-in QR on a rental phone |
| `qr_flutter` | 4.1 | Show a phone's sign-in QR in admin mode |
| `material_ui` | 1.1 | Material widgets |

</details>

### Backend and tools

| | Technology | Used for |
|:-:|---|---|
| <img src="https://cdn.jsdelivr.net/gh/devicons/devicon@latest/icons/firebase/firebase-original.svg" width="28" alt="Firebase" /> | **Firebase Authentication** | Email/password sign-in for admins and rental phones |
| <img src="https://cdn.jsdelivr.net/gh/devicons/devicon@latest/icons/firebase/firebase-original.svg" width="28" alt="Firebase" /> | **Cloud Firestore** | Database, offline sync and security rules (no Cloud Functions, no Storage) |
| <img src="https://cdn.jsdelivr.net/gh/devicons/devicon@latest/icons/googlecloud/googlecloud-original.svg" width="28" alt="Google Cloud" /> | **Google Cloud Console** | API key restrictions |
| <img src="https://cdn.jsdelivr.net/gh/devicons/devicon@latest/icons/nodejs/nodejs-original.svg" width="28" alt="Node.js" /> | **Node.js + npm** | Web tooling and Firebase CLI |
| <img src="https://cdn.jsdelivr.net/gh/devicons/devicon@latest/icons/android/android-original.svg" width="28" alt="Android" /> | **Android SDK Platform-Tools** | `adb` to install the app and set Device Owner |
| <img src="https://cdn.jsdelivr.net/gh/devicons/devicon@latest/icons/vscode/vscode-original.svg" width="28" alt="VS Code" /> | **VS Code** | Editor |
| <img src="https://cdn.jsdelivr.net/gh/devicons/devicon@latest/icons/git/git-original.svg" width="28" alt="Git" /> | **Git** | Version control |

## 🧭 How it works

```mermaid
flowchart LR
  subgraph Admin["🧑‍💼 Admin"]
    W["Web dashboard<br/>React on Vercel"]
    O["Owner's phone<br/>Flutter admin mode"]
  end
  subgraph FB["🔥 Cloud Firestore"]
    C[("commands<br/>per phone")]
    S[("device<br/>live state")]
    L[("sessions · renters<br/>events")]
  end
  subgraph Phone["📱 Rental phone · Device Owner"]
    F["Flutter UI<br/>lock screen · owner panel"]
    K["Kotlin engine<br/>countdown · kiosk · alarm"]
  end
  W -- "one batch per action" --> C
  O -- "one batch per action" --> C
  W --> L
  C -- "listen, works offline" --> F
  F <--> K
  F -- "ACK + state, on events only" --> S
  S -- "live countdown" --> W
  S -- "live countdown" --> O
```

- **The phone is the source of truth.** The Kotlin engine counts down on `SystemClock.elapsedRealtime()`,
  so changing the clock does nothing, and it keeps working with no internet.
- **No per-second writes.** Each screen extrapolates the countdown from `remainingSeconds` and `anchorAt`.
  Firestore only stores these events: `SESSION_START`, `SESSION_PAUSE`, `SESSION_RESUME`, `SESSION_EXTEND`,
  `DEVICE_LOCK`, `DEVICE_UNLOCK`, `UTANG_PAYMENT`, `TEST_MODE_RUN`.
- **One writer per field.** The admin writes commands and billing; each phone writes only its own live state.

### Session lifecycle

```mermaid
stateDiagram-v2
  direction LR
  [*] --> AVAILABLE
  AVAILABLE --> ACTIVE: Start session
  ACTIVE --> PAUSED: Pause
  PAUSED --> ACTIVE: Resume
  ACTIVE --> ACTIVE: Extend
  ACTIVE --> LOCKED: Time is up or remote lock
  LOCKED --> ACTIVE: Extend & continue
  ACTIVE --> AVAILABLE: End session
  PAUSED --> AVAILABLE: End session
  LOCKED --> AVAILABLE: End session
```

Only **ACTIVE** lets the renter use the phone. In every other state, including **AVAILABLE**, a rental phone
shows the HULAM KO! lock screen, unless the owner has opened **Owner mode** for 15 minutes.

## 🚀 Getting started

> [!IMPORTANT]
> Follow the **[Firebase setup guide](docs/FIREBASE_SETUP.md)** first. It creates the project, publishes the
> security rules and fills in `web/.env` and `mobile/env/firebase.json` (both are git-ignored).

**Web app**
```bash
cd web
npm install
npm run dev            # http://localhost:5173
```

**Android app**
```bash
cd mobile
flutter pub get
flutter run --dart-define-from-file=env/firebase.json
flutter build apk --release --dart-define-from-file=env/firebase.json
```

Then prepare each rental phone with the **[Device Owner setup guide](docs/DEVICE_OWNER_SETUP.md)**.

## 🔑 Owner PINs

Rental phones have **no** screen lock, so each phone gets its own owner-only PINs, up to 10 per phone:

1. Admin → **Devices** → a unit → **Add PIN** → name it (e.g. "Staff - Ana") → **PIN**.
2. The rental phone opens **New owner PIN** by itself, and you type the PIN there.
   If the phone already has PINs, one of them (or the master PIN) is asked first.
3. From then on, **any** of that phone's PINs, or the master PIN, is needed to unlock it, open the owner
   controls, and **sign the unit out**.
4. Remove a PIN with 🗑 in Devices. The phone drops it the next time it is online.

> [!NOTE]
> **Why no fingerprint on rental phones?** Android only keeps fingerprints while a system screen lock is set,
> and that lock would stop the renter from using the phone. Fingerprint/face is used on the **owner's** phone
> instead, before PINs are revealed.

## 🛡️ Anti-cheat protections

These need the app to be the phone's **Device Owner** (set once with `adb`).

| # | Protection | How | Where |
|:-:|---|---|---|
| 1 | Offline immunity | Native engine + local state; Firestore offline queue | `RentalEngine.kt`, `RentalStore.kt` |
| 2 | Clock tampering | Countdown on `elapsedRealtime()`; `DISALLOW_CONFIG_DATE_TIME` + auto time | `RentalEngine.kt`, `KioskManager.kt` |
| 3 | Force-stop / clear data / clear cache / uninstall | `setUserControlDisabledPackages` + `DISALLOW_APPS_CONTROL` + `setUninstallBlocked`; sticky foreground service. Lifted only inside the app with the admin's **protection password** | `KioskManager.kt`, `RentalService.kt` |
| 4 | Reboot persistence | `BOOT_COMPLETED` receiver; remaining time reconciled after boot | `Receivers.kt`, `RentalEngine.kt` |
| 5 | Safe mode blocked | `DISALLOW_SAFE_BOOT` | `KioskManager.kt` |
| 6 | Factory reset blocked | `DISALLOW_FACTORY_RESET`; Android's "blocked" screen shows a HULAM KO! message | `KioskManager.kt` |
| 7 | Kiosk lock | `setLockTaskPackages` + `LOCK_TASK_FEATURE_NONE`, on whenever no session is running and after 0:00 | `KioskManager.kt`, `RentalController.kt`, `MainActivity.kt` |
| 8 | Max alarm volume | `STREAM_ALARM` forced to max; volume-down and mute blocked; Do Not Disturb bypass | `AlarmController.kt`, `MainActivity.kt` |

**Phones that are not Device Owner** get a best-effort fallback instead, turned on from Owner → *Not fully
protected*: **Device admin** (Android greys out Force stop and Clear storage, and uninstall needs the admin turned
off first) and **Display over other apps** (`KioskGuard.kt` covers other apps and brings the lock screen back).
Android's screen pinning is not used, because its *"No, thanks"* button let renters skip the lock. See
[the setup guide](docs/DEVICE_OWNER_SETUP.md#phones-that-are-not-device-owner).

> [!WARNING]
> A browser cannot do any of these. **Browser Unit Mode** (for iPhones and tablets) is only a soft lock: the
> user can leave it by closing the tab. Use Android Device Owner phones for real rentals.

## 🔐 Security

- **No keys in the code.** Firebase config lives only in `web/.env`, Vercel environment variables and
  `mobile/env/firebase.json`, all git-ignored. So are `google-services.json`, `key.properties` and `*.jks`.
- **Security rules protect the data**, not the API key:
  - each phone reads and writes only its own data;
  - events can't be edited or deleted;
  - plain-text PINs are readable by admins only, and phones keep only salted SHA-256 hashes.
- **No source maps** in production builds.
- API keys are restricted to the Vercel domain and the signed APK
  ([guide, Part D](docs/FIREBASE_SETUP.md#part-d-hide-and-lock-down-the-keys)).

### 💸 Free-tier compliance
- No Cloud Functions, no Cloud Storage, no Blaze plan. The logo and alarm sound are bundled in the apps.
- Rental-phone accounts are created from the admin app through a secondary Firebase app (`SecondaryWorker`),
  so no server or Admin SDK is needed.
- About 15–20 writes per complete rental. The countdown itself never writes.

## 📚 Documentation

| Guide | What's inside |
|---|---|
| [Firebase setup](docs/FIREBASE_SETUP.md) | Project, Auth, Firestore rules, `.env`, Vercel deploy, APK build, key restrictions |
| [Device Owner setup](docs/DEVICE_OWNER_SETUP.md) | Preparing a rental phone: `adb`, protections, owner PINs, test session, walk-ins, owner mode, phones without Device Owner |
| [Firestore schema](docs/FIRESTORE_SCHEMA.md) | Every collection and field, who writes it, and what each event means |

<details>
<summary><b>📁 Folder structure</b></summary>

```
LOYXKY_RENTAL/
├─ firestore.rules · firestore.indexes.json · firebase.json
├─ docs/       FIREBASE_SETUP.md · DEVICE_OWNER_SETUP.md · FIRESTORE_SCHEMA.md
├─ web/        vercel.json · .env.example
│  └─ src/
│     ├─ lib/         firebase · actions · deviceSync · engine · alarm · pin · pricing · live · types
│     ├─ hooks/       useFirestore · useAuthRole · useAdminData · useNow
│     ├─ components/  Splash · Layout · DeviceCard · DeviceActions · LockedAlerts · ui
│     └─ pages/       Login · Dashboard · Renters · Devices · Settings · Analytics · UnitScreen
└─ mobile/     pubspec.yaml · env/firebase.example.json · assets/{images,sounds}
   ├─ lib/
   │  ├─ core/     theme · pricing · pin · models · native · audio · local_notifs · owner_auth
   │  ├─ admin/    admin_home · dashboard_page · session_sheets · admin_actions · admin_data
   │  ├─ device/   device_home · device_controller · device_sync
   │  └─ widgets/  splash · common
   └─ android/app/src/main/kotlin/app/loyxky/rental/
        RentalEngine · RentalStore · RentalController · RentalService · Notifier
        AlarmController · KioskManager · KioskGuard · Receivers · NativeBridge · LoyxkyApplication · MainActivity
```

</details>

<details>
<summary><b>🧯 Troubleshooting: APK build fails with "PKIX path building failed"</b></summary>

Gradle can't download from Maven because something on the PC inspects HTTPS traffic (an antivirus web shield or
a proxy), and Java doesn't trust its certificate. Either:

- turn off HTTPS/SSL scanning in the antivirus while building; or
- import the antivirus/proxy root certificate into the JDK that Gradle uses (`flutter doctor -v` shows its path):
  ```bash
  keytool -importcert -alias local-https-inspection -file root.cer -cacerts -storepass changeit
  ```

</details>

---

<div align="center">
<sub>Built for small cellphone rental shops · ₱10 per hour · runs on free tiers</sub>
</div>
