# Alarm Spike (throwaway)

A throwaway iPhone app for the device tests on the wayfinder map "Map: Alarm Groups v1 spec" (issue 1). Never reused in the real app. Results are in the resolution comments on issues 10, 11, 14 and 15.

## Experiments

1. **Wrist stop and snooze** (issue 10): one AlarmKit alarm with Snooze and no app code attached.
2. **Alarm cap and horizon** (issue 11): books alarms until the system refuses (safety stop at 2,000), and alarms up to 2 years ahead.
3. **Live Activity from alarm stops** (issue 14): three alarms on a 7-minute timeline; the stop and snooze intents start, update or restart the app's own Live Activity.
4. **Same-minute alarms** (issue 15): two alarms for the same instant.

Alarms in experiments 2 to 4 carry stop and snooze intents that write to the on-screen log with the real time, the app state and whether the phone was locked. "Copy log" copies it oldest first.

## Layout

- `App/`: the app. `SpikeModel` books the alarms, `SpikeIntents` holds the intents, `TimelineDriver` drives the Live Activity.
- `Widget/`: the widget extension with both Live Activities (the alarm countdown that snooze needs, and the timeline).
- `Shared/`: types both targets compile.
- `Config/`: the two Info.plist files. AlarmKit needs only `NSAlarmKitUsageDescription` and `NSSupportsLiveActivities`, no capability.

The project file is hand-written and uses folder-synchronised groups, so a new Swift file in `App/`, `Widget/` or `Shared/` is picked up without editing it.

## Build and install

Needs iOS 26.1 or later. Bundle ID `app.alarmspike.x7k2q`; set your own team in the project's build settings. Open `AlarmSpike.xcodeproj` and run, or from this folder:

```bash
xcodebuild -project AlarmSpike.xcodeproj -scheme AlarmSpike -destination 'id=<device-udid>' -derivedDataPath build -allowProvisioningUpdates build
```

```bash
xcrun devicectl device install app --device <device-udid> build/Build/Products/Debug-iphoneos/AlarmSpike.app
```

`xcrun devicectl list devices` gives the UDID. On a free Apple account the build expires after 7 days, and the developer profile must be trusted on the phone once (Settings, General, VPN & Device Management).
