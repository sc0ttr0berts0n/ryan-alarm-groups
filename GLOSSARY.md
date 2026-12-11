# Alarm Groups

An iPhone alarm app for one person whose work follows a rotating timetable. Alarms are organised into groups, and a calendar decides which groups apply on which days.

## Language

**Alarm**:
A single time of day, belonging to exactly one alarm group, that alerts like a Clock app alarm; the days it fires come from its group, never from the alarm itself. It always offers stop and can offer snooze.
_Avoid_: Reminder, notification

**Alarm Group**:
A named, coloured set of alarms that can be turned on or off together and that share one sound.
_Avoid_: Set, batch, folder

**Work Day**:
A Monday-to-Friday date that is not a skip day.
_Avoid_: Weekday, school day

**Cycle**:
The repeating rotation of six cycle days that work days step through in order.
_Avoid_: Rotation, week

**Cycle Day**:
One numbered position (Day 1 to Day 6) in the cycle, assigned to a work day.
_Avoid_: Day number, slot

**Schedule**:
One of the two working patterns, A or B, that a cycle day follows and that determines which alarm group applies.
_Avoid_: Cycle A, Cycle B, shift

**Skip Day**:
A Monday-to-Friday date, such as a holiday, on which no schedule applies and the cycle pauses rather than advancing.
_Avoid_: Holiday, day off, exception

**Skip Range**:
A run of consecutive dates entered together, such as a term break, whose Monday-to-Friday dates are all skip days.
_Avoid_: Break, vacation, holiday period

**Anchor**:
A statement that the first work day on or after a given date is a given cycle day; later work days are counted from it until the next anchor.
_Avoid_: Reset, start date, offset

**Master Switch**:
The single app-wide switch that, when off, silences every alarm without affecting the cycle.
_Avoid_: App switch, pause, silent mode

**Group Switch**:
The on/off switch of one alarm group.
_Avoid_: Master switch

**Independent Group**:
An alarm group that no schedule uses, which fires every day while its group switch is on, including weekends and skip days.
_Avoid_: Manual group, standalone group, extra group

**Alarm Skip**:
A one-time silencing of an alarm's next occurrence, after which the alarm returns by itself with its switch unchanged.
_Avoid_: Skip day, mute, snooze, pause

**Group Skip**:
A one-time silencing of every alarm in an alarm group for the group's next day of firing, after which the group returns by itself with its switches unchanged.
_Avoid_: Skip day, mute, pause

**Scheduling Window**:
The days ahead for which alarms are currently set on the phone; alarms beyond it do not fire until the app is opened and the window is renewed.
_Avoid_: Horizon, buffer, queue

**Renewal Reminder**:
A notification, not an alarm, asking the user to open the app before the scheduling window runs out.
_Avoid_: Top-up alert, keep-alive
