import 'package:eflutter/data/models/exam_attempt.dart';
import 'package:eflutter/data/models/exam_questions.dart';
import 'package:eflutter/data/models/grammar/grammar_unit.dart';

class ErrorDnaPart {
  ErrorDnaPart(this.key, this.label);

  final String key;
  final String label;
  int correct = 0;
  final List<int> wrong = [];
  final List<int> unanswered = [];

  int get total => correct + wrong.length + unanswered.length;

  Map<String, dynamic> toJson() => {
    'part': key,
    'total': total,
    'correct': correct,
    'wrong': wrong.length,
    'unanswered': unanswered.length,
  };
}

class ErrorDnaMistake {
  const ErrorDnaMistake({
    required this.questionId,
    required this.part,
    required this.question,
    required this.selected,
    required this.correct,
    required this.explanation,
  });

  final int questionId;
  final String part;
  final String question;
  final String selected;
  final String correct;
  final String explanation;

  Map<String, dynamic> toJson() => {
    'questionId': questionId,
    'part': part,
    'question': question,
    'selected': selected,
    'correct': correct,
    'explanation': explanation,
  };
}

class ErrorDnaSnapshot {
  ErrorDnaSnapshot._(this.examType, this.parts, this.mistakes, this.numbers);

  final String examType;
  final List<ErrorDnaPart> parts;
  final List<ErrorDnaMistake> mistakes;
  final Map<int, int> numbers;

  factory ErrorDnaSnapshot.fromAttempt(ExamAttempt attempt) {
    final parts = <String, ErrorDnaPart>{};
    final mistakes = <ErrorDnaMistake>[];
    final numbers = <int, int>{};
    var position = 0;
    for (final section in attempt.questions) {
      final questions = [
        ...section.groups.expand((group) => group.questions),
        ...section.questions,
      ];
      for (final question in questions) {
        numbers[question.id] = question.number ?? ++position;
        if (question.excludedFromScore) continue;
        final key = question.part ?? section.code;
        final label =
            _partLabel(question.part) ??
            (section.title.isEmpty ? section.code : section.title);
        final part = parts.putIfAbsent(key, () => ErrorDnaPart(key, label));
        if (question.selectedOptionId == null) {
          part.unanswered.add(question.id);
        } else if (question.isCorrect == true) {
          part.correct++;
        } else {
          part.wrong.add(question.id);
          mistakes.add(
            ErrorDnaMistake(
              questionId: question.id,
              part: key,
              question: question.content,
              selected: _optionText(question, question.selectedOptionId),
              correct: _optionText(question, question.correctOptionId),
              explanation: question.explanation,
            ),
          );
        }
      }
    }
    return ErrorDnaSnapshot._(
      attempt.exam?.type.toUpperCase() ?? '',
      parts.values.toList(),
      mistakes,
      numbers,
    );
  }

  Map<String, dynamic> toRequest(List<UnitSummary> units) {
    // Include each Part before filling remaining space with Reading mistakes.
    final sample = <ErrorDnaMistake>[];
    final perPart = <String, int>{};
    for (final item in mistakes) {
      final count = perPart[item.part] ?? 0;
      if (count >= 3) continue;
      sample.add(item);
      perPart[item.part] = count + 1;
    }
    final remaining = mistakes.where((item) => !sample.contains(item)).toList()
      ..sort((a, b) {
        int rank(ErrorDnaMistake item) =>
            item.part == '5' || item.part == '6' ? 0 : 1;
        return rank(a).compareTo(rank(b));
      });
    sample.addAll(remaining);
    return {
      'examType': examType,
      'parts': parts.map((part) => part.toJson()).toList(),
      'mistakes': sample
          .take(28)
          .map(
            (item) => {
              'questionId': item.questionId,
              'part': item.part,
              'question': _clip(item.question, 600),
              'selected': _clip(item.selected, 200),
              'correct': _clip(item.correct, 200),
              'explanation': _clip(item.explanation, 600),
            },
          )
          .toList(),
      'grammarUnits': units
          .take(150)
          .map((unit) => {'id': unit.id, 'title': unit.title})
          .toList(),
    };
  }

  static String _optionText(ExamQuestion question, int? optionId) {
    for (final option in question.options) {
      if (option.id == optionId) {
        return '${option.key}. ${option.content ?? ''}'.trim();
      }
    }
    return '';
  }

  static String _clip(String value, int maxLength) =>
      value.length <= maxLength ? value : value.substring(0, maxLength);

  static String? _partLabel(String? part) {
    if (part == null || part.isEmpty) return null;
    final match = RegExp(r'(\d+)$').firstMatch(part);
    return match == null ? part : 'Part ${match.group(1)}';
  }
}

class ErrorDnaGrammarRecommendation {
  const ErrorDnaGrammarRecommendation(
    this.unitId,
    this.reason,
    this.questionIds,
  );

  final int unitId;
  final String reason;
  final List<int> questionIds;

  Map<String, dynamic> toJson() => {
    'unitId': unitId,
    'reason': reason,
    'questionIds': questionIds,
  };

  factory ErrorDnaGrammarRecommendation.fromJson(Map<String, dynamic> json) =>
      ErrorDnaGrammarRecommendation(
        (json['unitId'] as num).toInt(),
        json['reason'] as String? ?? '',
        (json['questionIds'] as List<dynamic>? ?? const [])
            .whereType<num>()
            .map((id) => id.toInt())
            .toList(),
      );
}

class ErrorDnaAdvice {
  const ErrorDnaAdvice(this.summary, this.nextSteps, this.grammar);

  final String summary;
  final List<String> nextSteps;
  final List<ErrorDnaGrammarRecommendation> grammar;

  Map<String, dynamic> toJson() => {
    'summary': summary,
    'nextSteps': nextSteps,
    'grammar': grammar.map((item) => item.toJson()).toList(),
  };

  factory ErrorDnaAdvice.fromJson(Map<String, dynamic> json) => ErrorDnaAdvice(
    json['summary'] as String? ?? '',
    (json['nextSteps'] as List<dynamic>? ?? const [])
        .whereType<String>()
        .toList(),
    (json['grammar'] as List<dynamic>? ?? const [])
        .whereType<Map<String, dynamic>>()
        .map(ErrorDnaGrammarRecommendation.fromJson)
        .toList(),
  );
}
