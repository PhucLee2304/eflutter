import 'package:eflutter/data/services/ai_service.dart';
import 'package:eflutter/data/models/ai_chat.dart';
import 'package:eflutter/presentation/ai/ai_markdown_text.dart';
import 'package:flutter/material.dart';

/// Model đơn giản cho một tin nhắn trong cuộc hội thoại.
class _ChatMessage {
  final String text;
  final bool isUser;

  _ChatMessage({required this.text, required this.isUser});

  factory _ChatMessage.fromHistory(AiChatMessage message) =>
      _ChatMessage(text: message.content, isUser: message.role == 'user');
}

class AiChatScreen extends StatefulWidget {
  const AiChatScreen({super.key});

  @override
  State<AiChatScreen> createState() => _AiChatScreenState();
}

class _AiChatScreenState extends State<AiChatScreen> {
  final _service = AiService();
  final _messages = <_ChatMessage>[];
  final _controller = TextEditingController();
  final _scrollController = ScrollController();
  bool _isLoading = false;
  bool _isConversationLoading = false;
  bool _isOlderLoading = false;
  bool _isHistoryLoading = false;
  String? _historyError;
  int? _conversationId;
  int _messagePage = 1;
  int _messagePageCounts = 1;
  int _historyPage = 0;
  int _historyPageCounts = 1;
  final _conversations = <AiChatConversation>[];

  static const _suggestions = [
    'What does "hello" mean?',
    'Explain the present perfect tense',
    'Give me a TOEIC Part 5 question',
    'What is the difference between "do" and "make"?',
  ];

  @override
  void initState() {
    super.initState();
    _loadConversations(reset: true);
  }

  @override
  void dispose() {
    _controller.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  Future<void> _sendMessage(String text) async {
    final trimmed = text.trim();
    if (trimmed.isEmpty ||
        _isLoading ||
        _isConversationLoading ||
        _isOlderLoading) {
      return;
    }

    _controller.clear();
    final outgoing = _ChatMessage(text: trimmed, isUser: true);
    setState(() {
      _messages.add(outgoing);
      _isLoading = true;
    });
    _scrollToBottom();

    try {
      final reply = await _service.sendMessage(
        trimmed,
        conversationId: _conversationId,
      );
      if (mounted) {
        setState(() {
          _conversationId = reply.conversationId;
          _messages.add(_ChatMessage(text: reply.answer, isUser: false));
          _isLoading = false;
        });
        _scrollToBottom();
        _loadConversations(reset: true);
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _messages.remove(outgoing);
          _isLoading = false;
        });
        _controller.text = trimmed;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Could not send the message. Please try again.'),
          ),
        );
      }
    }
  }

  Future<void> _loadConversations({bool reset = false}) async {
    if (_isHistoryLoading) return;
    final page = reset ? 1 : _historyPage + 1;
    if (!reset && page > _historyPageCounts) return;
    setState(() {
      _isHistoryLoading = true;
      _historyError = null;
    });
    try {
      final result = await _service.listConversations(page: page);
      if (!mounted) return;
      setState(() {
        if (reset) _conversations.clear();
        _conversations.addAll(result.conversations);
        _historyPage = result.page;
        _historyPageCounts = result.pageCounts;
        _isHistoryLoading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _historyError = 'Could not load chat history.';
        _isHistoryLoading = false;
      });
    }
  }

  Future<void> _openConversation(int id) async {
    if (_isLoading || _isConversationLoading || _isOlderLoading) return;
    setState(() => _isConversationLoading = true);
    try {
      final result = await _service.getConversation(id);
      if (!mounted) return;
      setState(() {
        _conversationId = result.conversation.id;
        _messages
          ..clear()
          ..addAll(result.messages.map(_ChatMessage.fromHistory));
        _messagePage = result.page;
        _messagePageCounts = result.pageCounts;
        _isConversationLoading = false;
      });
      _scrollToBottom();
    } catch (_) {
      if (!mounted) return;
      setState(() => _isConversationLoading = false);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Could not open this conversation.')),
      );
    }
  }

  Future<void> _loadOlderMessages() async {
    final id = _conversationId;
    if (id == null ||
        _isOlderLoading ||
        _isLoading ||
        _messagePage >= _messagePageCounts) {
      return;
    }
    final nextPage = _messagePage + 1;
    final oldExtent = _scrollController.hasClients
        ? _scrollController.position.maxScrollExtent
        : 0.0;
    setState(() => _isOlderLoading = true);
    try {
      final result = await _service.getConversation(id, page: nextPage);
      if (!mounted || _conversationId != id) return;
      setState(() {
        _messages.insertAll(0, result.messages.map(_ChatMessage.fromHistory));
        _messagePage = result.page;
        _messagePageCounts = result.pageCounts;
        _isOlderLoading = false;
      });
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (_scrollController.hasClients) {
          _scrollController.jumpTo(
            _scrollController.offset +
                _scrollController.position.maxScrollExtent -
                oldExtent,
          );
        }
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _isOlderLoading = false);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Could not load older messages.')),
      );
    }
  }

  void _startNewConversation() {
    if (_isLoading || _isConversationLoading) return;
    setState(() {
      _conversationId = null;
      _messages.clear();
      _messagePage = 1;
      _messagePageCounts = 1;
    });
    _controller.clear();
  }

  Future<void> _deleteConversation(AiChatConversation conversation) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Delete conversation?'),
        content: const Text(
          'All messages in this conversation will be deleted.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    try {
      await _service.deleteConversation(conversation.id);
      if (!mounted) return;
      setState(
        () => _conversations.removeWhere((item) => item.id == conversation.id),
      );
      if (_conversationId == conversation.id) _startNewConversation();
      _loadConversations(reset: true);
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Could not delete this conversation.')),
      );
    }
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scrollController.hasClients) {
        _scrollController.animateTo(
          _scrollController.position.maxScrollExtent,
          duration: const Duration(milliseconds: 300),
          curve: Curves.easeOut,
        );
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return Scaffold(
      drawer: _buildHistoryDrawer(context),
      onDrawerChanged: (isOpen) {
        if (isOpen) {
          _loadConversations(reset: true);
        }
      },
      appBar: AppBar(
        title: Row(
          children: [
            CircleAvatar(
              radius: 18,
              backgroundColor: colorScheme.primaryContainer,
              child: Icon(
                Icons.smart_toy_rounded,
                size: 20,
                color: colorScheme.primary,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'AI Tutor',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  Text(
                    'Your English learning assistant',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        actions: [
          Builder(
            builder: (scaffoldContext) => IconButton(
              tooltip: 'Chat history',
              onPressed: () => Scaffold.of(scaffoldContext).openDrawer(),
              icon: const Icon(Icons.history_rounded),
            ),
          ),
          IconButton(
            tooltip: 'New chat',
            onPressed: _isLoading || _isConversationLoading
                ? null
                : _startNewConversation,
            icon: const Icon(Icons.add_comment_outlined),
          ),
        ],
      ),
      body: _isConversationLoading
          ? const Center(child: CircularProgressIndicator())
          : Column(
              children: [
                Expanded(
                  child: _messages.isEmpty
                      ? _buildEmptyState(context)
                      : _buildMessageList(context),
                ),
                _buildInputBar(context),
              ],
            ),
    );
  }

  Widget _buildHistoryDrawer(BuildContext context) {
    final theme = Theme.of(context);
    return Drawer(
      child: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 8, 8),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      'Chat history',
                      style: theme.textTheme.titleLarge,
                    ),
                  ),
                  IconButton(
                    tooltip: 'Refresh history',
                    onPressed: _isHistoryLoading
                        ? null
                        : () => _loadConversations(reset: true),
                    icon: const Icon(Icons.refresh_rounded),
                  ),
                ],
              ),
            ),
            ListTile(
              leading: const Icon(Icons.add_comment_outlined),
              title: const Text('New chat'),
              enabled: !_isLoading && !_isConversationLoading,
              onTap: () {
                Navigator.pop(context);
                _startNewConversation();
              },
            ),
            const Divider(height: 1),
            Expanded(
              child: _conversations.isEmpty && _isHistoryLoading
                  ? const Center(child: CircularProgressIndicator())
                  : _historyError != null && _conversations.isEmpty
                  ? Center(
                      child: TextButton(
                        onPressed: () => _loadConversations(reset: true),
                        child: Text('$_historyError Tap to retry.'),
                      ),
                    )
                  : _conversations.isEmpty
                  ? const Center(
                      child: Padding(
                        padding: EdgeInsets.all(16),
                        child: Text(
                          'No saved conversations yet. New chats will appear here.',
                          textAlign: TextAlign.center,
                        ),
                      ),
                    )
                  : ListView.builder(
                      itemCount:
                          _conversations.length +
                          (_historyPage < _historyPageCounts ? 1 : 0),
                      itemBuilder: (context, index) {
                        if (index == _conversations.length) {
                          return TextButton(
                            onPressed: _isHistoryLoading
                                ? null
                                : () => _loadConversations(),
                            child: Text(
                              _isHistoryLoading ? 'Loading...' : 'Load more',
                            ),
                          );
                        }
                        final conversation = _conversations[index];
                        return ListTile(
                          selected: conversation.id == _conversationId,
                          leading: const Icon(
                            Icons.chat_bubble_outline_rounded,
                          ),
                          title: Text(
                            conversation.title,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                          ),
                          onTap: _isLoading || _isConversationLoading
                              ? null
                              : () {
                                  Navigator.pop(context);
                                  _openConversation(conversation.id);
                                },
                          trailing: PopupMenuButton<String>(
                            tooltip: 'Conversation options',
                            enabled: !_isLoading && !_isConversationLoading,
                            onSelected: (value) {
                              if (value == 'delete') {
                                _deleteConversation(conversation);
                              }
                            },
                            itemBuilder: (_) => const [
                              PopupMenuItem(
                                value: 'delete',
                                child: Text('Delete'),
                              ),
                            ],
                          ),
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildEmptyState(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            CircleAvatar(
              radius: 44,
              backgroundColor: colorScheme.primaryContainer,
              child: Icon(
                Icons.smart_toy_rounded,
                size: 48,
                color: colorScheme.primary,
              ),
            ),
            const SizedBox(height: 20),
            Text(
              'Hi! I’m your AI Tutor',
              style: theme.textTheme.titleLarge?.copyWith(
                fontWeight: FontWeight.bold,
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 8),
            Text(
              'Ask me anything about English, vocabulary, grammar, or TOEIC!',
              style: theme.textTheme.bodyMedium?.copyWith(
                color: colorScheme.onSurfaceVariant,
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 28),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              alignment: WrapAlignment.center,
              children: _suggestions
                  .map(
                    (s) => ActionChip(
                      label: Text(s),
                      avatar: Icon(
                        Icons.chat_bubble_outline_rounded,
                        size: 16,
                        color: colorScheme.primary,
                      ),
                      onPressed: () => _sendMessage(s),
                    ),
                  )
                  .toList(),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildMessageList(BuildContext context) {
    final hasOlder =
        _conversationId != null && _messagePage < _messagePageCounts;
    return ListView.builder(
      controller: _scrollController,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      itemCount: _messages.length + (_isLoading ? 1 : 0) + (hasOlder ? 1 : 0),
      itemBuilder: (context, index) {
        if (hasOlder && index == 0) {
          return Center(
            child: TextButton(
              onPressed: _isOlderLoading ? null : _loadOlderMessages,
              child: Text(
                _isOlderLoading ? 'Loading...' : 'Load older messages',
              ),
            ),
          );
        }
        if (hasOlder) index--;
        if (index == _messages.length) {
          // Typing indicator
          return _TypingIndicatorBubble();
        }
        final msg = _messages[index];
        return _MessageBubble(message: msg);
      },
    );
  }

  Widget _buildInputBar(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return SafeArea(
      child: Container(
        padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
        decoration: BoxDecoration(
          color: theme.scaffoldBackgroundColor,
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.06),
              blurRadius: 10,
              offset: const Offset(0, -3),
            ),
          ],
        ),
        child: Row(
          children: [
            Expanded(
              child: TextField(
                controller: _controller,
                enabled:
                    !_isLoading && !_isConversationLoading && !_isOlderLoading,
                maxLines: 4,
                minLines: 1,
                textInputAction: TextInputAction.newline,
                decoration: InputDecoration(
                  hintText: 'Ask a question...',
                  filled: true,
                  fillColor: colorScheme.surfaceContainerHighest.withValues(
                    alpha: 0.5,
                  ),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(24),
                    borderSide: BorderSide.none,
                  ),
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 10,
                  ),
                ),
                onSubmitted:
                    _isLoading || _isConversationLoading || _isOlderLoading
                    ? null
                    : _sendMessage,
              ),
            ),
            const SizedBox(width: 8),
            AnimatedOpacity(
              opacity: _isLoading || _isConversationLoading || _isOlderLoading
                  ? 0.5
                  : 1.0,
              duration: const Duration(milliseconds: 200),
              child: FilledButton(
                onPressed:
                    _isLoading || _isConversationLoading || _isOlderLoading
                    ? null
                    : () => _sendMessage(_controller.text),
                style: FilledButton.styleFrom(
                  shape: const CircleBorder(),
                  padding: const EdgeInsets.all(14),
                ),
                child: const Icon(Icons.send_rounded, size: 20),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _MessageBubble extends StatelessWidget {
  final _ChatMessage message;

  const _MessageBubble({required this.message});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final isUser = message.isUser;

    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        mainAxisAlignment: isUser
            ? MainAxisAlignment.end
            : MainAxisAlignment.start,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          if (!isUser) ...[
            CircleAvatar(
              radius: 16,
              backgroundColor: colorScheme.primaryContainer,
              child: Icon(
                Icons.smart_toy_rounded,
                size: 16,
                color: colorScheme.primary,
              ),
            ),
            const SizedBox(width: 6),
          ],
          Flexible(
            child: Container(
              constraints: BoxConstraints(
                maxWidth: MediaQuery.of(context).size.width * 0.75,
              ),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              decoration: BoxDecoration(
                color: isUser
                    ? colorScheme.primary
                    : colorScheme.surfaceContainerHighest,
                borderRadius: BorderRadius.only(
                  topLeft: const Radius.circular(18),
                  topRight: const Radius.circular(18),
                  bottomLeft: Radius.circular(isUser ? 18 : 4),
                  bottomRight: Radius.circular(isUser ? 4 : 18),
                ),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.06),
                    blurRadius: 4,
                    offset: const Offset(0, 2),
                  ),
                ],
              ),
              child: isUser
                  ? Text(
                      message.text,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: colorScheme.onPrimary,
                        height: 1.45,
                      ),
                    )
                  : AiMarkdownText(
                      message.text,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: colorScheme.onSurface,
                        height: 1.45,
                      ),
                    ),
            ),
          ),
          if (isUser) ...[
            const SizedBox(width: 6),
            CircleAvatar(
              radius: 16,
              backgroundColor: colorScheme.secondaryContainer,
              child: Icon(
                Icons.person_rounded,
                size: 16,
                color: colorScheme.secondary,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// Typing indicator khi AI đang xử lý.
class _TypingIndicatorBubble extends StatefulWidget {
  @override
  State<_TypingIndicatorBubble> createState() => _TypingIndicatorBubbleState();
}

class _TypingIndicatorBubbleState extends State<_TypingIndicatorBubble>
    with TickerProviderStateMixin {
  final List<AnimationController> _controllers = [];
  final List<Animation<double>> _animations = [];

  @override
  void initState() {
    super.initState();
    for (int i = 0; i < 3; i++) {
      final controller = AnimationController(
        vsync: this,
        duration: const Duration(milliseconds: 600),
      );
      final animation = Tween<double>(
        begin: 0,
        end: 6,
      ).animate(CurvedAnimation(parent: controller, curve: Curves.easeInOut));
      _controllers.add(controller);
      _animations.add(animation);
      Future.delayed(Duration(milliseconds: i * 150), () {
        if (mounted) controller.repeat(reverse: true);
      });
    }
  }

  @override
  void dispose() {
    for (final c in _controllers) {
      c.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          CircleAvatar(
            radius: 16,
            backgroundColor: colorScheme.primaryContainer,
            child: Icon(
              Icons.smart_toy_rounded,
              size: 16,
              color: colorScheme.primary,
            ),
          ),
          const SizedBox(width: 6),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            decoration: BoxDecoration(
              color: colorScheme.surfaceContainerHighest,
              borderRadius: const BorderRadius.only(
                topLeft: Radius.circular(18),
                topRight: Radius.circular(18),
                bottomRight: Radius.circular(18),
                bottomLeft: Radius.circular(4),
              ),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: List.generate(3, (i) {
                return AnimatedBuilder(
                  animation: _animations[i],
                  builder: (context, child) {
                    return Container(
                      margin: const EdgeInsets.symmetric(horizontal: 2),
                      transform: Matrix4.translationValues(
                        0,
                        -_animations[i].value,
                        0,
                      ),
                      child: child,
                    );
                  },
                  child: Container(
                    width: 7,
                    height: 7,
                    decoration: BoxDecoration(
                      color: colorScheme.onSurfaceVariant.withValues(
                        alpha: 0.6,
                      ),
                      shape: BoxShape.circle,
                    ),
                  ),
                );
              }),
            ),
          ),
        ],
      ),
    );
  }
}
