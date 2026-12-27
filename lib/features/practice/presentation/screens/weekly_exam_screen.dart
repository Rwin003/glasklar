import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/widgets/ambient_background.dart';
import '../../../../core/widgets/bidi_text.dart';
import '../../../../core/widgets/glass_card.dart';
import '../../domain/entities/weekly_exam_models.dart';
import '../controllers/weekly_exam_controller.dart';

/// Guided 4-step Mini-Goethe Weekly Exam (`Lesen → Hören → Schreiben → Sprechen`).
class WeeklyExamScreen extends ConsumerStatefulWidget {
  const WeeklyExamScreen({super.key});

  @override
  ConsumerState<WeeklyExamScreen> createState() => _WeeklyExamScreenState();
}

class _WeeklyExamScreenState extends ConsumerState<WeeklyExamScreen> {
  final TextEditingController _schreibenController = TextEditingController();
  final TextEditingController _sprechenFallbackController =
      TextEditingController();

  static const List<String> _stepLabels = <String>[
    'Lesen',
    'Hören',
    'Schreiben',
    'Sprechen',
  ];

  @override
  void initState() {
    super.initState();
    Future<void>.microtask(() {
      if (mounted) {
        unawaited(
          ref.read(weeklyExamControllerProvider.notifier).generateExam(),
        );
      }
    });
  }

  @override
  void dispose() {
    _schreibenController.dispose();
    _sprechenFallbackController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(weeklyExamControllerProvider);
    final controller = ref.read(weeklyExamControllerProvider.notifier);

    return Scaffold(
      extendBodyBehindAppBar: true,
      appBar: AppBar(title: const Text('Mini-Goethe Weekly Exam')),
      body: AmbientBackground(
        child: SafeArea(
          child: state.isGenerating
              ? const Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      CircularProgressIndicator(),
                      SizedBox(height: AppSpacing.lg),
                      Text('Generating personalized 4-skill exam...'),
                    ],
                  ),
                )
              : state.blueprint == null
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(AppSpacing.xl),
                    child: GlassCard(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: <Widget>[
                          const Icon(
                            Icons.cloud_off_rounded,
                            size: 36,
                            color: AppColors.warning,
                          ),
                          const SizedBox(height: AppSpacing.md),
                          Text(
                            state.errorMessage ?? 'Could not generate exam.',
                            textAlign: TextAlign.center,
                          ),
                          const SizedBox(height: AppSpacing.lg),
                          FilledButton(
                            onPressed: controller.generateExam,
                            child: const Text('Try Again'),
                          ),
                        ],
                      ),
                    ),
                  ),
                )
              : Column(
                  children: <Widget>[
                    if (state.stepIndex < 4)
                      Padding(
                        padding: const EdgeInsets.fromLTRB(
                          AppSpacing.screenPadding,
                          AppSpacing.xs,
                          AppSpacing.screenPadding,
                          AppSpacing.sm,
                        ),
                        child: Row(
                          children: List<Widget>.generate(4, (index) {
                            final isActive = index == state.stepIndex;
                            final isDone = index < state.stepIndex;
                            return Expanded(
                              child: Padding(
                                padding: EdgeInsets.only(
                                  right: index == 3 ? 0 : 6,
                                ),
                                child: Container(
                                  padding: const EdgeInsets.symmetric(
                                    vertical: 8,
                                  ),
                                  decoration: BoxDecoration(
                                    color: isActive
                                        ? AppColors.primaryAccent.withValues(
                                            alpha: 0.22,
                                          )
                                        : (isDone
                                              ? AppColors.success.withValues(
                                                  alpha: 0.14,
                                                )
                                              : Colors.white.withValues(
                                                  alpha: 0.04,
                                                )),
                                    borderRadius: BorderRadius.circular(10),
                                    border: Border.all(
                                      color: isActive
                                          ? AppColors.primaryAccent
                                          : AppColors.glassBorder,
                                    ),
                                  ),
                                  child: Text(
                                    _stepLabels[index],
                                    textAlign: TextAlign.center,
                                    style: TextStyle(
                                      fontSize: 11.5,
                                      fontWeight: FontWeight.w600,
                                      color: isActive
                                          ? AppColors.textPrimary
                                          : (isDone
                                                ? AppColors.success
                                                : AppColors.textSecondary),
                                    ),
                                  ),
                                ),
                              ),
                            );
                          }),
                        ),
                      ),
                    if (state.errorMessage != null)
                      Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: AppSpacing.screenPadding,
                          vertical: 4,
                        ),
                        child: TranslucentListCard(
                          padding: const EdgeInsets.all(AppSpacing.md),
                          backgroundColor: AppColors.error.withValues(
                            alpha: 0.1,
                          ),
                          borderColor: AppColors.error.withValues(alpha: 0.35),
                          child: Text(
                            state.errorMessage!,
                            style: const TextStyle(fontSize: 12.5),
                          ),
                        ),
                      ),
                    Expanded(
                      child: ListView(
                        padding: const EdgeInsets.all(AppSpacing.screenPadding),
                        children: switch (state.stepIndex) {
                          0 => _buildLesen(state, controller),
                          1 => _buildHoeren(state, controller),
                          2 => _buildSchreiben(state, controller),
                          3 => _buildSprechen(state, controller),
                          _ => _buildSummary(context, state, controller),
                        },
                      ),
                    ),
                  ],
                ),
        ),
      ),
    );
  }

  List<Widget> _buildLesen(
    WeeklyExamState state,
    WeeklyExamController controller,
  ) {
    final bp = state.blueprint!;
    return <Widget>[
      GlassCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            const Text(
              'Lesen · Read the passage',
              style: TextStyle(
                fontWeight: FontWeight.w700,
                color: AppColors.primaryAccent,
              ),
            ),
            const SizedBox(height: AppSpacing.md),
            GermanText(
              bp.lesenPassageDe,
              style: const TextStyle(fontSize: 15, height: 1.55),
            ),
          ],
        ),
      ),
      const SizedBox(height: AppSpacing.lg),
      ...List<Widget>.generate(
        bp.lesenQuestions.length,
        (i) => _QuestionCard(
          index: i,
          question: bp.lesenQuestions[i],
          selectedOption: state.lesenAnswers[i],
          onSelected: (opt) => controller.selectLesenAnswer(i, opt),
        ),
      ),
      const SizedBox(height: AppSpacing.md),
      FilledButton(
        onPressed: () => controller.goToStep(1),
        child: const Text('Continue to Hören'),
      ),
    ];
  }

  List<Widget> _buildHoeren(
    WeeklyExamState state,
    WeeklyExamController controller,
  ) {
    final bp = state.blueprint!;
    return <Widget>[
      GlassCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            const Text(
              'Hören · Listen carefully (script hidden)',
              style: TextStyle(
                fontWeight: FontWeight.w700,
                color: AppColors.secondaryAccent,
              ),
            ),
            const SizedBox(height: AppSpacing.md),
            Row(
              children: <Widget>[
                Expanded(
                  child: FilledButton.icon(
                    onPressed: controller.playHoerenScript,
                    icon: const Icon(Icons.play_arrow_rounded),
                    label: Text(
                      state.hoerenReplayCount == 0
                          ? 'Play Audio'
                          : 'Replay (${state.hoerenReplayCount}x)',
                    ),
                  ),
                ),
                const SizedBox(width: AppSpacing.sm),
                IconButton.outlined(
                  tooltip: 'Stop audio',
                  onPressed: controller.stopHoerenScript,
                  icon: const Icon(Icons.stop_rounded),
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.md),
            Row(
              children: <Widget>[
                const Text(
                  'Speed:',
                  style: TextStyle(color: AppColors.textSecondary),
                ),
                const SizedBox(width: AppSpacing.sm),
                ChoiceChip(
                  selected: (state.hoerenSpeed - 0.85).abs() < 0.01,
                  showCheckmark: false,
                  label: const Text('0.85x'),
                  onSelected: (_) => controller.setHoerenSpeed(0.85),
                ),
                const SizedBox(width: AppSpacing.sm),
                ChoiceChip(
                  selected: (state.hoerenSpeed - 1.0).abs() < 0.01,
                  showCheckmark: false,
                  label: const Text('1.0x'),
                  onSelected: (_) => controller.setHoerenSpeed(1.0),
                ),
              ],
            ),
          ],
        ),
      ),
      const SizedBox(height: AppSpacing.lg),
      ...List<Widget>.generate(
        bp.hoerenQuestions.length,
        (i) => _QuestionCard(
          index: i,
          question: bp.hoerenQuestions[i],
          selectedOption: state.hoerenAnswers[i],
          onSelected: (opt) => controller.selectHoerenAnswer(i, opt),
        ),
      ),
      const SizedBox(height: AppSpacing.md),
      FilledButton(
        onPressed: () => controller.goToStep(2),
        child: const Text('Continue to Schreiben'),
      ),
    ];
  }

  List<Widget> _buildSchreiben(
    WeeklyExamState state,
    WeeklyExamController controller,
  ) {
    final bp = state.blueprint!;
    return <Widget>[
      GlassCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            const Text(
              'Schreiben · Writing Task',
              style: TextStyle(
                fontWeight: FontWeight.w700,
                color: AppColors.primaryAccent,
              ),
            ),
            const SizedBox(height: AppSpacing.sm),
            GermanText(
              bp.schreibenPromptDe,
              style: const TextStyle(fontSize: 15, height: 1.45),
            ),
            if (bp.schreibenBullets.isNotEmpty) ...<Widget>[
              const SizedBox(height: AppSpacing.md),
              ...bp.schreibenBullets.map(
                (bullet) => Padding(
                  padding: const EdgeInsets.only(bottom: 4),
                  child: GermanText(
                    '• $bullet',
                    style: const TextStyle(color: AppColors.textSecondary),
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
      const SizedBox(height: AppSpacing.lg),
      TextField(
        controller: _schreibenController,
        onChanged: controller.updateSchreibenText,
        maxLines: 7,
        decoration: const InputDecoration(
          hintText: 'Schreibe deine Antwort hier auf Deutsch...',
          alignLabelWithHint: true,
        ),
      ),
      const SizedBox(height: AppSpacing.lg),
      FilledButton.icon(
        onPressed: state.isGrading
            ? null
            : controller.gradeSchreibenAndContinue,
        icon: state.isGrading
            ? const SizedBox(
                width: 16,
                height: 16,
                child: CircularProgressIndicator(strokeWidth: 2),
              )
            : const Icon(Icons.auto_awesome_rounded),
        label: Text(
          state.isGrading ? 'Grading Schreiben...' : 'Grade & Continue',
        ),
      ),
    ];
  }

  List<Widget> _buildSprechen(
    WeeklyExamState state,
    WeeklyExamController controller,
  ) {
    final bp = state.blueprint!;
    return <Widget>[
      GlassCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            const Text(
              'Sprechen · 30–60s Voice Response',
              style: TextStyle(
                fontWeight: FontWeight.w700,
                color: AppColors.secondaryAccent,
              ),
            ),
            const SizedBox(height: AppSpacing.sm),
            GermanText(
              bp.sprechenPromptDe,
              style: const TextStyle(fontSize: 15, height: 1.45),
            ),
            if (bp.sprechenBullets.isNotEmpty) ...<Widget>[
              const SizedBox(height: AppSpacing.md),
              ...bp.sprechenBullets.map(
                (bullet) => Padding(
                  padding: const EdgeInsets.only(bottom: 4),
                  child: GermanText(
                    '• $bullet',
                    style: const TextStyle(color: AppColors.textSecondary),
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
      const SizedBox(height: AppSpacing.xl),
      Center(
        child: Column(
          children: <Widget>[
            GestureDetector(
              onTap: state.isGrading
                  ? null
                  : () {
                      unawaited(HapticFeedback.mediumImpact());
                      if (state.isRecording) {
                        unawaited(controller.stopSprechenRecording());
                      } else {
                        unawaited(controller.startSprechenRecording());
                      }
                    },
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 220),
                width: 88,
                height: 88,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color:
                      (state.isRecording
                              ? AppColors.error
                              : AppColors.primaryAccent)
                          .withValues(alpha: 0.2),
                  border: Border.all(
                    color: state.isRecording
                        ? AppColors.error
                        : AppColors.primaryAccent,
                    width: 2,
                  ),
                ),
                child: Icon(
                  state.isRecording ? Icons.stop_rounded : Icons.mic_rounded,
                  size: 38,
                  color: state.isRecording
                      ? AppColors.error
                      : AppColors.primaryAccent,
                ),
              ),
            ),
            const SizedBox(height: AppSpacing.sm),
            Text(
              state.isRecording
                  ? 'Recording ${state.recordingSeconds}s / 60s'
                  : (state.recordedAudio != null
                        ? 'Clip ready (${state.recordingSeconds}s) · Tap to re-record'
                        : 'Tap mic to record'),
              style: const TextStyle(color: AppColors.textSecondary),
            ),
          ],
        ),
      ),
      const SizedBox(height: AppSpacing.xl),
      TextField(
        controller: _sprechenFallbackController,
        onChanged: controller.updateSprechenFallback,
        maxLines: 3,
        decoration: const InputDecoration(
          labelText: 'Optional text fallback (if no mic)',
          hintText: 'Write what you would say in German...',
        ),
      ),
      const SizedBox(height: AppSpacing.lg),
      FilledButton.icon(
        onPressed: state.isGrading ? null : controller.submitSprechenAndFinish,
        icon: state.isGrading
            ? const SizedBox(
                width: 16,
                height: 16,
                child: CircularProgressIndicator(strokeWidth: 2),
              )
            : const Icon(Icons.check_circle_outline_rounded),
        label: Text(
          state.isGrading
              ? 'Evaluating Speaking...'
              : 'Submit Speaking & Finish',
        ),
      ),
    ];
  }

  List<Widget> _buildSummary(
    BuildContext context,
    WeeklyExamState state,
    WeeklyExamController controller,
  ) {
    final exam = state.savedExam;
    final avg = exam?.averageScore.round() ?? 0;

    return <Widget>[
      GlassCard(
        child: Column(
          children: <Widget>[
            Text(
              'Exam Complete!',
              style: Theme.of(context).textTheme.headlineSmall
                  ?.copyWith(fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: AppSpacing.sm),
            Text(
              '$avg%',
              style: const TextStyle(
                fontSize: 48,
                fontWeight: FontWeight.w700,
                color: AppColors.primaryAccent,
              ),
            ),
            const SizedBox(height: AppSpacing.md),
            if (exam != null)
              Wrap(
                spacing: 8,
                runSpacing: 8,
                alignment: WrapAlignment.center,
                children: <Widget>[
                  _ScoreChip(label: 'Lesen', score: exam.lesenScore),
                  _ScoreChip(label: 'Hören', score: exam.hoerenScore),
                  _ScoreChip(label: 'Schreiben', score: exam.schreibenScore),
                  _ScoreChip(label: 'Sprechen', score: exam.sprechenScore),
                ],
              ),
          ],
        ),
      ),
      const SizedBox(height: AppSpacing.lg),
      if (state.blueprint != null) ...<Widget>[
        TranslucentListCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              const Text(
                'Hören Transcript (revealed)',
                style: TextStyle(fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: AppSpacing.xs),
              GermanText(
                state.blueprint!.hoerenScriptDe,
                style: const TextStyle(
                  color: AppColors.textSecondary,
                  height: 1.45,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: AppSpacing.md),
      ],
      if (state.schreibenEval != null) ...<Widget>[
        _EvalCard(title: 'Schreiben Feedback', eval: state.schreibenEval!),
        const SizedBox(height: AppSpacing.md),
      ],
      if (state.sprechenEval != null) ...<Widget>[
        _EvalCard(title: 'Sprechen Feedback', eval: state.sprechenEval!),
        const SizedBox(height: AppSpacing.md),
      ],
      if (state.allMissedVocab.isNotEmpty) ...<Widget>[
        FilledButton.icon(
          onPressed: () async {
            final res = await controller.importMissedVocabToLeitner();
            if (!context.mounted) {
              return;
            }
            final summary = res.valueOrNull;
            if (summary != null) {
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  content: Text(
                    'Imported ${summary.addedCount} missed words to Leitner Box 1 (${summary.skippedCount} skipped).',
                  ),
                ),
              );
            }
          },
          icon: const Icon(Icons.library_add_rounded),
          label: Text(
            'Import Missed Vocab (${state.allMissedVocab.length}) to Box 1',
          ),
        ),
        const SizedBox(height: AppSpacing.sm),
      ],
      OutlinedButton(
        onPressed: () => Navigator.of(context).pop(),
        child: const Text('Back to Practice'),
      ),
    ];
  }
}

class _QuestionCard extends StatelessWidget {
  const _QuestionCard({
    required this.index,
    required this.question,
    required this.selectedOption,
    required this.onSelected,
  });

  final int index;
  final ExamQuestion question;
  final int? selectedOption;
  final ValueChanged<int> onSelected;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.md),
      child: TranslucentListCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            GermanText(
              '${index + 1}. ${question.promptDe}',
              style: const TextStyle(
                fontWeight: FontWeight.w600,
                fontSize: 14.5,
              ),
            ),
            const SizedBox(height: AppSpacing.sm),
            ...List<Widget>.generate(question.options.length, (optIdx) {
              final isSelected = selectedOption == optIdx;
              return Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: InkWell(
                  onTap: () => onSelected(optIdx),
                  borderRadius: BorderRadius.circular(10),
                  child: Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(
                      horizontal: AppSpacing.md,
                      vertical: 10,
                    ),
                    decoration: BoxDecoration(
                      color: isSelected
                          ? AppColors.primaryAccent.withValues(alpha: 0.2)
                          : Colors.white.withValues(alpha: 0.04),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(
                        color: isSelected
                            ? AppColors.primaryAccent
                            : AppColors.glassBorder,
                      ),
                    ),
                    child: GermanText(
                      question.options[optIdx],
                      style: TextStyle(
                        color: isSelected
                            ? AppColors.textPrimary
                            : AppColors.textSecondary,
                      ),
                    ),
                  ),
                ),
              );
            }),
          ],
        ),
      ),
    );
  }
}

class _ScoreChip extends StatelessWidget {
  const _ScoreChip({required this.label, required this.score});

  final String label;
  final int score;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.06),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.glassBorder),
      ),
      child: Text(
        '$label: $score%',
        style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600),
      ),
    );
  }
}

class _EvalCard extends StatelessWidget {
  const _EvalCard({required this.title, required this.eval});

  final String title;
  final SkillEvaluation eval;

  @override
  Widget build(BuildContext context) {
    return TranslucentListCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Row(
            children: <Widget>[
              Expanded(
                child: Text(
                  title,
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
              ),
              Text(
                '${eval.score}%',
                style: const TextStyle(
                  fontWeight: FontWeight.w700,
                  color: AppColors.primaryAccent,
                ),
              ),
            ],
          ),
          if (eval.transcriptDe != null &&
              eval.transcriptDe!.isNotEmpty) ...<Widget>[
            const SizedBox(height: AppSpacing.sm),
            GermanText(
              'Transcript: ${eval.transcriptDe!}',
              style: const TextStyle(
                fontSize: 13,
                color: AppColors.textSecondary,
              ),
            ),
          ],
          if (eval.correctedDe != null &&
              eval.correctedDe!.isNotEmpty) ...<Widget>[
            const SizedBox(height: AppSpacing.sm),
            GermanText(
              eval.correctedDe!,
              style: const TextStyle(fontSize: 13.5, color: AppColors.success),
            ),
          ],
          const SizedBox(height: AppSpacing.sm),
          PersianText(
            eval.feedbackFa,
            fontSize: 13.5,
            color: AppColors.textSecondary,
          ),
        ],
      ),
    );
  }
}
