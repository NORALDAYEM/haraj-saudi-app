import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:haraj_admin/plate_view.dart';

void main() {
  test('حروف اللوحة وأرقامها بأي ترتيب، وفئتها من نوع المركبة', () {
    expect(splitPlate('١٢٣٤ أ ب ح', 'SA').digits, '1234');
    expect(splitPlate('ABJ 1234', 'SA').letters, 'أبح');
    expect([plateClassOf('motorcycle'), plateClassOf('dyna'), plateClassOf('sedan')], [PlateClass.bike, PlateClass.truck, PlateClass.car]);
    expect([plateCountryOfPhone('+971501234567'), plateCountryOfPhone('0501234567')], ['AE', 'SA']);
  });

  testWidgets('اللوحة تُرسم لكل دولة ونوع بلا قص', (t) async {
    for (final iso in plateCountries.keys) {
      for (final kind in ['sedan', 'motorcycle', 'dyna']) {
        await t.pumpWidget(MaterialApp(home: Scaffold(body: Center(child: PlateView.known(plate: 'أ ب ح 1234', iso: iso, kind: kind)))));
        expect(t.takeException(), isNull, reason: '$iso $kind');
      }
    }
  });
}
