import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/providers/core_providers.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/utils/german_article_helper.dart';
import '../../../../core/widgets/ambient_background.dart';
import '../../../../core/widgets/article_badge.dart';
import '../../../../core/widgets/bidi_text.dart';
import '../../../../core/widgets/glass_card.dart';
import '../../domain/entities/leitner_card.dart';
import '../../domain/services/leitner_srs_scheduler.dart';
import '../controllers/vocab_controller.dart';

/// Interactive 5-box Leitner review session with flippable glass flashcards.
class LeitnerReviewScreen extends ConsumerStatefulWidget {
  const LeitnerReviewScreen({required this.initialCards, super.key});

  final List<LeitnerCard> initialCards;

  @override
  ConsumerState<LeitnerReviewScreen> createState() =>
      _LeitnerReviewScreenState();
}

class _LeitnerReviewScreenState extends ConsumerState<LeitnerReviewScreen>
    with SingleTickerProviderStateMixin {
  late final AnimationController _flipController;
  late final List<LeitnerCard> _queue;

  int _currentIndex = 0;
  int _knownCount = 0;
  int _againCount = 0;
  bool _isFlipped = false;
  double _dragOffsetX = 0;
  bool _isSubmitting = false;

  @override
  void initState() {
    super.initState();
    _queue = List<LeitnerCard>.of(widget.initialCards);
    _flipController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 360),
    );
  }

  @override
  void dispose() {
    _flipController.dispose();
    super.dispose();
  }

  void _toggleFlip() {
    unawaited(HapticFeedback.selectionClick());
    if (_isFlipped) {
      unawaited(_flipController.reverse());
    } else {
      unawaited(_flipController.forward());
    }
    setState(() => _isFlipped = !_isFlipped);
  }

  Future<void> _submitDecision({required bool known}) async {
    if (_isSubmitting || _currentIndex >= _queue.length) {
      return;
    }
    setState(() => _isSubmitting = true);
    unawaited(
      known ? HapticFeedback.mediumImpact() : HapticFeedback.lightImpact(),
    );

    final card = _queue[_currentIndex];
    await ref
        .read(vocabControllerProvider.notifier)
        .reviewCard(card: card, known: known);

    if (!mounted) {
      return;
    }

    _flipController.reset();
    setState(() {
      if (known) {
        _knownCount++;
      } else {
        _againCount++;
      }
      _currentIndex++;
      _isFlipped = false;
      _dragOffsetX = 0;
      _isSubmitting = false;
    });
  }

  void _speakCard(LeitnerCard card) {
    final speed = ref.read(preferencesServiceProvider).ttsSpeed;
    unawaited(
      ref.read(ttsServiceProvider).speak(card.displayGerman, speed: speed),
    );
  }

  @override
  Widget build(BuildContext context) {
    final total = _queue.length;
    final isDone = _currentIndex >= total;

    return Scaffold(
      extendBodyBehindAppBar: true,
      appBar: AppBar(
        title: Text(
          isDone ? 'Review Complete' : 'Review ${_currentIndex + 1} / $total',
        ),
      ),
      body: AmbientBackground(
        child: SafeArea(
          child: isDone
              ? _SessionCompleteView(
                  knownCount: _knownCount,
                  againCount: _againCount,
                  onDone: () => Navigator.of(context).pop(),
                )
              : _buildReviewBody(context, _queue[_currentIndex], total),
        ),
      ),
    );
  }

  Widget _buildReviewBody(BuildContext context, LeitnerCard card, int total) {
    final progress = total > 0 ? (_currentIndex / total).clamp(0.0, 1.0) : 0.0;
    final swipeStrength = (_dragOffsetX.abs() / 130).clamp(0.0, 1.0);
    final isSwipingRight = _dragOffsetX > 18;
    final isSwipingLeft = _dragOffsetX < -18;

    return Padding(
      padding: const EdgeInsets.all(AppSpacing.screenPadding),
      child: Column(
        children: <Widget>[
          ClipRRect(
            borderRadius: BorderRadius.circular(999),
            child: LinearProgressIndicator(
              value: progress,
              minHeight: 5,
              backgroundColor: Colors.white.withValues(alpha: 0.08),
              valueColor: const AlwaysStoppedAnimation<Color>(
                AppColors.primaryAccent,
              ),
            ),
          ),
          const SizedBox(height: AppSpacing.md),
          Row(
            children: <Widget>[
              Text(
                'Box ${card.box} · ${LeitnerSrsScheduler.intervalDaysForBox(card.box)}d',
                style: Theme.of(context).textTheme.labelMedium?.copyWith(
                  color: AppColors.textSecondary,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const Spacer(),
              if (card.lektionNumber != null)
                Text(
                  'Lektion ${card.lektionNumber}',
                  style: Theme.of(context).textTheme.labelMedium
                      ?.copyWith(color: AppColors.primaryAccent),
                ),
            ],
          ),
          const SizedBox(height: AppSpacing.lg),
          Expanded(
            child: GestureDetector(
              onTap: _toggleFlip,
              onHorizontalDragUpdate: (details) {
                setState(() => _dragOffsetX += details.delta.dx);
              },
              onHorizontalDragEnd: (details) {
                final velocity = details.primaryVelocity ?? 0;
                if (_dragOffsetX > 95 || velocity > 550) {
                  unawaited(_submitDecision(known: true));
                } else if (_dragOffsetX < -95 || velocity < -550) {
                  unawaited(_submitDecision(known: false));
                } else {
                  setState(() => _dragOffsetX = 0);
                }
              },
              child: Transform.translate(
                offset: Offset(_dragOffsetX, 0),
                child: Transform.rotate(
                  angle: (_dragOffsetX / 900).clamp(-0.18, 0.18),
                  child: AnimatedBuilder(
                    animation: _flipController,
                    builder: (context, _) {
                      final angle = _flipController.value * math.pi;
                      final showingBack = angle > math.pi / 2;
                      final borderColor = isSwipingRight
                          ? AppColors.success.withValues(
                              alpha: 0.25 + 0.55 * swipeStrength,
                            )
                          : isSwipingLeft
                          ? AppColors.error.withValues(
                              alpha: 0.25 + 0.55 * swipeStrength,
                            )
                          : AppColors.glassBorder;

                      return Transform(
                        alignment: Alignment.center,
                        transform: Matrix4.identity()
                          ..setEntry(3, 2, 0.0012)
                          ..rotateY(angle),
                        child: showingBack
                            ? Transform(
                                alignment: Alignment.center,
                                transform: Matrix4.identity()..rotateY(math.pi),
                                child: _FlashcardBack(
                                  card: card,
                                  borderColor: borderColor,
                                  onSpeak: () => _speakCard(card),
                                ),
                              )
                            : _FlashcardFront(
                                card: card,
                                borderColor: borderColor,
                                onSpeak: () => _speakCard(card),
                              ),
                      );
                    },
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: AppSpacing.xl),
          // Swipe / tap controls
          Row(
            children: <Widget>[
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: _isSubmitting
                      ? null
                      : () => _submitDecision(known: false),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: AppColors.error,
                    side: BorderSide(
                      color: AppColors.error.withValues(alpha: 0.45),
                    ),
                  ),
                  icon: const Icon(Icons.replay_rounded),
                  label: const Text('Again (Box 1)'),
                ),
              ),
              const SizedBox(width: AppSpacing.md),
              Expanded(
                child: FilledButton.icon(
                  onPressed: _isSubmitting
                      ? null
                      : () => _submitDecision(known: true),
                  style: FilledButton.styleFrom(
                    backgroundColor: AppColors.success,
                    foregroundColor: AppColors.background,
                  ),
                  icon: const Icon(Icons.check_rounded),
                  label: Text(
                    'Known (Box ${LeitnerSrsScheduler.nextBox(currentBox: card.box, known: true)})',
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.sm),
          Text(
            'Tap card to flip · Swipe right if known, left to repeat',
            style: Theme.of(context).textTheme.bodySmall
                ?.copyWith(color: AppColors.textMuted),
          ),
        ],
      ),
    );
  }
}

class _FlashcardFront extends StatelessWidget {
  const _FlashcardFront({
    required this.card,
    required this.borderColor,
    required this.onSpeak,
  });

  final LeitnerCard card;
  final Color borderColor;
  final VoidCallback onSpeak;

  @override
  Widget build(BuildContext context) {
    final article = GermanArticle.tryParse(card.article);
    final textTheme = Theme.of(context).textTheme;

    return GlassCard(
      borderColor: borderColor,
      padding: const EdgeInsets.all(AppSpacing.xxl),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: <Widget>[
          if (article != null) ...<Widget>[
            ArticleBadge(article: article),
            const SizedBox(height: AppSpacing.md),
          ],
          GermanText(
            card.word,
            textAlign: TextAlign.center,
            style: textTheme.headlineMedium?.copyWith(
              fontWeight: FontWeight.w700,
              color: article?.color ?? AppColors.textPrimary,
            ),
          ),
          const SizedBox(height: AppSpacing.xl),
          OutlinedButton.icon(
            onPressed: onSpeak,
            icon: const Icon(Icons.volume_up_rounded),
            label: const Text('Pronounce'),
          ),
          const SizedBox(height: AppSpacing.xxl),
          Text(
            'Tap to reveal meaning',
            style: textTheme.labelMedium?.copyWith(color: AppColors.textMuted),
          ),
        ],
      ),
    );
  }
}

class _FlashcardBack extends StatelessWidget {
  const _FlashcardBack({
    required this.card,
    required this.borderColor,
    required this.onSpeak,
  });

  final LeitnerCard card;
  final Color borderColor;
  final VoidCallback onSpeak;

  @override
  Widget build(BuildContext context) {
    final article = GermanArticle.tryParse(card.article);
    final textTheme = Theme.of(context).textTheme;

    return GlassCard(
      borderColor: borderColor,
      padding: const EdgeInsets.all(AppSpacing.xl),
      child: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Row(
              children: <Widget>[
                if (article != null) ...<Widget>[
                  ArticleBadge(article: article, compact: true),
                  const SizedBox(width: AppSpacing.sm),
                ],
                Expanded(
                  child: GermanText(
                    card.word,
                    style: textTheme.titleLarge?.copyWith(
                      fontWeight: FontWeight.w700,
                      color: article?.color ?? AppColors.textPrimary,
                    ),
                  ),
                ),
                IconButton(
                  tooltip: 'Pronounce',
                  onPressed: onSpeak,
                  icon: const Icon(
                    Icons.volume_up_rounded,
                    color: AppColors.primaryAccent,
                  ),
                ),
              ],
            ),
            if (card.plural != null && card.plural!.isNotEmpty) ...<Widget>[
              const SizedBox(height: AppSpacing.xs),
              GermanText(
                'Plural: ${card.plural}',
                style: textTheme.bodyMedium?.copyWith(
                  color: AppColors.textSecondary,
                ),
              ),
            ],
            if (card.verbForms != null &&
                card.verbForms!.isNotEmpty) ...<Widget>[
              const SizedBox(height: AppSpacing.xs),
              GermanText(
                card.verbForms!,
                style: textTheme.bodyMedium?.copyWith(
                  color: AppColors.textSecondary,
                ),
              ),
            ],
            const Divider(height: AppSpacing.xl),
            PersianText(
              card.persianMeaning,
              fontSize: 20,
              fontWeight: FontWeight.w700,
            ),
            if (card.exampleDe != null &&
                card.exampleDe!.isNotEmpty) ...<Widget>[
              const SizedBox(height: AppSpacing.xl),
              GermanText(
                card.exampleDe!,
                style: textTheme.bodyMedium?.copyWith(
                  color: AppColors.textPrimary,
                  height: 1.45,
                ),
              ),
            ],
            if (card.exampleFa != null &&
                card.exampleFa!.isNotEmpty) ...<Widget>[
              const SizedBox(height: AppSpacing.sm),
              PersianText(
                card.exampleFa!,
                fontSize: 14,
                color: AppColors.textSecondary,
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _SessionCompleteView extends StatelessWidget {
  const _SessionCompleteView({
    required this.knownCount,
    required this.againCount,
    required this.onDone,
  });

  final int knownCount;
  final int againCount;
  final VoidCallback onDone;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.screenPadding),
        child: GlassCard(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              const Icon(
                Icons.celebration_rounded,
                size: 48,
                color: AppColors.success,
              ),
              const SizedBox(height: AppSpacing.lg),
              Text(
                'Gut gemacht!',
                style: textTheme.headlineSmall?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: AppSpacing.sm),
              Text(
                'You reviewed ${knownCount + againCount} cards ($knownCount known · $againCount repeated).',
                textAlign: TextAlign.center,
                style: textTheme.bodyMedium?.copyWith(
                  color: AppColors.textSecondary,
                ),
              ),
              const SizedBox(height: AppSpacing.xl),
              SizedBox(
                width: double.infinity,
                child: FilledButton(
                  onPressed: onDone,
                  child: const Text('Back to Vocab'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
