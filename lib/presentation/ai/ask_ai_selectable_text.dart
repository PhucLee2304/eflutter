import 'package:eflutter/presentation/ai/selected_text_ai_sheet.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Allows Flutter's custom selection menu on web only while a supported screen is open.
class AskAiBrowserMenuScope extends StatefulWidget {
  final Widget child;

  const AskAiBrowserMenuScope({super.key, required this.child});

  @override
  State<AskAiBrowserMenuScope> createState() => _AskAiBrowserMenuScopeState();
}

class _AskAiBrowserMenuScopeState extends State<AskAiBrowserMenuScope> {
  static int _activeScopes = 0;
  static bool _restoreBrowserMenu = false;
  static Future<void> _menuOperation = Future<void>.value();

  @override
  void initState() {
    super.initState();
    if (!kIsWeb) return;
    if (_activeScopes++ == 0) {
      _restoreBrowserMenu = BrowserContextMenu.enabled;
    }
    _menuOperation = _menuOperation.then((_) async {
      try {
        if (_activeScopes > 0 && BrowserContextMenu.enabled) {
          await BrowserContextMenu.disableContextMenu();
        }
      } catch (_) {}
    });
  }

  @override
  void dispose() {
    if (kIsWeb) {
      _activeScopes--;
      _menuOperation = _menuOperation.then((_) async {
        try {
          if (_activeScopes == 0 &&
              _restoreBrowserMenu &&
              !BrowserContextMenu.enabled) {
            await BrowserContextMenu.enableContextMenu();
          }
        } catch (_) {}
      });
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

/// Enables Ask AI on learning text only. Titles remain regular Text widgets.
class AskAiSelectableText extends StatelessWidget {
  final String? text;
  final TextSpan? textSpan;
  final String source;
  final String? entryWord;
  final String? contextText;
  final TextStyle? style;
  final TextAlign? textAlign;
  final VoidCallback? onTap;

  const AskAiSelectableText(
    String this.text, {
    super.key,
    required this.source,
    this.entryWord,
    this.contextText,
    this.style,
    this.textAlign,
    this.onTap,
  }) : textSpan = null;

  const AskAiSelectableText.rich(
    TextSpan this.textSpan, {
    super.key,
    required this.source,
    this.entryWord,
    this.contextText,
    this.style,
    this.textAlign,
    this.onTap,
  }) : text = null;

  static final _englishPhrase = RegExp(r"^[A-Za-z][A-Za-z\s'\u2019-]*$");
  static final _edgePunctuation = RegExp(r'^[^A-Za-z]+|[^A-Za-z]+$');

  @override
  Widget build(BuildContext context) {
    Widget menuBuilder(BuildContext menuContext, EditableTextState editable) {
      final value = editable.currentTextEditingValue;
      final selection = value.selection;
      final raw = selection.isValid && !selection.isCollapsed
          ? selection.textInside(value.text)
          : '';
      final selected = raw.replaceAll(_edgePunctuation, '').trim();
      final canAsk =
          selected.length <= 160 &&
          selected.split(RegExp(r'\s+')).length <= 20 &&
          _englishPhrase.hasMatch(selected);
      final buttons = <ContextMenuButtonItem>[
        ...editable.contextMenuButtonItems,
        if (canAsk)
          ContextMenuButtonItem(
            label: 'Ask AI',
            onPressed: () {
              final surrounding =
                  contextText ??
                  _surroundingSentence(
                    value.text,
                    selection.start,
                    selection.end,
                  );
              editable.hideToolbar();
              SelectedTextAiSheet.show(
                menuContext,
                selectedText: selected,
                contextText: surrounding,
                source: source,
                entryWord: entryWord,
              );
            },
          ),
      ];
      return AdaptiveTextSelectionToolbar.buttonItems(
        anchors: editable.contextMenuAnchors,
        buttonItems: buttons,
      );
    }

    if (textSpan != null) {
      return SelectableText.rich(
        textSpan!,
        style: style,
        textAlign: textAlign,
        onTap: onTap,
        contextMenuBuilder: menuBuilder,
      );
    }
    return SelectableText(
      text!,
      style: style,
      textAlign: textAlign,
      onTap: onTap,
      contextMenuBuilder: menuBuilder,
    );
  }

  static String _surroundingSentence(String text, int start, int end) {
    final previous = text.lastIndexOf(RegExp(r'[.!?\n]'), start - 1);
    final next = text.indexOf(RegExp(r'[.!?\n]'), end);
    final sentenceStart = previous < 0 ? 0 : previous + 1;
    final sentenceEnd = next < 0 ? text.length : next + 1;
    if (sentenceEnd - sentenceStart <= 600) {
      return text
          .substring(sentenceStart, sentenceEnd)
          .replaceAll('\uFFFC', '')
          .trim();
    }
    final windowStart = (start - 200).clamp(0, text.length);
    final windowEnd = (end + 200).clamp(0, text.length);
    return text
        .substring(windowStart, windowEnd)
        .replaceAll('\uFFFC', '')
        .trim();
  }
}
