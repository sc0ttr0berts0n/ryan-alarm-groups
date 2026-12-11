# What a Live Activity can do without a server (iOS 26+)

Research for issue #12. Sources read on 2026-12-11. It builds on `docs/research/alarmkit-capabilities.md` (branch `research/alarmkit-capabilities`) and does not repeat it.

Every claim is tagged with how well it is supported:

- **[Doc]** Apple reference documentation or a documentation article (ActivityKit, WidgetKit, SwiftUI, App Intents, AlarmKit, Human Interface Guidelines). Read through the JSON that backs each page, so quotes are exact.
- **[WWDC]** A WWDC session transcript.
- **[Apple forum]** A post by Apple staff on the Apple Developer Forums. First-party but informal, not an API contract. Forum pages were read through a fetch-and-summarise tool; re-check the wording in a browser before a decision hangs on it.
- **[Community]** Developer-reported behaviour, no Apple confirmation.
- **[Inference]** My reasoning from the sources above. Not stated by Apple.
- **[Silent]** Apple's documentation does not say.

## Short answer

A Live Activity with no push server is **event-driven, not periodic**. Nothing lets the app say "re-render every N minutes" or "apply this content at 14:30". Between updates the picture is a fixed layout in which only a small set of system date views keep moving: timer text, relative-date text, and a timer-interval progress bar.

What the app does get:

1. **A hook at every alarm.** AlarmKit's stop and secondary (snooze) intents are `LiveActivityIntent`s. Apple documents that such an intent runs in the app's process, launched in the background, and may **start** as well as update a Live Activity. Since every alarm rings until the user acts on it, each alarm gives the app one chance to redraw the timeline.
2. **Self-moving views between those hooks.** A countdown to the next alarm and a progress bar that fills across a fixed span of time both run with no app involvement.
3. **A way round the eight-hour limit.** End the activity and request a new one from an alarm intent, or pre-schedule a second activity with the iOS 26 `start:` parameter.

So neither candidate design works as literally described (content sliding continuously past a fixed "now", or a bar that continuously rescales). Both work in an inverted form: **the scale stays fixed between alarms, a system-drawn "now" fill advances across it, and the window re-anchors or the bar rescales in a step each time an alarm is stopped or snoozed.** Details in "What this means for the two designs".

## 1. Starting and updating from the alarm's stop or snooze intent

**Verified from Apple docs:**

- `AlarmConfiguration` takes `stopIntent: (any LiveActivityIntent)?` and `secondaryIntent: (any LiveActivityIntent)?`. They are "the intent to execute when a person taps the stop button" and "... the secondary button". [Doc: AlarmConfiguration.alarm(schedule:attributes:stopIntent:secondaryIntent:sound:)]
- A `LiveActivityIntent` may start a Live Activity from the background. "In general, your app needs to be in the foreground to start a Live Activity. However, you can use a `LiveActivityIntent` and start the Live Activity in its `perform()` method. When the system performs the intent, the system launches your app process without opening the app, performs the intent, and starts the Live Activity." [Doc: LiveActivityIntent]
- The intent runs in the app, not the widget extension: "If you adopt the `LiveActivityIntent` ... protocol, the system runs the app intent in the app's process." [Doc: Adding interactivity to widgets and Live Activities] So `perform()` can read the app's own store, call `AlarmManager`, and call ActivityKit.
- Updating and ending never needed the foreground: "You can update or end a Live Activity while your app is in the background, but you can only start a Live Activity while the app is in the foreground, unless you adopt App Intents and start the Live Activity using a `LiveActivityIntent`." [Doc: Activity]
- Starting from the background by any other route fails with `ActivityAuthorizationError.visibility`, "The app tried to start the Live Activity while it was in the background." [Doc]

**Uncertain:**

- Apple never states the AlarmKit-specific case in so many words: that `Activity.request` succeeds inside an alarm's stop intent. It follows from the protocol's documented purpose and from AlarmKit requiring that protocol, but it is [Inference] until run on a device.
- Whether the intent runs when the app was force-quit. The AlarmKit FAQ was asked exactly this ("What about force closed apps?") and answered only that the `stopIntent` "is called" and "any code in the perform method of this AppIntent would execute". [Apple forum, DTS, Aug 2025] The `LiveActivityIntent` page says the system "launches your app process", which suggests yes. [Doc, general case]
- Whether it runs when the alarm is stopped on a locked phone or with a hardware button. Earlier research found Apple staff saying the stop intent is invoked "when the device is unlocked". The secondary intent is "only available after first unlock". [Doc: AlarmConfiguration] For ordinary Live Activity buttons, "on a locked device, buttons and toggles are inactive". [Doc] The alarm's own stop control does work on the Lock Screen, but whether the app's intent then runs is [Silent].
- How long `perform()` may run, and whether snoozing (secondary behaviour `.countdown`) runs the secondary intent in addition to the system's own snooze. The parameter description implies it does; not spelled out. [Silent]
- A June 2026 forum post reports `Activity.request` from a Siri-triggered `LiveActivityIntent` failing with an authorisation error when another activity is already active (FB23079760), with no Apple answer seen. [Community, seen only as a thread listing]

**Other moments the app can update (all [Doc] unless marked):**

- While the app is in the foreground.
- From Background Tasks: `update(_:)` works "while it's in the background — for example, by using Background Tasks". But the system decides when a background task runs: it "doesn't guarantee launching the task at the specified date, but only that it won't begin sooner". This is opportunistic, not a clock.
- From `AlarmManager.alarmUpdates`, only while the app process happens to be alive. [Inference]
- AlarmKit does not launch the app when an alarm merely fires. [Silent; no such hook exists in the API]

## 2. What moves on its own between updates

**The rendering model.** A Live Activity is not live code. "Live Activities don't use a timeline mechanism to update their content. However, they use WidgetKit and a widget extension with a similar cycle of view archiving and decoding." [Doc: Adding interactivity] "The system can't run your code or update data bindings at the time it renders your widget." [Doc, same article, about widgets] AlarmKit's own docs use the same language: "When archiving the widget, the widget extension selects which state to display". [Doc: AlarmAttributes] The extension produces a view archive per update; the system replays it.

**Views documented to keep updating inside an archived view** [Doc: Displaying dynamic dates in widgets; the article is written for widgets, and Live Activities share the archive cycle per the quote above]:

| View | Behaviour |
| --- | --- |
| `Text(date, style: .timer)` | Counts down to the date, then counts up after it passes. |
| `Text(date, style: .relative)` / `.offset` | "11 min, 14 sec" / "-11 minutes", updating automatically. |
| `Text(timerInterval: start...end, pauseTime:countsDown:showsHours:)` | Timer bounded by an interval; stops at the end. |
| `ProgressView(timerInterval: start...end, countsDown:)` | "Fills in automatically as time passes from the start of the date range to the end", "without reloading". |
| `Text(date, style: .time)`, `Text(start...end)` | Absolute times; static but locale-correct. |

**Limits on those views:**

- "Date-relative progress views ... don't support custom styles." [Doc: ProgressView(timerInterval:...)] The bar is the system's linear or circular look. A June 2026 forum post lists the gaps (no control over bar height, track styling, or a divider at the fill edge) and got only "file feedback" from Apple. [Apple forum for the non-answer; Community for the list]
- Timer text reserves full width "because its content keeps changing ... Widgets can't perform layout again after the system archives them". [Doc: Text(timerInterval:...)] This sentence is the clearest statement of the core constraint: **layout is frozen between updates.**
- There is no self-updating minute-granularity countdown ("3 min") other than the `.relative`/`.offset` styles' own formats. [Community, same forum post; Doc by absence]
- How `ProgressView(timerInterval:)` draws before its start date or after its end date is not documented. [Silent] Reasonable expectation is empty before and full after, but a per-segment design would depend on it.
- `TimelineView` is not listed among the views that keep updating, and developers report it ticking only once or twice in a Live Activity. [Doc by absence; Community, seen only as a search summary]

**Can anything slide a window or rescale a bar without an update? No.**

- Position, size and visibility of ordinary views cannot depend on the current time, because no app code runs at render time and layout is not redone. [Doc, quotes above]
- Animations happen only when content changes, and "have a maximum duration of two seconds". [Doc: Animating data updates in widgets and Live Activities] They animate the transition into an update; they cannot run for minutes. On an Always-On display at reduced luminance "the system doesn't perform animations". [Doc]
- The one thing that travels across the layout by itself is the fill edge of a timer-interval progress bar. [Inference from the above]

**One scheduled visual change is available: the stale date.** "At the specified date, the `activityState` changes to `ActivityState.stale` and `isStale` changes to `true`", and Apple's example has the activity then "display text to indicate that the displayed information is outdated" in a situation where the app could not update it. [Doc: Displaying live data] The view reads `context.isStale`, so one alternative rendering can be pre-armed per update. That the system re-renders at the stale date with the app not running is implied by that example rather than stated outright.

## 3. Pre-scheduling updates

- **There is no API to schedule a content update for a future time.** `Activity` has `request`, `update` and `end`; `update` applies immediately. [Doc by absence] The `timestamp:` parameter on `update(_:alertConfiguration:timestamp:)` is "the time the data in the payload was generated", used to discard out-of-order updates. It is not a delivery time. [Doc]
- Apple contrasts this with widgets: "Instead of using a timeline mechanism, Live Activities receive updated data from your app with ActivityKit and from your server with ActivityKit push notifications." [Doc: ActivityKit]
- Two June 2026 forum threads ask precisely this ("Schedule an update to the Live Activity", "Schedule an Update or End") and had no replies when read. [Community; absence of an Apple answer]
- **What can be set for a future time** [Doc]:
  - The **start** of a Live Activity, new in iOS 26: `Activity.request(attributes:content:pushType:style:alertConfiguration:start:)`. "The system starts the Live Activity at the specified date, even if the app is in the background." It must be requested from the foreground (or a `LiveActivityIntent`), an `AlertConfiguration` is mandatory so the person is notified when it starts, the activity is `.pending` until then, and "scheduled Live Activities count towards" the limit on simultaneous activities.
  - The stale date (section 2).
  - Removal after ending: `end(_:dismissalPolicy: .after(date))`, within four hours.
  - Anything expressed through the self-updating date views.
- Whether a `.pending` activity accepts `update` before it starts is not documented. [Silent]

## 4. How often the app may update locally

- **Apple publishes no number for app-initiated updates.** The only documented budget is for push: "The system allows for a certain budget of ActivityKit push notifications per hour." `NSSupportsLiveActivitiesFrequentUpdates` concerns "frequent updates with remote push notifications". [Doc] For `update(_:)` from the app: [Silent].
- Apple staff confirm local updates are nonetheless throttled: "We purposely discourage and throttle update frequencies similar to a now playing experience in Live Activities ... usually priority and budget matter the most here", and the Lock Screen and SpringBoard "also have a say in whether an update takes place, independent from your app's request". Also: "APNs with frequent updates enabled is the supported way to update a Live Activity that needs a lot of updates. Other background types can allow for more frequent updates, but this behavior is not explicitly supported." [Apple forum, Frameworks Engineer, Apr and Jun 2024]
- Design guidance: "Update a Live Activity only when new content is available." [Doc: HIG]
- Payload: static plus dynamic data "can't exceed a combined size of 4 KB". [Doc] A day of alarm times fits comfortably. [Inference]
- **For this app the binding limit is not the budget but runtime.** With no server, the app can only call `update` at the moments listed in section 1. One update per alarm interaction, a few dozen a day at most, is nowhere near "now playing" frequency, so throttling is unlikely to bite. [Inference]

## 5. The eight-hour and twelve-hour limits, and restarting

- "A Live Activity can be active for up to eight hours unless its app or a person ends it before this limit. After the eight-hour limit, the system automatically ends the Live Activity, and immediately removes it from the Dynamic Island. However, the Live Activity remains on the Lock Screen until a person removes it or for up to four additional hours ... As a result, a Live Activity remains on the Lock Screen for a maximum of 12 hours." [Doc]
- Once ended it "won't update its content anymore" and "the system ignores attempts to update a Live Activity that ended". [Doc] Whether timer text and progress bars keep moving in an ended activity is [Silent].
- HIG: Live Activities "work best for tracking short to medium duration activities that don't exceed eight hours". [Doc]
- **Restarting mid-day.** The limit is stated per Live Activity, and nothing documents a per-app daily allowance or a cool-down. [Doc for the wording; Silent on any cool-down] A new activity presumably gets its own eight hours. [Inference] Ways to start the second one without a server:
  1. In an alarm's stop or snooze intent: end the old activity (`.immediate`) and `request` a new one. [Doc for each piece; Inference for the combination]
  2. Pre-schedule it with `start:` while the app is in the foreground in the morning. It will alert the user when it starts, and counts towards the activity limit while pending. [Doc]
  3. When the user opens the app.
- If the user swipes the activity away it is dismissed, and the app should treat that as "off for now". The next alarm intent could start it again, but HIG warns that activities that "appear unexpectedly can be surprising or even unwanted". [Doc]
- Limits on count: an app "can start or schedule several Live Activities ... the exact number may depend on a variety of factors"; errors are `targetMaximumExceeded` (per app) and `globalMaximumExceeded` (device). No numbers published. [Doc]

## 6. Coexisting with AlarmKit's countdown Live Activity

- **When AlarmKit's activity exists.** Only for alarms that have a countdown: a pre-alert countdown, or the post-alert (snooze) countdown, plus the paused state. "If your alarm supports countdown functionality, your app is required to implement it using a Live Activity." [WWDC25 230] The alert itself is system UI, not the app's Live Activity. For this app that means a second, system-driven activity appears while an alarm is snoozed. [Inference from Doc/WWDC]
- **How it is declared.** In the widget extension: `ActivityConfiguration(for: AlarmAttributes<Metadata>.self)`. [WWDC25 230; Doc: sample article] The app's own timeline activity is a second `ActivityConfiguration` for its own `ActivityAttributes` type in the same `WidgetBundle`: "add the Live Activity to your WidgetBundle". [Doc] Apple documents apps running several Live Activities at once. Nothing says an AlarmKit configuration and a custom one cannot share an extension; nothing explicitly says they can. [Inference; Silent on the specific pairing]
- **Who drives it.** The system. Its content state is `AlarmPresentationState`, "the system managed content state of an alarm Live Activity", which "the system automatically updates" as the alarm changes state. The app supplies only static `AlarmAttributes` (presentation, tint, `metadata`) at scheduling time. [Doc] The app cannot push the day's timeline into it later; `metadata` could carry a snapshot of the day as of scheduling, within 4 KB. [Inference]
- **Ordering and the Dynamic Island.** For an app's own activities, `relevanceScore` picks which one shows in the Dynamic Island and the Lock Screen order; with equal scores the first started wins. [Doc] Whether the system-managed alarm activity takes part in that ordering, counts towards the app's concurrent limit, or appears in `Activity<AlarmAttributes<...>>.activities` is [Silent].
- **Hard requirement carried over from earlier research:** if the app supports a countdown presentation it must ship the widget extension, or "the system may unexpectedly dismiss alarms and fail to alert". [Doc]
- When the alarm activity cannot be shown (after restart, before first unlock) the system falls back to its own templated presentation. [WWDC25 230] The app's own activity has no such fallback. [Inference]

## What this means for the two designs

Common to both: redraws happen at **alarm stop, alarm snooze, app foreground, and whenever a background task happens to run**. Between those, only timer text and timer-interval progress fills move.

### Sliding time window (30 min / 1 h / 2 h, passed alarms stay visible behind "now")

- **As literally described (fixed "now", alarms drift towards it): not feasible.** It needs the positions of alarm markers to change continuously, which needs a re-layout, which needs an update. [Doc-based]
- **Feasible variant: a fixed window with a moving "now".** At each update, lay out a window from a little before the current time to window-length after it, alarm ticks at fixed positions, and draw `ProgressView(timerInterval: windowStart...windowEnd, countsDown: false)` underneath so the fill edge is "now". Passed alarms stay visible behind the fill automatically. A `Text(timerInterval:)` or `.timer` text counts down to the next alarm. When that alarm is stopped or snoozed, the intent re-anchors the window; the change animates (up to two seconds). [Inference built on Doc]
- **Weak points.** (a) If alarms are further apart than the window, the fill reaches the end with no update; choose the window to span at least to the next alarm, and set `staleDate` to the window end to switch to a fallback look. (b) The countdown text keeps pointing at the alarm that is ringing until the user acts, which is acceptable. (c) The fill is a stock progress bar; ticks and labels must be overlaid on it, and its exact geometry is not customisable. (d) The 30 min window is the most exposed to (a); 2 h the least.

### Bar covering the remaining day that rescales as the day shortens

- **As literally described (continuous rescale): not feasible**, for the same reason.
- **Feasible variant A: stepwise rescale.** At each alarm interaction, redraw the bar to span from now to day end. Between alarms a progress fill shows time passing. The bar "breathes" at each alarm rather than shrinking smoothly.
- **Feasible variant B: fixed full-day bar.** One `ProgressView(timerInterval: dayStart...dayEnd)` with every alarm ticked on it; the fill is "now". Needs no updates at all for the timeline itself; only the "next alarm" countdown needs the per-alarm update. This is the most robust option on paper, and it degrades gracefully if an intent never runs. The cost is that a long day compresses closely spaced alarms.
- **Both variants hit the eight-hour limit** if the working day is longer than eight hours or the activity is started early. Plan a restart at a mid-day alarm (section 5).

### If a truly sliding view matters

A Lock Screen or Home Screen **widget** (not a Live Activity) does have a timeline: the app can hand WidgetKit entries for the whole day in advance, "at least about 5 minutes apart", and the system renders each at its time with no app runtime. [Doc: Keeping a widget up to date] That gives a window that slides in five-minute steps, at the price of not being in the Dynamic Island and not being pinned to the top of the Lock Screen. It could complement the Live Activity.

## Device tests needed

1. Does `Activity.request` succeed inside an AlarmKit `stopIntent` and `secondaryIntent` with the app (a) suspended, (b) force-quit, (c) phone locked, (d) alarm stopped by hardware button, (e) alarm stopped from Apple Watch?
2. Does snoozing run the secondary intent, and does the app's own activity update while AlarmKit's countdown activity is showing?
3. `ProgressView(timerInterval:)` with a start in the future and after its end: what is drawn? Does it keep moving on the Always-On display, in the Dynamic Island, and after the activity has ended?
4. Does the view re-render at `staleDate` with the app not running?
5. End-and-request a new activity at hour 7 from an intent: is it accepted, and does the new one get a full eight hours? Any visible flicker or alert?
6. A scheduled-start (`start:`) activity as the afternoon hand-over: how intrusive is the mandatory alert?
7. With the timeline activity and an AlarmKit snooze countdown both live: which takes the Dynamic Island, and does `relevanceScore` influence it?
8. Overlaying tick marks on the stock progress bar: do they line up across Lock Screen, expanded island, and StandBy?

## Sources

Apple documentation:

- ActivityKit: https://developer.apple.com/documentation/activitykit
- Displaying live data with Live Activities: https://developer.apple.com/documentation/activitykit/displaying-live-data-with-live-activities
- Activity: https://developer.apple.com/documentation/activitykit/activity
- Activity.request(attributes:content:pushType:style:alertConfiguration:start:): https://developer.apple.com/documentation/activitykit/activity/request(attributes:content:pushtype:style:alertconfiguration:start:)
- Activity.update(_:) and update(_:alertConfiguration:timestamp:): https://developer.apple.com/documentation/activitykit/activity/update(_:) , https://developer.apple.com/documentation/activitykit/activity/update(_:alertconfiguration:timestamp:)
- Activity.end(_:dismissalPolicy:): https://developer.apple.com/documentation/activitykit/activity/end(_:dismissalpolicy:)
- ActivityState, ActivityContent.staleDate, ActivityAuthorizationError: https://developer.apple.com/documentation/activitykit/activitystate , https://developer.apple.com/documentation/activitykit/activitycontent/staledate , https://developer.apple.com/documentation/activitykit/activityauthorizationerror
- ActivityKit updates (June 2025: scheduled start): https://developer.apple.com/documentation/updates/activitykit
- Starting and updating Live Activities with ActivityKit push notifications (budget wording): https://developer.apple.com/documentation/activitykit/starting-and-updating-live-activities-with-activitykit-push-notifications
- NSSupportsLiveActivitiesFrequentUpdates: https://developer.apple.com/documentation/bundleresources/information-property-list/nssupportsliveactivitiesfrequentupdates
- LiveActivityIntent: https://developer.apple.com/documentation/appintents/liveactivityintent
- Adding interactivity to widgets and Live Activities: https://developer.apple.com/documentation/widgetkit/adding-interactivity-to-widgets-and-live-activities
- Animating data updates in widgets and Live Activities: https://developer.apple.com/documentation/widgetkit/animating-data-updates-in-widgets-and-live-activities
- Displaying dynamic dates in widgets: https://developer.apple.com/documentation/widgetkit/displaying-dynamic-dates
- Keeping a widget up to date: https://developer.apple.com/documentation/widgetkit/keeping-a-widget-up-to-date
- Text(timerInterval:pauseTime:countsDown:showsHours:): https://developer.apple.com/documentation/swiftui/text/init(timerinterval:pausetime:countsdown:showshours:)
- ProgressView(timerInterval:countsDown:label:currentValueLabel:): https://developer.apple.com/documentation/swiftui/progressview/init(timerinterval:countsdown:label:currentvaluelabel:)
- BGTaskRequest.earliestBeginDate: https://developer.apple.com/documentation/backgroundtasks/bgtaskrequest/earliestbegindate
- AlarmKit: AlarmAttributes, AlarmPresentationState, AlarmConfiguration, sample article: https://developer.apple.com/documentation/alarmkit/alarmattributes , https://developer.apple.com/documentation/alarmkit/alarmpresentationstate , https://developer.apple.com/documentation/alarmkit/alarmmanager/alarmconfiguration , https://developer.apple.com/documentation/alarmkit/scheduling-an-alarm-with-alarmkit
- Human Interface Guidelines, Live Activities: https://developer.apple.com/design/human-interface-guidelines/live-activities

WWDC:

- WWDC25 session 230, "Wake up to the AlarmKit API": https://developer.apple.com/videos/play/wwdc2025/230/
- WWDC23 session 10184, "Meet ActivityKit": https://developer.apple.com/videos/play/wwdc2023/10184/
- WWDC23 session 10185, "Update Live Activities with push notifications": https://developer.apple.com/videos/play/wwdc2023/10185/

Apple Developer Forums:

- "Live Activity Stops Updating after...", replies from an Apple Frameworks Engineer, Apr and Jun 2024: https://developer.apple.com/forums/thread/748569 [Apple forum]
- AlarmKit FAQ, Apple DTS engineer, Aug 2025: https://developer.apple.com/forums/thread/797158 [Apple forum]
- "Requests + suggestions for Live Activity UI limitations", Jun 2026, Apple reply points to Feedback Assistant only: https://developer.apple.com/forums/thread/834337 [Community, with Apple non-answer]
- "Schedule an update to the Live Activity", Jun 2026, no replies: https://developer.apple.com/forums/thread/834462 [Community]
- "Schedule an Update or End (LiveActivities)", Jun 2026, no replies when listed; thread itself not read: https://developer.apple.com/forums/thread/834315 [Community]
- "Activity.request from Siri-triggered LiveActivityIntent fails", Jun 2026; seen only in a listing: https://developer.apple.com/forums/thread/834349 [Community]
- "TimelineView in LiveActivity Widget"; seen only as a search-result summary: https://developer.apple.com/forums/thread/766932 [Community]
