# Deadline Engine Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** A pure Dart package that turns WhatsApp messages into a correct, explained list of deadlines, including changes, questions and a calendar file.

**Architecture:** Messages are stored raw and merged without duplicates. Each message is read into clauses (class, topic, date). A replay walks all messages in time order, applies changes through a scoring matcher, and lays the student's edits on top. Same input always gives the same output.

**Tech Stack:** Dart 3.14, `package:test`, `package:lints`, `package:archive` (zip reading).

**Spec:** `docs/superpowers/specs/2026-12-24-deadline-radar-design.md`

**Later plans, not covered here:** (2) phone spike for the background listener; (3) app screens, database, reminders, setup, privacy build check. Spec sections 3, 6 (Notifications), 7, 8 (Reminders) and 10 belong to those.

## Global Constraints

- Package path `packages/deadline_engine`. No Flutter imports, no network code, no `DateTime.now()` inside `lib/`.
- All times are the phone's local time. Numeric dates are day first unless the caller says otherwise.
- Relative dates count from when the message was sent, never from import time.
- Questions, hearsay and "no extension" messages never change a date.
- While a question is unanswered, `reminderDates` includes the earliest possible date.
- Raw message text is never altered in the store, except that an edited message's newer text replaces the older.
- Real chat files live in `real_chats/`, which is ignored by git.
- All commands run from `packages/deadline_engine` unless stated.

## Review Focus

1. One message listing several deadlines ("DBMS A2 - Friday, OS record - Thursday" on separate lines): each becomes its own deadline. Test in Task 5.
2. An announcement ending in a tag question ("DBMS assignment due Friday, ok?"): still a deadline, not a question. Test in Task 5.
3. "illa" meaning plain "no" ("extension illa", "naan pannala illa"): must not cancel anything. Test in Task 5.
4. An older export imported later reveals an earlier founding message: ticks and edits stay attached. Test in Task 8.
5. A date without a year sent in late December ("submit by 4/1"): means next January. Test in Task 4.

## File Structure

```
.gitignore                              real_chats/, .dart_tool/, build/
packages/deadline_engine/
  pubspec.yaml, analysis_options.yaml
  lib/deadline_engine.dart              public exports
  lib/lexicon.json                      English and Tanglish words (data only)
  lib/src/model.dart                    shared types
  lib/src/export_parser.dart            .txt/.zip to messages
  lib/src/merge.dart                    message ids, duplicates, edits, deletions
  lib/src/lexicon.dart                  loads lexicon.json, normalises text
  lib/src/date_reader.dart              dates and times in text
  lib/src/clause_reader.dart            topic and class per clause
  lib/src/matcher.dart                  scoring a change against deadlines
  lib/src/replay.dart                   messages + edits to deadlines + questions
  lib/src/ics_writer.dart               calendar file
  bin/evaluate.dart                     accuracy on labelled real chats
  test/<same name>_test.dart            one per source file
```

---

### Task 1: Package, shared types and export parser

**Files:** Create `.gitignore`, `pubspec.yaml`, `analysis_options.yaml`, `lib/deadline_engine.dart`, `lib/src/model.dart`, `lib/src/export_parser.dart`. Test: `test/export_parser_test.dart`

**Interfaces, produces** (`model.dart`; all classes immutable with const constructors, named required parameters and value equality):

```dart
enum MessageSource { export, notification }
class ChatMessage { String id, groupId, sender, text; DateTime sentAt; MessageSource source; bool edited, deleted; }
class DueDate { DateTime day; int? minuteOfDay; }        // day is local midnight; implements Comparable, no time sorts as end of day
enum TaskKind { assignment, record, quiz, exam, project, fee, form, other }
class Topic { String? subject; TaskKind? kind; int? number; String? unknownSubject; }
```

`export_parser.dart`:

```dart
class ParsedExport { List<ChatMessage> messages; bool dayOrderUnclear; }
class ExportFormatException implements Exception { String message; }
String readExportText(List<int> bytes, String fileName);  // .txt as UTF-8, or the first .txt inside a .zip
ParsedExport parseExport(String raw, {required String groupId, bool? dayFirst});
String messageId(String groupId, DateTime sentAt, String text); // "<epoch minutes>-<FNV-1a 32-bit hex of groupId|text>"
```

- [ ] **Step 1:** From the project root run `git init`, then create the package files. Run `dart pub add archive` and `dart pub add --dev test lints`.
- [ ] **Step 2: Write failing tests.** Use a table of raw text to expected messages:

| Test name | Input | Expect |
|---|---|---|
| android 12h with U+202F | `04/01/2027, 6:42\u202fpm - Priya: Hi` | sender Priya, `DateTime(2027,1,4,18,42)`, text "Hi" |
| android 24h, 2-digit year | `04/01/27, 18:42 - Priya: Hi` | same time |
| ios brackets with seconds | `[04/01/27, 6:42:05 PM] Priya: Hi` | second is 5 |
| multi-line | header line, then `line two` | text "Hi\nline two" |
| colon in text | `... - Priya: Due: Friday` | text "Due: Friday" |
| system line | `... - Priya added Ravi` | no message |
| media | `... - Priya: <Media omitted>` | no message |
| edited | text ending `<This message was edited>` | marker removed, `edited` true |
| deleted | `This message was deleted` and `You deleted this message` | `deleted` true |
| month first found | file containing `01/13/2027` | that file read month first, `dayOrderUnclear` false |
| order unclear | only `04/01/2027` | day first, `dayOrderUnclear` true |
| not an export | `hello world` | throws `ExportFormatException` |
| zip | zip of `chat.txt` and `a.jpg` | text of `chat.txt` |

- [ ] **Step 3:** Run `dart test test/export_parser_test.dart`. Expected: FAIL, functions not defined.
- [ ] **Step 4:** Implement. Ids of identical messages in the same minute get suffixes `-1`, `-2` in file order.
- [ ] **Step 5:** Run `dart test` and `dart analyze`. Expected: all pass, "No issues found!".
- [ ] **Step 6:** Commit `feat: parse WhatsApp exports`.

### Task 2: Merging messages from both sources

**Files:** Create `lib/src/merge.dart`. Test: `test/merge_test.dart`

**Interfaces:** Consumes `ChatMessage`. Produces `List<ChatMessage> mergeMessages(List<ChatMessage> stored, List<ChatMessage> incoming)`, sorted by `sentAt`, ties in stored-then-file order.

Rules: pair each incoming message with at most one stored message in the same group, equal after lower-casing and collapsing whitespace, sent within two minutes; prefer same sender, then nearest time. A pair keeps the **stored id** and the time that has seconds. An unpaired incoming message marked edited or deleted updates a stored message only if exactly one unpaired stored message has the same sender within two minutes. Edited replaces the text; deleted sets the flag and keeps the text.

- [ ] **Step 1: Write failing tests:**
  - `importing the same export twice changes nothing`: `merge(merge([], a), a)` equals `merge([], a)`
  - `notification and export copy become one`: 18:42:30 and 18:42:00, senders "Priya" and "~Priya S": one message, stored id, time 18:42:30
  - `two real copies in one export stay two`
  - `three minutes apart stays two`
  - `edited text replaces stored text and keeps id`
  - `deleted keeps text and sets flag`
  - `two possible originals: neither is changed`
  - `pieces equal whole`: merging halves in either order gives the same texts and times as merging all
- [ ] **Step 2:** Run `dart test test/merge_test.dart`. Expected: FAIL.
- [ ] **Step 3:** Implement. **Step 4:** Run again. Expected: PASS.
- [ ] **Step 5:** Commit `feat: merge messages without duplicates`.

### Task 3: Word list and normalising

**Files:** Create `lib/lexicon.json`, `lib/src/lexicon.dart`. Test: `test/lexicon_test.dart`

**Interfaces, produces:**

```dart
class Lexicon {
  factory Lexicon.fromJson(String json);
  String normalise(String text);           // lower case, runs of 3+ letters to 1, variants to canonical
  bool has(String category, String normalisedText); // whole words or phrases only
  TaskKind? kindOf(String word);
}
```

`lexicon.json` has `variants` (spelling to canonical), `kinds` (word to TaskKind) and `categories`. Starting content:

| Category | Canonical words |
|---|---|
| today / tomorrow / dayAfter | today, innaiku / tomorrow, naalaiku / day after tomorrow, naalanniku |
| submit | submit, due, deadline, last date, submit pannunga, kudukanum |
| change | moved, shifted, changed, extended, preponed, rescheduled, now, maathitanga, thalli vechutanga |
| postponed | postponed, thalli vechutanga |
| cancel | cancelled, called off, cancel aagiduchu |
| hearsay | i think, maybe, may, might, heard, nenaikiren, solranga |
| question | irukka, eppo, when, is it, ah, aa (last two only as the final word) |
| noExtension | no extension, extension illa, no change |

Variants include at least: tmrw, tmw, tomo to tomorrow; nalaiku, naalaiki, nalaikku to naalaiku; innikku, inniku to innaiku; assgn, assgnmt, asgmt to assignment; mathitanga, maathitaanga to maathitanga; canceled to cancelled; weds to wednesday, plus the usual short weekday and month names. Do **not** map "sat" or "sun" unless preceded by by/on/this/next or followed by "ku".

- [ ] **Step 1: Write failing tests:** `normalise('Submitttt by TMRW')` is `'submit by tomorrow'`; `pannunga` is unchanged; `normalise('nalaiku')` is `'naalaiku'`; `has('hearsay','mayor')` is false; `kindOf('assignment')` is `TaskKind.assignment`; `'i sat there'` contains no saturday; `'by sat'` becomes `'by saturday'`.
- [ ] **Step 2:** Run `dart test test/lexicon_test.dart`. Expected: FAIL.
- [ ] **Step 3:** Implement. **Step 4:** Run again. Expected: PASS.
- [ ] **Step 5:** Commit `feat: add English and Tanglish word list`.

### Task 4: Reading dates and times

**Files:** Create `lib/src/date_reader.dart`. Test: `test/date_reader_test.dart`

**Interfaces:** Consumes `Lexicon`, `DueDate`. Produces:

```dart
class DateReading { DueDate due; DueDate? alternative; int start, end; }  // alternative is always later than due
class DateReader {
  DateReader(Lexicon lexicon);
  List<DateReading> read(String normalised, DateTime sentAt);  // in text order
  int? extendByDays(String normalised);                        // "extended by 2 days" is 2
}
```

- [ ] **Step 1: Write failing tests.** Sent Mon 4 Jan 2027, 18:42, unless given:

| Text | Expect |
|---|---|
| wednesday | 6 Jan |
| friday, sent Fri 8 Jan | 8 Jan, alternative 15 Jan |
| next friday | 8 Jan, alternative 15 Jan |
| next friday, sent Sat 9 Jan | 15 Jan, no alternative |
| tomorrow; naalaiku | 5 Jan |
| naalanniku | 6 Jan |
| 9/1; 9 jan; jan 9; 9th january; 09-01-2027 | 9 Jan 2027 |
| 4/1, sent 28 Dec 2026 | 4 Jan 2027 |
| 2/1 (two days ago) | 2 Jan 2027 |
| 31/2; 45/3 | nothing |
| friday 5 pm; friday 5 manikku; friday 17:00 | 8 Jan, minute 1020 |
| friday 10 manikku | 8 Jan, minute 600 |
| friday eod | 8 Jan, no time |
| 5 pm (no date) | 4 Jan, minute 1020 if later than sent, else nothing |
| unit 3/4; marks 9/10 | nothing |
| extended by 2 days | `extendByDays` 2, `read` empty |

  Rules behind the table: with no year, choose the date from 30 days before sending to 335 days after. Weeks start on Monday; "next X" has two readings only when the coming X is in the sender's current week. An hour from 1 to 7 without am/pm means afternoon; 8 to 12 is taken as written. A bare `n/m` after unit, chapter, page, marks, module or score is not a date.
- [ ] **Step 2:** Run `dart test test/date_reader_test.dart`. Expected: FAIL.
- [ ] **Step 3:** Implement. **Step 4:** Run again. Expected: PASS.
- [ ] **Step 5:** Commit `feat: read English and Tanglish dates`.

### Task 5: Topic and class of each clause

**Files:** Create `lib/src/clause_reader.dart`. Test: `test/clause_reader_test.dart`

**Interfaces:** Consumes `Lexicon`, `DateReader`, `Topic`. Produces:

```dart
enum MessageClass { newDeadline, change, cancellation, confirmation, question, hearsay, postponedNoDate, unrelated }
class Clause { MessageClass type; Topic topic; DateReading? date; DueDate? oldDate; int? extendByDays; }
class ClauseReader {
  ClauseReader(Lexicon lexicon, List<Subject> subjects);
  List<Clause> read(ChatMessage message);   // unrelated clauses are left out
}
class Subject { String name; List<String> aliases; }   // in model.dart
```

Splitting: on new lines and on sentence ends (`.`, `!`, `?` followed by a space). A clause with a date or class but no topic takes the topic of the clause before it. A line of the form "topic - date" is a new deadline.

Order of checks, first match wins: question, hearsay, noExtension (confirmation), cancel, change, new. Remove a closing "ok?", "okay?", "ok va?" or "right?" before the question check. "illa" cancels only directly after a task kind word. A change word without a date or day count is `postponedNoDate` if in the postponed list, otherwise unrelated. New needs a date plus a submit word or a task kind. With two dates and a change word, the one after "from", or before "one"/"is now", is `oldDate`.

`unknownSubject` is set when no known subject matches and the word directly before the task kind, or before a change word, is written in capitals (2 to 6 letters) in the original text and is not a lexicon word.

- [ ] **Step 1: Write failing tests** with subjects DBMS and OS, sent Mon 4 Jan 2027:

| Text | Expect |
|---|---|
| DBMS assignment 2 submit by Wednesday | newDeadline, DBMS, assignment, 2, 6 Jan |
| DBMS assgn Friday ku maathitanga | change, DBMS, assignment, no number, 8 Jan |
| Wednesday one is now Friday | change, oldDate 6 Jan, date 8 Jan |
| Quiz cancel aagiduchu; quiz illa | cancellation, quiz |
| Is it moved to Friday?; Friday ah? | question |
| No extension, Wednesday only; extension illa | confirmation |
| I think they may postpone | hearsay |
| OS record postponed, date later | postponedNoDate, OS |
| DBMS assignment extended by 2 days | change, extendByDays 2 |
| DBMS assignment due Friday, ok? | newDeadline, 8 Jan |
| naan pannala illa | empty |
| DBMS A2 - Friday (new line) OS record - Thursday | two newDeadlines: DBMS 2, 8 Jan; OS record, 7 Jan |
| Anyone finished DBMS assignment? Submit by Friday | question, then newDeadline DBMS, 8 Jan |
| DSA assignment moved to Friday | change, subject null, unknownSubject "DSA" |
| See you Friday | empty |

- [ ] **Step 2:** Run `dart test test/clause_reader_test.dart`. Expected: FAIL.
- [ ] **Step 3:** Implement ("A2" reads as assignment 2). **Step 4:** Run again. Expected: PASS.
- [ ] **Step 5:** Commit `feat: classify messages and find topics`.

### Task 6: Matching a change to a deadline

**Files:** Create `lib/src/matcher.dart`; add to `model.dart`. Test: `test/matcher_test.dart`

**Interfaces, produces.** In `model.dart`:

```dart
enum DeadlineStatus { open, cancelled, dismissed }
enum DeadlineFlag { checkDate, postponedNoDate, sourceDeleted }
class HistoryEntry { String messageId, sender; DateTime at; DueDate? from; DueDate? to; List<String> reasons; }
class Deadline {
  String id; String groupId; Topic topic; String title; DueDate due; DeadlineStatus status; bool ticked;
  Set<DeadlineFlag> flags; List<DueDate> reminderDates; List<HistoryEntry> history; Set<String> messageIds; int revision;
}
```

`title` is subject (or `unknownSubject`), kind and number joined by spaces, such as "DBMS assignment 2". With neither subject nor kind it is the first 40 characters of the clause.

In `matcher.dart`:

```dart
class Candidate { Deadline deadline; int score; List<String> reasons; }
sealed class MatchOutcome {}
class Winner extends MatchOutcome { Candidate candidate; }
class Ask extends MatchOutcome { List<Candidate> candidates; }   // best first
class NoMatch extends MatchOutcome {}
MatchOutcome matchChange(Clause clause, ChatMessage message, List<Deadline> deadlines, {required int Function(Deadline) messagesSince});
```

Starting weights, kept together as named constants for tuning:

| Evidence | Points |
|---|---|
| Same subject | 4 |
| Same number | 4 |
| Same task kind / different kind named | 2 / -3 |
| Old date named and equal | 5 |
| Only candidate not ruled out | 1 |
| Mentioned in the last 10 messages and 6 hours | 1 |
| Same sender as founding message | 1 |
| Up to two days past due | -3, and always Ask |
| Different subject or number named, cancelled, or more than two days past due | ruled out |

A winner needs a lead of 3 over the next candidate, and at least 4 points to move earlier or cancel, 5 to move later. An `unknownSubject` always gives Ask. Candidates below 1 point are dropped, except those past due by up to two days whose subject or number matches. Nothing left gives NoMatch.

- [ ] **Step 1: Write failing tests:**
  - `DBMS moved to Friday, one DBMS deadline`: Winner
  - `DBMS moved to Friday, DBMS assignment and DBMS record open`: Ask with both
  - `DBMS assignment moved, assignment and record open`: Winner is the assignment
  - `DBMS assignment moved, A1 and A2 open, A2 just discussed by same sender`: Ask
  - `moved to Friday with no topic, one deadline open`: Ask
  - `Wednesday one is now Friday, one of three due Wednesday`: Winner
  - `different subject named`: NoMatch
  - `unknown subject DSA`: Ask
  - `deadline passed yesterday`: Ask; `passed three days ago`: NoMatch
  - `ticked deadline still matches`: Winner
  - `winner carries readable reasons`: contains `'same subject: DBMS'`
- [ ] **Step 2:** Run `dart test test/matcher_test.dart`. Expected: FAIL.
- [ ] **Step 3:** Implement. **Step 4:** Run again. Expected: PASS.
- [ ] **Step 5:** Commit `feat: match changes to deadlines`.

### Task 7: Replay

**Files:** Create `lib/src/replay.dart`; add to `model.dart`. Test: `test/replay_test.dart`

**Interfaces, produces:**

```dart
enum QuestionKind { whichDeadline, whichDate, newOrChange, conflict, lateExtension, unknownSubject, ownDateChanged }
class Question { String id; QuestionKind kind; String messageId; List<String> deadlineIds; DueDate? proposed; DueDate? alternative; String? subjectWord; }
class ReplayResult { List<Deadline> deadlines; List<Question> questions; }
ReplayResult replay({required List<ChatMessage> messages, required List<StudentEdit> edits, required List<Subject> subjects, required Lexicon lexicon});
```

`StudentEdit` is a sealed class in `model.dart` with no subtypes used until Task 8. Deadline id is `<founding message id>#<clause index>`; question id is `<message id>#<clause index>?`. Groups are replayed separately.

For each clause in time order:

1. question, hearsay: skip.
2. confirmation: add a history entry to a Winner; change nothing else.
3. newDeadline: find a non-past open deadline with the same subject, kind and number.
   - Same date: confirmation. Different date: change.
   - No number on the new message and exactly one fit: apply if the date is earlier. If later, ask `newOrChange`, keeping the old deadline and reminders.
   - Two or more fit: ask `whichDeadline`.
   - None, or the fit is past due: create a deadline. An alternative date sets `checkDate` and asks `whichDate`.
4. change, cancellation, postponedNoDate: call `matchChange`. Winner applies. Ask makes a question of the fitting kind. NoMatch with a date asks `newOrChange`; without a date it is ignored.
5. A change that disagrees with another sender's change to the same deadline within 6 hours restores the date from before both and asks `conflict`.

A question that proposes a date adds that date to `reminderDates` of each named deadline. `reminderDates` always holds `due`, sorted, without repeats. `revision` counts every change message seen for the deadline plus every student edit on it, so it only rises. A deleted founding or change message sets `sourceDeleted` and still counts.

- [ ] **Step 1: Write failing tests** (one scenario each, asserting due date, reminder dates, history and questions):
  - `change moves the date and keeps history`: Wed to Fri, history from 6 Jan to 8 Jan, sender Priya
  - `question and hearsay leave everything as it was`
  - `ambiguous change keeps both dates and asks`
  - `possible earlier date is added to reminders`
  - `ambiguous new Friday uses the earlier date with checkDate`
  - `repeat announcement does not duplicate`
  - `numberless later announcement asks newOrChange`
  - `weekly announcement after the due date is a new deadline`
  - `extended by 2 days counts from the current date`
  - `postponed without date keeps reminders and sets the flag`
  - `conflicting changes restore the old date and ask`
  - `cancelled deadline stays in the list as cancelled`
  - `late extension asks`
  - `gap filled later gives the same result as full history`: replay of merged pieces equals replay of the whole
  - `two groups never affect each other`
- [ ] **Step 2:** Run `dart test test/replay_test.dart`. Expected: FAIL.
- [ ] **Step 3:** Implement. **Step 4:** Run again. Expected: PASS.
- [ ] **Step 5:** Commit `feat: replay messages into deadlines`.

### Task 8: The student's edits

**Files:** Modify `lib/src/model.dart`, `lib/src/replay.dart`. Test: `test/edits_test.dart`

**Interfaces, produces** (each has `DateTime madeAt`):

```dart
class Tick extends StudentEdit { String deadlineId; bool ticked; }
class SetDate extends StudentEdit { String deadlineId; DueDate due; }
class Dismiss extends StudentEdit { String deadlineId; }                       // "not a deadline"
class UndoChange extends StudentEdit { String deadlineId; String messageId; }
class AnswerDeadline extends StudentEdit { String questionId; String? deadlineId; bool isNew; } // null and not new: ignore message
class AnswerDate extends StudentEdit { String questionId; DueDate due; }
class AddByHand extends StudentEdit { String id; String groupId; String title; DueDate due; }
```

An edit belongs to a deadline if its id matches or its message part is in the deadline's `messageIds`. Answers and undos take effect at the message's place in the replay; ticks, dates and dismissals at `madeAt`. A change arriving after a `SetDate` keeps the student's date, adds the proposed date to `reminderDates` and asks `ownDateChanged`.

- [ ] **Step 1: Write failing tests:**
  - `undo restores the old date and survives re-import`
  - `newer message can change the date after undo`
  - `revision is higher after undo than before it`
  - `tick survives re-import and a date change`
  - `own date stays when a newer message differs, and asks`
  - `dismissed deadline does not return on re-import`
  - `answer picks the deadline and removes the question`; `answer as new creates one`; `answer ignore changes nothing`
  - `edits stay attached when an older founding message is imported later`
  - `hand-added deadline appears and can be changed by a message`
  - `edit for an unknown deadline is ignored without error`
- [ ] **Step 2:** Run `dart test test/edits_test.dart`. Expected: FAIL.
- [ ] **Step 3:** Implement. **Step 4:** Run `dart test`. Expected: all PASS.
- [ ] **Step 5:** Commit `feat: apply student edits and undo`.

### Task 9: Calendar file

**Files:** Create `lib/src/ics_writer.dart`. Test: `test/ics_writer_test.dart`

**Interfaces, produces:** `String writeIcs(List<Deadline> deadlines, {required DateTime generatedAt})`

- [ ] **Step 1: Write failing tests:** only open, unticked deadlines are written; UID is `<deadline id>@deadline-radar`; SEQUENCE equals `revision`; no time gives `DTSTART;VALUE=DATE:20270108` and `DTEND;VALUE=DATE:20270109`; 5 pm gives `DTSTART:20270108T170000` with no DTEND; `DTSTAMP` is UTC; commas, semicolons, backslashes and new lines are escaped; lines end in CRLF and fold at 75 bytes without splitting a character; no source message text appears.
- [ ] **Step 2:** Run `dart test test/ics_writer_test.dart`. Expected: FAIL.
- [ ] **Step 3:** Implement. **Step 4:** Run again. Expected: PASS.
- [ ] **Step 5:** Commit `feat: write calendar file`.

### Task 10: Measuring on real messages

**Files:** Create `bin/evaluate.dart`, `lib/src/evaluation.dart`, `README.md`. Test: `test/evaluation_test.dart`

**Interfaces, produces:**

```dart
class Expected { Topic topic; DueDate due; }
class Score { int correct, missed, falseDeadlines, wrongDates, wrongLaterDates, questions; }
Score evaluate(ReplayResult result, List<Expected> expected);  // pairs by equal subject, kind and number
```

Command: `dart run bin/evaluate.dart <export.txt> <labels.json>`. Labels: `{"subjects":[{"name":"DBMS","aliases":[]}],"deadlines":[{"subject":"DBMS","kind":"assignment","number":2,"due":"2027-01-08"}]}`. It prints each count on its own line and exits 1 if `wrongLaterDates` is above zero. A deadline with an open question counts as a question, not as wrong.

- [ ] **Step 1: Write failing tests** for `evaluate`: one case per count, plus a perfect result.
- [ ] **Step 2:** Run `dart test test/evaluation_test.dart`. Expected: FAIL.
- [ ] **Step 3:** Implement, and describe the label format and the tuning/held-back split in `README.md`.
- [ ] **Step 4:** Run `dart test` and `dart analyze`. Expected: all pass, "No issues found!".
- [ ] **Step 5:** Commit `feat: measure accuracy on labelled chats`.
- [ ] **Step 6 (needs the user's messages):** Label them, have the user confirm the labels, split them, tune only on the tuning part, then report the held-back counts. Until this is done, say plainly that accuracy on real chats is unknown.
