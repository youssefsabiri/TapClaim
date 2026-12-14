# TapClaim (version 2)

Smart tags for shared dorm fridges: an HCI prototype at Tsinghua University.
Students clip a Bluetooth tag on their food box and claim it in the app. Housemates see the item is taken, the owner gets expiry reminders, and anyone holding someone else's food gets a warning.

**No Mac?** See **RUN_ON_WINDOWS.md** (Windows 11 + iPhone via GitHub Actions + Sideloadly).

---

## What the app does

### 1. Account (first launch)
1. **Create account** with your **full name, phone number** (country code picker, +86 by default) and a **password** (at least 6 characters).
   - There is no SMS or email verification in this demo. Phone number + password is your login.
2. **Choose your reminders:**
   - when: on the expiry day, 1 day before, 3 days before, 1 week before, or a custom number of days;
   - what time of day.

   This setting is saved in your account and used for all your food. You can change it later in **Profile**.
3. Next time, use **Log in** with your phone number and password. The app also remembers you, so you stay logged in.

### 2. Fridge tab (home)
Shows every tag your phone can hear, each with **signal bars** (green / orange / red, like the phone's own signal), an **estimated distance**, and a **NEAREST** badge on the closest one.

| Tag state | What you see | What you can do |
|---|---|---|
| Available | 🟢 "Available · tap to claim" | Tap the card → enter the food name and expiry date → **Claim** |
| Yours | 🔵 **YOURS** label, food name, expiry | **Untag** button next to the signal → confirm → done |
| Someone else's | Greyed out, 🔒 food name + expiry | Nothing. **The owner's name is never shown.** |

### 3. My Food tab
- Your items, soonest expiry first. Expired items are at the top in red, with "throw it away and untag".
- Each item has a one-tap **Untag** button (with a confirmation).
- The tab badge counts items expiring today or tomorrow.

### 4. Reminders (local notifications on the owner's phone)
- **Before expiry:** one reminder per item, at the user's chosen number of days before and time of day.
- **After expiry:** starting the day after the expiry date, a reminder **every 12 hours** urging the owner to throw the food away and untag it. This continues until it is untagged.
- Reminders are refreshed every time the app opens or a claim changes.

### 5. Theft warning
If your phone stays **within about 2 m (signal at least −68 dBm) of someone else's tag for 10 continuous seconds**:
- the phone vibrates;
- a popup says **"This food belongs to someone else!"**, without naming the owner.

Short signal dips (under 2.5 s) don't reset the 10 seconds. Each tag warns once per approach, and re-arms after you walk away.

### 6. Profile tab
Your name, phone, item counts, reminder setting (with **Change**), and **Log out**. No technical settings.

---

## How it works

| Part | Technology |
|---|---|
| Finding tags | CoreLocation iBeacon ranging. UUID `FDA50693-A4E2-4FB1-AFCF-C6EB07647825`, Major `1` (one fridge), Minor = tag number |
| Distance | Calculated from the smoothed signal: d = 10^((−55 − RSSI) / 43). Calibrated so −68 dBm ≈ 2 m |
| Accounts | Supabase Auth, phone + password. Internally the phone number becomes a hidden login name (`p8613812345678@tapclaim.app`). Email confirmation is off and no email is ever sent. Passwords are stored as secure hashes |
| Shared data | Supabase Postgres via its REST API. Every phone re-downloads the claims every 5 s while open |
| Privacy | Row-level security: you can read only **your own** profile. Claims show food + expiry to everyone, but only the owner can untag |
| Notifications | iOS local notifications (no push server needed) |

### Database (`supabase/schema.sql`)
- **profiles** (one row per user): `id`, `full_name`, `phone`, `remind_days_before`, `remind_minutes` (e.g. 540 = 09:00), `reminders_set`. Created automatically at sign-up by a database trigger.
- **claims** (one row per claimed tag): `tag_minor` (unique), `owner_id`, `food_name`, `expiry_date`, `claimed_at`.

The Supabase project is `tapclaim` (region Singapore, `https://vnwnwggyijfrmnjxujrr.supabase.co`). To see users and claims, open the Supabase dashboard → **Table Editor**.

### Code map (`TapClaim/`)
| File | Role |
|---|---|
| `Config.swift` | Supabase URL + key, tag UUID, distance calibration, theft rule (−68 dBm, 10 s) |
| `SupabaseAPI.swift` | Sign up, log in, token refresh, profile and claim requests |
| `SessionStore.swift` | Login state: launching → signed out → reminder setup → main app |
| `ClaimStore.swift` | Shared claims, synced every 5 s; claim and untag |
| `BeaconScanner.swift` | iBeacon ranging and signal smoothing |
| `TheftGuard.swift` | The 10-second ownership check |
| `Reminders.swift` | Expiry and every-12-hours expired notifications |
| `AuthViews.swift` | Welcome, Create account, Log in |
| `ReminderSetupView.swift` | Reminder preference screen (sign-up step 2, and Profile → Change) |
| `FridgeView.swift` | Home tab and the tag cards |
| `ClaimSheet.swift` | Claim form |
| `MyFoodView.swift` | My Food tab |
| `ProfileView.swift` | Profile tab |
| `Theme.swift`, `Components.swift` | Tsinghua purple #660874, white, light plum #F5EDF7; badges, signal bars, pills |

---

## Tags

| Tags | Minor | Config app | Status |
|---|---|---|---|
| Black Holyiot (motion) | 1, 2, 3 | NexBeacon Pro, password `holyiot8` | ✅ done: iBeacon, UUID above, Major 1, 1 s interval, RSSI at 1 m −55 dBm |
| White Radioland B4 | 4 – 9 | RL Beacon Tool | To do: same UUID, Major 1, Minor 4–9, about 500–1000 ms interval |

---

## Limits of this prototype (for the report)
- There's no password reset and no SMS verification. Anyone who knows your phone number and password can log in.
- There's one fridge (Major 1).
- Scanning, syncing and the theft warning only run while the app is open. Reminders work even when it's closed, but the reminders already planned for expired food cover about 3 days, and opening the app plans the next ones.
- The black tags' accelerometer slot isn't used yet. Reading it would need CoreBluetooth.
- Free Apple ID sideloading means the app must be reinstalled every 7 days (see RUN_ON_WINDOWS.md).
