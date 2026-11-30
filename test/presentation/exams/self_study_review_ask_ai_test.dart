import 'package:eflutter/core/base/remote_data_base.dart';
import 'package:eflutter/core/di/injection.dart';
import 'package:eflutter/core/loading/loading_service.dart';
import 'package:eflutter/data/models/exam_attempt.dart';
import 'package:eflutter/presentation/ai/ask_ai_selectable_text.dart';
import 'package:eflutter/presentation/classrooms/assignment_review_view.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

class _ReviewRemote extends Fake implements RemoteDataBase {
  _ReviewRemote(this.attempt);

  final ExamAttempt attempt;

  @override
  Future<ExamAttempt> getAttemptHistory(int attemptId) async => attempt;
}

ExamAttempt _attempt({required String mode, required String status}) =>
    ExamAttempt.fromJson({
      'id': 1,
      'examId': 1,
      'mode': mode,
      'status': status,
      'questions': [
        {
          'id': 1,
          'code': 'READING',
          'title': 'Reading section',
          'order': 1,
          'groups': [],
          'questions': [
            {
              'id': 11,
              'content': 'She ran into an old friend.',
              'order': 1,
              'explanation': 'Ran into means met by chance.',
              'correctOptionId': 21,
              'selectedOptionId': 21,
              'isCorrect': true,
              'options': [
                {'id': 21, 'key': 'A', 'content': 'ran into', 'order': 1},
              ],
            },
          ],
        },
      ],
    });

void main() {
  setUp(() => getIt.registerSingleton(LoadingService()));

  tearDown(() async {
    if (getIt.isRegistered<RemoteDataBase>()) {
      await getIt.unregister<RemoteDataBase>();
    }
    await getIt.unregister<LoadingService>(
      disposingFunction: (service) => service.dispose(),
    );
  });

  Future<void> showReview(
    WidgetTester tester, {
    required ExamAttempt attempt,
    required bool enableAskAi,
  }) async {
    getIt.registerSingleton<RemoteDataBase>(_ReviewRemote(attempt));
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: AssignmentReviewView(
              attemptId: 1,
              onBack: () {},
              enableAskAi: enableAskAi,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('submitted self-study review enables Ask AI on question text', (
    tester,
  ) async {
    await showReview(
      tester,
      attempt: _attempt(mode: 'PRACTICE', status: 'SUBMITTED'),
      enableAskAi: true,
    );

    expect(
      find.byWidgetPredicate(
        (widget) =>
            widget is AskAiSelectableText &&
            widget.text == 'She ran into an old friend.',
      ),
      findsOneWidget,
    );
    expect(find.byType(AskAiSelectableText), findsNWidgets(3));
    final option = tester.widget<AskAiSelectableText>(
      find.byWidgetPredicate(
        (widget) => widget is AskAiSelectableText && widget.text == 'ran into',
      ),
    );
    expect(
      option.contextText,
      contains('Question: She ran into an old friend.'),
    );
  });

  testWidgets(
    'wide self-study review keeps its SelectionArea and Ask AI menu',
    (tester) async {
      tester.view.physicalSize = const Size(1200, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await showReview(
        tester,
        attempt: _attempt(mode: 'PRACTICE', status: 'SUBMITTED'),
        enableAskAi: true,
      );

      expect(find.byType(SelectionArea), findsOneWidget);
      final question = find.text('She ran into an old friend.');
      await tester.ensureVisible(question);
      await tester.longPressAt(
        tester.getTopLeft(question) + const Offset(30, 10),
      );
      await tester.pumpAndSettle();
      expect(find.text('Ask AI'), findsOneWidget);
    },
  );

  testWidgets('classroom review keeps the original text widgets', (
    tester,
  ) async {
    await showReview(
      tester,
      attempt: _attempt(mode: 'ASSIGNMENT', status: 'SUBMITTED'),
      enableAskAi: true,
    );
    expect(find.byType(AskAiSelectableText), findsNothing);
  });

  testWidgets('unfinished self-study review does not offer Ask AI', (
    tester,
  ) async {
    await showReview(
      tester,
      attempt: _attempt(mode: 'PRACTICE', status: 'IN_PROGRESS'),
      enableAskAi: true,
    );
    expect(find.byType(AskAiSelectableText), findsNothing);
  });
}
