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
  int testedAttempts = 0;
  int total = 0;
  int wrong = 0;
  int unanswered = 0;

  factory StudyPlanRecurringError.fromJson(Map<String, dynamic> json) =>
      StudyPlanRecurringError(json['part'] as String? ?? '')
        ..attempts = (json['attempts'] as num?)?.toInt() ?? 0
        ..testedAttempts = (json['testedAttempts'] as num?)?.toInt() ?? 0
        ..total = (json['total'] as num?)?.toInt() ?? 0
        ..wrong = (json['wrong'] as num?)?.toInt() ?? 0
        ..unanswered = (json['unanswered'] as num?)?.toInt() ?? 0;

  Map<String, dynamic> toJson() => {
    'part': part,
    'attempts': attempts,
    'testedAttempts': testedAttempts,
    'total': total,
    'wrong': wrong,
    'unanswered': unanswered,
  };
}

/// Uses complete TEST attempts, newest first, with at most 24 question samples.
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

  List<StudyPlanRecurringError> get partResults {
    final byPart = <String, StudyPlanRecurringError>{};
    for (final attempt in attempts) {
      final snapshot = ErrorDnaSnapshot.fromAttempt(attempt);
      for (final part in snapshot.parts) {
        final item = byPart.putIfAbsent(
          part.key,
          () => StudyPlanRecurringError(part.key),
        );
        item.testedAttempts++;
        item.total += part.total;
        if (part.wrong.isNotEmpty || part.unanswered.isNotEmpty) {
          item.attempts++;
        }
        item.wrong += part.wrong.length;
        item.unanswered += part.unanswered.length;
      }
    }
    final result = byPart.values.toList()
      ..sort((a, b) {
        final aNumber = int.tryParse(a.part);
        final bNumber = int.tryParse(b.part);
        if (aNumber != null && bNumber != null) {
          return aNumber.compareTo(bNumber);
        }
        return a.part.compareTo(b.part);
      });
    return result;
  }

  List<StudyPlanRecurringError> get recurringErrors {
    final result = partResults.where((part) => part.attempts > 0).toList()
      ..sort((a, b) {
        final count = b.attempts.compareTo(a.attempts);
        return count != 0
            ? count
            : (b.wrong + b.unanswered).compareTo(a.wrong + a.unanswered);
      });
    return result.take(8).toList();
  }

  Map<String, dynamic> toRequest(
    List<UnitSummary> units, {
    Map<int, ErrorDnaAdvice> errorDnaByAttempt = const {},
  }) {
    if (attempts.length < 3 || attempts.length > 6) {
      throw StateError('Study plan requires three to six full tests');
    }
    final snapshots = [
      for (final attempt in attempts) ErrorDnaSnapshot.fromAttempt(attempt),
    ];
    for (var i = 0; i < attempts.length; i++) {
      _validateStudyPlanAttempt(attempts[i], snapshots[i], examType);
    }
    final samples = _selectStudyPlanSamples(attempts, snapshots);
    final availableUnits = units
        .where((unit) => unit.id > 0 && unit.title.trim().isNotEmpty)
        .take(100)
        .toList();
    return {
      'examType': examType,
      'attempts': [
        for (var i = 0; i < attempts.length; i++)
          {
            'attemptId': attempts[i].id,
            'examId': attempts[i].examId,
            'score': attempts[i].score,
            'totalQuestions': snapshots[i].parts.fold<int>(
              0,
              (total, part) => total + part.total,
            ),
            'parts': snapshots[i].parts.map((part) => part.toJson()).toList(),
          },
      ],
      'trend': trend,
      'repeatedExam': repeatedExam,
      'recurringErrors': [
        for (final item in recurringErrors)
          {
            'part': item.part,
            'attempts': item.attempts,
            'wrong': item.wrong,
            'unanswered': item.unanswered,
          },
      ],
      'samples': samples,
      'errorDna': _studyPlanErrorDna(
        attempts,
        snapshots,
        errorDnaByAttempt,
        availableUnits.map((unit) => unit.id).toSet(),
      ),
      'grammarUnits': availableUnits
          .map((unit) => {'id': unit.id, 'title': _clip(unit.title, 200)})
          .toList(),
    };
  }
}

List<Map<String, dynamic>> _studyPlanErrorDna(
  List<ExamAttempt> attempts,
  List<ErrorDnaSnapshot> snapshots,
  Map<int, ErrorDnaAdvice> saved,
  Set<int> availableUnits,
) {
  final result = <Map<String, dynamic>>[];
  for (var index = 0; index < attempts.length; index++) {
    final attempt = attempts[index];
    final advice = saved[attempt.id];
    if (advice == null) continue;
    final wrongQuestions = {
      for (final mistake in snapshots[index].mistakes)
        mistake.questionId: mistake,
    };
    final grammar = <Map<String, dynamic>>[];
    final seenUnits = <int>{};
    for (final item in advice.grammar) {
      if (!availableUnits.contains(item.unitId) ||
          !seenUnits.add(item.unitId) ||
          item.reason.trim().isEmpty) {
        continue;
      }
      final ids = item.questionIds
          .toSet()
          .where((id) {
            final mistake = wrongQuestions[id];
            return mistake != null &&
                mistake.explanation.trim().isNotEmpty &&
                (attempt.exam?.type.toUpperCase() == 'THPT' ||
                    mistake.part == '5' ||
                    mistake.part == '6');
          })
          .take(24)
          .toList();
      if (ids.isEmpty) continue;
      grammar.add({
        'unitId': item.unitId,
        'reason': _clip(item.reason.trim(), 300),
        'questionIds': ids,
      });
      if (grammar.length == 3) break;
    }
    final summary = _clip(advice.summary.trim(), 700);
    final nextSteps = advice.nextSteps
        .where((step) => step.trim().isNotEmpty)
        .take(5)
        .map((step) => _clip(step.trim(), 250))
        .toList();
    if (summary.isEmpty && nextSteps.isEmpty && grammar.isEmpty) continue;
    result.add({
      'attemptId': attempt.id,
      'summary': summary,
      'nextSteps': nextSteps,
      'grammar': grammar,
    });
  }
  return result;
}

void _validateStudyPlanAttempt(
  ExamAttempt attempt,
  ErrorDnaSnapshot snapshot,
  String examType,
) {
  if (attempt.mode != 'TEST' ||
      attempt.status != 'SUBMITTED' ||
      attempt.exam?.type.toUpperCase() != examType ||
      (attempt.section != null && attempt.section != 'FULL') ||
      attempt.parts.isNotEmpty ||
      attempt.score == null ||
      !attempt.score!.isFinite ||
      attempt.totalQuestions <= 0 ||
      snapshot.parts.isEmpty) {
    throw StateError('Invalid full test history');
  }
  final questions = [
    for (final section in attempt.questions) ...[
      for (final group in section.groups) ...group.questions,
      ...section.questions,
    ],
  ];
  if (questions.length != attempt.totalQuestions ||
      questions.map((question) => question.id).toSet().length !=
          questions.length) {
    throw StateError('Incomplete full test questions');
  }
  final scoredQuestions = questions
      .where((question) => !question.excludedFromScore)
      .length;
  final partTotal = snapshot.parts.fold<int>(
    0,
    (sum, part) => sum + part.total,
  );
  final correctTotal = snapshot.parts.fold<int>(
    0,
    (sum, part) => sum + part.correct,
  );
  if (partTotal != scoredQuestions ||
      (attempt.correctAnswers != null &&
          correctTotal != attempt.correctAnswers)) {
    throw StateError('Incomplete full test results');
  }
  final partKeys = snapshot.parts.map((part) => part.key).toSet();
  if (examType == 'TOEIC' &&
      (partKeys.length != 7 ||
          !partKeys.containsAll(const {'1', '2', '3', '4', '5', '6', '7'}))) {
    throw StateError('Incomplete TOEIC Part results');
  }
}

List<Map<String, dynamic>> _selectStudyPlanSamples(
  List<ExamAttempt> attempts,
  List<ErrorDnaSnapshot> snapshots,
) {
  const sampleLimit = 24;
  final wrongByPart = <String, int>{};
  for (final snapshot in snapshots) {
    for (final part in snapshot.parts) {
      wrongByPart[part.key] = (wrongByPart[part.key] ?? 0) + part.wrong.length;
    }
  }
  final preferredAttempt = <int, int>{};
  final preferredExample = <int, ErrorDnaMistake>{};
  for (var i = 0; i < snapshots.length; i++) {
    for (final mistake in snapshots[i].mistakes) {
      final previous = preferredExample[mistake.questionId];
      if (previous == null ||
          _studyPlanSampleQuality(mistake) >
              _studyPlanSampleQuality(previous)) {
        preferredAttempt[mistake.questionId] = i;
        preferredExample[mistake.questionId] = mistake;
      }
    }
  }
  final chosenIds = <int>{};
  final chosenByPart = <String, int>{};
  final selected = <Map<String, dynamic>>[];
  while (selected.length < sampleLimit) {
    var added = false;
    for (var i = 0; i < attempts.length && selected.length < sampleLimit; i++) {
      ErrorDnaMistake? best;
      for (final candidate in snapshots[i].mistakes) {
        if (chosenIds.contains(candidate.questionId) ||
            preferredAttempt[candidate.questionId] != i) {
          continue;
        }
        if (best == null ||
            _compareStudyPlanSamples(
                  candidate,
                  best,
                  wrongByPart,
                  chosenByPart,
                ) <
                0) {
          best = candidate;
        }
      }
      if (best == null) continue;
      chosenIds.add(best.questionId);
      chosenByPart[best.part] = (chosenByPart[best.part] ?? 0) + 1;
      selected.add({
        'attemptId': attempts[i].id,
        'questionId': best.questionId,
        'part': best.part,
        'question': _clip(best.question, 500),
        'selected': _clip(best.selected, 200),
        'correct': _clip(best.correct, 200),
        'explanation': _clip(best.explanation, 500),
      });
      added = true;
    }
    if (!added) break;
  }
  return selected;
}

int _studyPlanSampleQuality(ErrorDnaMistake sample) =>
    (sample.explanation.trim().isNotEmpty ? 4 : 0) +
    (sample.question.trim().isNotEmpty ? 1 : 0) +
    (sample.correct.trim().isNotEmpty ? 1 : 0);

int _compareStudyPlanSamples(
  ErrorDnaMistake a,
  ErrorDnaMistake b,
  Map<String, int> wrongByPart,
  Map<String, int> chosenByPart,
) {
  final aExplained = a.explanation.trim().isNotEmpty;
  final bExplained = b.explanation.trim().isNotEmpty;
  if (aExplained != bExplained) return aExplained ? -1 : 1;
  final aWrong = wrongByPart[a.part] ?? 1;
  final bWrong = wrongByPart[b.part] ?? 1;
  final aShare = (chosenByPart[a.part] ?? 0) * bWrong;
  final bShare = (chosenByPart[b.part] ?? 0) * aWrong;
  if (aShare != bShare) return aShare.compareTo(bShare);
  if (aWrong != bWrong) return bWrong.compareTo(aWrong);
  return a.questionId.compareTo(b.questionId);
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
