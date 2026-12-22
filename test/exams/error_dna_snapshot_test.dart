import 'package:eflutter/data/models/error_dna.dart';
import 'package:eflutter/data/models/exam_attempt.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test(
    'counts wrong and unanswered separately and excludes unscored questions',
    () {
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
                'id': 11,
                'part': '5',
                'number': 101,
                'selectedOptionId': 1,
                'correctOptionId': 1,
                'isCorrect': true,
                'options': [],
              },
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
              {
                'id': 13,
                'part': '5',
                'number': 103,
                'selectedOptionId': null,
                'options': [],
              },
              {
                'id': 14,
                'part': '5',
                'number': 104,
                'selectedOptionId': 2,
                'isCorrect': false,
                'excludedFromScore': true,
                'options': [],
              },
            ],
          },
        ],
      });

      final snapshot = ErrorDnaSnapshot.fromAttempt(attempt);
      expect(snapshot.parts.single.total, 3);
      expect(snapshot.parts.single.correct, 1);
      expect(snapshot.parts.single.wrong, [12]);
      expect(snapshot.parts.single.unanswered, [13]);
      expect(snapshot.numbers[12], 102);
      expect(snapshot.mistakes.single.selected, 'B. go');
      expect(snapshot.mistakes.single.correct, 'A. goes');
      expect((snapshot.toRequest([])['mistakes'] as List).length, 1);
    },
  );

  test('sends up to 28 wrong answers while keeping Part 5 examples', () {
    final attempt = ExamAttempt.fromJson({
      'id': 2,
      'examId': 3,
      'exam': {'id': 3, 'title': 'TOEIC', 'type': 'TOEIC'},
      'mode': 'TEST',
      'status': 'SUBMITTED',
      'sections': [
        {
          'id': 1,
          'code': 'FULL',
          'title': 'Full exam',
          'questions': [
            for (var i = 0; i < 30; i++)
              {
                'id': i + 1,
                'part': i < 25 ? '1' : '5',
                'selectedOptionId': 2,
                'correctOptionId': 1,
                'isCorrect': false,
                'content': 'Question ${i + 1}',
                'explanation': 'Explanation ${i + 1}',
                'options': [
                  {'id': 1, 'key': 'A', 'content': 'correct'},
                  {'id': 2, 'key': 'B', 'content': 'wrong'},
                ],
              },
          ],
        },
      ],
    });

    final snapshot = ErrorDnaSnapshot.fromAttempt(attempt);
    final sent = (snapshot.toRequest([])['mistakes'] as List)
        .cast<Map<String, dynamic>>();
    expect(snapshot.mistakes.length, 30);
    expect(sent.length, 28);
    expect(sent.where((item) => item['part'] == '5').length, 5);
    expect(sent.where((item) => item['part'] == '1').length, 23);
  });
}
