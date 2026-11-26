import 'package:flutter/material.dart';
import 'package:flutter_markdown_plus/flutter_markdown_plus.dart';

/// Renders AI responses inside existing chat bubbles and explanation sheets.
class AiMarkdownText extends StatelessWidget {
  final String text;
  final TextStyle? style;

  const AiMarkdownText(this.text, {super.key, this.style});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final bodyStyle = style ?? theme.textTheme.bodyMedium ?? const TextStyle();
    final headingStyle = bodyStyle.copyWith(fontWeight: FontWeight.w700);

    return MarkdownBody(
      data: text,
      selectable: true,
      softLineBreak: true,
      styleSheet: MarkdownStyleSheet.fromTheme(theme).copyWith(
        p: bodyStyle,
        listBullet: bodyStyle,
        h1: headingStyle,
        h2: headingStyle,
        h3: headingStyle,
        h4: headingStyle,
        h5: headingStyle,
        h6: headingStyle,
        blockSpacing: 8,
        listIndent: 20,
      ),
    );
  }
}
