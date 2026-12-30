# Off Pillow 3.0

One shared five-minute allowance leads into WHOOP Journal, then two more shared minutes lead into a mirror photo. [Start here](docs/Off-Pillow-Setup.md) for the morning walkthrough and iPhone Shortcuts setup. The [competitive review](docs/Off-Pillow-Research.md) explains the product decisions.

This is the in-place successor to Brush. The Home Screen name and icon changed. The project name, Xcode scheme, app identifier, Swift module, defaults, history path, timer URL and original Shortcuts intent remain compatible with installed builds. Open `Brush.xcodeproj` in Xcode 27.2 or later and select **BrushReminder** for the personal-team iPhone build. It targets iOS 27.

## iPhone 17 Pro

The target is iPhone 17 Pro only. The app, timer extension and test targets set the device family to iPhone. Mac Catalyst, iOS-on-Mac and iOS-on-Vision support are off. The application entry point and its actions check for the hardware identifier `iPhone18,1`, verified against the connected iPhone and the iPhone 17 Pro simulator. The release verifier also requires a single matching device in each signing profile. A different iPhone cannot enter the routine UI in this build.

The bottom bar follows the iPhone `homeTabs` implementation from No Flow Zone’s `Screens.swift`. SwiftUI owns selection, drag tracking and content insets. **+** is in Plan. The header controls use the grouped interactive tint, highlight and contrast treatment adapted from `Theme.swift`. A scroll-phase signal pauses the moving birds and ripples without publishing a scroll state through the rest of the page. The static landscape and moving detail remain separate. The phone can choose its own refresh rate. The decorative layer updates at most 20 times per second independently of the native controls.

The **Glass tint** slider in Settings adjusts the header glass. Reduce Transparency and Increase Contrast use opaque controls with clear edges. The native tab bar continues to follow the system settings. Text in longer pages fades into the lake color behind the tab labels. Range changes in App activity reuse summaries calculated off the main actor. Dates and CSV rows are formatted only when the system requests the exported file.

## The wake plan

Open the alarm time on Wake or the Wake plan row just below the filters in Plan. All, Due now and Paused change only the list of routines. Build 13 starts both **Bathroom mirror** and **WHOOP Journal** at **6 AM local time** by default. Edit the time in Wake plan to move both checks together. This works with the alarm sound off. Reminders, wake alarm, walk, paired code and self-report start off. A successful photo stops the wake vibration. The default shared meter is documented below.

The first load, including a background Shortcuts invocation, converts a single active, required stock brushing selfie at 6 AM or 8 AM on all seven days. It leaves custom photo instructions, other schedules, paused plans, multistep plans and additional routines alone. A new routine ID keeps an existing brushing entry and a mirror entry distinct even on the same day. The previous schedule is used to reconcile existing history before saving the new journal. Re-selecting the toothbrush preset after the upgrade is supported.

- **Task only** takes you directly to your usual proof. Only the final proof counts as the first check.
- **Walk** counts steps reported after Start walking. The pedometer is created on demand. The phone cannot establish where you walked or whether you were asleep.
- **Scan** recognizes an exact barcode or QR payload using VisionKit. Only a salted SHA-256 fingerprint is retained for matching. Scanned links are never followed. A 20-step walk can replace a scan when away. A copy of the same code can match.
- **Try the route** uses the selected stop without saving a receipt, completing a task, changing app access or scheduling an alarm. It shows a preview of the final proof. A real stop’s receipt is scoped to the task and scheduled cycle. Undo or a new day requires a fresh check.
- **Wake alarm** uses AlarmKit with its own identifier and the task’s local weekly schedule. Enabling it requires an explicit save and permission. The app suppresses the ordinary start reminder for that task while the alarm is scheduled. Pausing or deleting the task cancels this app’s alarm. Changes to a ringing schedule are checked on activation. Use the Clock app as a backup until you have tested the alarm on your device.
- **No snooze** uses a custom Open Off Pillow action alongside iOS’s Stop button. Opening the app during the alert stops only that occurrence. Each scheduled mirror cycle requests a vibration every two seconds in the foreground until the mirror is verified. WHOOP completion has no effect on vibration. The system controls the sound level and can suppress haptics.
- **Still up?** offers a quiet local reminder when enabled and a self-report after completion. Opening its notification selects the matching completed task, including from another tab. The response can be recorded once during the same cycle. It never reopens an access requirement. The Mornings section of Stats includes finishes with a recorded first check and separates the first-check goal from the routine's own finish goal.

The bedroom curtains open after a first check. Settings lets you turn them off. The date, sky, focus and greeting use the phone's clock. A fixed sky only affects the artwork.

## Wake

**First light** is the default. Use the clock, photo stack and gear for scheduling, private recap and Settings. The shared wake uses one backdrop across both checks and a native tab bar. Settings also includes four alternative layouts.

**Shared time.** The personal build accepts a shared Check Off Pillow open trigger and a shared Pause Off Pillow Time close trigger for Instagram and TikTok. Record App Open and Record App Close are optional named replacements. Use a single pair of signals per app. WakeUsage persists one interval plus two daily totals in app preferences. It runs separately from optional named analytics. The first 300 seconds lead to WHOOP Journal. Verification opens a fresh 120-second allowance before the mirror check. Either check can be done early in sequence. Off Pillow activation pauses an interval. iOS can delay, drop or reorder signals, and the app only requests redirection on the next open or switch. No timer kicks a user out of a continuous session. Before wake, after both checks and from midnight to the next wake, there is no morning redirect.

**Mirror storage.** Only an explicit opt-in writes verified mirror frames. Vision and UIKit align and render metadata-free 800 × 1000 frames. Ambiguous or absent faces use a full-frame fit. MirrorArchive uses authenticated encryption, a non-synchronizing device-only passcode-bound Keychain key, complete file protection and backup exclusions. Deleting all removes the key and the private directory. No image or journal answer goes into the event ledger. The review UI hides images during inactive or captured scenes.

**Deployment.** The explicit launch argument --enable-shared-morning enables both existing, co-scheduled checks on the paired phone. Normal launches respect pauses and edits. Never use it for routine renewal. Verify the selection and both triggers separately on the iPhone.

Choose **Settings → Daylight**, to switch between **Alpine lake** and **Coast**. The lake has a little cabin. The lighthouse beam comes on as the coast gets dark. Both follow your local clock. Slide across the color strip to see a full day, or pick Dawn, Noon, Dusk or Night.

Tap Play beside **Preview the day** to watch 24 hours in 18 seconds. Tap Pause or drag the slider to stop at any point. **Now** returns to the current time. Playback stops when you leave the app. With Reduce Motion on or scenery animation off, you can still explore the day manually.

Keep **Follow local time** on to set dawn and dusk. The defaults are 6:30 AM and 6 PM. The artwork uses no location data. To keep a favorite sky, turn off **Follow local time**, pick the time and tap the checkmark. The greeting, check-ins, schedule and redirects still use your real clock.

On standalone routines, tap the date for History or the flame for Stats. Swipe the routine panel to move between routines. Tap the name to edit. The menu includes current check-in undo and timer reset. After completing a routine, use its seven-day strip to open a day or add a note.

- **Photo** checks a new camera image on the iPhone using Apple’s on-device model. Custom task images are discarded after verification. Specify something visible in the frame. Results can be wrong, and a photo cannot establish identity, elapsed time, or past actions.
- **Bathroom mirror** opens the rear camera and checks three conditions on device. The model must report a person reflected holding a phone, a bathroom fixture and a real scene. A covered face is fine. The app accepts only a live camera capture from the current cycle. Opt-in recap storage is explained above. The camera and model can be checked under Settings. The photo rule is independent of the title and symbol.
- **WHOOP Journal** uses the previous calendar day relative to the start of the wake cycle. The signed shortcut passes an image to Verify WHOOP Journal, which shares the main app’s store. The on-device model must recognize the Journal and a dated saved confirmation or the correct day’s green dot. The date is compared again at commit time. An image check can make mistakes and does not authenticate a WHOOP account. The app retains no screenshot or journal answers.
- **Brushing guide** remains a separate optional preset. It splits the timer into four equal parts with a haptic at each change. You can pause, resume or reset it. A brushing selfie finishes that preset only.
- **Timer** tracks elapsed time if you leave the app. Return when it ends to finish. Off Pillow cannot verify what you did during the timer.
- **Check-in** lets you mark a routine complete manually.

In Settings, you can also add a first name, turn off motion or haptics, and check notification access. **Photo checks** shows camera permission and on-device image support without opening the camera. Reduce Motion stops the ambient animation.

## Lock Screen and Dynamic Island

In BrushReminder, start a guide or timer and tap **Lock Screen**. This is optional and starts off. If iOS asks, allow Live Activities. **Live** appears when the activity starts. The countdown and pause indicator follow the timer even if you switch apps. Tap the activity to return to the timer. Finishing the countdown leaves the photo or check-in step to you.

Turn off **Settings → Lock Screen timers** to remove the activities and keep timing in Off Pillow. Pausing, resetting or completing a routine updates the corresponding activity. Only a timer action or turning on this setting starts one. An activity won't start if the planned finish reaches the routine’s next daily reset.

BrushLive only gets a routine identifier, timing and the kind of guide. It uses generic names and never receives photos, custom routine titles or notes. The timer has no server or push dependency. A timer link can reopen a current timer but can’t start one, finish a routine or change the schedule.

## Routines and timing

Tap **+** to start from a preset or enter your own task. Choose the symbol, color, proof, days, local start time, reminders, and whether the routine is required for app redirects. Use the menu in Plan to duplicate, pause, resume or edit. **Finish within** adds an optional timing goal. Checking in after that goal still counts and releases that requirement.

Wake checks close at local midnight. From midnight to the next scheduled wake time the morning checks never redirect, even if they were unfinished. Starting a photo before wake time cannot satisfy the new day. Other routines, including evening timers, retain their overnight schedules. Editing a color, timing goal or optional photo guide keeps the current check-in.

Scheduled reminders may show the routine name on the lock screen. When reminders are on, a running timer can also send an end alert if there is room after the scheduled reminders. Closing the guide leaves its timer running.

## History and stats

- Filter by routine, including previously tracked routines. Choose 7, 30 or 90 days or all time. Tap the **Completion** title to change the chart to **Check-in delay**, **Timer use** or **App redirects**. Longer timelines combine days into bars. Tap a bar to inspect it, then tap its dates to open History on the first day. Completion comparisons appear once both periods have been tracked.
- Completion rate includes finished and missed routines. Open checks stay out of the denominator until they close. Missing a scheduled check breaks the streak. Unscheduled and paused days do not. The all-routines streak waits for all of today’s scheduled checks, including those that start later.
- Clock averages account for midnight. Typical delay is the median interval between a scheduled start and completion. Timer totals count completed timers and full optional guides followed by a successful photo.
- Redirects count on the local date you returned, even if that routine started the night before. The chart shows how many days had a redirect and how many times you returned today. History also shows each day's count.
- The calendar groups check-ins by the local date on which the routine started. It also shows future scheduled days. Check-in notes are local and excluded from the CSV export. Deleting a routine keeps prior records. Undoing a check-in removes its note.
- Version 1.0 kept only the last completion per routine. Off Pillow imports that timestamp if available. New history is stored in the app’s Application Support folder. The original routine settings remain in the same defaults domain. No sample history is included on the phone.

## App activity and redirects

**Check Off Pillow** is the original parameterless `CheckBrushRoutines` action, previously titled **Check Brush Routines**. It brings Off Pillow forward only when a required task is outstanding. A shared app trigger can stay attached to that check. It does not identify the source app. Shortcuts may briefly show an app before redirecting. Already-open apps, disabled shortcuts and interrupted foreground switches are outside the app’s control.

The shared trigger should select **Instagram and TikTok only**. YouTube must be unchecked in the trigger on the iPhone because the shared action cannot filter incoming apps. The separate **Record App Open** action can receive a name. It checks both morning routines for Instagram and TikTok and skips them for YouTube. **Record App Close** receives a name and always runs in the background. See the [setup guide](docs/Off-Pillow-Setup.md) for optional per-app history, testing and privacy controls. Installing the app alone cannot produce named history. No Apple Screen Time data is retrieved.

**Stats → App activity** shows opens, pre-completion attempts, paired time, average duration, first reach, hourly activity and weekly changes. Review opens shows the underlying timestamps. The report uses local calendar days. The comparison of task and first open excludes days without both. The app stores its 35-day event history in a separate, app-private SQLite database outside backups, pruning on read or write. Turning off recording leaves the check in place. Deleting app activity leaves the separate routine journal and anonymous return counts unchanged. The routine CSV includes first-check timestamps, travel and self-reports. It does not contain app events, notes, codes or images.

The separate **Brush** scheme includes **BrushMonitor** and requires a team supporting Family Controls and App Groups. On a suitably signed device, authorize Screen Time in Settings and select individual apps to keep available. Other restrictable apps and web categories are shielded while any required check is outstanding. Test the release and reset on a physical device before relying on this scheme.

## Development

The project is generated from `project.yml` with XcodeGen. The icon is the layered `App/Daybreak.icon` package. Keep the production bundle and intent name unchanged for existing Shortcuts. The personal development build has a time-limited profile. Update in place using the same signing team and identifier to preserve the app container. When signing BrushReminder, validate both the app and its embedded BrushLive extension for the target iPhone and use the earlier expiration date.

From this directory, run the schedule, history and migration tests with

    swiftc Shared/Routine.swift Shared/History.swift Shared/Morning.swift Shared/AppActivity.swift Shared/WakeUsage.swift Tests/main.swift -o "$TMPDIR/off-pillow-tests"
    TZ=America/New_York "$TMPDIR/off-pillow-tests"

The executable also accepts a path to an exported preferences plist as its first argument for read-only migration checks. It exercises 366 paired resets and relaunches, alarm pulse timing and WHOOP date checks, including checks one second before the reset. Run the UI tests from the BrushReminder scheme on a simulator. The tests use isolated defaults and journal files. Simulator-only previews require a UUID in `BRUSH_TEST_SUITE` and a Debug build. Camera verification needs a compatible physical iPhone.

The simulator contracts test invokes the actual open and close action bodies for permitted switches. It also checks the pending task decision, cleanup after a canceled foreground request, pausing, cached totals before and after erasure, alarm schedule construction, suppression of duplicate reminders and the silent follow-up request. The separate reminder navigation test injects a pending response from Stats with another routine due. The tests do not create Shortcuts triggers or schedule a real alarm. Isolated step and barcode inputs exercise the route UI. Live camera inference, Motion & Fitness counts, real ringing, and OS-delivered events need separate iPhone checks. Test data and the sensor substitutes are excluded from the iPhone release.

## License

Off Pillow is under the [MIT license](LICENSE).
