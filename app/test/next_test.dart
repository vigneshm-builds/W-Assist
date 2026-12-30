import 'dart:convert';

import 'package:deadline_radar/core/home_list.dart';
import 'package:flutter/widgets.dart' show AppLifecycleState;
import 'package:flutter_test/flutter_test.dart';

import 'fakes.dart';
import 'helpers.dart';
import 'screen_helpers.dart';

void main() {
  setUpAll(loadFonts);

  test('the widget follows the list', () async {
    final rig = await Rig.start(at(5, 10));
    addTearDown(() => rig.store.close());
    final radar = rig.radar;
    List<String> titles() => [
      for (final n in jsonDecode(rig.phone.next!) as List)
        '${(n as Map)['title']} ${n['day']} ${n['minute']} ${n['isSure']}',
    ];
    await radar.service.update(
      'cse',
      imported: [
        say('OS quiz on 12 Jan at 10 am', at(4)),
        say('dbms assignment 2 due 8 Jan', at(4, 9, 1)),
        say('Maths record due 3 Jan', at(2)),
      ],
    );
    await rig.load();
    expect(titles(), [
      'DBMS assignment 2 2027-01-08 null true',
      'OS quiz 2027-01-12 600 true',
    ]);
    rig.phone.hear('OS quiz preponed to 7 Jan', at(5, 9));
    await rig.refresh();
    expect(titles().first, startsWith('OS quiz 2027-01-07'));
    final quiz = radar.deadlines.firstWhere((d) => d.title == 'OS quiz');
    await radar.tick(quiz, true);
    expect(titles(), hasLength(1));
    await radar.takeBack('cse');
    expect(titles(), hasLength(2));
    await radar.deleteAll();
    expect(titles(), isEmpty);
  });

  test('it gets no more than it can use', () async {
    final rig = await Rig.start(at(5, 10));
    addTearDown(() => rig.store.close());
    await rig.load();
    for (var i = 6; i < 26; i++) {
      await rig.radar.add('own', 'Task $i', jan(i));
    }
    final json = nextJson(rig.radar.deadlines, rig.now);
    expect(jsonDecode(json) as List, hasLength(12));
  });

  testWidgets('a tap in the widget opens the deadline', (tester) async {
    final phone = FakePhone();
    final radar = await openApp(tester, [
      ('DBMS quiz on 8 Jan', at(4, 9), 'Priya'),
    ], phone: phone);
    phone.tapped = radar.deadlines.single.id;
    tester.binding
      ..handleAppLifecycleStateChanged(AppLifecycleState.inactive)
      ..handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await settle(tester);
    expect(find.text('What the group said'), findsOneWidget);
    expect(phone.tapped, isNull);
  });
}
