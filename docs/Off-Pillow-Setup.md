# Off Pillow on your iPhone

On the first launch, choose whether to keep mirror photos. Either choice lets you complete the check. Tap the clock in **Wake** or the row below the filters in **Plan** to edit the wake time. It starts at **6 AM local time every day** by default, with or without the alarm sound. The schedule follows Off Pillow, independently of Apple Clock.

## Your morning

| When | Instagram and TikTok |
| --- | --- |
| Before wake time | Available without a timer |
| First open after wake | 5 minutes shared between both apps |
| First allowance used | Verify WHOOP Journal |
| WHOOP complete | 2 more shared minutes, starting with the next open |
| Second allowance used | Take a bathroom mirror photo |
| Both done | Unrestricted until the next scheduled morning |

You can finish either check early, in order. Finishing WHOOP replaces any leftover time with two minutes. Midnight ends the previous routine, including any unfinished checks. The next wake starts a fresh allowance. Changing apps or restarting Off Pillow does not grant more time.

## Set up Shortcuts on the iPhone

Keep the existing **Check Brush Routines** shortcut if it runs **Check Off Pillow**. In Shortcuts, edit the existing open automation, then create one close automation. For each, choose **App**, select only **Instagram** and **TikTok**, and choose **Run Immediately**.

| Trigger | Action |
| --- | --- |
| Is Opened | Check Off Pillow |
| Is Closed | Pause Off Pillow Time |

The open action can ask permission to bring Off Pillow forward. Leave both triggers enabled on the iPhone. Tap **Estimated time left** in Wake to see whether the close action has reached the app today. For a quick test, open Instagram, leave it, open TikTok, then return to Wake. Both visits should reduce one balance.

[Shortcuts app triggers](https://support.apple.com/en-ae/guide/shortcuts/apde31e9638b/ios) supply an estimate. A missing close can count time away, and a delayed or missing open can undercount usage. The app checks for a redirect when you open or switch to a selected app. It cannot interrupt continuous use at zero or detect an app already open at wake time. Another app may appear briefly. This personal build does not use Screen Time shields.

## 1. WHOOP Journal

1. Search the iPhone’s Shortcuts library for **WHOOP or Silent**. If missing, open the pending `WHOOP or Silent.shortcut` in Files and choose **Add Shortcut**. You can also save the bundled file from **Verify WHOOP Journal**. Keep just one copy.
2. For one-button verification, choose **Settings → Action Button → Shortcut → WHOOP or Silent**. This replaces the current assignment. Running it outside WHOOP should only show instructions.
3. Save your entry in WHOOP. [WHOOP’s morning prompt covers the previous day](https://support.whoop.com/s/article/WHOOP-Journal-Overview?language=en_US). If you opened the Journal yourself, select the date shown in Off Pillow.
4. On WHOOP Home select Today and show My Journal with all seven weekdays and yesterday’s green check. Today can be empty. Use the seven-day Home row. The dated calendar is no longer supported. Press and hold the Action Button. Allow the shortcut to share its screenshot with Off Pillow if asked.
5. The shortcut checks for WHOOP and passes the screenshot directly to Off Pillow. There is no Save to Photos action. The local text and checkmark detector can misread a screenshot and cannot verify the WHOOP account or authenticate the image. Off Pillow stores the completion time and no screenshot or answers.

Without the shortcut, use **Copy and Delete** on a screenshot, then **Verify WHOOP Journal → Paste** in Off Pillow. An image you choose manually from Photos stays there.

## 2. Mirror photo

Take the photo in private. Tap **Take mirror photo** and use the back camera. Include your reflection holding the phone and a visible sink, shower or other bathroom fixture. The phone can cover your face. If verification fails, step back and try again. A capture started before the wake time cannot carry over.

## Recap and privacy

Open the photo stack on Wake or **Settings → Mirror recap and storage**. Change **Keep new mirror photos**, play the timelapse, choose a speed, scrub, delete one frame or delete them all. Turning off retention leaves previous frames until you delete them.

Only verified, opted-in mirror frames are kept. On-device face detection centers and scales a clear face. If no face stands out, the whole image fits in the frame. The app strips original metadata, encrypts the rendered frame, uses a device-only key requiring a passcode, and excludes the private folder and files from backups. There is no export, Photos save or upload. Deleting the app or removing the device passcode can permanently remove access. Review photos directly on your unlocked phone with screen capture off.

## Wake alarm

Go to **Wake → Wake plan → Wake alarm → Save**. Allow alarms if asked. Look for **Alarm on** in Plan. This uses the mirror routine’s local time and days. Keep an existing backup until you hear it ring on your iPhone.

Off Pillow offers **Open Off Pillow** and no Snooze. Opening the app during the alarm silences this occurrence. With the alarm enabled, the app requests a vibration every two seconds while active until the mirror photo passes. WHOOP remains a separate check. Locking your phone or leaving the app can interrupt haptics. Returning resumes the pulses if the mirror check is still due.

[iOS supplies a Stop control](https://developer.apple.com/documentation/alarmkit/alarmpresentation/alert-swift.struct). Stopping the sound never marks a task complete. For maximum alarm volume use [Settings → Sounds & Haptics → Ringtone and Alerts](https://support.apple.com/en-us/118444). This changes your other alerts too.

## Current build

Off Pillow 3.0 build 15 is signed for the paired iPhone 17 Pro through **December 28, 2026 at 8:13 PM Eastern**. Scheduled renewal remains paused. Sign again before expiry. The manual installer (`Install Off Pillow.command`) checks the package and device and updates in place. It cannot assign the Action Button or create iPhone automations.

## Wake screen

**First light** is the default. The sky follows local time and stays in place through both checks. Choose **Settings → Wake screen** to try Dial, Daybook, Pace or Looking glass. For the landscape, use **Settings → Daylight**. The Settings gear, alarm time and photo stack stay in the same places.

## Change the routine

Use **Wake → Wake plan**, or the fixed **Wake plan** row below the Plan filters. **Task only** skips the optional walk or scan before the photo. WHOOP remains a separate task. To change the photo check, tap **Bathroom mirror** and select **Photo check**. A custom requirement uses the text you provide. To use the old brushing guide as a separate task, choose **+ → Brush your teeth**.

## Using the glass bar

Tap a tab or press and slide along the glass to move between **Wake**, **Plan**, **Stats** and **History**. Tap **Wake** again to return to the next due task. Tap **History** again to return to today. Use **+** in Plan to add a routine. In **Settings**, **Glass tint** adjusts the top controls. The bottom bar follows your iPhone’s accessibility settings.

## Optional app activity

The shared open and close actions do not report app names. For per-app estimates, the existing named actions support these inputs.

| App | Is Opened | Is Closed |
| --- | --- | --- |
| Instagram | Record App Open → Instagram | Record App Close → Instagram |
| TikTok | Record App Open → TikTok | Record App Close → TikTok |

Use one open and one close action per app. When changing to named actions, remove each corresponding selection from both shared triggers to prevent duplicate checks. The close action records a timestamp in the background. In **Stats → App activity**, inspect **Signals received** to verify each event.

The dashboard starts empty. It cannot backfill past activity. The dates, app names, opens, closes and redirect requests come from Shortcuts. [Apple’s app triggers](https://support.apple.com/en-az/guide/shortcuts/apde31e9638b/10.0/ios/27) include switches to and away from the app. Delayed or missing events affect these estimates. Off Pillow never reads the system Screen Time database.

## Reading the dashboard

- **Opens** include attempts during a required routine. **Attempts** count a requested redirect, which does not prove access was prevented. The anonymous return chart counts actual returns to a due routine separately.
- **Estimated time** includes matching opens and closes. A new open interrupts any unmatched one. Duplicate consecutive opens of the same kind within 1.5 seconds are ignored. Missing closes, redirects and gaps over four hours add no time. A dash indicates insufficient observations. Time across midnight is apportioned to the selected days. The average uses complete sessions ending in the period.
- **First reach** lists the first named open from 4 AM to noon, using the phone’s local timezone. **Task first** compares that with a same-day morning finish only when both were observed. An absent signal never counts as a phone-free morning.
- **Week over week** uses seven calendar days through now and the preceding seven through the same time on the final day. It appears once there is a record reaching back to the start of the comparison. Charts describe reported interactions, not every pickup or scroll.
- **Privacy** lets you pause or delete named events. Both leave routine checks, notes and anonymous redirect totals alone. App events stay in a separate local database excluded from backup. Records older than 35 calendar days are removed at the next read or write. No photo, raw barcode, web address or screen content is stored in that database.
