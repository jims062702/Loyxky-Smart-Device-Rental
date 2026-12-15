# Rental phone setup (Device Owner)

Do this once per rental phone. Device Owner mode is what lets LOYXKY:
- block force-stop, clear-data, uninstall, safe mode and factory reset;
- pin the lock screen (kiosk);
- keep the alarm at maximum volume.

Without it the app still counts down, locks and plays the alarm, but a renter could get around it.

**You need:**
- A PC with **adb**: Android SDK Platform-Tools, or `flutter doctor` already has it.
- The signed release APK: `mobile/build/app/outputs/flutter-apk/app-release.apk` (see [FIREBASE_SETUP.md](FIREBASE_SETUP.md), Step 12).
- The device account for this phone. Admin → Devices → *Create device account* shows the email and password **once**.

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
- Settings → Apps → Permissions → **Autostart**: allow LOYXKY after installing.

## 3. Install and make LOYXKY the Device Owner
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

## 4. Sign in and protect the phone
1. Open **LOYXKY** and sign in with this phone's device account (e.g. `unit01@loyxky.app`).
2. Allow **notifications**. Tap **Owner** → enter the master PIN → the **Anti-tamper protections** card:
   - **Battery: unrestricted** → Allow.
   - **Exact alarms** → Allow (Android 12+).
   - **DND access** → Allow, so the alarm sounds even in Do Not Disturb.
   - **Re-apply** → every row should turn ✓.
3. In the admin (web or the owner's phone): **Devices** → this unit should show *android · Device Owner ✓*.

## 5. Add the owner PINs for this phone
A phone can have **one or more** owner PINs (up to 10), for example one for you and one per staff member.

1. Admin → **Devices** → this unit → **Add PIN**. Name it (e.g. "Owner", "Staff - Ana"), then choose **PIN**.
   Fingerprint is shown but disabled; see why below.
2. The rental phone opens **New owner PIN: <name>** by itself. Type a 4–8 digit PIN, then repeat it.
   From the second PIN on, the phone first asks for one of its existing PINs (or the master PIN).
3. The PIN appears in the unit's list in Devices. Tap **Show** to see all of them. Repeat **Add PIN** for each person.

From then on, **any** of these PINs (or the master PIN as a backup) is required to:
- unlock the phone when it is locked or out of time;
- open the Owner panel (extend, resume, Unlock Only);
- **sign the unit out of LOYXKY**.

To change someone's PIN, add a new one for them, then remove the old one with 🗑. Removing works any time, even
while the unit is rented, and reaches the phone the next time it is online.

**Why no fingerprint on rental phones:** Android enrolls fingerprints only after a system screen lock
(PIN/pattern/password) is set. That lock would apply to the whole phone and stop the renter from using it. On the
**owner's own phone** (admin mode), LOYXKY does use fingerprint/face to protect revealing PINs.

## 6. Test before renting it out
1. Admin → Dashboard → this unit → **Test Unit - 1 Min** (₱0, not counted in analytics).
2. Expect:
   - the sticky notification counting down;
   - Bisaya reminders at 0:30 and 0:15 (test thresholds; real sessions use 10 and 5 minutes);
   - at 0:00, the kiosk lock screen and a looping **"Bayad, bayad, bayad, bayad!"** at max volume.
3. Try the volume-down button, Home and Recents: nothing should get past the lock screen.
4. Unlock on the phone with one of its owner PINs, or from the admin with **Unlock Only (End Session)**.
5. Also try: swipe the notification away (it comes back), reboot during a session (the timer continues), and turn on
   airplane mode (the timer and lock still work).

## 7. Updating the app
Install updates with the **same release keystore**: `adb install -r app-release.apk`, or copy the APK to the phone.
A Device Owner app signed with a different key cannot be updated; the phone would need a factory reset.
Keep `loyxky-release.jks` and its passwords backed up offline.

## 8. Decommission (sell / repair / reuse)
1. Make sure the unit is **Available**.
2. On the phone: **Owner** → an owner PIN → **Decommission: release Device Owner**. This removes all restrictions and releases
   Device Owner.
3. Then uninstall LOYXKY, delete the unit in Admin → Devices, and delete its login in
   Firebase Console → Authentication.
