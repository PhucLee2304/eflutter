import 'package:dio/dio.dart';
import 'package:eflutter/data/models/dictionary/word.dart';
import 'package:eflutter/data/models/error_dna.dart';
import 'package:eflutter/data/models/ai_chat.dart';
import 'package:eflutter/data/models/personal_study_plan.dart';
import 'package:eflutter/data/models/grammar/grammar_unit.dart';
import 'package:injectable/injectable.dart';

@lazySingleton
class AiRemoteData {
  final Dio _dio;
  AiRemoteData(this._dio);

  /// Gửi tin nhắn đến AI Tutor và nhận câu trả lời.
  Future<AiChatReply> sendMessage(String message, {int? conversationId}) async {
    final body = <String, dynamic>{'message': message};
    if (conversationId != null) {
      body['conversationId'] = conversationId;
    }
    final response = await _dio.post('/ai/api/v1/chat', data: body);
    final data = response.data as Map<String, dynamic>;
    return AiChatReply.fromJson(data);
  }

  Future<AiChatConversationPage> listConversations({int page = 1}) async {
    final response = await _dio.get(
      '/ai/api/v1/chat/conversations',
      queryParameters: {'page': page, 'pageSize': 50},
    );
    return AiChatConversationPage.fromJson(
      response.data as Map<String, dynamic>,
    );
  }

  Future<AiChatConversationDetail> getConversation(
    int id, {
    int page = 1,
  }) async {
    final response = await _dio.get(
      '/ai/api/v1/chat/conversations/$id',
      queryParameters: {'page': page, 'pageSize': 50},
    );
    return AiChatConversationDetail.fromJson(
      response.data as Map<String, dynamic>,
    );
  }

  Future<void> deleteConversation(int id) async {
    await _dio.delete('/ai/api/v1/chat/conversations/$id');
  }

  /// Gọi AI để giải thích chi tiết một từ vựng (Phase 2 RAG).
  /// Flutter gửi kèm dữ liệu từ điển để AI xây dựng context.
  Future<String> explainWord(WordDetail word) async {
    // Chuyển meanings sang format mà backend AI service mong đợi
    final meaningsJson = word.meanings
        .map(
          (m) => {
            'partOfSpeech': m.partOfSpeech,
            'definitions': m.definitions
                .take(3)
                .map((d) => d.definition)
                .toList(),
            'examples': m.definitions
                .where((d) => d.example != null && d.example!.isNotEmpty)
                .take(2)
                .map((d) => d.example!)
                .toList(),
            'synonyms': m.synonyms.take(4).toList(),
          },
        )
        .toList();

    final response = await _dio.post(
      '/ai/api/v1/words/explain',
      data: {
        'word': word.word,
        'phonetic': word.phonetic ?? '',
        'meanings': meaningsJson,
      },
    );
    final data = response.data as Map<String, dynamic>;
    return data['answer'] as String? ?? '';
  }

  /// Send the displayed grammar practice and selected option to the AI service.
  Future<String> explainGrammar({
    required UnitDetail unit,
    required PracticeQuestion question,
    required int selectedOptionIndex,
  }) async {
    final response = await _dio.post(
      '/ai/api/v1/grammar/explain',
      data: {
        'unitTitle': unit.title,
        'question': question.question,
        'options': question.options,
        'correct': question.correct,
        'explanation': question.explanation,
        'selectedOptionIndex': selectedOptionIndex,
      },
    );
    final data = response.data as Map<String, dynamic>;
    return data['answer'] as String? ?? '';
  }

  Future<String> explainSelectedText({
    required String selectedText,
    required String contextText,
    required String source,
    String? entryWord,
  }) async {
    final body = <String, dynamic>{
      'selectedText': selectedText,
      'contextText': contextText,
      'source': source,
    };
    if (entryWord != null) {
      body['entryWord'] = entryWord;
    }
    final response = await _dio.post('/ai/api/v1/text/explain', data: body);
    final data = response.data as Map<String, dynamic>;
    return data['answer'] as String? ?? '';
  }

  Future<String> explainTranscript(String content) async {
    final response = await _dio.post(
      '/ai/api/v1/transcripts/explain',
      data: {'content': content},
    );
    final data = response.data as Map<String, dynamic>;
    return data['answer'] as String? ?? '';
  }

  Future<ErrorDnaAdvice> analyzeErrorDna(Map<String, dynamic> context) async {
    final response = await _dio.post('/ai/api/v1/error-dna', data: context);
    return ErrorDnaAdvice.fromJson(response.data as Map<String, dynamic>);
  }

  Future<PersonalStudyPlan> createStudyPlan(
    Map<String, dynamic> context,
  ) async {
    final response = await _dio.post('/ai/api/v1/study-plan', data: context);
    return PersonalStudyPlan.fromJson(response.data as Map<String, dynamic>);
  }
}
