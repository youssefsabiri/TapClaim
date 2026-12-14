# TapClaim iOS app: beginner's guide

This guide takes you from zero to the TapClaim prototype running on your iPhone and talking to your BLE tags. No iOS experience needed. Follow the parts in order.

---

## Part 0: What you need

| Item | Notes |
|---|---|
| **A Mac** *or* **a Windows PC** | **Only have Windows? Follow `RUN_ON_WINDOWS.md` instead of Parts 3 and 5.** A free cloud Mac builds the app, and Sideloadly installs it from Windows. |
| **Xcode 16 or newer** | Free from the Mac App Store. It's a large download (10+ GB), so start it early. |
| **An iPhone running iOS 17 or newer** | Plus its USB cable. |
| **A free Apple ID** | You don't need the paid Apple Developer Program. With a free ID, the app stops opening after 7 days. To fix that, connect the phone and press ▶ in Xcode again. |
| **Your tags** | 3 black Holyiot (already configured) + 6 white Radioland (configured in Part 2). |

---

## Part 1: What's in this folder

```
TapClaim/
├── README.md                ← this guide
├── RUN_ON_WINDOWS.md        ← no Mac? start here (Windows 11 + iPhone)
├── .github/workflows/build-ipa.yml  ← cloud build script used by the Windows route
├── TapClaim.xcodeproj       ← DOUBLE-CLICK THIS to open the project in Xcode
└── TapClaim/                ← the app's code
    ├── TapClaimApp.swift     App entry point; creates the 3 shared objects below
    ├── Models.swift          Data types + default settings (UUID, Major, shelves, demo users)
    ├── ClaimStore.swift      Saves/loads claims in UserDefaults (Tagging / Untagging)
    ├── BeaconScanner.swift   CoreLocation iBeacon ranging (finds tags, reads Minor + RSSI)
    ├── TheftGuard.swift      Ownership check: "This item belongs to someone else!"
    ├── ExpiryReminders.swift Local notification the morning before food expires
    ├── ContentView.swift     Tab bar (Nearby · My Food · Profile) + theft alert popup
    ├── ScanView.swift        "Nearby" tab: list of detected tags
    ├── ClaimSheet.swift      Form to claim a tag (food name, expiry, shelf, shared with)
    ├── MyFoodView.swift      "My Food" dashboard, sorted by expiry
    ├── ItemDetailView.swift  Item details + "Eaten / Untag" button
    ├── SettingsView.swift    "Profile" tab: user switch, UUID, threshold, demo mode
    ├── Components.swift      Small UI pieces (tag icon, signal bars, expiry badge)
    └── Assets.xcassets       App icon and accent colour
```

### How the app maps to your requirements

| Requirement | Where it lives |
|---|---|
| 1. Scanning & detection (UUID, Minor, RSSI) | `BeaconScanner.swift` + `ScanView.swift` |
| 2. Claiming food (name + expiry → Minor) | `ClaimSheet.swift` → `ClaimStore.claim(...)` |
| 3. "My Food" sorted by expiry | `MyFoodView.swift` (uses `ClaimStore.items(ownedBy:)`) |
| 4. Theft warning (RSSI > −70, not yours) | `TheftGuard.swift`, alert shown in `ContentView.swift` |
| 5. Untagging | `ItemDetailView.swift` button and swipe-left in My Food → `ClaimStore.untag(...)` |
| CoreLocation, not CoreBluetooth | `CLLocationManager.startRangingBeacons(satisfying:)` |
| `ObservableObject` + `@Published` | `BeaconScanner`, `ClaimStore`, `TheftGuard` |
| Local storage instead of a backend | `UserDefaults` (claims) + `@AppStorage` (settings) |

**Extras from your design deck:** shelf picker, "shared with" owners (they don't trigger the theft warning), and expiry reminders.

---

## Part 2: Prepare the tags

The app finds tags by their iBeacon identity, made of three numbers:

- **UUID** = "this is a TapClaim tag". It must be the **same on all 9 tags**: `FDA50693-A4E2-4FB1-AFCF-C6EB07647825`
- **Major** = which fridge. Use `1` on all tags.
- **Minor** = which tag. Each tag gets its own number.

| Tags | Minor | Configure with |
|---|---|---|
| Black Holyiot (motion) | 1, 2, 3 | NexBeacon Pro (password `holyiot8`) |
| White Radioland B4 | 4, 5, 6, 7, 8, 9 | RL Beacon Tool |

**Tip:** write the Minor number on each tag with a marker. You'll need it during the demo.

### 2a. Black Holyiot tags: done ✅

All three are confirmed in NexBeacon Pro (password **`holyiot8`**, the factory default):

| Tag | Frame | UUID | Major | Minor | ADV interval | RSSI at 1 m |
|---|---|---|---|---|---|---|
| Black #1 | iBeacon | `FDA50693-A4E2-4FB1-AFCF-C6EB07647825` | 1 | **1** | 10 × 100 ms = 1 s | −55 dBm |
| Black #2 | iBeacon | same | 1 | **2** | 1 s | −55 dBm |
| Black #3 | iBeacon | same | 1 | **3** | 1 s | −55 dBm |

NexBeacon Pro shows the UUID without dashes (`FDA50693A4E24FB1AFCFC6EB07647825`). It's the same UUID: the app adds the dashes.

Nothing to change. If you edit a slot later, remember to tap the **save icon (top right)**, or the change is lost. The default password `holyiot8` means anyone with the app could reconfigure your tags. That's fine for a demo, but it's worth mentioning as a security point in your report.

### 2b. Configure the 6 white Radioland tags

1. Install **RL Beacon Tool**, turn on Bluetooth and press the button on the tag (if it has one) to wake it.
2. Connect to the tag. If it asks for a password, use the default listed on the seller's product page or in the manual; check there, as it varies by seller.
3. Set the mode/frame to **iBeacon**.
4. Set **UUID** = `FDA50693-A4E2-4FB1-AFCF-C6EB07647825`, **Major** = `1`, **Minor** = `4` (then 5, 6, 7, 8, 9 for the next tags).
5. Set the advertising interval to about **500–1000 ms**. Shorter intervals react faster but use more battery.
6. Leave TX power at the default or medium. Save or apply, then disconnect.

**Check:** in RL Beacon Tool or NexBeacon Pro, the scanned list should show each tag with its new Minor.

---

## Part 3: Open the project in Xcode

1. **Install Xcode** from the Mac App Store and open it once. Accept the licence. If it offers to install the **iOS** platform/simulator, say yes.
2. **Add your Apple ID:** Xcode menu → **Settings…** → **Accounts** → **+** → **Apple ID** → sign in.
3. **Unzip** `TapClaim.zip` and **double-click `TapClaim.xcodeproj`**.
4. On the left is the **Project Navigator**. Click the blue **TapClaim** icon at the top. In the middle pane, select the **TapClaim** target (under "TARGETS").
5. Open the **Signing & Capabilities** tab:
   - Tick **Automatically manage signing**.
   - Set **Team** to *"Your Name (Personal Team)"*.
   - If you see a red error about the **Bundle Identifier**, change it to something unique, e.g. `com.youssefsabiri.tapclaim`.

> **Xcode won't open the project, or says it's from a newer version?** Use **Part 9 (Plan B)** to create a fresh project and copy the files in. It takes 5 minutes.

---

## Part 4: Info.plist keys (already done for you, here's how to check)

iOS blocks location and iBeacon access unless the app explains why. TapClaim needs only **one** key:

| Key (raw name) | Shown in Xcode as | Value |
|---|---|---|
| `NSLocationWhenInUseUsageDescription` | Privacy - Location When In Use Usage Description | TapClaim uses your location to detect the Bluetooth tags (iBeacons) on food in the shared fridge. |

This project generates its Info.plist automatically, and the key is already set. **To see it or add it yourself:** click the blue TapClaim project → target **TapClaim** → **Info** tab → under *Custom iOS Target Properties*, hover any row → click **+** → start typing *"Privacy - Location When In Use"* → paste the sentence into the Value column.

You do **not** need:
- the Bluetooth keys, because the app uses CoreLocation, not CoreBluetooth;
- "Always" location, because the demo only scans while the app is open.

---

## Part 5: Run it

### Option A: on the Simulator (to try the UI, no tags needed)

1. At the top centre of Xcode, click the device menu and pick e.g. **iPhone 16**.
2. Press **▶** (or **⌘R**). The first build takes a minute.
3. In the app, go to **Profile** → turn on **Demo mode (simulated tags)**. Fake tags 1–5 appear on **Nearby**.

> The Simulator can't detect real Bluetooth beacons. That's an Apple limitation, which is why Demo mode exists.

### Option B: on your iPhone (real tags)

1. Connect the iPhone with the cable. Unlock it and tap **Trust** if asked.
2. **Turn on Developer Mode** on the iPhone: **Settings → Privacy & Security → Developer Mode → On**, then restart the phone. The option only appears after the phone has been connected to Xcode once.
3. In Xcode's device menu (top centre), choose **your iPhone**. Press **▶**.
4. First time only: the iPhone may say **"Untrusted Developer"**. Go to **Settings → General → VPN & Device Management** → tap your Apple ID → **Trust**. Press ▶ in Xcode again.
5. When TapClaim asks for location, choose **Allow While Using App**. Keep **Precise: On**, because iBeacon detection does not work with approximate location.
6. Make sure **Bluetooth** is on (Control Centre).

After the first time, you can unplug the cable. The app stays on the phone for 7 days with a free Apple ID.

---

## Part 6: Using the app (and a 2-minute demo script)

### The three tabs

- **Nearby:** every tag the phone hears, with its **Minor**, **RSSI** (dBm; closer to 0 = nearer) and estimated distance.
  - 🟢 *Available · tap to claim*
  - 🔵 *Yours · food · days left*
  - 🔴 *Melina's · not yours*
  - **NEAREST** marks the strongest signal, which is the tag in your hand.
- **My Food:** only *your* items, soonest expiry first, with coloured badges (red = expired, orange = today/tomorrow, green = fine). The tab badge counts items expiring within a day. Swipe left on an item to **Untag**.
- **Profile:** your name and a quick **Switch user** control (Youssef / Melina / Arda), beacon UUID and Major, theft-warning sensitivity, Demo mode, and **Delete all claims**.

### Demo script for your presentation

1. **Tagging.** Signed in as *Youssef*: hold **Tag 1** against the phone so it shows **NEAREST**. Tap it, type *Greek yogurt*, tap **Today** or **+2d**, pick **Shelf 2**, then tap **Claim**.
2. **My Food.** Show the yogurt with its expiry badge. If you picked *Today*, an expiry reminder pops up about 10 seconds later.
3. **Theft warning.** Go to **Profile** → switch to **Melina** → go to **Nearby** → pick up Tag 1 and bring it to the phone. The phone buzzes and shows **"Warning: This item belongs to someone else!"**
4. **Untagging.** Switch back to **Youssef** → **My Food** → tap the yogurt → **Eaten / Untag**. On **Nearby**, Tag 1 is **Available** again.

### How the theft warning decides

- It uses the *smoothed* signal: each reading counts 40%, the previous average 60%. This stops one noisy reading from firing it.
- It fires when that signal is **stronger than −70 dBm** and the tag is claimed by someone who is neither you nor in the item's "shared with" list.
- Each tag warns **once per approach**. It re-arms after the signal drops below about −75 dBm, i.e. once you put the item back.
- **Calibrate it for your tags.** The black tags are set to "RSSI at 1 m = −55 dBm", and NexBeacon Pro showed about −54 dBm at 0.4 m. So **−70 can fire from roughly 2–4 m away**, i.e. across a small kitchen.
  - For a "you picked it up" feeling, set it to **−60** (arm's length) or **−55** (in your hand) in Profile.
  - Before the demo, stand at the fridge and watch the dBm values on the Nearby tab to choose a number.
- RSSI also varies between tags (black vs white), between phones, and when the tag is behind food or inside the fridge.

---

## Part 7: Troubleshooting

| Problem | Fix |
|---|---|
| No tags on Nearby | Check Bluetooth is on, Location is allowed with Precise on, and the tag is awake (press its button or shake the black ones). Check the UUID and Major in Profile match the tags; set Major to 0 to listen to any fridge. |
| Only the black tags show | The white tags' UUID or Major doesn't match. Redo Part 2b. |
| "Location access is off" | iPhone **Settings → TapClaim → Location → While Using**, with **Precise Location** on. |
| Signing error / "Failed to register bundle identifier" | Change the Bundle Identifier to something unique (Part 3, step 5). |
| "Developer Mode disabled" | Part 5B, step 2. |
| App won't open after a week | Free-account apps expire after 7 days. Connect the phone and press ▶ again. |
| Red build errors in Xcode | Use the **Product → Clean Build Folder** menu, then ▶ again. If it persists, copy the error text and send it to me. |
| Tags appear and disappear | Normal near fridges, since metal and water block Bluetooth. An ADV interval of about 500 ms helps. The app keeps a tag for 6 s before greying it out. |

---

## Part 8: Limits of this prototype (good to mention in your report)

1. **There's no shared database.** Claims are saved only on this phone (UserDefaults), so two phones don't see each other's claims. That's why the demo uses **Switch user**. The real system would sync claims through a backend such as Firebase or CloudKit.
2. **Motion slot not used.** The black tags' Slot 2 (accelerometer, shake-triggered) isn't an iBeacon frame, so CoreLocation can't see it. Reading it would need **CoreBluetooth**. That's a good next step: "someone picked up your box" alerts, even without the phone nearby.
3. **Foreground only.** Scanning runs while the app is open. Background detection would need region monitoring plus "Always" location permission.
4. **RSSI ≠ exact distance.** Proximity is an estimate, which links to your deck's key question about picking the right tag when many sit close together.

---

## Part 9: Plan B, building the project from scratch (if the .xcodeproj won't open)

1. Xcode → **File → New → Project…** → **iOS** → **App** → Next.
2. Product Name: `TapClaim`. Team: your Personal Team. Organization Identifier: e.g. `com.youssefsabiri`. Interface: **SwiftUI**. Language: **Swift**. Storage: **None**. Untick tests. Then **Next** and choose a folder.
3. In the Project Navigator, **delete** the generated `ContentView.swift` and `TapClaimApp.swift` (right-click → Delete → Move to Trash).
4. From this zip's inner `TapClaim/` folder, **drag all the `.swift` files** onto the yellow `TapClaim` folder in Xcode's navigator. Tick **Copy items if needed** and the **TapClaim** target, then click Finish.
5. Optional: replace the new project's `Assets.xcassets` with the one from the zip to get the app icon.
6. Target → **General** → set **Minimum Deployments: iOS 17.0**.
7. Add the location key as in **Part 4**.
8. Press ▶.
