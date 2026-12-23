# Off Pillow

**Get out of bed before you scroll.**

**December 16 campus recommendation** — Keep Off Pillow for an adult college pilot. Test “Your 8 AM starts at the sink” and a camera-free desk routine. The campus brief covers the closest U.S. competitors, pricing, naming risk, launch thresholds, TikTok scripts and younger audiences. Try the local morning planner. It does not change the iPhone app.

For someone who turns off an alarm and opens Instagram under the covers, the first useful destination might be eight steps away. Start there. Tonight, choose the sink, a desk or another spot. Tomorrow, take the phone there and do something you already need to do.

## What’s already available

I reviewed these public listings and help pages on December 16, 2026. They describe the products’ advertised features. I did not install or test competitors. Store ratings, prices and descriptions can change.

| Product | How it tries to get you up | What that means for Off Pillow |
| --- | --- | --- |
| [Rise · Morning App Blocker](https://apps.apple.com/us/app/rise-morning-app-blocker/id6757456182) | Steps or an object photo, per-day wake windows and stats. | The closest general competitor. Compare time to first successful setup and repeat use before claiming a benefit. |
| [BrushLock](https://apps.apple.com/us/app/brushlock-toothbrush-timer/id6799753195) | Brushing checks using motion on camera, sound or a timer, with a family mode. | A separate dental timer for families is a crowded pitch. Give students a camera-free desk alternative. |
| [Rise · Wake Up Blocker](https://apps.apple.com/us/app/rise-wake-up-blocker/id6837593202) | A second product using a real-world NFC, barcode or QR key at a destination. | A toothpaste barcode is already an option. Rehearse the walk and ask about staying up afterwards. |
| [Alarmy](https://apps.apple.com/us/app/alarmy-loud-alarm-clock/id1163786766) | Challenges, anti-snooze tools and sleep features. | A larger library of alarm challenges is a weak reason to switch. Do one short, rehearsable trip well. |
| [Morning Unlock](https://apps.apple.com/us/app/morning-unlock/id6760789941) | Distracting apps stay locked until a photo of a familiar object such as a toothbrush passes a check. It adds friend streaks and competition. | This is the closest match to the original Brush idea. A toothbrush photo alone is a crowded starting point. |
| [Wakn up](https://apps.apple.com/us/app/wakn-up-alarm-to-wake-up/id6758896186) | Physical and mental tasks, competitive wake-ups and social app restrictions. | Leave the leaderboard out of the first minute. Keep the next physical action visible. |
| [Nuj](https://nuj.app/) | Scan a barcode before a deadline or pay a penalty that goes to charity. It supports backup codes. | A household object is a practical destination. Use the existing object without a financial penalty or cloud account. |
| [Dawnr](https://apps.apple.com/us/app/dawnr-alarm-clock-you-walk-to/id6779396455) | Its current listing describes a separate physical device for new scan-to-stop alarms and optional Screen Time limits. | Let someone use the toothpaste they already own. |
| [Citrel](https://apps.apple.com/us/app/citrel-wake-up-alarm-clock/id6832494205) and [Feet First](https://rowhousesoftware.com/feetfirst) | Movement or other checks, plus ways to follow up after an alarm. | Getting to the sink and staying up are different outcomes. Let the person report the second one. |
| [one sec](https://feedback.one-sec.app/help/articles/8606742-customize-the-intervention-ios) | Intervenes at the moment someone tries to open an app. | Treat a redirect as a chance to show one useful next action. Count returns without inventing screen time saved. |

Two things stood out in [individual Alarmy reviews](https://apps.apple.com/gb/app/alarmy-loud-alarm-clock/id1163786766?see-all=reviews). A familiar kitchen photo can get someone to breakfast yet be impossible away from home. A loud alarm can also bother neighbors. Those are anecdotes. They motivate a travel alternative, a rehearsal and a quiet option.

## Product decision

**Lead with the walk from bed to the first useful task.** Several competitors already combine alarms, movement and blocking. The bet here is that a short route someone can rehearse in advance is easier to keep using than a collection of morning challenges. That needs testing.

- **Tonight** — Set the first destination, choose a walk or a paired code if wanted, then rehearse. A rehearsal never counts as a completion. A ringing alarm is optional.
- **At wake time** — Show one direction. The first step can be a walk, a scan, or going straight to the existing task. A person away from a paired code can take a 20-step walk. Keep the existing final task in place.
- **Afterwards** — Record the first check and task finish separately. An optional “Still up?” prompt records a self-report. Missing an answer says nothing about whether a person went back to sleep.

The app can observe a step count, a matching code, a visible task or a deliberate tap. None establishes exactly when someone woke up or whether they stayed out of bed. A repeated or photographed code can be copied. A phone can move independently of its owner. The interface and analytics should reflect those limits.

On this iPhone the existing Shortcuts action redirects selected app openings. It cannot prevent bypasses or report total time in other apps. Keep its internal identifier intact. Stopping a system alarm must never complete the task. See Apple’s [AlarmKit sample](https://developer.apple.com/documentation/alarmkit/scheduling-an-alarm-with-alarmkit), [step counter](https://developer.apple.com/documentation/coremotion/cmpedometer) and [live scanner](https://developer.apple.com/documentation/visionkit/datascannerviewcontroller).

## Where app activity belongs

[ScreenZen](https://screenzen.co/) already promotes fewer automatic checks at bedtime and on waking. [one sec’s iOS guide](https://tutorials.one-sec.app/en/articles/10309122) describes interventions when an app opens, with options to intervene immediately or later. A generic screen-time chart alone gives someone little reason to switch. Pair the first named open with the morning they just completed. The question worth answering is **“Did I get to the sink before reaching for a feed?”**

[Apple describes the two app triggers](https://support.apple.com/en-az/guide/shortcuts/apde31e9638b/10.0/ios/27) as including switches to and away from a selected app. A named open can count a request to redirect. It can’t prove access was prevented. A matching close permits an elapsed-time estimate. If a close is missing or an open prompted a redirect, give that session no duration. Only show named data after it arrives. Offer controls to pause recording and to erase it without disabling the morning check.

Start with Instagram, TikTok and YouTube. The existing shared routine check stays compatible and anonymous. There is no retrospective import of Screen Time data. The only source of those app names is the explicit choice in the new actions.

## How to decide if it works

Compare seven mornings with the existing task alone against the same weekdays with a walk or code first. Keep wake time and final task constant. Use the median minutes from scheduled start to **task completion** for both periods. The first-check measure changes meaning between these settings, so don’t compare that across modes. Include missed mornings and report the number of answers to “Still up?” alongside the results. Ask which mornings needed a workaround. Keep the extra step only if it helps people finish earlier or stay up more often without adding missed mornings.

**Suggested listing**  
Off Pillow — Get Out of Bed  
*Reach the sink before the feed.*

The name is a working choice. A preliminary search found other products using names such as [Feet First](https://rowhousesoftware.com/feetfirst) and [Outstep](https://outstepapp.com/). No App Store name reservation or trademark clearance was performed.
