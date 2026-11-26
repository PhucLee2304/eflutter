import 'package:eflutter/presentation/ai/ask_ai_selectable_text.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets(
    'selection offers Ask AI on learning text, while title is plain text',
    (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
          body: AskAiBrowserMenuScope(
            child: Column(
              children: [
                Text('Unit title'),
                AskAiSelectableText(
                  'She ran into an old friend.',
                  source: 'grammar',
                ),
              ],
            ),
            ),
          ),
        ),
      );

      await tester.longPress(find.text('She ran into an old friend.'));
      await tester.pumpAndSettle();

      expect(find.text('Ask AI'), findsOneWidget);
      expect(find.byType(SelectableText), findsOneWidget);
      expect(find.text('Unit title'), findsOneWidget);
    },
  );

  testWidgets('rich grammar text keeps formatting and offers Ask AI', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: AskAiSelectableText.rich(
            TextSpan(
              children: [
                TextSpan(text: 'She '),
                TextSpan(
                  text: 'ran into',
                  style: TextStyle(fontWeight: FontWeight.bold),
                ),
                TextSpan(text: ' an old friend.'),
              ],
            ),
            source: 'grammar',
          ),
        ),
      ),
    );

    await tester.longPress(find.byType(SelectableText));
    await tester.pumpAndSettle();
    expect(find.text('Ask AI'), findsOneWidget);
  });

  testWidgets('normal tap still invokes the original content action', (
    tester,
  ) async {
    var taps = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: AskAiSelectableText(
            'look up',
            source: 'dictionary',
            onTap: () => taps++,
          ),
        ),
      ),
    );
    await tester.tap(find.text('look up'));
    expect(taps, 1);
  });

  testWidgets('word chip tap is handled once with a nested InkWell', (
    tester,
  ) async {
    var taps = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: InkWell(
            onTap: () => taps++,
            child: AskAiSelectableText(
              'look up',
              source: 'dictionary',
              onTap: () => taps++,
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('look up'));
    expect(taps, 1);
  });
}
