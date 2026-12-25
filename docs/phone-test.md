# Phone test

OnePlus CPH2613, Android 16, battery setting left at "limited", app `spikes/phone_test`.

| Condition | Read | Reminder |
|---|---|---|
| App in recents, screen on, charging | yes, updated in under 1 s | moved to the new date, one per deadline, 56 s late |
| Phone restarted | listener came back by itself within about a minute; a new message was read without opening the app | arrived, 2 min 14 s late |
| Screen off overnight | | |
| Battery saver | skipped, the user's decision | |
| Real group, WhatsApp closed | yes, two messages in one notification, title and date right | |
| Muted group | not tested; the app assumes it cannot read them (the user's decision) | |
| Chat already open | NOT read: WhatsApp posts no notification | |
| 30 messages at once | skipped, the user's decision | |

- Dart can set and move reminders in the background; no Kotlin alarms are needed so far.
- The phone gives exact alarms up to 2 min 14 s of slack.
- Do Not Disturb was on: reminders appear in the list but may make no sound. Setup should mention it.
- At 13:47, 3 minutes after the restart, the listener connected a second time with no "disconnected" before it: the phone had probably stopped the app, and it came back by itself without losing a message.

**Result:** go ahead. Dart in the background reads and reminds. Setup asks to keep the group unmuted, and the app asks for an import now and then for what was read in WhatsApp itself. Still open: overnight with the screen off.
