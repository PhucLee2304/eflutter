import 'package:eflutter/presentation/ai/ask_ai_selectable_text.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('Ask AI menu works inside the existing review SelectionArea', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: SelectionArea(
            child: Column(
              children: [
                SelectionContainer.disabled(child: Text('Section title')),
                AskAiSelectableText(
                  'She ran into an old friend.',
                  source: 'selfStudyReview',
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
  });

  testWidgets('section title does not offer Ask AI', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: SelectionArea(
            child: Column(
              children: [
                SelectionContainer.disabled(child: Text('Section title')),
                AskAiSelectableText(
                  'She ran into a friend.',
                  source: 'selfStudyReview',
                ),
              ],
            ),
          ),
        ),
      ),
    );

    await tester.longPress(find.text('Section title'));
    await tester.pumpAndSettle();
    expect(find.text('Ask AI'), findsNothing);
  });
}
