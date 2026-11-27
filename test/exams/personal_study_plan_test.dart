import 'package:eflutter/data/models/exam_attempt.dart';
import 'package:eflutter/data/models/exam_attempt_page.dart';
import 'package:eflutter/data/models/personal_study_plan.dart';
import 'package:flutter_test/flutter_test.dart';

ExamAttempt mockAttempt(
  int id,
  int examId,
  double score, {
  bool unanswered = false,
}) => ExamAttempt.fromJson({
  'id': id,
  'examId': examId,
  'exam': {'id': examId, 'title': 'Mock', 'type': 'TOEIC'},
  'mode': 'TEST',
  'status': 'SUBMITTED',
  'score': score,
  'sections': [
    {
      'id': 1,
      'code': 'READING',
      'title': 'Reading',
      'questions': [
        {
          'id': id * 10,
          'part': '5',
          'selectedOptionId': unanswered ? null : 2,
          'correctOptionId': 1,
          'isCorrect': false,
          'content': 'He ___ here.',
          'options': [
            {'id': 1, 'key': 'A', 'content': 'goes'},
            {'id': 2, 'key': 'B', 'content': 'go'},
          ],
        },
      ],
    },
  ],
});

void main() {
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
        mockAttempt(6, 1, 600),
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
        'wrong': 5,
        'unanswered': 1,
      });
      final request = evidence.toRequest([]);
      expect((request['attempts'] as List), hasLength(6));
      expect((request['samples'] as List), hasLength(5));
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
}
