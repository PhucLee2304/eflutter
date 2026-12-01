class AiChatReply {
  final String answer;
  final int conversationId;

  const AiChatReply({required this.answer, required this.conversationId});

  factory AiChatReply.fromJson(Map<String, dynamic> json) => AiChatReply(
    answer: json['answer'] as String,
    conversationId: json['conversationId'] as int,
  );
}

class AiChatConversation {
  final int id;
  final String title;
  final DateTime createdAt;
  final DateTime updatedAt;

  const AiChatConversation({
    required this.id,
    required this.title,
    required this.createdAt,
    required this.updatedAt,
  });

  factory AiChatConversation.fromJson(Map<String, dynamic> json) =>
      AiChatConversation(
        id: json['id'] as int,
        title: json['title'] as String,
        createdAt: DateTime.parse(json['createdAt'] as String),
        updatedAt: DateTime.parse(json['updatedAt'] as String),
      );
}

class AiChatMessage {
  final int id;
  final String role;
  final String content;
  final DateTime createdAt;

  const AiChatMessage({
    required this.id,
    required this.role,
    required this.content,
    required this.createdAt,
  });

  factory AiChatMessage.fromJson(Map<String, dynamic> json) => AiChatMessage(
    id: json['id'] as int,
    role: json['role'] as String,
    content: json['content'] as String,
    createdAt: DateTime.parse(json['createdAt'] as String),
  );
}

class AiChatConversationPage {
  final List<AiChatConversation> conversations;
  final int page;
  final int pageCounts;

  const AiChatConversationPage({
    required this.conversations,
    required this.page,
    required this.pageCounts,
  });

  factory AiChatConversationPage.fromJson(Map<String, dynamic> json) =>
      AiChatConversationPage(
        conversations: (json['conversations'] as List<dynamic>)
            .map(
              (item) =>
                  AiChatConversation.fromJson(item as Map<String, dynamic>),
            )
            .toList(),
        page: json['page'] as int,
        pageCounts: json['pageCounts'] as int,
      );
}

class AiChatConversationDetail {
  final AiChatConversation conversation;
  final List<AiChatMessage> messages;
  final int page;
  final int pageCounts;

  const AiChatConversationDetail({
    required this.conversation,
    required this.messages,
    required this.page,
    required this.pageCounts,
  });

  factory AiChatConversationDetail.fromJson(Map<String, dynamic> json) =>
      AiChatConversationDetail(
        conversation: AiChatConversation.fromJson(
          json['conversation'] as Map<String, dynamic>,
        ),
        messages: (json['messages'] as List<dynamic>)
            .map((item) => AiChatMessage.fromJson(item as Map<String, dynamic>))
            .toList(),
        page: json['page'] as int,
        pageCounts: json['pageCounts'] as int,
      );
}
