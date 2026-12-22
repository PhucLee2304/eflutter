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
  List<StudyPlanRecurringError> _partResults = const [];
  String? _error;
  bool _loadError = false;
  String? _cacheKey;
  String? _signature;
  int? _userId;
  bool _checking = true;
  bool _creating = false;
  bool _hadPlan = false;

  @override
  void initState() {
    super.initState();
    _check();
  }

  String _signatureOf(ExamAttemptPage page, List<List<int>> dnaRevisions) =>
      jsonEncode({
        'total': page.total,
        'attempts': [
          for (final a in page.attempts)
            [a.id, a.updatedAt?.toIso8601String(), a.score],
        ],
        if (dnaRevisions.isNotEmpty) 'errorDna': dnaRevisions,
      });

  Future<String> _currentSignature(ExamAttemptPage page, int userId) async {
    final revisions = <List<int>>[];
    for (final attempt in page.attempts) {
      final revision = await ErrorDnaCache.revision(userId, attempt.id);
      if (revision != null) revisions.add([attempt.id, revision]);
    }
    return _signatureOf(page, revisions);
  }

  Future<void> _check() async {
    setState(() {
      _checking = true;
      _error = null;
      _loadError = false;
      _page = null;
      _plan = null;
      _partResults = const [];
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
      final user = await getIt<RemoteDataBase>().getMe();
      final signature = await _currentSignature(page, user.id);
      final cacheKey = 'personalStudyPlan:v4:${user.id}:${widget.examType}';
      final raw = (await SharedPreferences.getInstance()).getString(cacheKey);
      PersonalStudyPlan? cached;
      var hadPlan = false;
      var partResults = <StudyPlanRecurringError>[];
      if (raw != null) {
        try {
          final entry = jsonDecode(raw) as Map<String, dynamic>;
          hadPlan = entry['plan'] is Map<String, dynamic>;
          if (entry['signature'] == signature && hadPlan) {
            cached = PersonalStudyPlan.fromJson(
              entry['plan'] as Map<String, dynamic>,
            );
            partResults = (entry['partResults'] as List<dynamic>? ?? const [])
                .whereType<Map<String, dynamic>>()
                .map(StudyPlanRecurringError.fromJson)
                .toList();
            if (partResults.isEmpty) {
              partResults =
                  (entry['recurringErrors'] as List<dynamic>? ?? const [])
                      .whereType<Map<String, dynamic>>()
                      .map(StudyPlanRecurringError.fromJson)
                      .toList();
            }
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
        _userId = user.id;
        _plan = cached;
        _partResults = partResults;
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
      final savedDna = <int, ErrorDnaAdvice>{};
      final userId = _userId;
      final signature = userId == null
          ? _signature
          : await _currentSignature(page, userId);
      if (userId != null) {
        for (final attempt in attempts) {
          final advice = await ErrorDnaCache.load(userId, attempt);
          if (advice != null) savedDna[attempt.id] = advice;
        }
      }
      final plan = await AiService().createStudyPlan(
        evidence.toRequest(
          curriculum.dataOrNull?.units ?? const [],
          errorDnaByAttempt: savedDna,
        ),
      );
      if (plan.overview.trim().isEmpty || plan.steps.isEmpty) {
        throw StateError('Empty study plan');
      }
      final key = _cacheKey;
      if (key != null) {
        await (await SharedPreferences.getInstance()).setString(
          key,
          jsonEncode({
            'signature': signature,
            'plan': plan.toJson(),
            'partResults': evidence.partResults
                .map((item) => item.toJson())
                .toList(),
          }),
        );
      }
      if (!mounted) return;
      setState(() {
        _plan = plan;
        _signature = signature;
        _partResults = evidence.partResults;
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
    final partByCode = {for (final item in _partResults) item.part: item};
    final partResults = widget.examType == 'TOEIC' && plan != null
        ? [
            for (var part = 1; part <= 7; part++)
              partByCode['$part'] ?? StudyPlanRecurringError('$part'),
          ]
        : _partResults;
    return Container(
      width: double.infinity,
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
              if (page != null && enough)
                FilledButton.icon(
                  onPressed: _creating || _checking ? null : _create,
                  icon: const Icon(Icons.auto_awesome, size: 18),
                  label: Text(
                    _hadPlan || plan != null
                        ? 'Update study plan'
                        : 'Create study plan',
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
            const SizedBox(height: 16),
            Text(
              'Your mock test history',
              style: Theme.of(
                context,
              ).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 6),
            Text(
              page.total == 0
                  ? 'You have not completed a full ${widget.examType} mock test yet.'
                  : 'You have completed ${page.total} full ${widget.examType} mock ${page.total == 1 ? 'test' : 'tests'}. '
                        'This summary uses your ${attempts.length} most recent ${attempts.length == 1 ? 'test' : 'tests'}.',
            ),
            if (page.bestScore != null)
              Text(
                'Your highest score across all full ${widget.examType} tests is '
                '${_score(page.bestScore!)} out of ${widget.examType == 'THPT' ? '10' : '990'}.',
              ),
            if (!enough)
              Padding(
                padding: const EdgeInsets.only(top: 10),
                child: Text(
                  'Complete ${3 - attempts.length} more full ${widget.examType} mock ${3 - attempts.length == 1 ? 'test' : 'tests'} to create a personalized study plan. '
                  'Each test needs to cover the full exam and have a final score.',
                ),
              )
            else ...[
              const SizedBox(height: 14),
              Text(
                'What your scores show',
                style: Theme.of(
                  context,
                ).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 6),
              Text(
                'Your latest ${_testCount(evidence.recentCount)} averaged '
                '${_score(evidence.recentAverage!)} points, compared with '
                '${_score(evidence.olderAverage!)} points across the previous '
                '${_testCount(evidence.olderCount)}.',
              ),
              Text(_trendObservation(evidence.trend)),
              if (attempts.length < 6)
                const Text(
                  'This is an early comparison based on fewer than six tests, so the pattern may change as you complete more exams.',
                ),
              if (evidence.repeatedExam)
                const Padding(
                  padding: EdgeInsets.only(top: 8),
                  child: Text(
                    'Some of these tests used the same exam. A higher score may partly reflect answers you remember, so try a new exam to check your progress.',
                  ),
                ),
              if (plan != null && partResults.isNotEmpty) ...[
                const SizedBox(height: 14),
                Text(
                  'Results by Part',
                  style: Theme.of(
                    context,
                  ).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 6),
                for (final item in partResults)
                  Text(_mistakeSummary(item, attempts.length)),
                const SizedBox(height: 4),
                Text(
                  partResults.every((part) => part.attempts == 0)
                      ? 'No incorrect or unanswered questions in these tests.'
                      : partResults.any((part) => part.attempts > 1)
                      ? 'Some Parts had errors in more than one test, so they may be worth reviewing first.'
                      : 'These questions are worth reviewing, but there is not yet a repeated pattern across tests.',
                ),
              ],
            ],
          ],
          if (plan != null) ...[
            const SizedBox(height: 16),
            Text(
              'Personalized advice',
              style: Theme.of(
                context,
              ).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 6),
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

String _testCount(int count) => '$count ${count == 1 ? 'test' : 'tests'}';

String _trendObservation(String trend) => switch (trend) {
  'rising' =>
    'Your recent scores are higher, which suggests progress. Keep practicing to see whether this improvement continues.',
  'falling' =>
    'Your recent scores are lower. Reviewing the questions you missed may help you identify what changed.',
  'stable' =>
    'Your scores have been fairly steady. Focus on the questions you missed to find a useful next step.',
  _ => 'There are not enough results yet to describe a score trend.',
};

String _areaName(String part) {
  final number = RegExp(r'\d+$').firstMatch(part)?.group(0);
  if (number != null) return 'Part $number';
  final name = part.trim().replaceAll('_', ' ').toLowerCase();
  if (name.isEmpty) return 'this section';
  return '${name[0].toUpperCase()}${name.substring(1)}';
}

String _mistakeSummary(StudyPlanRecurringError item, int totalTests) {
  final coveredTests = item.testedAttempts > 0
      ? item.testedAttempts
      : totalTests;
  if (item.wrong == 0 && item.unanswered == 0) {
    return 'In ${_areaName(item.part)}, there were no incorrect or unanswered questions across $coveredTests tests.';
  }
  final counts = [
    if (item.wrong > 0)
      '${(item.wrong / coveredTests).toStringAsFixed(1)} incorrect answers',
    if (item.unanswered > 0)
      '${(item.unanswered / coveredTests).toStringAsFixed(1)} unanswered questions',
  ];
  final answered = item.total - item.unanswered;
  final wrongRate = item.total == 0
      ? ''
      : answered > 0
      ? ' (${(item.wrong * 100 / answered).toStringAsFixed(1)}% incorrect among answered questions)'
      : ' (no questions were answered)';
  return 'In ${_areaName(item.part)}, you averaged ${counts.join(' and ')} per test$wrongRate; '
      'errors appeared in ${item.attempts} of the $coveredTests tests covering this Part.';
}
