import 'package:eflutter/data/models/exam_attempt.dart';
import 'package:eflutter/data/models/exam_attempt_page.dart';
import 'package:eflutter/data/models/error_dna.dart';
import 'package:eflutter/data/models/personal_study_plan.dart';
import 'package:eflutter/data/models/grammar/grammar_unit.dart';
import 'package:eflutter/data/services/ai_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

ExamAttempt mockAttempt(
  int id,
  int examId,
  double score, {
  bool unanswered = false,
  int reportedQuestions = 7,
  bool explained = true,
}) => ExamAttempt.fromJson({
  'id': id,
  'examId': examId,
  'exam': {'id': examId, 'title': 'Mock', 'type': 'TOEIC'},
  'mode': 'TEST',
  'status': 'SUBMITTED',
  'score': score,
  'totalQuestions': reportedQuestions,
  'correctAnswers': 6,
  'sections': [
    {
      'id': 1,
      'code': 'LISTENING',
      'title': 'Listening',
      'questions': [
        for (var part = 1; part <= 4; part++)
          {
            'id': examId * 100 + part,
            'part': '$part',
            'selectedOptionId': 1,
            'correctOptionId': 1,
            'isCorrect': true,
            'content': 'Question $part',
          },
      ],
    },
    {
      'id': 2,
      'code': 'READING',
      'title': 'Reading',
      'questions': [
        for (var part = 5; part <= 7; part++)
          {
            'id': examId * 100 + part,
            'part': '$part',
            'selectedOptionId': part == 5 && unanswered
                ? null
                : part == 5
                ? 2
                : 1,
            'correctOptionId': 1,
            'isCorrect': part != 5,
            'content': 'He ___ here.',
            'explanation': part == 5 && explained
                ? 'Check the verb tense.'
                : '',
            'options': [
              {'id': 1, 'key': 'A', 'content': 'goes'},
              {'id': 2, 'key': 'B', 'content': 'go'},
            ],
          },
      ],
    },
  ],
});

ExamAttempt fullToeicAttempt(int id) {
  const sizes = [6, 25, 39, 30, 30, 16, 54];
  var number = 0;
  final questions = <Map<String, dynamic>>[];
  for (var part = 1; part <= 7; part++) {
    for (var index = 0; index < sizes[part - 1]; index++) {
      number++;
      final wrong =
          (part == 5 && index < 10) ||
          (part == 6 && index < 5) ||
          (part == 7 && index < 5);
      questions.add({
        'id': id * 1000 + number,
        'part': '$part',
        'selectedOptionId': wrong ? 2 : 1,
        'correctOptionId': 1,
        'isCorrect': !wrong,
        'content': 'Question $number',
        'explanation': wrong && index < 4
            ? 'Review the explanation for this error.'
            : '',
      });
    }
  }
  return ExamAttempt.fromJson({
    'id': id,
    'examId': id,
    'exam': {'id': id, 'title': 'Mock', 'type': 'TOEIC'},
    'mode': 'TEST',
    'status': 'SUBMITTED',
    'score': 700,
    'totalQuestions': 200,
    'correctAnswers': 180,
    'sections': [
      {'id': id, 'code': 'FULL', 'title': 'Full', 'questions': questions},
    ],
  });
}

ExamAttempt fullThptAttempt(int id) => ExamAttempt.fromJson({
  'id': id,
  'examId': id,
  'exam': {'id': id, 'title': 'THPT Mock', 'type': 'THPT'},
  'mode': 'TEST',
  'status': 'SUBMITTED',
  'score': 9.75,
  'totalQuestions': 40,
  'correctAnswers': 39,
  'sections': [
    {
      'id': id,
      'code': 'FULL',
      'title': 'Full',
      'questions': [
        for (var number = 1; number <= 40; number++)
          {
            'id': id * 100 + number,
            'selectedOptionId': number == 1 ? 2 : 1,
            'correctOptionId': 1,
            'isCorrect': number != 1,
            'content': 'Question $number',
            'explanation': number == 1 ? 'Check the rule.' : '',
          },
      ],
    },
  ],
});

void main() {
  test('Error DNA cache belongs to one user and one attempt version', () async {
    SharedPreferences.setMockInitialValues({});
    final attempt = mockAttempt(3, 3, 600);
    const advice = ErrorDnaAdvice('Review Part 5', ['Check the rule'], []);
    await ErrorDnaCache.save(10, attempt, advice);
    expect((await ErrorDnaCache.load(10, attempt))?.summary, advice.summary);
    expect(await ErrorDnaCache.load(11, attempt), isNull);
    expect(
      await ErrorDnaCache.load(10, mockAttempt(3, 3, 600, unanswered: true)),
      isNull,
    );
    expect(await ErrorDnaCache.revision(10, attempt.id), isNotNull);
  });

  test('Study Plan uses only valid, saved Error DNA for included tests', () {
    final attempts = [
      mockAttempt(3, 3, 600),
      mockAttempt(2, 2, 590),
      mockAttempt(1, 1, 580),
    ];
    final evidence = StudyPlanEvidence('TOEIC', attempts);
    final request = evidence.toRequest(
      const [UnitSummary(id: 7, title: 'Subject Verb Agreement')],
      errorDnaByAttempt: {
        3: const ErrorDnaAdvice(
          'Check Part 5',
          [
            'Review verb forms',
            'Practice Part 5',
            'Check explanations',
            'Review unanswered questions',
            'Try a new test',
            'Extra step',
          ],
          [
            ErrorDnaGrammarRecommendation(7, 'Verb form', [305, 999]),
          ],
        ),
        99: const ErrorDnaAdvice('Not in plan', [], []),
      },
    );
    final dna = (request['errorDna'] as List).cast<Map<String, dynamic>>();
    expect(dna, hasLength(1));
    expect(dna.single['attemptId'], 3);
    expect(dna.single['nextSteps'], [
      'Review verb forms',
      'Practice Part 5',
      'Check explanations',
      'Review unanswered questions',
      'Try a new test',
    ]);
    expect((dna.single['grammar'] as List).single['questionIds'], [305]);
    expect((request['attempts'] as List), hasLength(3));
  });

  test('reads lifetime best from the full test list response', () {
    final page = ExamAttemptPage.fromJson({
      'data': [],
      'page': 1,
      'pageCounts': 1,
      'total': 12,
      'bestScore': 845,
    });
    expect(page.total, 12);
    expect(page.bestScore, 845);
  });

  test(
    'compares recent scores and counts repeated Part errors and reused exam',
    () {
      final evidence = StudyPlanEvidence('TOEIC', [
        mockAttempt(6, 1, 600, explained: false),
        mockAttempt(5, 2, 590, unanswered: true),
        mockAttempt(4, 3, 580),
        mockAttempt(3, 1, 480),
        mockAttempt(2, 4, 470),
        mockAttempt(1, 5, 460),
      ]);
      expect(evidence.trend, 'rising');
      expect(evidence.recentAverage, 590);
      expect(evidence.olderAverage, 470);
      expect(evidence.repeatedExam, isTrue);
      expect(evidence.recurringErrors.single.toJson(), {
        'part': '5',
        'attempts': 6,
        'testedAttempts': 6,
        'total': 6,
        'wrong': 5,
        'unanswered': 1,
      });
      expect(evidence.partResults.map((part) => part.part), [
        '1',
        '2',
        '3',
        '4',
        '5',
        '6',
        '7',
      ]);
      expect(evidence.partResults.first.wrong, 0);
      final request = evidence.toRequest([]);
      expect((request['attempts'] as List), hasLength(6));
      expect((request['samples'] as List), hasLength(4));
      final samples = (request['samples'] as List).cast<Map<String, dynamic>>();
      expect(
        samples.singleWhere(
          (sample) => sample['questionId'] == 105,
        )['attemptId'],
        3,
      );
      expect((request['attempts'] as List).first['totalQuestions'], 7);
    },
  );

  test('uses a smaller score threshold for THPT', () {
    expect(
      describeStudyTrend('THPT', [
        mockAttempt(3, 3, 8.0),
        mockAttempt(2, 2, 7.9),
        mockAttempt(1, 1, 7.0),
      ]),
      'rising',
    );
  });

  test('selects 24 explained examples across all six full TOEIC tests', () {
    final evidence = StudyPlanEvidence('TOEIC', [
      for (var id = 6; id >= 1; id--) fullToeicAttempt(id),
    ]);
    final request = evidence.toRequest([]);
    final samples = (request['samples'] as List).cast<Map<String, dynamic>>();
    expect(samples, hasLength(24));
    expect(
      samples.map((sample) => sample['questionId']).toSet(),
      hasLength(24),
    );
    for (var id = 1; id <= 6; id++) {
      expect(
        samples.where((sample) => sample['attemptId'] == id),
        hasLength(4),
      );
    }
    expect(
      samples.map((sample) => sample['part']).toSet(),
      containsAll(['5', '6', '7']),
    );
    expect(
      samples.every((sample) => (sample['explanation'] as String).isNotEmpty),
      isTrue,
    );
    expect(
      (request['attempts'] as List).every(
        (attempt) => attempt['totalQuestions'] == 200,
      ),
      isTrue,
    );
    expect(evidence.recurringErrors.first.wrong, 60);
    final part5 = evidence.partResults.singleWhere((part) => part.part == '5');
    expect(part5.total, 180);
    expect(part5.testedAttempts, 6);
  });

  test('rejects an incomplete question history before creating a request', () {
    final evidence = StudyPlanEvidence('TOEIC', [
      mockAttempt(3, 3, 600, reportedQuestions: 8),
      mockAttempt(2, 2, 590),
      mockAttempt(1, 1, 580),
    ]);
    expect(() => evidence.toRequest([]), throwsStateError);
  });

  test('keeps full THPT results with their original section key', () {
    final evidence = StudyPlanEvidence('THPT', [
      fullThptAttempt(3),
      fullThptAttempt(2),
      fullThptAttempt(1),
    ]);
    final request = evidence.toRequest([]);
    expect((request['attempts'] as List).first['totalQuestions'], 40);
    expect(evidence.recurringErrors.single.part, 'FULL');
    expect((request['samples'] as List), hasLength(3));
  });
}
