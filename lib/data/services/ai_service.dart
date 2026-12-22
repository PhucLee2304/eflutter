import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:eflutter/core/di/injection.dart';
import 'package:eflutter/data/data_sources/ai_remote_data.dart';
import 'package:eflutter/data/models/dictionary/word.dart';
import 'package:eflutter/data/models/ai_chat.dart';
import 'package:eflutter/data/models/error_dna.dart';
import 'package:eflutter/data/models/exam_attempt.dart';
import 'package:eflutter/data/models/personal_study_plan.dart';
import 'package:eflutter/data/models/grammar/grammar_unit.dart';
import 'package:shared_preferences/shared_preferences.dart';

class AiService {
  final AiRemoteData _remote;

  AiService()
    : _remote = getIt.isRegistered<AiRemoteData>()
          ? getIt<AiRemoteData>()
          : AiRemoteData(getIt<Dio>());

  /// Gửi tin nhắn của người dùng và trả về câu trả lời từ AI.
  Future<AiChatReply> sendMessage(String message, {int? conversationId}) {
    return _remote.sendMessage(message, conversationId: conversationId);
  }

  Future<AiChatConversationPage> listConversations({int page = 1}) {
    return _remote.listConversations(page: page);
  }

  Future<AiChatConversationDetail> getConversation(int id, {int page = 1}) {
    return _remote.getConversation(id, page: page);
  }

  Future<void> deleteConversation(int id) {
    return _remote.deleteConversation(id);
  }

  /// Gọi AI để giải thích chi tiết một từ vựng (Phase 2 RAG).
  Future<String> explainWord(WordDetail word) {
    return _remote.explainWord(word);
  }

  Future<String> explainGrammar({
    required UnitDetail unit,
    required PracticeQuestion question,
    required int selectedOptionIndex,
  }) {
    return _remote.explainGrammar(
      unit: unit,
      question: question,
      selectedOptionIndex: selectedOptionIndex,
    );
  }

  Future<String> explainSelectedText({
    required String selectedText,
    required String contextText,
    required String source,
    String? entryWord,
  }) {
    return _remote.explainSelectedText(
      selectedText: selectedText,
      contextText: contextText,
      source: source,
      entryWord: entryWord,
    );
  }

  Future<String> explainTranscript(String content) {
    return _remote.explainTranscript(content);
  }

  Future<ErrorDnaAdvice> analyzeErrorDna(Map<String, dynamic> context) {
    return _remote.analyzeErrorDna(context);
  }

  Future<PersonalStudyPlan> createStudyPlan(Map<String, dynamic> context) {
    return _remote.createStudyPlan(context);
  }
}

/// Stores only analyses the learner explicitly requested, for this user and
/// this exact submitted attempt version.
class ErrorDnaCache {
  static String _key(int userId, int attemptId) =>
      'errorDna:v1:$userId:$attemptId';

  static String _version(ExamAttempt attempt) => jsonEncode({
    'examId': attempt.examId,
    'updatedAt': attempt.updatedAt?.toUtc().toIso8601String(),
    'submittedAt': attempt.submittedAt?.toUtc().toIso8601String(),
    'score': attempt.score,
    'answers': [
      for (final section in attempt.questions)
        for (final question in [
          ...section.groups.expand((group) => group.questions),
          ...section.questions,
        ])
          [
            question.id,
            question.part ?? section.code,
            question.selectedOptionId,
            question.correctOptionId,
            question.isCorrect,
            question.excludedFromScore,
          ],
    ],
  });

  static Future<void> save(
    int userId,
    ExamAttempt attempt,
    ErrorDnaAdvice advice,
  ) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      _key(userId, attempt.id),
      jsonEncode({
        'userId': userId,
        'attemptId': attempt.id,
        'version': _version(attempt),
        'savedAt': DateTime.now().toUtc().microsecondsSinceEpoch,
        'advice': advice.toJson(),
      }),
    );
  }

  static Future<ErrorDnaAdvice?> load(int userId, ExamAttempt attempt) async {
    try {
      final raw = (await SharedPreferences.getInstance()).getString(
        _key(userId, attempt.id),
      );
      if (raw == null) return null;
      final entry = jsonDecode(raw) as Map<String, dynamic>;
      if (entry['userId'] != userId ||
          entry['attemptId'] != attempt.id ||
          entry['version'] != _version(attempt) ||
          entry['advice'] is! Map<String, dynamic>) {
        return null;
      }
      return ErrorDnaAdvice.fromJson(entry['advice'] as Map<String, dynamic>);
    } catch (_) {
      return null;
    }
  }

  /// Used only to invalidate a previously generated study plan when DNA changes.
  static Future<int?> revision(int userId, int attemptId) async {
    try {
      final raw = (await SharedPreferences.getInstance()).getString(
        _key(userId, attemptId),
      );
      if (raw == null) return null;
      final entry = jsonDecode(raw) as Map<String, dynamic>;
      if (entry['userId'] != userId ||
          entry['attemptId'] != attemptId ||
          entry['advice'] is! Map<String, dynamic>) {
        return null;
      }
      return (entry['savedAt'] as num?)?.toInt();
    } catch (_) {
      return null;
    }
  }
}
