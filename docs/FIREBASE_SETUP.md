# Firebase setup: step by step (Spark plan, ₱0)

This sets up everything LOYXKY needs: **Firebase Authentication (email/password)**
and **Cloud Firestore**. Nothing else. No Cloud Functions, no Storage, no Blaze
upgrade. Allow about 20 minutes.

> **Before you start:** a Google account, Node.js 18+ (for the web app) and the
> Flutter SDK (for the Android app).

---

## Part A: Create the project

### Step 1: Create a Firebase project
1. Open <https://console.firebase.google.com> → **Create a project**.
2. Name it, e.g. `loyxky-rental`. Note the **Project ID** shown under the name (e.g. `loyxky-rental-4f2a1`).
3. **Google Analytics:** turn it **off** (not needed).
4. Click **Create project**. New projects are on the free **Spark** plan. **Do not upgrade to Blaze.**

### Step 2: Turn on Email/Password sign-in
1. Left menu → **Build → Authentication** → **Get started**.
2. **Sign-in method** tab → **Email/Password** → enable the **first** switch only (leave "Email link" off) → **Save**.
3. **Settings** tab → **User actions**:
   - **Enable create (sign-up)**: leave **ON**. The admin app creates the rental-phone accounts with it.
     Strangers who sign up get nothing: the security rules give them zero access.
   - **Email enumeration protection**: leave **ON**.

### Step 3: Create the Firestore database
1. Left menu → **Build → Firestore Database** → **Create database**.
2. Edition: **Standard**. Database ID: keep **`(default)`** (the apps use the default database).
3. Location: **`asia-southeast1` (Singapore)**, the closest region to the Philippines.
   ⚠️ You cannot change this later.
4. Choose **Start in production mode** → **Create**.

### Step 4: Publish the LOYXKY security rules
These rules **are** your security. Without them nothing is protected.

**Option 1: console (simplest)**
1. Firestore Database → **Rules** tab.
2. Delete everything there, paste the full contents of [`firestore.rules`](../firestore.rules) → **Publish**.

**Option 2: Firebase CLI**
```bash
npm install -g firebase-tools
firebase login
cd LOYXKY_RENTAL
firebase use --add            # pick your project, alias "default"
firebase deploy --only firestore:rules,firestore:indexes
```
No composite indexes are needed: every query uses a single field.

---

## Part B: Connect the web app (Vercel)

### Step 5: Register a Web app
1. Project Overview (⚙️ gear) → **Project settings** → **General** → *Your apps* → click **`</>` (Web)**.
2. Nickname `LOYXKY Web`. **Do not** tick "Firebase Hosting" (we use Vercel) → **Register app**.
3. You will see a `firebaseConfig = { apiKey: …, authDomain: …, … }` block. Keep this page open.

### Step 6: Put the config in `web/.env` (never in code)
The file **`web/.env` already exists** with empty values. Open it and paste each value after the `=`
(no quotes, no spaces). Fill it from the config block:

| `web/.env` key | value from `firebaseConfig` |
|---|---|
| `VITE_FIREBASE_API_KEY` | `apiKey` |
| `VITE_FIREBASE_AUTH_DOMAIN` | `authDomain` |
| `VITE_FIREBASE_PROJECT_ID` | `projectId` |
| `VITE_FIREBASE_STORAGE_BUCKET` | `storageBucket` |
| `VITE_FIREBASE_MESSAGING_SENDER_ID` | `messagingSenderId` |
| `VITE_FIREBASE_APP_ID` | `appId` |

`web/.env` is git-ignored, so it is never committed. Restart `npm run dev` after editing it.

### Step 7: Create the owner account
```bash
npm install
npm run dev          # opens http://localhost:5173
```
1. The splash plays, then the login page. Choose **First-time owner setup**.
2. Enter your email and a strong password → **Create owner account**.
   The rules allow this **only once**: the first account to claim `meta/owner` becomes the owner/admin.
3. You land on the Dashboard. Open **Settings**: the **Master Device Unlock PIN** starts as **`1234`**.
   **Change it now** (4–8 digits). Use the 👁 toggle to show it whenever you forget it.

### Step 8: Deploy to Vercel (free Hobby plan)
1. Push the project to a **private** GitHub repo (check `git status` first: no `.env` must appear).
2. <https://vercel.com/new> → import the repo.
3. **Root Directory:** `web` · **Framework Preset:** Vite (build `npm run build`, output `dist`, already in `vercel.json`).
4. **Environment Variables:** add the same six `VITE_FIREBASE_*` keys and values (tick Production and Preview).
5. **Deploy**. `vercel.json` rewrites every route to `index.html`, so `/renters`, `/analytics` and the rest work on refresh.

---

## Part C: Connect the Android app

### Step 9: Register an Android app
1. Project settings → *Your apps* → **Add app → Android**.
2. **Package name:** `app.loyxky.rental` (must match exactly).
3. Nickname `LOYXKY Android`. SHA-1 is optional now (needed in Step 13).
4. **Register app** → **Download `google-services.json`**. You only need it to copy values; the build does **not** use the file,
   and it is git-ignored anyway.

### Step 10: Fill `mobile/env/firebase.json` (never committed)
The file **`mobile/env/firebase.json` already exists** with empty values. Fill it from `google-services.json`:

| `env/firebase.json` key | where it is in `google-services.json` |
|---|---|
| `FIREBASE_API_KEY` | `client[0].api_key[0].current_key` |
| `FIREBASE_ANDROID_APP_ID` | `client[0].client_info.mobilesdk_app_id` |
| `FIREBASE_MESSAGING_SENDER_ID` | `project_info.project_number` |
| `FIREBASE_PROJECT_ID` | `project_info.project_id` |
| `FIREBASE_STORAGE_BUCKET` | `project_info.storage_bucket` |

The values are injected at build time with `--dart-define-from-file`, so **no key is written in any `.dart` file**:
```bash
flutter run --dart-define-from-file=env/firebase.json
```

### Step 11: The release signing key (already created on this PC)
**What it is:** a file that "signs" the APK so Android knows every update comes from you. Android only
installs an update if it is signed with the **same key** as the app already on the phone. Rental phones block
uninstalling (Device Owner), so if this key is lost you would have to factory-reset every phone to install a
new version. Treat it like the keys to your shop.

**Already done for you:**

| File | What it is |
|---|---|
| `C:\Users\<you>\loyxky-release.jks` | The key itself |
| `mobile/android/key.properties` | Tells the build where the key is and its password (git-ignored) |

The build picks these up automatically; you don't need to type anything.

**What you must do: back them up.** Copy **both files** to two safe places, for example a USB flash drive and
your Google Drive. Never put them in the GitHub repo.

<details>
<summary>Making a key on another PC (only if you lost the files and have no backup)</summary>

```powershell
& "C:\Program Files\Android\Android Studio\jbr\bin\keytool.exe" -genkeypair -keystore "$env:USERPROFILE\loyxky-release.jks" `
  -storetype PKCS12 -alias loyxky -keyalg RSA -keysize 2048 -validity 10000 -dname "CN=LOYXKY, O=LOYXKY"
```
Then create `mobile/android/key.properties`:
```properties
storeFile=C:/Users/<you>/loyxky-release.jks
storePassword=<the password you typed>
keyAlias=loyxky
keyPassword=<the same password>
```
A new key cannot update phones that already have the old one installed.
</details>

### Step 12: Build the APK
```bash
cd mobile
flutter build apk --release --dart-define-from-file=env/firebase.json
# → build/app/outputs/flutter-apk/app-release.apk
```
Then provision phones (web **Devices** page) and follow [`DEVICE_OWNER_SETUP.md`](DEVICE_OWNER_SETUP.md).

---

## Part D: Hide and lock down the keys

### What "hidden" means for Firebase
A Firebase `apiKey` is an **identifier, not a password**. Every browser and phone needs it to talk to
Firebase, so it always ends up inside the built app (the JS bundle and the APK). You cannot hide it from a
determined user. What this project does:

| Protection | Where |
|---|---|
| Keys never in source code or git | `web/.env`, Vercel env vars, `mobile/env/firebase.json` (dart-define), all git-ignored by [`.gitignore`](../.gitignore) |
| `google-services.json`, `key.properties`, `*.jks`, service-account files can't be committed | [`.gitignore`](../.gitignore) |
| No source maps in production | `web/vite.config.ts` → `sourcemap: false` |
| Data access controlled by **security rules**, not by the key | [`firestore.rules`](../firestore.rules) |
| Plain-text master PIN readable by admins only; phones get a salted SHA-256 | `settings/global` vs `settings/devicePin` |
| Protection password (removes anti-uninstall / anti-reset): plain for admins only, phones get a salted SHA-256 | `settings/global` vs `settings/protection` |
| Per-phone owner PINs: plain text readable by admins only, the phone keeps salted SHA-256s; the phone can only **add** a PIN, and only while you have an "Add PIN" request open | `deviceSecrets/{deviceId}` vs `devices/{id}.unlockPins` |
| Rental-phone passwords kept for the sign-in QR, readable and writable by admins only | `deviceLogins/{deviceId}` |
| No cloud backup of the phone's state or cached PIN hash | `android:allowBackup="false"` + `data_extraction_rules.xml` |

### Step 13: Restrict the API keys (recommended)
1. Open <https://console.cloud.google.com> → select the same project → **APIs & Services → Credentials**.
2. **Browser key (auto created by Firebase)** → Edit:
   - *Application restrictions* → **Websites** → add `https://YOUR-APP.vercel.app/*`, your custom domain, and `http://localhost:5173/*`.
   - *API restrictions* → **Restrict key** → tick **Identity Toolkit API**, **Token Service API**, **Cloud Firestore API**. Save.
3. **Android key (auto created by Firebase)** → Edit:
   - *Application restrictions* → **Android apps** → add package `app.loyxky.rental` + the **SHA-1** of your release key:
     `68:8F:AB:E8:93:21:E2:0E:3F:91:1F:E7:FF:77:3B:80:56:7C:DB:61` (the key from Step 11) (add the debug SHA-1 too while testing:
     `cd mobile/android && gradlew signingReport`).
   - *API restrictions*: the same three APIs. Save.

Now a copied key is useless outside your Vercel domain and your signed APK.

### If a key or secret ever leaks
- **Firebase API key** committed by mistake: Credentials → **Create credentials → API key**, apply the same
  restrictions, put the new value in `web/.env` / Vercel / `env/firebase.json`, rebuild, then **delete** the old key.
- **Keystore password**: you cannot rotate a keystore for already-installed Device-Owner phones. Keep it offline.
- **Master PIN**: change it in Settings; phones pick up the new hash on their next sync.
- **One of a unit's owner PINs**: Devices → that unit → 🗑 next to the PIN. Then **Add PIN** (while Available) to give
  that person a new one; the phone asks for an existing PIN (or the master PIN) first.
- **A device account password** (or a photo of its sign-in QR): Firebase console → Authentication → Users → reset it.
  Then Devices → that phone → **Sign-in QR** → *Password changed?* → enter the new password, and scan the new QR on the phone.

### Never needed (don't create them)
- A **service-account / Admin SDK JSON**. Nothing in LOYXKY uses one.
- Cloud Functions, Storage buckets, or the Blaze plan.

---

## Part E: Spark-plan budget (free daily quota)

| Free quota | LOYXKY usage |
|---|---|
| 50,000 reads / day | Admin dashboards read a document only when it **changes**; analytics reads events once per page view |
| 20,000 writes / day | ~15–20 writes per complete rental (start, ack, extend, lock, unlock). The countdown itself **never** writes |
| 1 GiB stored | Text only; years of events for a small shop |

The countdown runs on each phone. Firestore only sees discrete events: `SESSION_START`, `SESSION_PAUSE`,
`SESSION_RESUME`, `SESSION_EXTEND`, `DEVICE_LOCK`, `DEVICE_UNLOCK`, `UTANG_PAYMENT`, `TEST_MODE_RUN`.

## Quick check that the rules work
- Sign in on the web with a random new account (not the owner): you should see **"This account has no LOYXKY access"**.
- Sign in with `unit01@loyxky.app` on a browser: you should get **Browser Unit Mode**, never the dashboard.
- Devices → a unit → **Sign-in QR** shows a QR. On the phone, **Scan QR to sign in** opens it as that unit.
- Devices → a unit → **Add PIN** → **PIN**: the phone (signed in as that unit) shows **New owner PIN**.
  Save a PIN there; it appears in the unit's PIN list and **Show** reveals it.
