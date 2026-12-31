import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kafamdakiler/ui/core/widgets.dart';

void main() {
  testWidgets('inside a tab shell the button leaves while the keyboard is open and comes back', (tester) async {
    addTearDown(tester.view.reset);
    await tester.pumpWidget(const MaterialApp(
      home: Scaffold(body: Scaffold(floatingActionButton: KlavyedeGizlenen(child: Text('yeni')))),
    ));
    expect(find.text('yeni'), findsOneWidget);

    tester.view.viewInsets = const FakeViewPadding(bottom: 600);
    await tester.pumpAndSettle();
    expect(find.text('yeni'), findsNothing);

    tester.view.viewInsets = FakeViewPadding.zero;
    await tester.pumpAndSettle();
    expect(find.text('yeni'), findsOneWidget);
  });
}
