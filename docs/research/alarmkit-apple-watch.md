# How AlarmKit alarms reach Apple Watch

Research for issue #3. Sources checked 2026-12-11. Only Apple sources are used; each claim is tagged with how strong the source is.

## Question

Do alarms scheduled by an iPhone app through AlarmKit alert on a paired Apple Watch with dismiss and snooze, without the app shipping its own watchOS app? Under what conditions? If not, what is the minimum a watchOS companion would need to do?

## Short answer

- **Yes, the alert reaches the watch without a watchOS app.** Apple states that the system forwards an AlarmKit alarm's alert presentation to a paired Apple Watch. The iPhone app does nothing extra, and no watch target is involved.
- **Dismiss and snooze on the watch are not explicitly documented.** Apple says the *alert presentation* is forwarded, and that presentation is defined as a title, a system stop button and an optional secondary (snooze/repeat) button. No Apple page says in so many words that the watch shows working stop and snooze buttons for a third-party AlarmKit alarm. This needs a device test.
- **The conditions (phone locked, watch on wrist, watchOS version) are not documented.** The only stated condition is that the watch is paired to the iPhone when the alarm fires.
- **A watchOS companion cannot improve on this with AlarmKit**, because AlarmKit does not exist on watchOS.

## What Apple says

### 1. The system forwards the alert to a paired watch (documented)

The sample-code article "Scheduling an alarm with AlarmKit", in the section "Configure the alarm's UI attributes", directly after describing the stop button and the secondary button:

> "The system forwards the alert presentation to a paired watch (if any) to notify people when an alarm is alerting."

Source: <https://developer.apple.com/documentation/alarmkit/scheduling-an-alarm-with-alarmkit>

WWDC25 session 230, "Wake up to the AlarmKit API":

> "Alarms are also supported in other system experiences, such as in StandBy and right on Apple Watch, if it's paired to iPhone when the alarm fires."

Source: <https://developer.apple.com/videos/play/wwdc2025/230/>

Neither source mentions a watchOS app, a watch target, WatchConnectivity or any opt-in by the developer. The sample project has an iOS app target and a widget extension only.

### 2. What "the alert presentation" contains (documented, for iPhone)

`AlarmPresentation.Alert`:

> "`Alert` configures the title and buttons in the alarm UI. The system provides a stop button automatically. Use this object to optionally define a secondary button and its behavior."

Source: <https://developer.apple.com/documentation/alarmkit/alarmpresentation/alert-swift.struct>

Session 230 on the alert UI: "People have the option of stopping the alert or snoozing it with an optional snooze button." Snooze is modelled as a secondary button with `secondaryButtonBehavior: .countdown` plus a `postAlert` countdown duration.

The inference that the watch therefore shows stop and snooze is reasonable, since the thing forwarded is the presentation that holds those buttons. It is still an inference. Apple does not state it.

### 3. AlarmKit is not available on watchOS (documented)

The AlarmKit framework page and every symbol page checked (`AlarmManager`, `AlarmPresentation`, `AlarmPresentation.Alert`) list availability as iOS 26.0+, iPadOS 26.0+ and Mac Catalyst 26.0+. watchOS is not listed.

Source: <https://developer.apple.com/documentation/alarmkit>

### 4. Apple staff on the forums (lower trust than documentation)

An Apple DTS engineer, replying about watchOS smart alarms:

> "we introduced AlarmKit in WWDC25, which is available in iOS 26 but can forward the alarm presentation to a paired watch when an alarm occurs."

Source: <https://developer.apple.com/forums/thread/794730>

The same engineer in a later thread (watchOS 27 era):

> "AlarmKit isn't currently available on watchOS, and so its impact is no more than the standard mirroring mechanism. That is, an iPhone alarm / notification is mirrored to its paire[d] watch as a standard alert / notification banner, if the user allows the mirroring."

Source: <https://developer.apple.com/forums/thread/858200>

This second reply matters for planning. It describes the watch side as standard mirroring that the user can allow or disallow, shown as a "standard alert / notification banner". That is weaker than the session's "right on Apple Watch" and it does not promise a full-screen alarm with stop and snooze. It is a forum reply and not documentation, and it does not say which setting controls the mirroring.

### 5. The built-in Clock app is a separate path (documented, but not about AlarmKit)

The Apple Watch User Guide says that with "Push Alerts from iPhone" turned on under Clock in the Apple Watch app, "Your Apple Watch alerts you when an alarm goes off so you can snooze or dismiss the alarm."

Source: <https://support.apple.com/guide/watch/alarms-apd27ce65478/watchos>

This is about alarms set in Apple's Clock app. The page does not mention third-party apps or AlarmKit, so it cannot be used as evidence that AlarmKit alarms get snooze and dismiss on the watch, or that this Clock setting governs them.

## Where Apple's documentation is silent

| Question | Status |
| --- | --- |
| Does the watch show working stop and snooze buttons for an AlarmKit alarm? | Not stated. Implied by "forwards the alert presentation". |
| Does stopping or snoozing on the watch stop or snooze the alarm on the iPhone? | Not stated. |
| Does a custom secondary button (`.custom`, which opens the app or runs an App Intent) work from the watch? | Not stated. |
| Minimum watchOS version for forwarding | Not stated. watchOS 26 is the natural pairing for iOS 26, but no page says so. |
| Behaviour when the iPhone is locked versus unlocked, or the watch is on or off the wrist | Not stated for AlarmKit. |
| Which user setting allows or blocks the forwarding | Not stated. The forum reply says only "if the user allows the mirroring". |
| Whether the watch plays sound, haptics or both, and whether it breaks through silent mode and Focus on the watch | Not stated. The "overrides focus and silent mode" statement is made about the device the alarm runs on. |
| Whether the alarm fires on the watch when the iPhone is out of range or powered off | Not stated. The alarm is scheduled on the iPhone and the watch has no AlarmKit, so assume it does not. |

## If forwarding turns out not to be enough

A watchOS companion cannot schedule AlarmKit alarms, since the framework is not on watchOS. Per the DTS reply in thread 858200, the only watch-side alarm mechanism for a third-party app is a `WKExtendedRuntimeSession` alarm session with `notifyUser(hapticType:repeatHandler:)`, which shows a system Open/Stop alert when the app is not active. The same staff reply in thread 794730 says such a session can only be started while the watch app is in the foreground and active, and only one can be scheduled at a time. That makes it a poor fit for mirroring a set of phone alarms. The minimum companion would therefore be a watch app that receives the alarm times from the phone and schedules one such session, with those limits. This option was not researched beyond those two staff replies.

## Recommendation for the plan

Treat watch delivery as free and plan no watchOS target. Before relying on it, run one device test on a paired iPhone and Apple Watch: schedule an AlarmKit alarm with a snooze button, lock the phone, wear the watch, and record what the watch shows, whether stop and snooze work from the wrist, and whether they silence the phone.
