# Deadline Radar: design

Date: 2026-12-24. Status: approved by the user on 2026-12-24.

Items marked **[my call]** were chosen by Claude, not stated by the user. Correct any of them.

## 1. What this is and why

An Android app that reads a class WhatsApp group, finds the deadlines, notices when one changes ("moved to Friday"), keeps them in a checklist and reminds the student in time.

The reason, as understood: submissions get missed because the message, or a later change to it, is buried in a busy group. **[my call: the user has not stated this reason in words]**

Asked for by the user:

- Reads the WhatsApp group chat, from an exported file and from new messages as they arrive
- Works out which message replaces which
- Mostly English, with Tanglish (Tamil in Latin letters)
- Deadline notifications
- A deadline list with checkboxes
- A calendar file
- Chats stay private
- Free for every user, with no paid service or API key behind it
- Flutter app for Android, no iPhone

### Goals

1. A changed deadline never leaves the student with only the old date and no warning.
2. Every deadline shows the messages it came from, so it can be checked in seconds.
3. Works fully offline.

### Non-goals for version 1

iPhone or web versions, accounts, sync between phones, sending WhatsApp messages, reading images, PDFs or voice notes, Tamil script, chat summaries, any cloud or on-device AI model.

### What would make it a failure

- It silently moves a deadline later when nobody announced that.
- It looks up to date when it has stopped reading messages.
- Any chat text leaves the phone without the student choosing to share it.

## 2. Approaches considered

| Approach | Trade-off |
|---|---|
| **Flutter Android app (picked by the user)** | Reads new messages itself and reminds offline. Android only. |
| Web app | Runs anywhere, but needs a new upload each time, and its own reminders would need a server. |
| Flutter on Android and iPhone, export only | Reaches everyone, but goes stale between imports, and iPhone publishing has a yearly fee. |

For understanding messages, **rules plus a word list, on the phone [my call]**. A cloud AI model needs a key and sends chats out. An on-device model is a large download, slow on cheap phones, and hard to explain when wrong. Rules can show why they decided something.

## 3. What the student sees

```
+--------------------------------+   +--------------------------------+
| Deadline Radar            [+]  |   | < DBMS assignment 2            |
| CSE-B  Last seen: today 6:42pm |   | Due Fri 8 Jan, 5:00 pm         |
| Fully checked up to: Sun 3 Jan |   | Remind: evening before, 3h     |
| NEEDS YOUR ANSWER (1)          |   |--------------------------------|
|  "Moved to Friday"             |   | HISTORY                        |
|  Which one?  DBMS A2 | OS rec  |   | Fri 8 Jan  "DBMS assgn Friday  |
|--------------------------------|   |   ku maathitanga"  Priya, 6:42 |
| THIS WEEK                      |   | Wed 6 Jan  "DBMS assignment 2  |
| [ ] DBMS assignment 2          |   |   submit by Wednesday" Rep,Mon |
|     Fri 5 pm   was Wed         |   |--------------------------------|
| [ ] OS record     Thu          |   | [Edit] [Not a deadline]        |
| [x] Maths quiz    Tue          |   | [Undo last change]             |
+--------------------------------+   +--------------------------------+
```

Screens:

- **Deadlines (home):** "Needs your answer" on top, then Overdue, This week, Later, Done. A status line shows the group, the last message seen, and the last full check by export.
- **Deadline detail:** date, history with source messages, edit, undo, "not a deadline".
- **Add by hand:** title, date, optional time.
- **Import:** pick or share an export, choose the group it belongs to, then see what was added and changed.
- **Settings:** groups to read, reminder times, calendar export, permission health check, delete all data.
- **First-run setup:** see section 7.

Visual style is left to the builder, within Material 3, light and dark, readable at large font sizes.

## 4. Structure

```
WhatsApp export (.txt/.zip) --> Export parser ----+
                                                  +--> Message store --> Engine --> Deadlines
WhatsApp notification --> Listener --> Queue -----+    (raw, never edited)            |
                                                                    student's edits --+
                                                                                      v
                                                             Checklist, reminders, .ics
```

1. **`packages/deadline_engine`**: pure Dart with no Flutter imports. Contains the export parser, date reader, message classifier, replacement logic and calendar writer. Takes messages plus the student's edits, returns deadlines plus questions. It is testable on a PC without Android tools.
2. **`app`**: Flutter screens, local SQLite database, reminders.
3. **Native listener (Kotlin)**: a `NotificationListenerService` that saves messages from chosen groups into a durable queue.

### Processing while the app is closed

The listener writes each message to the queue first. It then starts background work that runs the Dart engine without a screen, updates deadlines and reschedules reminders. The same catch-up runs when the app opens. This is required: otherwise "moved to Friday" would leave the old reminder active until the student opened the app.

The reminder plugin's README does not say whether scheduling from background Dart is supported. **Test this first on a real phone.** The fallback is to schedule the alarms from Kotlin.

## 5. The engine

### 5.1 Principle: replay, don't patch

Raw messages are stored and never edited. Deadlines are computed by replaying all of a group's messages in time order. If a later export fills in a missed message, the replay gives the right answer.

Ticks, edits, answers to questions and "not a deadline" are stored separately, keyed to a deadline's founding message, and applied on top. Importing again never erases them. A student's own date edit wins until a newer message changes that deadline; then the app asks.

### 5.2 Steps for each message

1. **Normalise:** lower case, collapse repeated letters, map spelling variants through the word list. The original text is kept.
2. **Read dates and times:** 9/1, 9 Jan, Friday, tomorrow, naalaiku, "5 manikku", EOD.
   - Relative dates count from **when the message was sent**, never from import time.
   - Numeric dates are day first.
   - A weekday means the next one after the message was sent. On that same weekday it is ambiguous and becomes a question. "Next Friday" also becomes a question if the two readings differ.
3. **Find the topic:** subject (DBMS, OS, Maths), task type (assignment, record, quiz, fee, form) and number (assignment 2). Subjects are learned from the group's messages, and the student can edit the list.
4. **Classify:** new deadline, change, cancellation, confirmation, question, or unrelated.

| Message | Class |
|---|---|
| "DBMS assignment 2 submit by Wednesday" | New |
| "DBMS assgn Friday ku maathitanga" | Change |
| "Quiz cancel aagiduchu" | Cancellation |
| "Is it moved to Friday?" / "Friday ah?" | Question: never changes a date |
| "No extension, Wednesday only" | Confirmation: never changes a date |
| "I think they may postpone" | Hearsay: never changes a date |

The Tanglish word list is a data file, so words can be added without touching code. It starts with time words (innaiku, naalaiku, naalanniku), submission words (submit pannunga, kudukanum), change words (maathitanga, thalli vechutanga), cancel words (illa, cancel aagiduchu) and spelling variants of each.

### 5.3 Which message replaces which

A change is scored against every open deadline in the same group:

| Evidence | Effect |
|---|---|
| Same subject | Strong for |
| Different subject named | Rules it out |
| Same task type; same number | For; strong for |
| Different number named | Rules it out |
| Message names the old date ("Wednesday one is now Friday") | Strong for |
| Deadline discussed in the last few messages | For, fading with distance and time |
| Same sender as the original | Weak for |
| Deadline already passed (up to two days) when the message was sent | Against; always asks |

Outcomes:

- **One clear winner:** apply the change, keep the old date in history, show "was Wed", notify the student.
- **Two close candidates, or only weak evidence:** keep existing dates and reminders, and ask under "Needs your answer", with a notification.
- **No candidate:** ask whether it is a new deadline.

Rules that override scores:

- A move to a **later** date needs stronger evidence than a move earlier, because a wrong later date causes a missed submission.
- A new announcement with the same subject, type and number but a different date is treated as a change.
- When a message gives no number: if exactly one open deadline fits its subject and type, that is the match ("DBMS assgn Friday ku maathitanga" updates DBMS assignment 2 when it is the only open DBMS assignment). If two or more fit, the app asks.
- A second message giving the same date is a confirmation, not a duplicate.
- Conflicting changes from different people within a short time: keep the date from before both changes, remind for the earliest date mentioned, and ask.
- Cancelled deadlines move to a "Cancelled" group with undo; they are not deleted.

**Whose word counts (decided by the user):** anyone in the group. A clear change applies at once, whoever sent it, and the app shows who said it with one-tap undo.

- "Clear" means a definite statement with one clear winner in the scoring above. Questions, hearsay and weak matches still never change a date by themselves.
- The change notification names the sender and both dates ("Priya: DBMS assignment 2 moved Wed to Fri") and has an **Undo** button. Undo is also on the detail screen.
- Undo restores the previous date and its reminders. That message is then ignored for that deadline in later replays and imports, so the change does not come back. A newer message can still change the date.
- There is no trusted-sender list in version 1.

**While a question is unanswered [my call]:** reminders always follow the earliest possible date, so waiting never causes a miss.

- A new deadline with an ambiguous date uses the earlier reading, marked "check date".
- A possible move to an earlier date adds reminders for that date and keeps the existing ones.
- "Extended by 2 days" is calculated from the current date.
- "Postponed, date later" keeps the old date and reminders, marked "postponed, new date not announced".

**Unknown subjects [my call]:** setup asks for the student's subjects and short names (DBMS, OS, DSA), and can be skipped. If a change message contains a word that looks like a subject but is not on the list, the app asks and offers to add it. It never treats that message as naming no subject.

**Which deadlines can be matched [my call]:** "open" means not cancelled and not past its due date. Ticking is only the student's own mark, so ticked deadlines still match.

- If a ticked deadline's date changes, it stays ticked and the student gets one notice.
- A change message can also match a deadline up to two days past due, because extensions are often announced late. This always asks.
- A new announcement after the old due date, with no number, is a new deadline. This suits weekly tasks.

**Edited and deleted messages [my call]:** the first copy is kept. If an export shows a message marked as edited, with the same sender and time as a stored one but different text, the newer text replaces it in the replay, and the student is told if a date changed. If a source message was deleted, the deadline stays, marked "source message deleted". If the deleted message cancelled work or moved it to a later date, the app asks, because the sender may have taken it back.

Score weights and thresholds are left to the builder, tuned on the test set in section 9. Every applied change stores its reasons, for the detail screen and for debugging.

Exports are assumed not to show which message someone replied to, until a real export proves otherwise.

## 6. Getting messages in

### Export import

- From WhatsApp's share sheet or a file picker; `.txt` or `.zip` (media ignored).
- Handles 12 and 24-hour times, two and four-digit years, narrow no-break spaces, multi-line messages, system lines, "edited" and "deleted" markers.
- If day/month order is unclear across the whole file, ask once.
- An unreadable file gives a plain message and changes nothing.

### Notifications

- Only WhatsApp and WhatsApp Business are read, and only groups the student has chosen. Everything else is dropped in memory, never stored or logged.
- To offer groups to choose from, the app keeps group names (not messages) seen since access was granted. A group can also be chosen by importing its export.

### The same message arriving twice

Exports and notifications can both contain a message, with different time precision and sender names. Two messages match when they are in the same group, have the same normalised text and are within two minutes. Sender names only break ties. Identical short messages ("ok") may be merged wrongly, which does not affect deadlines.

## 7. First-run setup

One step per screen, each saying why it is needed:

1. Choose: import an export, or start with new messages only.
2. Allow notifications (reminders).
3. Allow notification access (reading new messages). On apps installed outside a store, Android blocks this at first, so the screen shows how to use App info > menu > "Allow restricted settings". Menu names vary by brand.
4. Choose groups, and enter subjects (can be skipped).
5. Turn off battery restrictions, with extra guidance for brands known to stop background apps.

The app is useful with only step 1 done. The health check in Settings shows each permission's state and links to the fix. **Importing an export is part of normal use, not a repair step. [my call]** Notifications give quick updates; an export confirms nothing was missed. The home screen therefore shows two times: "Last message seen" and "Fully checked up to" (the last export). It suggests a fresh export when the last one is over seven days old, or when a chosen group has been silent for three days. Both periods can be changed.

## 8. Reminders and calendar

Defaults **[my call]**, changeable in Settings and per deadline:

- 7:00 pm the evening before
- 3 hours before, when a time is given
- 8:00 am on the day, when no time is given
- A deadline with no time counts as due at the end of that day
- A reminder whose time has already passed is skipped; if the deadline is under 3 hours away, notify at once

Reminder buttons: **Done** and **Remind me in 1 hour**. Ticking a deadline cancels its reminders.

Reminders use Android's approximate scheduling, so they may arrive somewhat late. This avoids an extra permission and suits these times. Reminders are restored after a restart. Only the next 14 days are scheduled, topped up by background work and on opening, to stay well under the 500-alarm limit reported on Samsung phones.

**Calendar file:** exports open deadlines as `.ics` through the share sheet. Each deadline keeps the same event ID and a rising revision number, so calendars that support updates change the event and don't duplicate it. Deadlines without a time become all-day events. It is a snapshot, and the export screen says so.

## 9. Testing

**Needed from the user:** one real group export, or 30-50 messages with names removed, including some date changes and Tanglish. Made-up examples only prove the app knows the words we thought of. The engine can be started without this, but no claim that detection works on real chats can be made until it has been measured on real messages.

- Engine built test-first, with a table of cases per rule in section 5.
- Real messages are labelled and split: one part for tuning, one part held back for measuring.
- Reported separately: missed deadlines, false deadlines, wrong replacements, and questions asked. Wrong replacements that move a date later are the most serious, and the target for them on the held-back set is zero. This must be met on real messages before the app is shared with the class.
- Replay tests: importing the same export twice changes nothing; importing in pieces gives the same result as all at once.
- Real chat files stay out of version control.
- On a real Android phone with WhatsApp: listener with the app closed, muted group, a burst of messages, restart, battery saver, reminder arrival.

## 10. Privacy

- The release build does not request Android's internet permission, and a build check fails if a plugin adds it. The app then has no direct network access. (Changed on 30 Dec 2026: the app may use the internet for one thing, to look for a new version of itself on GitHub and to download it. The build check stays for every other permission, and a test allows only `lib/data/releases.dart` to use the network.)
- No analytics, ads, accounts or crash uploads.
- Data sits in the app's private storage and is excluded from Android cloud backup. "Delete all data" removes everything.
- Chat text leaves the app only when the student exports or shares something. Calendar events contain the title and date, not the source messages.

## 11. Known limits

- Muted groups, deleted messages, large bursts and time without access can cause missed messages. Muting is common in class groups, so setup warns about it and phone testing measures it.
- WhatsApp may post no notification for messages read while the chat is open or read first on another device, and the student's own messages are not announced to them. An active reader can therefore miss changes in the app. To be measured in phone testing.
- A group can turn on Advanced Chat Privacy, which blocks exports. New messages may still be read from notifications; confirm in phone testing.
- Deadlines inside images, PDFs and voice notes are not seen.
- Force-stopping the app stops reading and may stop reminders until it is opened again.

## 12. Cost and sharing the app

Users never pay, and nothing needs a server or key. For whoever publishes it, Google's rules on installing apps outside the Play Store are due to expand worldwide in 2027 (no India date found):

| Way to share | Cost to publisher | Catch |
|---|---|---|
| Limited distribution account | Free | Up to 50 devices; needs a payments profile with legal name and address, but no government ID |
| Full account | $25 | Identity check |
| Unverified app file | Free | Once the rules apply, each user does a one-time setup with a 24-hour wait |

A class over 50 needs one of the last two. This does not affect the build and can be decided at release.

## 13. Build order

1. Engine package, tested on the PC. Needs only Dart, which is installed.
2. Phone spike: background listener plus rescheduling a reminder with the app closed. Needs Java, the Android SDK and a real phone.
3. App: database, checklist, detail, import, add by hand.
4. Reminders, listener, setup and health check.
5. Calendar export, privacy build check, phone testing.

Java and the Android SDK are free downloads and will be installed only with the user's go-ahead.

## 14. Left to the builder

Database and state libraries, exact score weights, background work mechanism, minimum Android version (aim for 8.0 or later), visual details, file layout inside each package.

## Sources

- [Android developer verification](https://developer.android.com/developer-verification/guides), [limited distribution](https://developer.android.com/developer-verification/guides/limited-distribution.md.txt), [FAQ](https://developer.android.com/developer-verification/guides/faq.md.txt)
- [Restricted settings on Android 15](https://androidauthority.com/android-15-restricted-settings-sideloading-3481098)
- [Advanced Chat Privacy, EFF](https://www.eff.org/deeplinks/2025/09/what-whatsapps-advanced-chat-privacy-really-does)
- [flutter_local_notifications](https://pub.dev/packages/flutter_local_notifications)
- [Exact alarms on Android 14](https://developer.android.com/about/versions/14/changes/schedule-exact-alarms)
