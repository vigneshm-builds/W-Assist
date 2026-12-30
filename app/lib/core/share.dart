/// The deadlines of a group as one message for that group.
library;

import 'package:deadline_engine/deadline_engine.dart';

import 'home_list.dart';
import 'wording.dart';

/// What the messages of [groupId] say is due. Not what the student added alone,
/// nor what waits for a new date.
List<Deadline> toShare(List<Deadline> all, String groupId, DateTime now) => [
  for (final d in all)
    if (d.groupId == groupId &&
        d.messageIds.isNotEmpty &&
        d.status == DeadlineStatus.open &&
        !d.flags.contains(DeadlineFlag.postponedNoDate) &&
        !isPast(d.due, now))
      d,
]..sort((a, b) => a.due.compareTo(b.due));

/// One line for each, with the date first and never as "tomorrow": the message
/// is read on other days too. The app reads it back as the same deadlines, on
/// this phone and on a classmate's.
String shareText(List<Deadline> deadlines, DateTime now) => [
  '*What is due*',
  '',
  for (final d in deadlines)
    '${dueInWords(d.due, now)}: ${titleInWords(d.title)}'
        '${isSure(d) ? '' : ' (date not certain)'}',
].join('\n');
