import 'package:deadline_radar/core/share.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'fakes.dart';
import 'helpers.dart';
import 'screen_helpers.dart';

void main() {
  setUpAll(loadFonts);

  test('the app reads its own message as the same list', () async {
    final rig = await Rig.start(at(5, 10));
    addTearDown(() => rig.store.close());
    final radar = rig.radar;
    await radar.service.update(
      'cse',
      imported: [
        say('DBMS assignment 2 due 8 Jan', at(4)),
        say('OS quiz on 7 Jan at 10 am', at(4, 9, 1)),
        say('Maths record submit by 12 Jan', at(4, 9, 2)),
        say('Mini project review on 20 Jan', at(4, 9, 3)),
        say('Physics seminar on 9 Jan', at(4, 9, 4)),
        say('CN lab exam on 3 Jan', at(2)),
        say('DBMS quiz on 11 Jan', at(4, 9, 5)),
        say('DBMS quiz on 13 Jan', at(4, 9, 6)),
        say('Physics seminar postponed', at(4, 9, 7)),
      ],
    );
    await rig.load();
    await radar.add('cse', 'My own reading', jan(9));
    await radar.add('own', 'Buy a coat', jan(9));

    final text = shareText(toShare(radar.deadlines, 'cse', rig.now), rig.now);
    expect(
      text,
      '*What is due*\n\n'
      'Thu 7 Jan, 10 am: OS quiz\n'
      'Fri 8 Jan: DBMS assignment 2\n'
      'Mon 11 Jan: DBMS quiz (date not certain)\n'
      'Tue 12 Jan: Maths record\n'
      'Wed 20 Jan: Project',
    );
    final before = radar.deadlines;
    rig.phone.hear(text, at(5, 9), by: 'Arun');
    await rig.refresh();
    expect(
      [for (final d in radar.deadlines) (d.title, d.due, d.status)],
      [for (final d in before) (d.title, d.due, d.status)],
    );
  });

  testWidgets('checked, changed and sent', (tester) async {
    final phone = FakePhone();
    await openApp(tester, [
      ('DBMS quiz on 8 Jan', at(4, 9), 'Priya'),
      ('OS record due 9 Jan', at(4, 10), 'Arun'),
    ], phone: phone);
    await openTab(tester, 'Week');
    await tester.tap(find.byTooltip('Share with class'));
    await settle(tester);
    await shoot(tester, 'share-1');
    await tester.enterText(find.byType(TextField), 'DBMS quiz on Friday');
    await tapText(tester, 'Choose where to send it');
    expect(phone.sent, ['DBMS quiz on Friday']);
  });

  testWidgets('nothing to share, no button', (tester) async {
    final radar = await openApp(tester, [
      ('DBMS quiz on 2 Jan', at(1, 9), 'Priya'),
    ]);
    expect(radar.deadlines, isNotEmpty);
    expect(find.byTooltip('Share with class'), findsNothing);
  });
}
