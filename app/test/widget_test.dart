import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jaaaga/main.dart';

void main() {
  testWidgets('Explore shows sample centres and opens a centre', (tester) async {
    await tester.binding.setSurfaceSize(const Size(400, 900));
    await tester.pumpWidget(const ProviderScope(child: JaaagaApp()));
    await tester.pumpAndSettle();

    expect(find.text('Find your space'), findsWidgets);
    expect(find.text('JAAAGA Centre 1'), findsOneWidget);

    await tester.tap(find.text('JAAAGA Centre 1'));
    await tester.pumpAndSettle();
    expect(find.text('Spaces'), findsOneWidget);
    expect(find.text('Book a free tour'), findsOneWidget);
  });

  testWidgets('Requests: a member can raise a new request', (tester) async {
    await tester.binding.setSurfaceSize(const Size(400, 900));
    await tester.pumpWidget(const ProviderScope(child: JaaagaApp()));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Requests'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('New request'));
    await tester.pumpAndSettle();
    await tester.enterText(find.widgetWithText(TextField, 'Short title'), 'Projector not working');
    await tester.tap(find.text('Send request'));
    await tester.pumpAndSettle();

    expect(find.text('Projector not working'), findsOneWidget);
  });
}
