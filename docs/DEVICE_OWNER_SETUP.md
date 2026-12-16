# Rental phone setup (Device Owner)

Do this once per rental phone. Device Owner mode is what lets **HULAM KO!**:
- keep the phone locked whenever no session is running: no Home, Recents or other apps until the owner starts a
  session, and no "App is pinned" prompt the renter can dismiss;
- lock the phone by itself when the time reaches 00:00;
- block force-stop, clear-data, clear-cache, uninstall, safe mode and factory reset;
- keep the alarm at maximum volume.

Without it the app still counts down, locks and plays the alarm, but a renter can get around it. See
[Phones that are not Device Owner](#phones-that-are-not-device-owner).

**You need:**
- A PC with **adb**: Android SDK Platform-Tools, or `flutter doctor` already has it.
- The signed release APK: `mobile/build/app/outputs/flutter-apk/app-release.apk` (see [FIREBASE_SETUP.md](FIREBASE_SETUP.md), Step 12).
- The device account for this phone: Admin → **Devices** → **Add phone**. It shows a **sign-in QR** for the phone
  (you can show it again any time with **Sign-in QR** on that phone's card).

> [!NOTE]
> The app is called **HULAM KO!** on the phone, but its package name stays `app.loyxky.rental`. Device Owner and
> app updates depend on that name, so it never changes.

## 1. Factory reset with no accounts
Android only accepts a new Device Owner on a phone with **no accounts**.

1. Settings → System → Reset → **Erase all data**.
2. In the setup wizard, **skip** the Google account (and Mi/Samsung account). Connect Wi-Fi only.
3. Do **not** set a screen lock. Rental phones have no PIN/pattern, so the renter can use them.

## 2. Turn on USB debugging
1. Settings → About phone → tap **Build number** 7 times.
2. Settings → Developer options → **USB debugging** ON.

**Xiaomi / Redmi / POCO** also need:
- **Install via USB** and **USB debugging (Security settings)** ON. These need a SIM and a Mi account; sign out of
  the Mi account again afterwards.
- Settings → Apps → Permissions → **Autostart**: allow HULAM KO! after installing.

## 3. Install and make HULAM KO! the Device Owner
```bash
adb devices                                  # accept the RSA prompt on the phone
adb install app-release.apk
adb shell dpm set-device-owner app.loyxky.rental/.LoyxkyDeviceAdminReceiver
```

Expected output:
```
Success: Device owner set to package app.loyxky.rental
```

| Error | Fix |
|---|---|
| `Not allowed to set the device owner because there are already some accounts` | Remove every account (Google, Mi, Samsung, WhatsApp backup…) or factory reset again |
| `already several users on the device` | Remove extra users / Second Space / Dual Apps, or factory reset |
| `Unknown admin` | The APK isn't installed or the package name differs: reinstall the same APK |
| `device owner is already set` or `already provisioned` | Factory reset (step 1), then run the commands again before adding any account |

## 4. Sign in and protect the phone
1. Open **HULAM KO!** → **Scan QR to sign in** → allow the camera → point it at the phone's sign-in QR
   (Admin → Devices → **Sign-in QR**). No typing. You can still sign in with the email and password
   (e.g. `unit01@loyxky.app`) under *or with email*.
2. Allow **notifications**. Tap **Owner** → enter the master PIN → the **Protection** card:
   - **Battery** → Allow (unrestricted).
   - **Exact alarms** → Allow (Android 12+).
   - **Do Not Disturb** → Allow, so the alarm sounds even in Do Not Disturb.
   - **Re-apply** → the checklist should read *Device Owner (full lock)* ✓ and the badge turns green.
3. In the admin (web or the owner's phone): **Devices** → this unit should show a *Device Owner* badge. On the dashboard,
   a phone without it shows *Not Device Owner: basic lock only*.

From now on the phone shows the HULAM KO! lock screen whenever no session is running. Only the owner can get past it
(see [Owner mode](#owner-mode-use-the-phone-yourself)).

## 5. Add the owner PINs for this phone
A phone can have **one or more** owner PINs (up to 10), for example one for you and one per staff member.

1. Admin → **Devices** → this unit → **Add PIN**. Name it (e.g. "Owner", "Staff - Ana"), then choose **PIN**.
   Fingerprint is shown but disabled; see why below.
2. The rental phone opens **New owner PIN: <name>** by itself. Type a 4–8 digit PIN, then repeat it.
   From the second PIN on, the phone first asks for one of its existing PINs (or the master PIN).
3. The PIN appears in the unit's list in Devices. Tap **Show** to see all of them. Repeat **Add PIN** for each person.

From then on, **any** of these PINs (or the master PIN as a backup) is required to:
- unlock the phone when it is locked or out of time;
- open the Owner panel (add time, resume, end session, owner mode, test alarm);
- **sign the unit out of HULAM KO!**.

To change someone's PIN, add a new one for them, then remove the old one with 🗑. Removing works any time, even
while the unit is rented, and reaches the phone the next time it is online.

**Why no fingerprint on rental phones:** Android enrolls fingerprints only after a system screen lock
(PIN/pattern/password) is set. That lock would apply to the whole phone and stop the renter from using it. On the
**owner's own phone** (admin mode), HULAM KO! does use fingerprint/face to protect revealing PINs.

## 6. Test before renting it out
1. Before any session: press Home, Recents and Back. The phone must stay on the **Ready to rent** screen.
2. Owner → PIN → **Test alarm**. It plays at max volume for **5 seconds** and stops by itself (or tap *Stop test*).
3. Admin → Dashboard → this unit → **Test · 1 min** (**Test** on the web; ₱0, not counted in analytics). Expect:
   - the countdown ring on the phone and the sticky notification counting down;
   - Bisaya reminders at 0:30 and 0:15 (test thresholds; real sessions use 10 and 5 minutes);
   - at 0:00, the phone jumps back to HULAM KO! by itself: the **BAYAD!** screen and a looping
     **"Bayad, bayad, bayad, bayad!"** at max volume.
4. Try the volume-down button, Home and Recents: nothing should get past the lock screen.
5. Pause from the admin: the phone shows **Session paused** with the time left frozen. Resume continues from there.
   Then turn on airplane mode and do the same on the phone: **Owner** → PIN → **Pause**, then **Resume**. It works
   offline and syncs when the phone is back online.
6. Start a session for a renter, then **End session** (admin, or Owner → PIN on the phone) with time left. The
   renter's **Saved time** in Renters goes up by that time once the phone has synced.
7. Also try: swipe the notification away (it comes back), reboot during a session (the timer continues), and turn on
   airplane mode (the timer and lock still work).

## Saved time (renters)
Each renter has **Saved time**: paid time they have not used yet.

- **Start session** shows the renter's saved time. All of it goes onto the phone, and you can add more (paid or
  utang). A renter with no saved time must buy time to start.
- **End session** gives the time that was left back to the renter (on the web you can untick *Save … time left*).
  The phone counts it, so it is exact, also when the owner ends the session on the phone with no internet.
- **Renters → Add time** adds time any time: saved for their next rental, or, if they are using a phone right now,
  straight onto that phone.

Rental phones need app **1.2.0** or newer to give time back: install the new APK on every rental phone.

## Walk-in sessions (no renter)
**Start session** in the admin defaults to **Walk-in (no renter)**: pick the phone and the time, and the renter pays
upfront. A walk-in can't run up utang or keep unused time, so *Add time* for a walk-in is always paid and time left
at *End session* is not kept. Pick a renter from the list instead when you want utang or saved time.

## Owner mode (use the phone yourself)
Because the phone is locked whenever no session runs, the owner uses **Owner mode** to use it:

1. Tap **Owner** → an owner PIN → **Owner mode**.
2. Home, apps and Settings open for **15 minutes**. A banner shows the time left, with **Lock now**.
3. The phone locks again by itself after 15 minutes, when a session starts, when you tap **Lock now**, or when the
   phone restarts.

HULAM KO! itself stays protected during owner mode: it still can't be uninstalled, force-stopped or cleared.

## 7. Updating the app
Install updates with the **same release keystore**: `adb install -r app-release.apk`, or copy the APK to the phone.
A Device Owner app signed with a different key cannot be updated; the phone would need a factory reset.
Keep `loyxky-release.jks` and its passwords backed up offline.

Version 1.1.0 renamed the app from LOYXKY to HULAM KO!. It is the same app (same package and key), so it installs
over the old one and keeps Device Owner, sign-in and PINs.

## 8. Uninstall protection and the protection password
A renter **cannot uninstall HULAM KO!, factory reset the phone, or use Clear storage / Clear cache / Force stop**.
App settings are locked for every app on the phone, because Android's per-app protection leaves *Clear cache* open.
Android shows *"Blocked by your admin"* with the message *"Protected by HULAM KO! Only the owner can remove this app
or reset this phone."*

Android has no way to add a password box to its own uninstall or reset screens. So the password is asked inside
HULAM KO! instead:

- **Set it:** Admin → **Settings** → **Protection password** (6 or more characters). Change it any time; phones get
  the new one the next time they are online, and it keeps working offline after that.
- **Owner PINs can't remove protection.** Staff with a PIN can unlock rentals and use owner mode, but can't
  uninstall the app.
- Until you set a protection password, the **master PIN** works in its place.
- HULAM KO! keeps nothing important in its cache. Android may empty an app's cache on its own when storage is low,
  so the countdown, lock and alarm never depend on it.

> [!NOTE]
> Factory reset from **Settings** is blocked. A reset from Android's recovery menu (power + volume buttons) is below
> what any app can block. It erases HULAM KO!, so keep phones in sight and check *Last seen* on the dashboard.

## 9. Retire a phone (sell / repair / reuse)
1. Make sure the unit is **Available**.
2. On the phone: **Owner** → an owner PIN → **Remove protection (to uninstall or reset)** → the **protection password**
   → **Remove protection**. All restrictions are lifted and Device Owner is released.
3. Tap **Uninstall HULAM KO!** (or factory reset from Settings → System → Reset).
4. Delete the unit in Admin → Devices, and its login in Firebase Console → Authentication.

## Phones that are not Device Owner
If `dpm set-device-owner` was never run (for example the phone already had a Google account), Android does not let
any app fully lock it. The Owner panel then shows **Not fully protected** with two fixes. Turn both on:

| Fix | What it does |
|---|---|
| **Device admin** → *Activate* | Android greys out **Force stop** and **Clear storage** for HULAM KO!, and it can't be uninstalled until the admin is turned off. Trying to turn it off locks the screen and brings HULAM KO! back. |
| **Display over other apps** → *Allow* | When the renter leaves the lock screen without a session (or after 00:00), HULAM KO! covers the screen and brings itself back within about 1.5 seconds. |

What still gets through without Device Owner:
- Uninstall is possible after turning the device admin off in Settings, and factory reset and safe mode are not blocked.
  (On Samsung: Settings → Security and privacy → More security settings → Device admin apps → HULAM KO! →
  Deactivate.) Signing the phone in as the **owner** (admin account) turns the device admin off by itself.
- The renter can pull down the notification shade, and can reach another app for a moment before HULAM KO! comes back.
- HULAM KO! no longer uses Android's screen pinning on these phones, because its *"No, thanks"* button let the renter
  skip the lock.

For the full lock, back up the phone, then do steps 1–4 above.
