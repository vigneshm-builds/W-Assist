# Phone test

OnePlus CPH2613, Android 16, battery setting left at "limited", app `spikes/phone_test`.

| Condition | Read | Reminder |
|---|---|---|
| App in recents, screen on, charging | yes, updated in under 1 s | moved to the new date, one per deadline, 56 s late |
| Phone restarted | listener came back by itself within about a minute; a new message after a restart still to be tested | arrived, 2 min 14 s late |
| Screen off overnight | | |
| Battery saver | | |
| Muted group | | |
| Chat already open | | |
| 30 messages at once | | |

- Dart can set and move reminders in the background; no Kotlin alarms are needed so far.
- The phone gives exact alarms up to 2 min 14 s of slack.
- Do Not Disturb was on: reminders appear in the list but may make no sound. Setup should mention it.
