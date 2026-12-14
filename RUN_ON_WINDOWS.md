# Running TapClaim with only Windows 11 + iPhone 17 Pro Max

You don't need a Mac. The plan works in three stages:

```
 ① GitHub (free cloud Mac)  ──builds──▶  TapClaim.ipa
 ② Windows 11 + Sideloadly  ──signs with your Apple ID + installs──▶  iPhone
 ③ iPhone: trust + Developer Mode  ──▶  app runs
```

**Time:** about 45 minutes the first time, then 2 minutes each week.
**Cost:** free.
**Limits of a free Apple ID:**
- the app stops opening after **7 days**, so you re-install it (Stage 5);
- at most 3 sideloaded apps on the phone at once;
- at most 10 new App IDs per week.

> 🇨🇳 **In mainland China**, GitHub can be slow or blocked. Use a VPN for Stages 1–2. Sideloadly and Apple sign-in usually work without one.

---

## Stage 1: Put the project on GitHub (one time, about 10 minutes)

1. Go to **github.com** and create a free account. Verify your email.
2. Click **+** (top right) → **New repository**.
   - Name: `TapClaim`
   - **Public** (macOS build time is unlimited and free for public repos) or **Private** (also fine: one build uses about 50 of your 2,000 free monthly minutes).
   - Don't tick "Add a README". Click **Create repository**.
3. On your PC, **unzip `TapClaim.zip`**. Open the `TapClaim` folder. You should see `README.md`, `RUN_ON_WINDOWS.md`, `TapClaim.xcodeproj`, a `TapClaim` folder and a `.github` folder.
   - Can't see `.github`? In File Explorer, choose **View → Show → Hidden items**.
4. On the new repository's page, click the link **"uploading an existing file"**.
5. **Select everything inside** the `TapClaim` folder (Ctrl+A), including `.github`, and **drag it** onto the GitHub page. Drag the contents, not the outer folder.
6. Wait until all files are listed, then click **Commit changes**.

**Check:** the repository's main page shows `TapClaim.xcodeproj`, `TapClaim`, `README.md`, etc. at the top level. Click into `.github` → `workflows` and confirm `build-ipa.yml` is there.

> **`.github` didn't upload?** On the repo page, click **Add file → Create new file**. Type the name `.github/workflows/build-ipa.yml` (the slashes create the folders). Open `build-ipa.yml` from the zip in Notepad, copy everything, paste it in, then click **Commit changes**.

---

## Stage 2: Let GitHub build the app (about 5–10 minutes, automatic)

1. Click the **Actions** tab of your repository.
   - If GitHub asks, click **"I understand my workflows, go ahead and enable them"**.
2. You'll see a run called **Build TapClaim IPA**. It started when you uploaded.
   - No run there? Click **Build TapClaim IPA** on the left → **Run workflow** → **Run workflow**.
3. Wait for the **green ✓** (about 5–10 minutes).
4. Click the finished run. Scroll down to **Artifacts** and click **TapClaim-ipa** to download it.
5. The download is a `.zip`. **Extract it**: inside is **`TapClaim.ipa`**. Put it on your Desktop.

> **Red ✗ instead?** Click the run → click the failed step (e.g. "Build the app") → scroll to the red lines.
> Copy the lines that contain `error:` and send them to me. I'll fix the code; you upload the fixed file and it rebuilds automatically.

---

## Stage 3: Install Sideloadly and Apple's drivers on Windows (one time)

Sideloadly needs Apple's **website versions** of iTunes and iCloud to talk to your iPhone. The Microsoft Store versions don't work.

1. If you have iTunes or iCloud from the **Microsoft Store**, uninstall them first: **Settings → Apps → Installed apps**. Also uninstall **Apple Devices** if it's there.
2. Install **iTunes 64-bit** from Apple: `https://www.apple.com/itunes/download/win64`
3. Install **iCloud for Windows**, using the download link on **sideloadly.io** (the older web installer).
4. Download and install **Sideloadly** from **https://sideloadly.io**. Use only this official site.
5. Restart the PC.

---

## Stage 4: Install TapClaim on the iPhone

1. Connect the iPhone 17 Pro Max with a **USB-C cable**. Unlock it and tap **Trust This Computer**, then enter your passcode.
2. Open **Sideloadly**.
   - **iDevice:** your iPhone should appear. If it doesn't, open iTunes once, make sure it sees the phone, then reopen Sideloadly.
   - **IPA:** click the IPA icon and choose `TapClaim.ipa` from your Desktop.
   - **Apple account:** type your Apple ID email.
3. Click **Start**. Enter your Apple ID password, and the **6-digit code** that appears on your iPhone (two-factor authentication).
   - Your password goes to Apple only. If you prefer, you can use a second, spare Apple ID.
4. Wait until Sideloadly says **Done**. The TapClaim icon appears on the iPhone.

### First launch on the iPhone (one time)

5. **Turn on Developer Mode:** **Settings → Privacy & Security** → scroll to the bottom → **Developer Mode** → **On** → **Restart**.
   - After the restart, tap **Turn On** and enter your passcode.
   - The option only appears after Sideloadly has installed the app (step 4).
6. **Trust your Apple ID:** **Settings → General → VPN & Device Management** → tap your Apple ID email → **Trust**.
7. Open **TapClaim**:
   - **Location:** tap **Allow While Using App**, and make sure **Precise** is **On**. Without precise location, iOS won't report iBeacons.
   - **Notifications** (asked the first time you claim something): tap **Allow**.
8. Turn **Bluetooth** on (Control Centre).

### Quick test

- **Nearby** tab: within a few seconds, **Tag #1, #2 and #3** appear at about −50 to −60 dBm when they're near the phone.
- Hold one tag against the phone. It gets the **NEAREST** badge.
- Now follow the **demo script in README.md, Part 6**.

---

## Stage 4b: Put TapClaim on the Apple Watch

The watch app is inside the same `TapClaim.ipa`.

1. Make sure the watch is **paired** with the iPhone, and turn on **Developer Mode on the watch**: **Settings → Privacy & Security → Developer Mode → On**, restart, then confirm. If the option isn't there, do step 2 first, then come back.
2. After Sideloadly installs the iPhone app, open the **Watch** app on the iPhone → **My Watch** → scroll to **Available Apps** → **TapClaim → Install**.
3. If TapClaim isn't listed, Sideloadly may have removed the watch app. Look in its log for *"Watch apps will be stripped"*. In that case use **WatchBridge** on Windows, or an Xcode Mac, to install the watch app. See the README.
4. On the iPhone, go to **Profile → Apple Watch → Connect** and enter your password. The watch logs in by itself.
5. On the watch, allow **Bluetooth** when asked.

## Stage 5: Every 7 days (or after changing the code)

- **The app stopped opening?** Plug in the iPhone, open Sideloadly, choose the same `TapClaim.ipa` and the same Apple ID, then click **Start**. Your claims are kept, because it updates the existing app.
- **Changed the code?**
  1. On GitHub, open the file → click the ✏️ pencil → edit → **Commit changes**.
  2. Actions rebuilds automatically. Download the new `TapClaim.ipa`.
  3. Install it with Sideloadly as above.

---

## Troubleshooting

| Problem | Fix |
|---|---|
| Sideloadly doesn't see the iPhone | Use a data cable (not charge-only), unlock the phone, tap Trust. Make sure iTunes is the **apple.com** version, then restart the PC. |
| "Your maximum App ID limit has been reached" | Free accounts can create 10 App IDs per week. Wait a few days, or use another Apple ID. |
| Login or 2FA errors in Sideloadly | Make sure the iPhone is unlocked when the code arrives. Try again, or use a spare Apple ID. |
| App icon greyed out, or "Untrusted Developer" | Stage 4, step 6 (VPN & Device Management → Trust). |
| "Developer Mode required" | Stage 4, step 5. |
| App installed but no tags found | Check Location is **While Using** with **Precise On**, and Bluetooth is on. In the app, Profile should show UUID `FDA50693-A4E2-4FB1-AFCF-C6EB07647825` and Major `1`. |
| Theft warning fires from too far away | Profile → change the limit to **−60** or **−55** (see README Part 6). |
| GitHub build fails | Send me the red `error:` lines from the Actions log. |
