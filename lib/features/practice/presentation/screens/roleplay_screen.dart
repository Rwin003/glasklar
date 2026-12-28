import 'dart:async';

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
import '../../domain/entities/roleplay_models.dart';
import '../controllers/roleplay_controller.dart';

/// Multi-turn AI Voice Roleplay chat screen with native audio & Persian feedback.
class RoleplayScreen extends ConsumerStatefulWidget {
  const RoleplayScreen({required this.scenario, super.key});

  final RoleplayScenario scenario;

  @override
  ConsumerState<RoleplayScreen> createState() => _RoleplayScreenState();
}

class _RoleplayScreenState extends ConsumerState<RoleplayScreen> {
  final TextEditingController _inputController = TextEditingController();
  final ScrollController _scrollController = ScrollController();

  @override
  void initState() {
    super.initState();
    Future<void>.microtask(() {
      if (mounted) {
        unawaited(
          ref
              .read(roleplayControllerProvider.notifier)
              .startScenario(widget.scenario),
        );
      }
    });
  }

  @override
  void dispose() {
    _inputController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scrollController.hasClients) {
        unawaited(
          _scrollController.animateTo(
            _scrollController.position.maxScrollExtent,
            duration: const Duration(milliseconds: 220),
            curve: Curves.easeOutCubic,
          ),
        );
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(roleplayControllerProvider);
    final controller = ref.read(roleplayControllerProvider.notifier);

    ref.listen<RoleplayState>(roleplayControllerProvider, (prev, next) {
      if ((prev?.messages.length ?? 0) != next.messages.length) {
        _scrollToBottom();
      }
    });

    return Scaffold(
      extendBodyBehindAppBar: true,
      appBar: AppBar(title: Text(widget.scenario.title)),
      body: AmbientBackground(
        child: SafeArea(
          child: Column(
            children: <Widget>[
              if (state.errorMessage != null)
                Padding(
                  padding: const EdgeInsets.fromLTRB(
                    AppSpacing.screenPadding,
                    AppSpacing.xs,
                    AppSpacing.screenPadding,
                    AppSpacing.xs,
                  ),
                  child: TranslucentListCard(
                    padding: const EdgeInsets.all(AppSpacing.md),
                    backgroundColor: AppColors.error.withValues(alpha: 0.1),
                    borderColor: AppColors.error.withValues(alpha: 0.35),
                    child: Text(
                      state.errorMessage!,
                      style: const TextStyle(
                        fontSize: 12.5,
                        color: AppColors.textPrimary,
                      ),
                    ),
                  ),
                ),
              Expanded(
                child: ListView.builder(
                  controller: _scrollController,
                  padding: const EdgeInsets.all(AppSpacing.screenPadding),
                  itemCount: state.messages.length + (state.isSending ? 1 : 0),
                  itemBuilder: (context, index) {
                    if (index == state.messages.length) {
                      return const Padding(
                        padding: EdgeInsets.symmetric(vertical: AppSpacing.md),
                        child: Align(
                          alignment: Alignment.centerLeft,
                          child: TranslucentListCard(
                            padding: EdgeInsets.symmetric(
                              horizontal: AppSpacing.lg,
                              vertical: AppSpacing.md,
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: <Widget>[
                                SizedBox(
                                  width: 14,
                                  height: 14,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                  ),
                                ),
                                SizedBox(width: AppSpacing.sm),
                                Text('Thinking...'),
                              ],
                            ),
                          ),
                        ),
                      );
                    }
                    final message = state.messages[index];
                    return Padding(
                      padding: const EdgeInsets.only(bottom: AppSpacing.md),
                      child: message.isUser
                          ? _UserMessageBubble(
                              message: message,
                              onAddVocab: (vocab) async {
                                final result = await controller
                                    .addVocabToLeitner(vocab);
                                if (!context.mounted) {
                                  return;
                                }
                                final msg = result.valueOrNull == null
                                    ? (result.failureOrNull?.message ?? 'Error')
                                    : (result.valueOrNull!.addedCount > 0
                                          ? 'Added "${vocab.displayGerman}" to Box 1.'
                                          : '"${vocab.displayGerman}" is already in Leitner.');
                                ScaffoldMessenger.of(context)
                                    .showSnackBar(SnackBar(content: Text(msg)));
                              },
                            )
                          : _AiMessageBubble(message: message),
                    );
                  },
                ),
              ),
              // Frosted-glass composer
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  AppSpacing.md,
                  AppSpacing.xs,
                  AppSpacing.md,
                  AppSpacing.md,
                ),
                child: GlassCard(
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppSpacing.sm,
                    vertical: AppSpacing.xs,
                  ),
                  borderRadius: 22,
                  child: Row(
                    children: <Widget>[
                      Expanded(
                        child: state.isRecording
                            ? Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: AppSpacing.md,
                                  vertical: 12,
                                ),
                                child: Row(
                                  children: <Widget>[
                                    const Icon(
                                      Icons.fiber_manual_record_rounded,
                                      size: 14,
                                      color: AppColors.error,
                                    ),
                                    const SizedBox(width: AppSpacing.sm),
                                    Text(
                                      'Recording ${state.recordingSeconds}s / 60s',
                                      style: const TextStyle(
                                        fontWeight: FontWeight.w600,
                                        color: AppColors.error,
                                      ),
                                    ),
                                  ],
                                ),
                              )
                            : TextField(
                                controller: _inputController,
                                textInputAction: TextInputAction.send,
                                onSubmitted: (value) {
                                  _inputController.clear();
                                  unawaited(controller.sendTextMessage(value));
                                },
                                decoration: const InputDecoration(
                                  hintText: 'Write in German or tap mic...',
                                  filled: false,
                                  border: InputBorder.none,
                                  enabledBorder: InputBorder.none,
                                  focusedBorder: InputBorder.none,
                                  contentPadding: EdgeInsets.symmetric(
                                    horizontal: AppSpacing.md,
                                    vertical: AppSpacing.sm,
                                  ),
                                ),
                              ),
                      ),
                      if (!state.isRecording) ...<Widget>[
                        IconButton(
                          tooltip: 'Record voice',
                          icon: const Icon(
                            Icons.mic_rounded,
                            color: AppColors.textSecondary,
                          ),
                          onPressed: state.isSending
                              ? null
                              : () {
                                  unawaited(HapticFeedback.mediumImpact());
                                  unawaited(controller.startVoiceRecording());
                                },
                        ),
                        IconButton.filled(
                          tooltip: 'Send text',
                          style: IconButton.styleFrom(
                            backgroundColor: AppColors.primaryAccent,
                            foregroundColor: AppColors.background,
                          ),
                          icon: const Icon(Icons.send_rounded),
                          onPressed: state.isSending
                              ? null
                              : () {
                                  final text = _inputController.text;
                                  _inputController.clear();
                                  unawaited(controller.sendTextMessage(text));
                                },
                        ),
                      ] else
                        IconButton.filled(
                          tooltip: 'Stop & send audio',
                          style: IconButton.styleFrom(
                            backgroundColor: AppColors.error,
                            foregroundColor: AppColors.background,
                          ),
                          icon: const Icon(Icons.stop_rounded),
                          onPressed: state.isSending
                              ? null
                              : () {
                                  unawaited(HapticFeedback.mediumImpact());
                                  unawaited(controller.stopAndSendVoice());
                                },
                        ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _AiMessageBubble extends ConsumerStatefulWidget {
  const _AiMessageBubble({required this.message});

  final RoleplayMessage message;

  @override
  ConsumerState<_AiMessageBubble> createState() => _AiMessageBubbleState();
}

class _AiMessageBubbleState extends ConsumerState<_AiMessageBubble> {
  bool _showHint = false;

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: Alignment.centerLeft,
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: MediaQuery.sizeOf(context).width * 0.84,
        ),
        child: TranslucentListCard(
          padding: const EdgeInsets.all(AppSpacing.md),
          backgroundColor: AppColors.glassSurface.withValues(alpha: 0.78),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              GermanText(
                widget.message.textDe,
                style: const TextStyle(
                  fontSize: 15,
                  color: AppColors.textPrimary,
                  height: 1.45,
                ),
              ),
              const SizedBox(height: AppSpacing.xs),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  IconButton(
                    tooltip: 'Listen in German',
                    visualDensity: VisualDensity.compact,
                    icon: const Icon(
                      Icons.volume_up_rounded,
                      size: 18,
                      color: AppColors.primaryAccent,
                    ),
                    onPressed: () {
                      final speed = ref
                          .read(preferencesServiceProvider)
                          .ttsSpeed;
                      unawaited(
                        ref
                            .read(ttsServiceProvider)
                            .speak(widget.message.textDe, speed: speed),
                      );
                    },
                  ),
                  if (widget.message.hintFa != null &&
                      widget.message.hintFa!.isNotEmpty)
                    TextButton(
                      onPressed: () => setState(() => _showHint = !_showHint),
                      style: TextButton.styleFrom(
                        minimumSize: const Size(0, 28),
                        padding: const EdgeInsets.symmetric(horizontal: 6),
                        foregroundColor: AppColors.textSecondary,
                      ),
                      child: Text(
                        _showHint ? 'Hide hint' : 'Persian hint',
                        style: const TextStyle(fontSize: 11.5),
                      ),
                    ),
                ],
              ),
              if (_showHint && widget.message.hintFa != null) ...<Widget>[
                const Divider(height: AppSpacing.md),
                PersianText(
                  widget.message.hintFa!,
                  fontSize: 13.5,
                  color: AppColors.textSecondary,
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _UserMessageBubble extends StatefulWidget {
  const _UserMessageBubble({required this.message, required this.onAddVocab});

  final RoleplayMessage message;
  final ValueChanged<SuggestedVocab> onAddVocab;

  @override
  State<_UserMessageBubble> createState() => _UserMessageBubbleState();
}

class _UserMessageBubbleState extends State<_UserMessageBubble> {
  bool _expanded = false;

  @override
  Widget build(BuildContext context) {
    final msg = widget.message;

    return Align(
      alignment: Alignment.centerRight,
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: MediaQuery.sizeOf(context).width * 0.86,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: <Widget>[
            TranslucentListCard(
              padding: const EdgeInsets.all(AppSpacing.md),
              backgroundColor: AppColors.primaryAccent.withValues(alpha: 0.2),
              borderColor: AppColors.primaryAccent.withValues(alpha: 0.4),
              child: GermanText(
                msg.textDe,
                style: const TextStyle(
                  fontSize: 15,
                  color: AppColors.textPrimary,
                  height: 1.4,
                ),
              ),
            ),
            if (msg.hasFeedback) ...<Widget>[
              const SizedBox(height: 6),
              GestureDetector(
                onTap: () => setState(() => _expanded = !_expanded),
                child: TranslucentListCard(
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppSpacing.md,
                    vertical: AppSpacing.sm,
                  ),
                  borderRadius: 14,
                  backgroundColor: Colors.white.withValues(alpha: 0.04),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: <Widget>[
                      Row(
                        children: <Widget>[
                          const Icon(
                            Icons.auto_awesome_rounded,
                            size: 14,
                            color: AppColors.secondaryAccent,
                          ),
                          const SizedBox(width: 6),
                          const Expanded(
                            child: Text(
                              'Instant Feedback',
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                                color: AppColors.secondaryAccent,
                              ),
                            ),
                          ),
                          Icon(
                            _expanded
                                ? Icons.expand_less_rounded
                                : Icons.expand_more_rounded,
                            size: 18,
                            color: AppColors.textSecondary,
                          ),
                        ],
                      ),
                      if (_expanded) ...<Widget>[
                        if (msg.correctedDe != null &&
                            msg.correctedDe!.isNotEmpty) ...<Widget>[
                          const SizedBox(height: AppSpacing.sm),
                          GermanText(
                            '✓ ${msg.correctedDe!}',
                            style: const TextStyle(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w600,
                              color: AppColors.success,
                            ),
                          ),
                        ],
                        if (msg.feedbackFa != null &&
                            msg.feedbackFa!.isNotEmpty) ...<Widget>[
                          const SizedBox(height: AppSpacing.xs),
                          PersianText(
                            msg.feedbackFa!,
                            fontSize: 13,
                            color: AppColors.textSecondary,
                          ),
                        ],
                        if (msg.suggestedVocab.isNotEmpty) ...<Widget>[
                          const SizedBox(height: AppSpacing.sm),
                          Wrap(
                            spacing: 6,
                            runSpacing: 6,
                            children: msg.suggestedVocab.map((vocab) {
                              final article = GermanArticle.tryParse(
                                vocab.article,
                              );
                              return ActionChip(
                                visualDensity: VisualDensity.compact,
                                avatar: article != null
                                    ? ArticleBadge(
                                        article: article,
                                        compact: true,
                                      )
                                    : const Icon(
                                        Icons.add_rounded,
                                        size: 14,
                                        color: AppColors.primaryAccent,
                                      ),
                                label: Text(
                                  '+ ${vocab.word}',
                                  style: const TextStyle(fontSize: 11.5),
                                ),
                                onPressed: () => widget.onAddVocab(vocab),
                              );
                            }).toList(),
                          ),
                        ],
                      ],
                    ],
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
