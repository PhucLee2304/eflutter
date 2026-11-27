import 'package:eflutter/presentation/topics/widgets/transcript_ask_ai_row.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('primary tap seeks, secondary tap asks about the row', (
    tester,
  ) async {
    var seeks = 0;
    var asks = 0;
    final rowKey = GlobalKey();
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: TranscriptAskAiRow(
            rowKey: rowKey,
            content: 'Wait, what happened?',
            onTap: () => seeks++,
            onAskAi: () => asks++,
            child: const SizedBox(
              height: 80,
              width: 300,
              child: Text('Wait, what happened?'),
            ),
          ),
        ),
      ),
    );

    expect(rowKey.currentContext?.widget, isA<InkWell>());

    await tester.tap(find.text('Wait, what happened?'));
    expect(seeks, 1);
    expect(asks, 0);

    final gesture = await tester.createGesture(
      kind: PointerDeviceKind.mouse,
      buttons: kSecondaryMouseButton,
    );
    await gesture.down(tester.getCenter(find.byType(TranscriptAskAiRow)));
    await gesture.up();
    await tester.pumpAndSettle();
    expect(seeks, 1);
    expect(find.text('Ask AI'), findsOneWidget);

    await tester.tap(find.text('Ask AI'));
    await tester.pumpAndSettle();
    expect(asks, 1);
    expect(seeks, 1);

    await tester.longPress(find.text('Wait, what happened?'));
    await tester.pumpAndSettle();
    expect(find.text('Ask AI'), findsOneWidget);
  });
}
