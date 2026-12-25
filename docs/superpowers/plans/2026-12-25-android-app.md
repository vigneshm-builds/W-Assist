# Android App Plan

**Goal:** an Android app that shows the class group's deadlines, keeps them up to date by itself and reminds the student.

**Spec:** [2026-12-24-deadline-radar-design.md](../specs/2026-12-24-deadline-radar-design.md), sections 3, 4 and 6 to 11. The engine (`packages/deadline_engine`) is done; the app never decides dates itself.

**How it is built:** Claude writes it directly, test first, one commit per finished part. No helper agents, except one review at the end. All tests pass before each push to the code branch.

## Rules for every step

- Flutter and Kotlin, Android 8.0 or later, Material 3, light and dark, readable at large font sizes.
- No internet permission in the release build, no analytics, accounts, server or API key. No cloud backup.
- Raw messages are stored and never edited. The student's edits are stored apart. The list is always `replay(messages, edits, subjects, lexicon)`, run off the UI thread.
- Never log message text or deadline titles.
- Screens are designed with the skills the user chose: `design-taste-frontend`, `impeccable` and `frontend-design`. Load them at the start of step 3, before any screen is written. Section 3 of the spec and Material 3 still hold.
- `app/lib/data` holds the database, `app/lib/core` the update service, `app/lib/screens` the screens, `app/android` the Kotlin listener.

## Steps

### 1. Phone test (throwaway app)

Finds out whether the riskiest part works before anything depends on it. Needs Java, the Android SDK and a real phone.

- A small app reads notifications from a test WhatsApp group, saves them, starts the Dart engine with the app closed and moves a reminder.
- Measure: app closed, phone restarted, screen off overnight, battery saver, muted group, chat already open, a burst of 30 messages.
- **Done when** a short note in `docs/` says what works. If Dart cannot move a reminder in the background, Kotlin sets the alarms. If reading fails on the phone, stop and decide with the user.

### 2. Storage and updating

- SQLite tables: groups, messages, edits, subjects, notification queue, and the last list shown.
- `UpdateService.update(groupId)`: process the queue first, merge, replay, compare with the last list, save it, and return what was added, changed, moved earlier or removed.
- **Tests:** importing twice changes nothing; edits survive a new import; an older message found later that changes a date is reported; stopping halfway loses nothing.

### 3. Deadline list, detail and adding by hand

- Home: Needs your answer, Overdue, This week, Later, Done, Cancelled, and the status line ("Last seen", "Fully checked up to").
- Detail: date, history with who said what, edit, undo, "not a deadline". Marks a deleted source message.
- **Tests:** each group on the home screen; tick, edit, undo and dismiss each store the right edit and update the list; large font without cut-off text.

### 4. Import and questions

- Pick or share a `.txt` or `.zip` export, choose its group, then a summary: added, changed, earlier dates first.
- Questions offer every possible date. Choices the engine cannot apply are not offered. Old questions whose dates are long past are hidden.
- **Tests:** a whole invented export from file to list; the same file twice; the wrong group; each kind of question answered.

### 5. Reminders

- Evening before at 7 pm, 3 hours before, or 8 am on the day when there is no time. Buttons: Done, Remind me in 1 hour.
- Remind for every date still in question, also for a cancelled deadline with an open question.
- Set for the next 14 days, and again after a restart, an update or a time zone change.
- **Tests:** the reminder times for each case; a moved deadline drops its old reminder; ticked and dismissed ones stay quiet.

### 6. Reading new messages by itself

- The Kotlin listener saves messages from chosen groups only, into the queue, then runs the update in the background.
- First-run setup with notification access, reminder permission, battery setting and a warning about muted groups.
- A health check warns when reading has stopped. "Last seen" never claims more than was checked.
- **Tests:** queue to list on the PC; the seven conditions of step 1 again on the phone.

### 7. Calendar, privacy check and final review

- Calendar export through the share sheet, titles and dates only. "Delete all data".
- A build check that fails if any plugin adds the internet permission.
- One review of the whole app, one round of fixes, then a week of use on a real phone.

## Order

Step 1 comes first. Without a phone at hand, steps 2 to 4 can be built and tested on the PC, but steps 5 and 6 wait for step 1.

## Needed from the user

- Permission to install Java and the Android SDK: free, a few GB, on drive D because C is almost full.
- An Android phone with WhatsApp, a USB cable, and a small test group with a friend.
- 30 to 50 real group messages with names and numbers replaced, in `real_chats/`, before the app is shared with the class.

## Not in this version

iPhone, accounts, sync, images, PDFs, voice notes, Tamil script. How to share the app with the class is decided at release.
