# What AlarmKit allows (iOS 26+)

Research for issue #2. Sources read on 2026-12-11. Every claim is tagged with how well it is supported:

- **[Doc]** Apple's AlarmKit reference documentation or sample-code article.
- **[WWDC]** WWDC25 session 230, "Wake up to the AlarmKit API" (transcript).
- **[DTS]** A post by Apple staff on the Apple Developer Forums. First-party, but informal guidance rather than an API contract. The forum pages sit behind a browser check, so these were read through a fetch-and-summarise tool; the quoted sentences are short and worth re-checking in a browser before a decision hangs on their exact wording.
- **[Community]** Developer-reported behaviour on the forums, no Apple confirmation.
- **[Silent]** Apple's documentation does not say.

## Short answer for this app

AlarmKit can do what the app needs: an alarm for one concrete date and time is a first-class schedule type (`.fixed(Date)`), alarms are held by a system daemon rather than by the app, they break through silent mode and Focus, and Apple staff say they persist across reboots and force quits. The app can list and cancel its alarms at any time, and custom snooze length and custom sounds are supported.

The risks sit exactly where the design leans hardest:

1. **There is a cap on pending alarms and Apple does not publish it.** Scheduling throws `maximumLimitReached`; Apple staff say the limit is not a set number and depends on device state. "Schedule a year of dated alarms up front" cannot be assumed to work.
2. **How far ahead a fixed alarm may be scheduled is undocumented.**
3. **There is no update call.** Changing an alarm means cancel and schedule again.
4. **The system does not tell a non-running app that a one-shot alarm fired**, other than by the alarm vanishing from the list, so the app must keep its own record of what it scheduled.

A rolling window (keep only the next N days of dated alarms scheduled, top up whenever the app runs) is the design these constraints point to, but the window size has to be found by testing on a device, and the top-up needs some way to run if the app is not opened (see "Open questions").

## 1. Scheduling model

An alarm has an optional schedule and an optional countdown. `Alarm.Schedule` has exactly two cases. [Doc]

| Case | Meaning | Repeats |
| --- | --- | --- |
| `.fixed(Date)` | "A one-shot alarm that fires at a specific time, not a time relative to the current time zone." An absolute instant; it "does not change when device timezone changes" [WWDC]. | No |
| `.relative(Relative)` | Hour and minute "relative to the device's current time zone", for example a wake-up alarm. Follows the device through time-zone changes. | `Recurrence.never` or `Recurrence.weekly([Locale.Weekday])` |

Points that matter for a calendar-driven app:

- **The only recurrence is weekly by weekday.** There is no daily-with-exceptions, monthly, every-N-days, or date-list recurrence, and no way to attach skip dates to a repeating alarm. [Doc]
- **`Relative.Time` is hour and minute only; it carries no date.** A `.relative` schedule with `.never` therefore means "the next time the clock reads HH:MM". The docs do not state this in so many words [Silent], but the type has no date field, and a forum thread title ("Alarm.Schedule.Relative gets scheduled to next day if too close?") is consistent with it [Community].
- **So a specific calendar date requires `.fixed(Date)`.** The trade-off: `.fixed` is an absolute instant, so if the user travels, a 07:00 alarm scheduled at home fires at home-07:00, not local 07:00. Handling that means rescheduling on time-zone change. [Doc, WWDC for the semantics; the consequence is inference]
- If no schedule is supplied the alarm starts counting down immediately (a timer). [Doc]
- Each alarm is identified by a `UUID` that the app chooses and passes to `schedule(id:configuration:)`. [Doc]

Community reports of `.fixed` alarms occasionally firing at exactly midnight exist on the forums ("AlarmKit Fixed Schedule Going off at Midnight", "AlarmKit alarm occasionally fires at exactly 12:00 AM"). Not investigated in depth and not confirmed by Apple here. [Community]

## 2. Limits: count and horizon

- **A cap exists.** `AlarmManager.AlarmError` has one case, `maximumLimitReached`: "A maximum number of alarms is already scheduled." [Doc]
- **The number is not documented.** [Silent] Apple's AlarmKit FAQ on the forums says there is no set number, that "this does not mean you can schedule a limitless number of alarms", and that the device may impose a limit depending on its state and resources, surfaced as `maximumLimitReached`. [DTS]
- Whether the cap is per app or device-wide, and whether a weekly repeating alarm counts as one, is not stated. [Silent]
- A developer asking in June 2025 how many fixed-date alarms can be scheduled for a year ahead got no Apple answer. The 64 pending limit often quoted is for local notifications (UserNotifications), not AlarmKit. [Community]
- **Horizon: nothing in the documentation limits how far in the future a `.fixed` date may be.** [Silent] It takes any `Date`. Untested here.
- **Density warning.** Apple staff, replying to someone pre-registering sibling alarms at 10-minute intervals, said this "may encounter significant execution constraints" as it was not the intended design. [DTS] Separately, developers report closely spaced alarms on a locked device firing 20 seconds to several minutes late, or not until the device is woken; no Apple reply on that thread. [Community] This is about alarms minutes apart, not a few per day, but it is the nearest evidence on bulk scheduling.

## 3. Firing when the app has not been opened, and after reboot

- Alarms live in a system daemon, not in the app: `AlarmManager.alarms` "fetches all alarms from the daemon that belong to the current client". [Doc] Firing does not depend on the app running.
- The sample app notes that subscribing to `alarmUpdates` gives it "the latest state of an alarm even if the alarm state updated while the sample app isn't running". [Doc]
- **Reboot, force quit, crash:** the reference documentation does not address these directly. [Silent] The AlarmKit FAQ says alarms are "expected to persist regardless of app or device state changes" once successfully scheduled. [DTS]
- **After restart, before first unlock:** WWDC says the app's Live Activity cannot be shown then and the system's own presentation is used instead, which implies alarms still present in that state. [WWDC] The secondary-button intent is "only available after first unlock". [Doc]
- **No documented expiry for an app that is never opened.** [Silent]
- **Cases where alarms do not fire:**
  - Authorisation denied or the usage-description key missing: nothing is scheduled. [Doc]
  - The app is hidden, or locked behind passcode/Face ID: its alarms "will silently fail". [DTS]
  - An app that supports a countdown presentation but ships no widget extension: "the system may unexpectedly dismiss alarms and fail to alert". [Doc] An alert-only alarm (no countdown, no snooze) does not need one; adding snooze makes it a countdown and brings in this requirement.
- **Overlap:** when alarms from several apps coincide, which one wins is "non-deterministic". [DTS] The docs say nothing about two alarms from the same app at the same minute. [Silent]

## 4. Silent mode and Focus

- An alarm "overrides both a device's focus and silent mode, if necessary". [Doc] "The alert breaks through the silent mode and the current focus." [WWDC]
- "AlarmKit alarms can break through all focus modes." [DTS]
- This needs no special entitlement beyond the user's authorisation (contrast critical alerts). [Doc, by absence of any entitlement requirement in the docs]
- Volume: which volume setting alarms follow, and whether the app can influence it, is not documented. [Silent]
- The alert is forwarded to a paired Apple Watch. [Doc] (Covered in the separate Apple Watch research.)

## 5. Snooze and dismiss

- **Stop** is always present. From iOS 26.1 the system supplies the stop control itself; the initialiser that took an app-defined `stopButton` is deprecated ("stopButton is deprecated and will no longer be used"). [Doc]
- **One optional secondary button**, with exactly two behaviours [Doc]:
  - `.countdown`: sends the alarm back to a countdown, i.e. snooze (or repeat for a timer).
  - `.custom`: runs an app intent without changing the alarm's state (the sample uses it to open the app).
  So an alarm can have snooze **or** a custom action as its second button, not both.
- **Custom snooze length: yes, per alarm.** It is `Alarm.CountdownDuration.postAlert`, a `TimeInterval` in seconds; Apple's own example is a "9 minute snooze" written as `CountdownDuration(preAlert: nil, postAlert: 9 * 60)`. [Doc] If `postAlert` is nil the `preAlert` value is used. No minimum or maximum is documented. [Silent]
- The length is fixed when the alarm is scheduled. The user is not offered a choice of snooze lengths at alert time, and nothing documents a limit on how many times an alarm can be snoozed. [Silent on both]
- Snoozing puts the alarm in the countdown state, which is why snooze-capable alarms need the Live Activity widget extension (section 3). [Doc, WWDC]
- **App code on stop/snooze:** `stopIntent` and `secondaryIntent` (`LiveActivityIntent`) run when the user taps the buttons. [Doc] Per Apple staff, stopping via the system UI or a physical button invokes the stop intent "when the device is unlocked"; the before-first-unlock case was left unanswered. [DTS]
- Physical buttons stop the alerting alarm, and stop all alarms alerting at that moment. [DTS]
- **No auto-stop.** Apple staff: "I do not see an API to automatically end audible alerting after a configurable duration without user interaction"; the system expects explicit user interaction to dismiss a ringing alarm. [DTS] How long an unattended alarm keeps ringing is not documented. [Silent]
- After a stop, a one-shot alarm is deleted; a repeating alarm is rescheduled for its next occurrence. [Doc]
- The app can also drive the same transitions in code: `stop(id:)`, `countdown(id:)` (snooze), `pause(id:)`, `resume(id:)`. [Doc]

## 6. Sounds

- The `sound` parameter is ActivityKit's `AlertConfiguration.AlertSound`, default `.default`: "If you don't specify a sound parameter, your alarm will use a default system sound." [Doc, WWDC]
- **Custom sound:** `.named("file")`, where the file is "in your app's main bundle or the `Library/Sounds` folder of your app's data container". [Doc, WWDC] The `Library/Sounds` option means sounds need not be compiled into the app.
- **Sound is per alarm**, since it is a parameter of each `AlarmConfiguration`. [Doc]
- **There are exactly two options: the default sound or a file the app supplies.** No API exposes the system ringtone list, the user's Clock sounds, or the music library. [Doc, by absence]
- Supported file formats, maximum length, and whether a custom sound loops are not documented for AlarmKit. [Silent] Community reports conflict: one that custom sounds played once and clips were cut near 30 seconds on iOS 26.0 with different behaviour on 26.1, another that a 10-second WAV kept alerting until stopped on iOS 27.0.1. [Community] Needs a device test.
- No volume, fade-in, or vibration-pattern controls appear in the API. [Doc, by absence]

## 7. Authorisation

- Add `NSAlarmKitUsageDescription` to Info.plist. The string appears in the system prompt. If the key is missing or empty, "your app can't schedule alarms with AlarmKit". [Doc]
- Either call `AlarmManager.shared.requestAuthorization()` (async, returns the state), or let the system prompt automatically the first time the app schedules an alarm. [Doc, WWDC]
- States: `.notDetermined`, `.authorized`, `.denied`. Read `authorizationState`; observe `authorizationUpdates`. [Doc]
- If denied, "all attempts to schedule alarms fail". The user can change the setting later in Settings, per app. [Doc, WWDC]
- No special entitlement or Apple approval is mentioned anywhere in the documentation. [Doc, by absence]
- What happens to already-scheduled alarms if the user later revokes authorisation is not documented. [Silent]

## 8. Listing, updating, cancelling

| Need | API | Notes |
| --- | --- | --- |
| Create | `schedule(id:configuration:) async throws -> Alarm` | App supplies the UUID. Throws `maximumLimitReached` at the cap. |
| List | `alarms` (throwing property) returns `[Alarm]` | Only this app's alarms. Each has `id`, `schedule`, `countdownDuration`, `state` (`scheduled`, `countdown`, `paused`, `alerting`). The state is a snapshot. |
| Observe | `alarmUpdates` async sequence of `[Alarm]` | Emits when an alarm alerts, snoozes or is dismissed. An alarm absent from the stream is no longer scheduled. |
| Cancel | `cancel(id:)` | "Deletes the alarm from the system even if the alarm has a repeating schedule." |
| Update | none | No update or reschedule method exists. Cancel then schedule again. [Doc, by absence] |

All [Doc]. Further points:

- **The app must keep its own store.** The `Alarm` value returned by the system carries no title, attributes or metadata, only id, schedule, countdown and state. And "as soon as an alarm fires and stops it's deleted from the daemon's store. If you want to determine if a one-shot alarm has fired, persist your alarms in your own store and compare". [Doc] For this app, the mapping from alarm UUID to group and date has to live in the app's own data.
- No batch schedule or cancel-all call; operations are per id. [Doc, by absence]
- Whether scheduling with an id that is already in use replaces the alarm or throws is not documented. [Silent]
- There is no API to read or change alarms belonging to the Clock app or other apps. [Doc: `alarms` is scoped to "the current client"]
- iOS 27 adds overloads taking an `appEntityIdentifier` to associate an alarm with an App Intents entity; the iOS 26 forms remain. [Doc]

## Open questions for a device test

Apple's sources leave these unanswered, and each one affects the design:

1. The practical value of the `maximumLimitReached` cap, and whether it varies by device or over time.
2. Whether a `.fixed` alarm months ahead is accepted and fires.
3. Whether a custom sound loops until stopped on the target iOS version, and what formats and lengths work.
4. What happens when two of the app's alarms are due in the same minute.
5. How a rolling window gets topped up if the app is not opened. AlarmKit itself gives the app no background execution; the only AlarmKit hook is the stop/secondary intent, which runs when the user interacts with an alarm (documented as dependable only when the device is unlocked). Whether that is enough to schedule further alarms from, or whether background tasks are needed, was not established here.

## Sources

Apple documentation (read via the JSON that backs each page):

- AlarmKit framework: https://developer.apple.com/documentation/alarmkit
- Scheduling an alarm with AlarmKit (sample code): https://developer.apple.com/documentation/alarmkit/scheduling-an-alarm-with-alarmkit
- AlarmManager: https://developer.apple.com/documentation/alarmkit/alarmmanager
- AlarmManager.alarms: https://developer.apple.com/documentation/alarmkit/alarmmanager/alarms
- AlarmManager.schedule(id:configuration:): https://developer.apple.com/documentation/alarmkit/alarmmanager/schedule(id:configuration:)
- AlarmManager.cancel(id:) and stop(id:): https://developer.apple.com/documentation/alarmkit/alarmmanager/cancel(id:) , https://developer.apple.com/documentation/alarmkit/alarmmanager/stop(id:)
- AlarmManager.AlarmError.maximumLimitReached: https://developer.apple.com/documentation/alarmkit/alarmmanager/alarmerror/maximumlimitreached
- AlarmManager.AlarmConfiguration: https://developer.apple.com/documentation/alarmkit/alarmmanager/alarmconfiguration
- AlarmManager.requestAuthorization() and AuthorizationState: https://developer.apple.com/documentation/alarmkit/alarmmanager/requestauthorization() , https://developer.apple.com/documentation/alarmkit/alarmmanager/authorizationstate-swift.enum
- Alarm, Alarm.Schedule, Alarm.Schedule.Relative.Recurrence, Alarm.CountdownDuration: https://developer.apple.com/documentation/alarmkit/alarm , https://developer.apple.com/documentation/alarmkit/alarm/schedule-swift.enum , https://developer.apple.com/documentation/alarmkit/alarm/schedule-swift.enum/relative/recurrence , https://developer.apple.com/documentation/alarmkit/alarm/countdownduration-swift.struct
- AlarmPresentation.Alert and SecondaryButtonBehavior: https://developer.apple.com/documentation/alarmkit/alarmpresentation/alert-swift.struct , https://developer.apple.com/documentation/alarmkit/alarmpresentation/alert-swift.struct/secondarybuttonbehavior-swift.enum
- AlertConfiguration.AlertSound.named(_:): https://developer.apple.com/documentation/activitykit/alertconfiguration/alertsound/named(_:)
- NSAlarmKitUsageDescription: https://developer.apple.com/documentation/bundleresources/information-property-list/nsalarmkitusagedescription

WWDC:

- WWDC25 session 230, "Wake up to the AlarmKit API": https://developer.apple.com/videos/play/wwdc2025/230/

Apple Developer Forums:

- AlarmKit FAQ, Apple DTS engineer, Aug 2025, locked: https://developer.apple.com/forums/thread/797158 [DTS]
- "AlarmKit — system-owned alert timeout and unattended repeat behavior", Apple DTS reply, Oct 2026: https://developer.apple.com/forums/thread/852856 [DTS]
- "AlarmKit - How many fixed-date alarms can I schedule in my app at most?", no Apple reply: https://developer.apple.com/forums/thread/787520 [Community]
- "AlarmKit dense fan-out scheduling: alarms intermittently fire late or not at all on locked iOS 26.x device", no Apple reply: https://developer.apple.com/forums/thread/825427 [Community]
- "AlarmKit play sound only once": https://developer.apple.com/forums/thread/807752 [Community; seen only as a search-result summary, page not read]
