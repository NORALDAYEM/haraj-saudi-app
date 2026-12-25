import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:haraj_saudi_app/core/ad_board.dart';
import 'package:haraj_saudi_app/core/remote_control.dart';
import 'package:haraj_saudi_app/features/ad_board_view.dart';
import 'package:haraj_saudi_app/main.dart';

import 'user_harness.dart';

Map<String, dynamic> board(Map<String, dynamic> x) => {
      'id': 'b1', 'place': 'home', 'height': 120, 'width': 100, 'seconds': 3, //
      'slides': [
        {'type': 'text', 'title': 'العرض الأول', 'target': 'none'},
        {'type': 'text', 'title': 'العرض الثاني', 'target': 'none'},
      ],
      ...x,
    };

void main() {
  setUp(mockPlugins);

  testWidgets('اللوحة تتقلب وحدها وبكل الأشكال والحركات، وتُغلق', (t) async {
    for (final motion in ['slide', 'fade', 'zoom', 'flip', 'up', 'none']) {
      for (final shape in ['card', 'wide', 'pill', 'arch', 'leaf', 'ticket']) {
        final st = HarajState()..control = RemoteControl.fromJson({'boards': [board({'motion': motion, 'shape': shape, 'close': true, 'border': 2})]});
        await t.pumpWidget(MaterialApp(
          home: Directionality(
            textDirection: TextDirection.rtl,
            child: Scaffold(body: ListenableBuilder(listenable: st, builder: (_, __) => ListView(children: [for (final b in boardsIn(st, 'home')) AdBoardView(key: UniqueKey(), st: st, board: b)]))),
          ),
        ));
        expect(find.text('العرض الأول'), findsOneWidget);
        await t.pump(const Duration(milliseconds: 3050));
        await t.pump(const Duration(milliseconds: 700));
        await t.pump(const Duration(milliseconds: 50));
        expect(find.text('العرض الثاني'), findsOneWidget, reason: '$motion $shape');
        expect(t.takeException(), isNull);
        await t.tap(find.byTooltip('إغلاق الإعلان'));
        await t.pump();
        expect(find.byType(AdBoardView), findsNothing);
        await t.pumpWidget(const SizedBox());
        st.dispose();
      }
    }
  });

  test('الموعد والقسم والمكان تحكم ظهور اللوحة', () {
    bool shown(Map<String, dynamic> x, String place, [String? section]) => AdBoard.listFrom([board(x)]).single.showsIn(place, section);
    expect(shown({}, 'home', 'any'), isTrue);
    expect(shown({}, 'list'), isFalse);
    expect(shown({'to': '2020-01-01T00:00:00Z'}, 'home'), isFalse);
    expect(shown({'from': '2090-01-01T00:00:00Z'}, 'home'), isFalse);
    expect(shown({'sections': ['food']}, 'home', 'market'), isFalse);
    expect(shown({'sections': ['food']}, 'home', 'food'), isTrue);
    expect(AdBoard.listFrom([board({'slides': [{'type': 'image', 'url': 'http://x'}]})]), isEmpty);
  });

  test('تبديل الدول: الخادم يحدد المسموح، وما سُحب يعود', () {
    final st = HarajState();
    st.viewCountry = 'EG';
    st.applyRemoteConfig({'viewing': {'choices': ['SA', 'EG'], 'view': 'EG'}});
    expect([st.countryChoices.length, st.shownCountry, st.viewingAway], [2, 'EG', true]);
    st.applyRemoteConfig({'viewing': {'choices': <String>[], 'view': 'ALL'}});
    expect([st.viewCountry, st.viewingAway], ['', false]);
    st.dispose();
  });
}
