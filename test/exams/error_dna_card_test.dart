import 'package:dio/dio.dart';
import 'package:eflutter/core/di/injection.dart';
import 'package:eflutter/core/base/remote_data_base.dart';
import 'package:eflutter/data/data_sources/ai_remote_data.dart';
import 'package:eflutter/data/data_sources/grammar_remote_data.dart';
import 'package:eflutter/data/models/exam_attempt.dart';
import 'package:eflutter/data/models/grammar/grammar_unit.dart';
import 'package:eflutter/data/models/user.dart';
import 'package:eflutter/data/services/ai_service.dart';
import 'package:eflutter/data/repositories/grammar_repository.dart';
import 'package:eflutter/presentation/exams/error_dna_card.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _UserRemote extends Fake implements RemoteDataBase {
  @override
  Future<User> getMe() async =>
      const User(id: 10, email: 'learner@example.com', name: 'Learner');
}

class _GrammarData implements GrammarRemoteData {
  @override
  Future<CurriculumResponse> getCurriculum() async => const CurriculumResponse(
    data: [UnitSummary(id: 7, title: 'Subject Verb Agreement')],
    total: 1,
  );

  @override
  Future<UnitDetail> getUnitDetail(int id) => throw UnimplementedError();

  @override
  Future<void> submitProgress(int id, Map<String, dynamic> body) =>
      throw UnimplementedError();
}

void main() {
  testWidgets('AI is requested only after Analyze is tapped', (tester) async {
    SharedPreferences.setMockInitialValues({});
    var calls = 0;
    final dio = Dio();
    dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (options, handler) {
          calls++;
          expect(options.path, '/ai/api/v1/error-dna');
          handler.resolve(
            Response(
              requestOptions: options,
              data: {
                'summary': 'Cần ôn cấu trúc câu.',
                'nextSteps': ['Xem lại câu 102'],
                'grammar': [
                  {
                    'unitId': 7,
                    'reason': 'Hòa hợp chủ vị',
                    'questionIds': [12],
                  },
                ],
              },
            ),
          );
        },
      ),
    );
    getIt.registerSingleton<AiRemoteData>(AiRemoteData(dio));
    getIt.registerSingleton<RemoteDataBase>(_UserRemote());
    getIt.registerSingleton<GrammarRepository>(
      GrammarRepository(_GrammarData()),
    );
    addTearDown(() async {
      await getIt.unregister<AiRemoteData>();
      await getIt.unregister<RemoteDataBase>();
      await getIt.unregister<GrammarRepository>();
    });

    final attempt = ExamAttempt.fromJson({
      'id': 1,
      'examId': 3,
      'exam': {'id': 3, 'title': 'TOEIC', 'type': 'TOEIC'},
      'mode': 'TEST',
      'status': 'SUBMITTED',
      'sections': [
        {
          'id': 1,
          'code': 'READING',
          'title': 'Reading',
          'questions': [
            {
              'id': 12,
              'part': '5',
              'number': 102,
              'selectedOptionId': 2,
              'correctOptionId': 1,
              'isCorrect': false,
              'content': 'He ___ here.',
              'explanation': 'Use goes.',
              'options': [
                {'id': 1, 'key': 'A', 'content': 'goes'},
                {'id': 2, 'key': 'B', 'content': 'go'},
              ],
            },
          ],
        },
      ],
    });
    int? tappedQuestion;
    Widget card() => MaterialApp(
      home: Scaffold(
        body: SingleChildScrollView(
          child: ErrorDnaCard(
            attempt: attempt,
            onQuestionTap: (id) => tappedQuestion = id,
          ),
        ),
      ),
    );
    await tester.pumpWidget(card());
    expect(calls, 0);
    expect(find.text('Cần ôn cấu trúc câu.'), findsNothing);

    await tester.tap(find.text('Analyze errors'));
    await tester.pumpAndSettle();
    expect(calls, 1);
    expect(find.text('Cần ôn cấu trúc câu.'), findsOneWidget);
    expect(find.text('Subject Verb Agreement'), findsOneWidget);
    await tester.tap(find.textContaining('Part 5 ·'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Question 102'));
    expect(tappedQuestion, 12);
    expect((await ErrorDnaCache.load(10, attempt))?.summary, isNotEmpty);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpWidget(card());
    await tester.pump();
    await tester.pumpAndSettle();
    expect(find.text('AI insights'), findsOneWidget);
    expect(calls, 1);
  });
}
