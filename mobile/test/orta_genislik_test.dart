import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kafamdakiler/ui/core/widgets.dart';

void main() {
  // The left edge of a row's title, with a 52 dp camera cut-out on the left.
  Future<double> baslikSolu(WidgetTester tester, double genislik) async {
    tester.view.physicalSize = Size(genislik, 600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(
      home: Builder(
        builder: (context) => MediaQuery(
          data: MediaQuery.of(context).copyWith(padding: const EdgeInsets.only(left: 52)),
          child: const Material(child: OrtaGenislik(child: ListTile(title: Text('Arşiv')))),
        ),
      ),
    ));
    return tester.getTopLeft(find.text('Arşiv')).dx;
  }

  testWidgets('on a wide screen the empty side clears the cut-out, the row is not pushed in again', (tester) async {
    expect(await baslikSolu(tester, 1280), (1280 - 640) / 2 + 16);
  });

  testWidgets('without an empty side the row still keeps clear of the cut-out', (tester) async {
    expect(await baslikSolu(tester, 600), 52);
  });

  testWidgets('a side narrower than the cut-out leaves the rest of it', (tester) async {
    expect(await baslikSolu(tester, 700), 30 + 22);
  });
}
