import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:eflutter/core/base/remote_data_base.dart';
import 'package:eflutter/core/di/injection.dart';
import 'package:eflutter/data/models/error_dna.dart';
import 'package:eflutter/data/models/exam_attempt.dart';
import 'package:eflutter/data/models/exam_attempt_page.dart';
import 'package:eflutter/data/models/personal_study_plan.dart';
import 'package:eflutter/data/repositories/grammar_repository.dart';
import 'package:eflutter/data/services/ai_service.dart';
import 'package:eflutter/presentation/ai/ai_markdown_text.dart';
import 'package:eflutter/presentation/app/navigation/app_routes.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';

class PersonalStudyPlanCard extends StatefulWidget {
  const PersonalStudyPlanCard({super.key, required this.examType});

  final String examType;

  @override
  State<PersonalStudyPlanCard> createState() => _PersonalStudyPlanCardState();
}

class _PersonalStudyPlanCardState extends State<PersonalStudyPlanCard> {
  ExamAttemptPage? _page;
  PersonalStudyPlan? _plan;
  List<StudyPlanRecurringError> _recurringErrors = const [];
  String? _error;
  bool _loadError = false;
  String? _cacheKey;
  String? _signature;
  bool _checking = true;
  bool _creating = false;
  bool _hadPlan = false;

  @override
  void initState() {
    super.initState();
    _check();
  }

  String _signatureOf(ExamAttemptPage page) => jsonEncode({
    'total': page.total,
    'attempts': [
      for (final a in page.attempts)
        [a.id, a.updatedAt?.toIso8601String(), a.score],
    ],
  });

  Future<void> _check() async {
    setState(() {
      _checking = true;
      _error = null;
      _loadError = false;
      _page = null;
      _plan = null;
      _recurringErrors = const [];
    });
    try {
      final response = await getIt<Dio>().get(
        '/exams/api/v1/attempts',
        queryParameters: {
          'status': 'SUBMITTED',
          'mode': 'TEST',
          'fullOnly': true,
          'examType': widget.examType,
          'page': 1,
          'pageSize': 6,
        },
      );
      final page = ExamAttemptPage.fromResponse(
        response.data,
        requestedPage: 1,
      );
      if (page.attempts.any((a) => !_isFullTest(a))) {
        throw StateError('Unexpected attempt in full test history');
      }
      final signature = _signatureOf(page);
      final user = await getIt<RemoteDataBase>().getMe();
      final cacheKey = 'personalStudyPlan:v1:${user.id}:${widget.examType}';
      final raw = (await SharedPreferences.getInstance()).getString(cacheKey);
      PersonalStudyPlan? cached;
      var hadPlan = false;
      var recurringErrors = <StudyPlanRecurringError>[];
      if (raw != null) {
        try {
          final entry = jsonDecode(raw) as Map<String, dynamic>;
          hadPlan = entry['plan'] is Map<String, dynamic>;
          if (entry['signature'] == signature && hadPlan) {
            cached = PersonalStudyPlan.fromJson(
              entry['plan'] as Map<String, dynamic>,
            );
            recurringErrors =
                (entry['recurringErrors'] as List<dynamic>? ?? const [])
                    .whereType<Map<String, dynamic>>()
                    .map(StudyPlanRecurringError.fromJson)
                    .toList();
          }
        } catch (_) {
          // Ignore an invalid local cache and offer a fresh plan.
        }
      }
      if (!mounted) return;
      setState(() {
        _page = page;
        _signature = signature;
        _cacheKey = cacheKey;
        _plan = cached;
        _recurringErrors = recurringErrors;
        _hadPlan = hadPlan;
        _checking = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _error = 'Could not load full mock tests. Please try again.';
        _loadError = true;
        _checking = false;
      });
    }
  }

  Future<void> _create() async {
    final page = _page;
    if (_creating || page == null || page.attempts.length < 3) return;
    setState(() {
      _creating = true;
      _error = null;
      _loadError = false;
    });
    try {
      final remote = getIt<RemoteDataBase>();
      final histories = await Future.wait(
        page.attempts.map((a) => remote.getAttemptHistory(a.id)),
      );
      final attempts = <ExamAttempt>[];
      for (final attempt in histories) {
        if (!_isFullTest(attempt) ||
            ErrorDnaSnapshot.fromAttempt(attempt).parts.isEmpty) {
          throw StateError('Invalid full test history');
        }
        attempts.add(attempt);
      }
      final curriculum = await getIt<GrammarRepository>().getCurriculum();
      final evidence = StudyPlanEvidence(widget.examType, attempts);
      final plan = await AiService().createStudyPlan(
        evidence.toRequest(curriculum.dataOrNull?.units ?? const []),
      );
      if (plan.overview.trim().isEmpty || plan.steps.isEmpty) {
        throw StateError('Empty study plan');
      }
      final key = _cacheKey;
      if (key != null) {
        await (await SharedPreferences.getInstance()).setString(
          key,
          jsonEncode({
            'signature': _signature,
            'plan': plan.toJson(),
            'recurringErrors': evidence.recurringErrors
                .map((item) => item.toJson())
                .toList(),
          }),
        );
      }
      if (!mounted) return;
      setState(() {
        _plan = plan;
        _recurringErrors = evidence.recurringErrors;
        _hadPlan = true;
        _creating = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _error = 'Could not create the study plan. Please try again.';
        _loadError = false;
        _creating = false;
      });
    }
  }

  bool _isFullTest(ExamAttempt a) =>
      a.mode == 'TEST' &&
      a.status == 'SUBMITTED' &&
      a.exam?.type.toUpperCase() == widget.examType &&
      (a.section == null || a.section == 'FULL') &&
      a.parts.isEmpty &&
      a.score != null;

  @override
  Widget build(BuildContext context) {
    final page = _page;
    final attempts = page?.attempts ?? const <ExamAttempt>[];
    final evidence = StudyPlanEvidence(widget.examType, attempts);
    final colors = Theme.of(context).colorScheme;
    final enough = attempts.length >= 3;
    final plan = _plan;
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: colors.surface,
        border: Border.all(color: colors.outlineVariant),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 12,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(
                'Personal Study Plan · ${widget.examType}',
                style: Theme.of(
                  context,
                ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
              ),
              if (page != null && enough && plan == null)
                FilledButton.icon(
                  onPressed: _creating || _checking ? null : _create,
                  icon: const Icon(Icons.auto_awesome, size: 18),
                  label: Text(
                    _hadPlan ? 'Update study plan' : 'Create study plan',
                  ),
                ),
            ],
          ),
          if (_checking || _creating) ...[
            const SizedBox(height: 12),
            const LinearProgressIndicator(),
          ],
          if (_error != null) ...[
            const SizedBox(height: 12),
            Text(_error!, style: TextStyle(color: colors.error)),
            if (_loadError && !_creating)
              TextButton(
                onPressed: _check,
                child: const Text('Retry loading tests'),
              ),
          ],
          if (page != null) ...[
            const SizedBox(height: 12),
            Text(
              '${page.total} full ${widget.examType} mock tests · using ${attempts.length} most recent',
            ),
            if (page.bestScore != null)
              Text(
                'Personal best across all full tests: ${_score(page.bestScore!)}',
              ),
            if (!enough)
              const Padding(
                padding: EdgeInsets.only(top: 8),
                child: Text(
                  'Complete at least 3 full mock tests of this type to create a study plan.',
                ),
              )
            else ...[
              const SizedBox(height: 8),
              Text(
                attempts.length < 6
                    ? 'Limited data · trend is tentative'
                    : 'Trend based on 6 recent full tests',
              ),
              if (evidence.repeatedExam)
                const Padding(
                  padding: EdgeInsets.only(top: 6),
                  child: Text(
                    'Repeated exam detected. Higher scores may partly reflect remembered answers.',
                  ),
                ),
              const SizedBox(height: 8),
              Text('Score trend: ${_trendLabel(evidence.trend)}'),
              if (evidence.olderAverage != null)
                Text(
                  'Recent ${evidence.recentCount} avg ${_score(evidence.recentAverage!)} · '
                  'previous ${evidence.olderCount} avg ${_score(evidence.olderAverage!)}',
                ),
              if (_recurringErrors.isNotEmpty) ...[
                const SizedBox(height: 12),
                Text(
                  'Recurring mistakes',
                  style: Theme.of(context).textTheme.titleSmall,
                ),
                for (final item in _recurringErrors.take(4))
                  Text(
                    'Part ${item.part}: ${item.attempts}/${attempts.length} tests · '
                    '${item.wrong} wrong · ${item.unanswered} unanswered',
                  ),
              ],
            ],
          ],
          if (plan != null) ...[
            const SizedBox(height: 16),
            AiMarkdownText(plan.overview),
            const SizedBox(height: 12),
            Text(
              'Study order',
              style: Theme.of(
                context,
              ).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700),
            ),
            for (var i = 0; i < plan.steps.length; i++) ...[
              const SizedBox(height: 8),
              Text(
                '${i + 1}. ${plan.steps[i].title}',
                style: const TextStyle(fontWeight: FontWeight.w600),
              ),
              AiMarkdownText(plan.steps[i].reason),
              if (plan.steps[i].grammarUnitId case final id?)
                TextButton.icon(
                  onPressed: () => context.push(grammarUnitPath(id)),
                  icon: const Icon(Icons.menu_book_outlined, size: 17),
                  label: const Text('Open Grammar lesson'),
                ),
            ],
          ],
        ],
      ),
    );
  }

  String _score(double value) =>
      value.toStringAsFixed(widget.examType == 'THPT' ? 1 : 0);
}

String _trendLabel(String trend) => switch (trend) {
  'rising' => 'Rising',
  'falling' => 'Falling',
  'stable' => 'Mostly stable',
  _ => 'Not enough data',
};
