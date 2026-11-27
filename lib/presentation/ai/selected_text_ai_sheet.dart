import 'package:eflutter/data/services/ai_service.dart';
import 'package:eflutter/presentation/ai/ai_markdown_text.dart';
import 'package:flutter/material.dart';

class SelectedTextAiSheet extends StatefulWidget {
  final String selectedText;
  final String contextText;
  final String source;
  final String? entryWord;
  final String? transcriptContent;

  const SelectedTextAiSheet({
    super.key,
    required this.selectedText,
    required this.contextText,
    required this.source,
    this.entryWord,
    this.transcriptContent,
  });

  static Future<void> show(
    BuildContext context, {
    required String selectedText,
    required String contextText,
    required String source,
    String? entryWord,
  }) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (_) => SelectedTextAiSheet(
        selectedText: selectedText,
        contextText: contextText,
        source: source,
        entryWord: entryWord,
      ),
    );
  }

  static Future<void> showTranscript(BuildContext context, String content) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (_) => SelectedTextAiSheet(
        selectedText: content,
        contextText: content,
        source: 'transcript',
        transcriptContent: content,
      ),
    );
  }

  @override
  State<SelectedTextAiSheet> createState() => _SelectedTextAiSheetState();
}

class _SelectedTextAiSheetState extends State<SelectedTextAiSheet> {
  final _aiService = AiService();
  String? _answer;
  String? _error;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final answer = widget.transcriptContent == null
          ? await _aiService.explainSelectedText(
              selectedText: widget.selectedText,
              contextText: widget.contextText,
              source: widget.source,
              entryWord: widget.entryWord,
            )
          : await _aiService.explainTranscript(widget.transcriptContent!);
      if (answer.trim().isEmpty) {
        throw StateError('Empty AI explanation');
      }
      if (mounted) {
        setState(() {
          _answer = answer;
          _loading = false;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _error = 'Could not load the explanation. Please try again.';
          _loading = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return DraggableScrollableSheet(
      initialChildSize: 0.58,
      minChildSize: 0.36,
      maxChildSize: 0.92,
      expand: false,
      builder: (context, controller) => Column(
        children: [
          const SizedBox(height: 12),
          Center(
            child: Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: colors.outlineVariant,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 16, 12, 12),
            child: Row(
              children: [
                Icon(Icons.auto_awesome, color: colors.primary),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Ask AI',
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 17,
                        ),
                      ),
                      Text(
                        widget.selectedText,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(color: colors.primary),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  tooltip: 'Close',
                  onPressed: () => Navigator.of(context).pop(),
                  icon: const Icon(Icons.close),
                ),
              ],
            ),
          ),
          const Divider(height: 1),
          Expanded(
            child: _loading
                ? const Center(child: CircularProgressIndicator())
                : _error != null
                ? Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(_error!, textAlign: TextAlign.center),
                        const SizedBox(height: 12),
                        FilledButton.icon(
                          onPressed: _load,
                          icon: const Icon(Icons.refresh),
                          label: const Text('Try again'),
                        ),
                      ],
                    ),
                  )
                : ListView(
                    controller: controller,
                    padding: const EdgeInsets.all(20),
                    children: [
                      Text(
                        widget.transcriptContent == null
                            ? 'In context'
                            : 'Transcript',
                        style: TextStyle(
                          color: colors.primary,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(widget.contextText),
                      const SizedBox(height: 20),
                      AiMarkdownText(
                        _answer ?? '',
                        style: const TextStyle(fontSize: 15, height: 1.6),
                      ),
                    ],
                  ),
          ),
        ],
      ),
    );
  }
}
