import 'package:eflutter/data/models/error_dna.dart';
import 'package:eflutter/data/models/exam_attempt.dart';
import 'package:eflutter/data/models/grammar/grammar_unit.dart';

class StudyPlanStep {
  const StudyPlanStep(this.title, this.reason, this.grammarUnitId);

  final String title;
  final String reason;
  final int? grammarUnitId;

  factory StudyPlanStep.fromJson(Map<String, dynamic> json) => StudyPlanStep(
    json['title'] as String? ?? '',
    json['reason'] as String? ?? '',
    (json['grammarUnitId'] as num?)?.toInt(),
  );

  Map<String, dynamic> toJson() => {
    'title': title,
    'reason': reason,
    'grammarUnitId': grammarUnitId,
  };
}

class PersonalStudyPlan {
  const PersonalStudyPlan(this.overview, this.steps);

  final String overview;
  final List<StudyPlanStep> steps;

  factory PersonalStudyPlan.fromJson(Map<String, dynamic> json) =>
      PersonalStudyPlan(
        json['overview'] as String? ?? '',
        (json['steps'] as List<dynamic>? ?? const [])
            .whereType<Map<String, dynamic>>()
            .map(StudyPlanStep.fromJson)
            .toList(),
      );

  Map<String, dynamic> toJson() => {
    'overview': overview,
    'steps': steps.map((step) => step.toJson()).toList(),
  };
}

class StudyPlanRecurringError {
  StudyPlanRecurringError(this.part);

  final String part;
  int attempts = 0;
  int wrong = 0;
  int unanswered = 0;

  factory StudyPlanRecurringError.fromJson(Map<String, dynamic> json) =>
      StudyPlanRecurringError(json['part'] as String? ?? '')
        ..attempts = (json['attempts'] as num?)?.toInt() ?? 0
        ..wrong = (json['wrong'] as num?)?.toInt() ?? 0
        ..unanswered = (json['unanswered'] as num?)?.toInt() ?? 0;

  Map<String, dynamic> toJson() => {
    'part': part,
    'attempts': attempts,
    'wrong': wrong,
    'unanswered': unanswered,
  };
}

/// Uses complete TEST attempts, newest first, with at most 12 clipped question samples.
class StudyPlanEvidence {
  StudyPlanEvidence(this.examType, this.attempts)
    : repeatedExam =
          attempts.map((a) => a.examId).toSet().length < attempts.length,
      trend = describeStudyTrend(examType, attempts);

  final String examType;
  final List<ExamAttempt> attempts;
  final bool repeatedExam;
  final String trend;

  int get recentCount => (attempts.length + 1) ~/ 2;
  int get olderCount => attempts.length - recentCount;

  double? get recentAverage => attempts.isEmpty
      ? null
      : attempts
                .take(recentCount)
                .map((a) => a.score!)
                .reduce((a, b) => a + b) /
            recentCount;

  double? get olderAverage => olderCount == 0
      ? null
      : attempts
                .skip(recentCount)
                .map((a) => a.score!)
                .reduce((a, b) => a + b) /
            olderCount;

  List<StudyPlanRecurringError> get recurringErrors {
    final byPart = <String, StudyPlanRecurringError>{};
    for (final attempt in attempts) {
      final snapshot = ErrorDnaSnapshot.fromAttempt(attempt);
      for (final part in snapshot.parts) {
        if (part.wrong.isEmpty && part.unanswered.isEmpty) continue;
        final item = byPart.putIfAbsent(
          part.key,
          () => StudyPlanRecurringError(part.key),
        );
        item.attempts++;
        item.wrong += part.wrong.length;
        item.unanswered += part.unanswered.length;
      }
    }
    final result = byPart.values.toList()
      ..sort((a, b) {
        final count = b.attempts.compareTo(a.attempts);
        return count != 0
            ? count
            : (b.wrong + b.unanswered).compareTo(a.wrong + a.unanswered);
      });
    return result.take(8).toList();
  }

  Map<String, dynamic> toRequest(List<UnitSummary> units) {
    final samples = <Map<String, dynamic>>[];
    for (final attempt in attempts) {
      final snapshot = ErrorDnaSnapshot.fromAttempt(attempt);
      final reading = examType == 'TOEIC'
          ? snapshot.mistakes
                .where((m) => m.part == '5' || m.part == '6')
                .take(1)
                .toList()
          : <ErrorDnaMistake>[];
      final selected = [
        ...reading,
        ...snapshot.mistakes
            .where((m) => !reading.contains(m))
            .take(2 - reading.length),
      ];
      for (final mistake in selected) {
        samples.add({
          'questionId': mistake.questionId,
          'part': mistake.part,
          'question': _clip(mistake.question, 500),
          'selected': _clip(mistake.selected, 200),
          'correct': _clip(mistake.correct, 200),
          'explanation': _clip(mistake.explanation, 500),
        });
      }
    }
    return {
      'examType': examType,
      'attempts': [
        for (final attempt in attempts)
          {
            'attemptId': attempt.id,
            'examId': attempt.examId,
            'score': attempt.score,
            'parts': ErrorDnaSnapshot.fromAttempt(
              attempt,
            ).parts.map((part) => part.toJson()).toList(),
          },
      ],
      'trend': trend,
      'repeatedExam': repeatedExam,
      'recurringErrors': recurringErrors.map((item) => item.toJson()).toList(),
      'samples': samples.take(12).toList(),
      'grammarUnits': units
          .where((unit) => unit.id > 0 && unit.title.trim().isNotEmpty)
          .take(100)
          .map((unit) => {'id': unit.id, 'title': _clip(unit.title, 200)})
          .toList(),
    };
  }
}

String describeStudyTrend(String examType, List<ExamAttempt> attempts) {
  if (attempts.length < 2) return 'insufficient';
  final recentCount = (attempts.length + 1) ~/ 2;
  final recent =
      attempts.take(recentCount).map((a) => a.score!).reduce((a, b) => a + b) /
      recentCount;
  final older =
      attempts.skip(recentCount).map((a) => a.score!).reduce((a, b) => a + b) /
      (attempts.length - recentCount);
  final change = recent - older;
  final threshold = examType == 'THPT' ? 0.3 : 20.0;
  return change >= threshold
      ? 'rising'
      : change <= -threshold
      ? 'falling'
      : 'stable';
}

String _clip(String value, int length) =>
    value.length <= length ? value : value.substring(0, length);
