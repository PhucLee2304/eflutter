import 'package:eflutter/core/di/injection.dart';
import 'package:eflutter/core/base/remote_data_base.dart';
import 'package:eflutter/data/models/error_dna.dart';
import 'package:eflutter/data/models/exam_attempt.dart';
import 'package:eflutter/data/models/grammar/grammar_unit.dart';
import 'package:eflutter/data/repositories/grammar_repository.dart';
import 'package:eflutter/data/services/ai_service.dart';
import 'package:eflutter/presentation/ai/ai_markdown_text.dart';
import 'package:eflutter/presentation/app/navigation/app_routes.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

class ErrorDnaCard extends StatefulWidget {
  const ErrorDnaCard({
    super.key,
    required this.attempt,
    required this.onQuestionTap,
  });

  final ExamAttempt attempt;
  final ValueChanged<int> onQuestionTap;

  @override
  State<ErrorDnaCard> createState() => _ErrorDnaCardState();
}

class _ErrorDnaCardState extends State<ErrorDnaCard> {
  bool _loading = false;
  bool _opened = false;
  String? _error;
  ErrorDnaAdvice? _advice;
  List<UnitSummary> _units = const [];

  @override
  void initState() {
    super.initState();
    _restore();
  }

  Future<void> _restore() async {
    final attempt = widget.attempt;
    try {
      final user = await getIt<RemoteDataBase>().getMe();
      final advice = await ErrorDnaCache.load(user.id, attempt);
      if (advice == null || !mounted || _opened) return;
      setState(() {
        _advice = advice;
        _opened = true;
      });
      final curriculum = await getIt<GrammarRepository>().getCurriculum();
      if (!mounted || _loading) return;
      setState(() => _units = curriculum.dataOrNull?.units ?? const []);
    } catch (_) {
      // The cache is optional; analysis remains available.
    }
  }

  Future<void> _analyze() async {
    if (_loading) return;
    setState(() {
      _opened = true;
      _loading = true;
      _error = null;
    });
    final attempt = widget.attempt;
    final snapshot = ErrorDnaSnapshot.fromAttempt(attempt);
    try {
      final curriculum = await getIt<GrammarRepository>().getCurriculum();
      final units = curriculum.dataOrNull?.units ?? <UnitSummary>[];
      final advice = await AiService().analyzeErrorDna(
        snapshot.toRequest(units),
      );
      if (mounted) {
        setState(() {
          _units = units;
          _advice = advice;
          _loading = false;
        });
      }
      try {
        final user = await getIt<RemoteDataBase>().getMe();
        await ErrorDnaCache.save(user.id, attempt, advice);
      } catch (_) {
        // A local cache failure must not hide a successful AI result.
      }
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _error =
            'Could not load AI insights. You can still review the statistics below.';
        _loading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final snapshot = ErrorDnaSnapshot.fromAttempt(widget.attempt);
    final availableUnits = {for (final unit in _units) unit.id: unit};
    final validGrammar =
        _advice?.grammar.where(
          (item) =>
              availableUnits.containsKey(item.unitId) &&
              item.questionIds.any(
                (id) => snapshot.mistakes.any((m) => m.questionId == id),
              ),
        ) ??
        const Iterable<ErrorDnaGrammarRecommendation>.empty();

    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: colors.surface,
        border: Border.all(color: colors.outlineVariant),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Material(
        type: MaterialType.transparency,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Wrap(
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 12,
              runSpacing: 8,
              children: [
                Text(
                  'AI Error DNA',
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                FilledButton.icon(
                  onPressed: _loading ? null : _analyze,
                  icon: const Icon(Icons.auto_awesome, size: 18),
                  label: Text(_opened ? 'Analyze again' : 'Analyze errors'),
                ),
              ],
            ),
            if (!_opened) ...[
              const SizedBox(height: 8),
              const Text(
                'Review mistakes by Part, unanswered questions, and suggested next steps for this attempt.',
              ),
            ] else ...[
              const SizedBox(height: 16),
              for (final part in snapshot.parts) ...[
                _PartSummary(
                  part: part,
                  numbers: snapshot.numbers,
                  onTap: widget.onQuestionTap,
                ),
                const SizedBox(height: 10),
              ],
              if (snapshot.mistakes.length > 28)
                const Text(
                  'AI reviews up to 28 wrong answers; the statistics above include the full attempt.',
                ),
              if (_loading)
                const Padding(
                  padding: EdgeInsets.all(12),
                  child: Center(child: CircularProgressIndicator()),
                )
              else if (_error != null)
                Text(_error!, style: TextStyle(color: colors.error))
              else if (_advice != null) ...[
                const SizedBox(height: 8),
                Text(
                  'AI insights',
                  style: Theme.of(
                    context,
                  ).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 6),
                AiMarkdownText(_advice!.summary),
                if (_advice!.nextSteps.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  Text(
                    'What to study next',
                    style: Theme.of(context).textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  for (final step in _advice!.nextSteps)
                    Padding(
                      padding: const EdgeInsets.only(top: 6),
                      child: Text('• $step'),
                    ),
                ],
                if (validGrammar.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  Text(
                    'Recommended Grammar lessons',
                    style: Theme.of(context).textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  for (final item in validGrammar)
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text(availableUnits[item.unitId]!.title),
                      subtitle: Text(item.reason),
                      trailing: const Icon(Icons.arrow_forward_ios, size: 16),
                      onTap: () => context.push(grammarUnitPath(item.unitId)),
                    ),
                ],
              ],
            ],
          ],
        ),
      ),
    );
  }
}

class _PartSummary extends StatelessWidget {
  const _PartSummary({
    required this.part,
    required this.numbers,
    required this.onTap,
  });

  final ErrorDnaPart part;
  final Map<int, int> numbers;
  final ValueChanged<int> onTap;

  @override
  Widget build(BuildContext context) {
    final answered = part.correct + part.wrong.length;
    final rate = answered == 0
        ? '—'
        : '${(100 * part.correct / answered).round()}%';
    return ExpansionTile(
      tilePadding: EdgeInsets.zero,
      childrenPadding: const EdgeInsets.only(bottom: 8),
      title: Text('${part.label} · $rate correct among answered'),
      subtitle: Text(
        '${part.total} questions · ${part.correct} correct · ${part.wrong.length} wrong · ${part.unanswered.length} unanswered',
      ),
      children: [
        if (part.wrong.isNotEmpty)
          _QuestionLinks(
            label: 'Wrong',
            ids: part.wrong,
            numbers: numbers,
            onTap: onTap,
          ),
        if (part.unanswered.isNotEmpty)
          _QuestionLinks(
            label: 'Unanswered',
            ids: part.unanswered,
            numbers: numbers,
            onTap: onTap,
          ),
      ],
    );
  }
}

class _QuestionLinks extends StatelessWidget {
  const _QuestionLinks({
    required this.label,
    required this.ids,
    required this.numbers,
    required this.onTap,
  });

  final String label;
  final List<int> ids;
  final Map<int, int> numbers;
  final ValueChanged<int> onTap;

  @override
  Widget build(BuildContext context) => Wrap(
    crossAxisAlignment: WrapCrossAlignment.center,
    spacing: 4,
    children: [
      Text('$label:'),
      for (final id in ids)
        TextButton(
          onPressed: () => onTap(id),
          child: Text('Question ${numbers[id] ?? id}'),
        ),
    ],
  );
}
