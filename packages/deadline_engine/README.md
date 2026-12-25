# deadline_engine

A pure Dart package that turns class WhatsApp messages, in English and
Tanglish, into an explained list of deadlines, including changes, questions and
a calendar file. It has no Flutter and no network code.

## Running the tests

From `packages/deadline_engine`:

```
dart pub get
dart test
dart analyze
```

## How right is it?

**Accuracy on real chats has not been measured yet.** Passing tests show that
the code does what its examples say, not how often it is right about a real
class group.

## Measuring

`evaluate` in `lib/src/evaluation.dart` compares the engine's answer with
labels made by hand. This command runs it on a chat export:

```
dart run bin/evaluate.dart <export.txt|export.zip> <labels.json>
```

It reads the export, replays it with the subjects of the label file and no
student edits, and prints only counts, never a message or a sender:

```
correct: 12
missed: 1
false deadlines: 0
wrong dates: 1
wrong dates that are later: 0
questions: 2
```

(These numbers are made up to show the layout.)

| Option | When to use it |
| --- | --- |
| `--day-first` | The export writes 04/01 for 4 January. |
| `--month-first` | The export writes 04/01 for April 1. |

Without an option the order is read from the dates in the file. When they do
not settle it, the command stops and asks for one of the two. An option that
the dates in the file contradict stops it too.

| Exit code | Meaning |
| --- | --- |
| 0 | Counted, and no date is later than its label. |
| 1 | Counted, and at least one date is later than its label. |
| 2 | Nothing counted: wrong usage, a file that cannot be read, an export without chat messages, or a day order that is unclear or contradicted. |

### Label format

```json
{
  "subjects": [{"name": "DBMS", "aliases": []}],
  "deadlines": [
    {"subject": "DBMS", "kind": "assignment", "number": 2, "due": "2027-01-08"},
    {"kind": "fee", "due": "2027-01-09", "time": "17:00"}
  ]
}
```

| Field | Value |
| --- | --- |
| `subjects` | Required. Each has a `name` and a list of `aliases` used in chat. |
| `deadlines` | Required. The deadlines that should still be open. |
| `kind` | Optional: `assignment`, `record`, `quiz`, `exam`, `project`, `fee`, `form` or `other`. Leave it out when the chat names none ("DBMS submit by Friday"). |
| `due` | Required: `yyyy-mm-dd`. |
| `time` | Optional: `hh:mm`, 24-hour. Without it any time on that day is accepted. |
| `subject` | Optional: a `name` or alias listed in `subjects`, ignoring case. An alias means its subject. |
| `number` | Optional: as in "assignment 2". |

Any other key, at the top or in an entry, is an error, so a mistyped key cannot
be skipped silently.

### What is counted

Only open deadlines are scored. A deadline is paired with a label of the same
subject (ignoring case), kind and number. A missing subject, kind or number
matches only a missing one. Each deadline and label pairs once, in this order:

1. A label with a time and a deadline at exactly that date and time.
2. Any other match: the same day, and the same time if the label has one.
3. The closest day, then the closest time if the label has one.
4. Among equally close pairs, a deadline without a question first, then a pair
   where the deadline is late, so that a tie cannot hide lateness.

The order of deadlines and labels in the input makes no difference.

| Count | Meaning |
| --- | --- |
| correct | Paired, with the labelled date (and time, if labelled). |
| missed | A label with no deadline. |
| false deadlines | A deadline with no label. |
| wrong dates | Paired, but another day or time. |
| wrong dates that are later | The part of wrong dates on a later day, or at a later time on the right day. A missing time is not later. The target is zero. |
| questions | Deadlines with an open question, which count nowhere else, plus questions naming no open deadline. |

### Method

1. Export a real class chat and label its deadlines.
2. Have the student confirm the labels.
3. Split the labelled messages into a tuning part and a held-back part.
4. Tune the engine on the tuning part only.
5. Report the counts from the held-back part only.

Keep chats and their label files in `real_chats/`. Git ignores it, because they
hold other people's messages.
