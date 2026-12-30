import 'package:deadline_radar/core/changes.dart';
import 'package:deadline_radar/core/radar.dart';
import 'package:flutter/widgets.dart' show AppLifecycleState;
import 'package:flutter_test/flutter_test.dart';

import 'fakes.dart';
import 'helpers.dart';
import 'screen_helpers.dart';

void main() {
  setUpAll(loadFonts);

  List<String> told(Radar radar) => [
    for (final c in radar.missed) '${c.kind.name} ${c.title}',
  ];

  Future<Rig> left() async {
    final rig = await Rig.start(at(5, 10));
    await rig.radar.service.update(
      'cse',
      imported: [
        say('DBMS quiz on 12 Jan', at(4)),
        say('OS record due 13 Jan', at(4, 9, 1)),
      ],
    );
    await rig.load();
    expect(rig.radar.missed, isEmpty, reason: 'never looked before');
    await rig.radar.leave();
    return rig;
  }

  test('what others said while away, also after a restart', () async {
    final rig = await left();
    addTearDown(() => rig.store.close());
    rig.phone.hear('DBMS quiz preponed to 8 Jan', at(5, 11));
    rig.phone.hear('Maths assignment due 15 Jan', at(5, 12));
    rig.now = at(5, 18);
    await rig.refresh();
    final expected = ['earlier DBMS quiz', 'added Maths assignment'];
    expect(told(rig.radar), expected);
    expect(rig.radar.lookedAt, at(5, 10));

    // Kept until it is put away, however often the app is left.
    await rig.radar.leave();
    rig.open();
    await rig.load();
    expect(told(rig.radar), expected);
    await rig.radar.seeAll();
    expect(rig.radar.missed, isEmpty);
    rig.phone.hear('OS record cancelled', at(5, 19));
    await rig.refresh();
    expect(told(rig.radar), ['cancelled OS record']);
  });

  test('what the student does is no news', () async {
    final rig = await left();
    addTearDown(() => rig.store.close());
    final radar = rig.radar;
    rig.phone.hear('Maths assignment due 15 Jan', at(5, 12));
    await rig.refresh();
    Never none() => throw StateError('gone');
    get(String title) =>
        radar.deadlines.firstWhere((d) => d.title == title, orElse: none);
    await radar.setDate(get('DBMS quiz'), jan(9));
    await radar.dismiss(get('OS record'));
    await radar.add('own', 'Buy a coat', jan(10));
    expect(told(radar), ['added Maths assignment']);
    await radar.takeBack('cse');
    expect(told(radar), ['added Maths assignment']);
    await radar.tick(get('Maths assignment'), true);
    expect(told(radar), isEmpty);
  });

  test(
    'what is over is left out, and all of it when data is deleted',
    () async {
      final rig = await left();
      addTearDown(() => rig.store.close());
      rig.phone.hear('Physics test on 6 Jan', at(5, 12));
      await rig.refresh();
      expect(rig.radar.missed.single.kind, ChangeKind.added);
      rig.now = at(7, 9);
      expect(rig.radar.missed, isEmpty);
      await rig.radar.deleteAll();
      expect(rig.radar.lookedAt, isNull);
    },
  );

  testWidgets('shown on the home screen until put away', (tester) async {
    final phone = FakePhone();
    final radar = await openApp(tester, [
      ('DBMS quiz on 12 Jan', at(4, 9), 'Priya'),
      ('OS record due 13 Jan', at(4, 10), 'Arun'),
    ], phone: phone);
    expect(find.textContaining('What you missed'), findsNothing);
    await radar.leave();
    phone.hear('DBMS quiz preponed to 8 Jan', at(5, 9));
    phone.hear('OS record cancelled', at(5, 9, 1));
    tester.binding
      ..handleAppLifecycleStateChanged(AppLifecycleState.inactive)
      ..handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await settle(tester);
    expect(find.text('What you missed (2)'), findsOneWidget);
    await shoot(tester, 'missed-1');
    await tapText(tester, 'Got it');
    expect(find.textContaining('What you missed'), findsNothing);
  });
}
