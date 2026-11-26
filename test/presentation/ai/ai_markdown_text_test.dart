import 'package:eflutter/presentation/ai/ai_markdown_text.dart';
import 'package:flutter/material.dart';
import 'package:flutter_markdown_plus/flutter_markdown_plus.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('AI answer renders Markdown and remains selectable', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: AiMarkdownText('**Key point**\n\n- First step\n- Second step'),
        ),
      ),
    );

    final markdown = tester.widget<MarkdownBody>(find.byType(MarkdownBody));
    expect(markdown.selectable, isTrue);
    expect(find.textContaining('Key point', findRichText: true), findsWidgets);
    expect(find.textContaining('First step', findRichText: true), findsWidgets);
    expect(find.textContaining('**Key point**', findRichText: true), findsNothing);
  });
}
