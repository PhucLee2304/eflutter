import 'package:flutter/material.dart';

const maxTranscriptAskAiCharacters = 1500;

/// Keeps the existing primary tap for playback and offers Ask AI on a secondary tap.
class TranscriptAskAiRow extends StatelessWidget {
  const TranscriptAskAiRow({
    super.key,
    this.rowKey,
    required this.content,
    required this.onTap,
    required this.onAskAi,
    required this.child,
  });

  final Key? rowKey;
  final String content;
  final VoidCallback onTap;
  final VoidCallback onAskAi;
  final Widget child;

  Future<void> _showMenu(BuildContext context, Offset globalPosition) async {
    if (content.trim().isEmpty) return;
    final tooLong = content.trim().runes.length > maxTranscriptAskAiCharacters;
    final overlay = Overlay.of(context).context.findRenderObject() as RenderBox;
    final localPosition = overlay.globalToLocal(globalPosition);
    final choice = await showMenu<String>(
      context: context,
      position: RelativeRect.fromRect(
        Rect.fromLTWH(localPosition.dx, localPosition.dy, 0, 0),
        Offset.zero & overlay.size,
      ),
      items: [
        PopupMenuItem<String>(
          value: 'askAi',
          enabled: !tooLong,
          child: Text(tooLong ? 'Transcript too long for Ask AI' : 'Ask AI'),
        ),
      ],
    );
    if (choice == 'askAi' && context.mounted) onAskAi();
  }

  @override
  Widget build(BuildContext context) => InkWell(
    key: rowKey,
    onTap: onTap,
    onSecondaryTapUp: (details) => _showMenu(context, details.globalPosition),
    onLongPress: () {
      final box = context.findRenderObject();
      if (box is RenderBox) {
        _showMenu(context, box.localToGlobal(box.size.center(Offset.zero)));
      }
    },
    child: child,
  );
}
