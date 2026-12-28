import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/constants/app_constants.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/widgets/ambient_background.dart';
import '../../../../core/widgets/bidi_text.dart';
import '../../../../core/widgets/glass_card.dart';
import '../../../today/presentation/controllers/today_dashboard_controller.dart';
import '../controllers/onboarding_controller.dart';

/// 3-step first-launch onboarding: API key / offline, current Lektion, daily goal.
class OnboardingScreen extends ConsumerStatefulWidget {
  const OnboardingScreen({super.key});

  @override
  ConsumerState<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends ConsumerState<OnboardingScreen> {
  final PageController _pageController = PageController();
  final TextEditingController _apiKeyController = TextEditingController();
  bool _obscureKey = true;

  @override
  void dispose() {
    _pageController.dispose();
    _apiKeyController.dispose();
    super.dispose();
  }

  void _goToPage(int index) {
    ref.read(onboardingControllerProvider.notifier).setStep(index);
    _pageController.animateToPage(
      index,
      duration: const Duration(milliseconds: 280),
      curve: Curves.easeOutCubic,
    );
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(onboardingControllerProvider);

    return Scaffold(
      body: AmbientBackground(
        child: SafeArea(
          child: Column(
            children: <Widget>[
              const SizedBox(height: AppSpacing.lg),
              // Progress header
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.screenPadding,
                ),
                child: Row(
                  children: <Widget>[
                    Text(
                      AppConstants.appName,
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                        color: AppColors.primaryAccent,
                      ),
                    ),
                    const Spacer(),
                    Row(
                      children: List<Widget>.generate(3, (index) {
                        final isActive = index == state.stepIndex;
                        return AnimatedContainer(
                          duration: const Duration(milliseconds: 200),
                          margin: const EdgeInsets.only(left: 6),
                          width: isActive ? 22 : 8,
                          height: 6,
                          decoration: BoxDecoration(
                            color: isActive
                                ? AppColors.primaryAccent
                                : Colors.white.withValues(alpha: 0.16),
                            borderRadius: BorderRadius.circular(999),
                          ),
                        );
                      }),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: PageView(
                  controller: _pageController,
                  physics: const NeverScrollableScrollPhysics(),
                  children: <Widget>[
                    _ApiKeyStep(
                      controller: _apiKeyController,
                      obscureKey: _obscureKey,
                      state: state,
                      onToggleObscure: () {
                        setState(() => _obscureKey = !_obscureKey);
                      },
                      onKeyChanged: (value) {
                        ref
                            .read(onboardingControllerProvider.notifier)
                            .updateApiKey(value);
                      },
                      onTestConnection: () {
                        ref
                            .read(onboardingControllerProvider.notifier)
                            .testConnection();
                      },
                      onSkipOffline: () {
                        _apiKeyController.clear();
                        ref
                            .read(onboardingControllerProvider.notifier)
                            .updateApiKey('');
                        _goToPage(1);
                      },
                      onContinue: () => _goToPage(1),
                    ),
                    _LektionStep(
                      selectedNumber: state.currentLektionNumber,
                      onSelected: (number) {
                        ref
                            .read(onboardingControllerProvider.notifier)
                            .selectLektion(number);
                      },
                      onBack: () => _goToPage(0),
                      onContinue: () => _goToPage(2),
                    ),
                    _DailyGoalStep(
                      dailyGoalMinutes: state.dailyGoalMinutes,
                      isSaving: state.isSaving,
                      onChanged: (minutes) {
                        ref
                            .read(onboardingControllerProvider.notifier)
                            .setDailyGoalMinutes(minutes);
                      },
                      onBack: () => _goToPage(1),
                      onFinish: () {
                        final skip = _apiKeyController.text.trim().isEmpty;
                        ref
                            .read(onboardingControllerProvider.notifier)
                            .completeOnboarding(skipApiKey: skip);
                      },
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ApiKeyStep extends StatelessWidget {
  const _ApiKeyStep({
    required this.controller,
    required this.obscureKey,
    required this.state,
    required this.onToggleObscure,
    required this.onKeyChanged,
    required this.onTestConnection,
    required this.onSkipOffline,
    required this.onContinue,
  });

  final TextEditingController controller;
  final bool obscureKey;
  final OnboardingState state;
  final VoidCallback onToggleObscure;
  final ValueChanged<String> onKeyChanged;
  final VoidCallback onTestConnection;
  final VoidCallback onSkipOffline;
  final VoidCallback onContinue;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    return ListView(
      padding: const EdgeInsets.all(AppSpacing.screenPadding),
      children: <Widget>[
        const SizedBox(height: AppSpacing.xl),
        GlassCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              const Icon(
                Icons.auto_awesome_rounded,
                size: 32,
                color: AppColors.primaryAccent,
              ),
              const SizedBox(height: AppSpacing.lg),
              Text(
                'Connect Gemini AI',
                style: textTheme.headlineSmall?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: AppSpacing.sm),
              Text(
                'Power AI roleplay, deep dictionary lookups, and weekly mini-exams. Your key is encrypted locally via Android secure storage and never hardcoded.',
                style: textTheme.bodyMedium?.copyWith(
                  color: AppColors.textSecondary,
                  height: 1.5,
                ),
              ),
              const SizedBox(height: AppSpacing.xl),
              TextField(
                controller: controller,
                obscureText: obscureKey,
                onChanged: onKeyChanged,
                autocorrect: false,
                enableSuggestions: false,
                decoration: InputDecoration(
                  labelText: 'Gemini API Key',
                  hintText: 'API Key...',
                  suffixIcon: IconButton(
                    tooltip: obscureKey ? 'Show key' : 'Hide key',
                    icon: Icon(
                      obscureKey
                          ? Icons.visibility_outlined
                          : Icons.visibility_off_outlined,
                    ),
                    onPressed: onToggleObscure,
                  ),
                ),
              ),
              const SizedBox(height: AppSpacing.md),
              if (state.connectionMessage != null) ...<Widget>[
                Text(
                  state.connectionMessage!,
                  style: textTheme.bodySmall?.copyWith(
                    color: (state.connectionSucceeded ?? false)
                        ? AppColors.success
                        : AppColors.error,
                  ),
                ),
                const SizedBox(height: AppSpacing.md),
              ],
              Row(
                children: <Widget>[
                  Expanded(
                    child: OutlinedButton(
                      onPressed: state.isTestingConnection
                          ? null
                          : onTestConnection,
                      child: state.isTestingConnection
                          ? const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Text('Test Connection'),
                    ),
                  ),
                  const SizedBox(width: AppSpacing.sm),
                  Expanded(
                    child: FilledButton(
                      onPressed: onContinue,
                      child: const Text('Continue'),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.md),
              SizedBox(
                width: double.infinity,
                child: TextButton(
                  onPressed: onSkipOffline,
                  child: const Text(
                    'Skip / Offline Mode',
                    style: TextStyle(color: AppColors.textSecondary),
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _LektionStep extends ConsumerWidget {
  const _LektionStep({
    required this.selectedNumber,
    required this.onSelected,
    required this.onBack,
    required this.onContinue,
  });

  final int selectedNumber;
  final ValueChanged<int> onSelected;
  final VoidCallback onBack;
  final VoidCallback onContinue;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final lektionsAsync = ref.watch(activeBookLektionsProvider);
    final textTheme = Theme.of(context).textTheme;

    return Padding(
      padding: const EdgeInsets.all(AppSpacing.screenPadding),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          const SizedBox(height: AppSpacing.md),
          Text(
            'Where are you in Menschen A2.1?',
            style: textTheme.headlineSmall?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: AppSpacing.xs),
          Text(
            'AI roleplay and weekly exams will focus on Lektion 1 up to your current Lektion.',
            style: textTheme.bodyMedium?.copyWith(
              color: AppColors.textSecondary,
            ),
          ),
          const SizedBox(height: AppSpacing.lg),
          Expanded(
            child: lektionsAsync.when(
              data: (lektions) => ListView.separated(
                itemCount: lektions.length,
                separatorBuilder: (_, _) =>
                    const SizedBox(height: AppSpacing.sm),
                itemBuilder: (context, index) {
                  final lektion = lektions[index];
                  final isSelected = lektion.number == selectedNumber;
                  return TranslucentListCard(
                    onTap: () => onSelected(lektion.number),
                    padding: const EdgeInsets.symmetric(
                      horizontal: AppSpacing.lg,
                      vertical: AppSpacing.md,
                    ),
                    borderColor: isSelected
                        ? AppColors.primaryAccent.withValues(alpha: 0.7)
                        : AppColors.glassBorder,
                    backgroundColor: isSelected
                        ? AppColors.primaryAccent.withValues(alpha: 0.14)
                        : AppColors.listGlassFill,
                    child: Row(
                      children: <Widget>[
                        Text(
                          'L${lektion.number}',
                          style: textTheme.labelLarge?.copyWith(
                            color: isSelected
                                ? AppColors.primaryAccent
                                : AppColors.textSecondary,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(width: AppSpacing.md),
                        Expanded(
                          child: GermanText(
                            lektion.title,
                            style: textTheme.bodyMedium?.copyWith(
                              fontWeight: isSelected
                                  ? FontWeight.w600
                                  : FontWeight.w400,
                            ),
                          ),
                        ),
                        if (isSelected)
                          const Icon(
                            Icons.check_circle_rounded,
                            color: AppColors.primaryAccent,
                            size: 20,
                          ),
                      ],
                    ),
                  );
                },
              ),
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (_, _) => const Center(
                child: Text('Could not load Lektions from local database.'),
              ),
            ),
          ),
          const SizedBox(height: AppSpacing.lg),
          Row(
            children: <Widget>[
              OutlinedButton(onPressed: onBack, child: const Text('Back')),
              const SizedBox(width: AppSpacing.md),
              Expanded(
                child: FilledButton(
                  onPressed: onContinue,
                  child: const Text('Continue'),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _DailyGoalStep extends StatelessWidget {
  const _DailyGoalStep({
    required this.dailyGoalMinutes,
    required this.isSaving,
    required this.onChanged,
    required this.onBack,
    required this.onFinish,
  });

  final int dailyGoalMinutes;
  final bool isSaving;
  final ValueChanged<int> onChanged;
  final VoidCallback onBack;
  final VoidCallback onFinish;

  static const List<int> _presets = <int>[15, 30, 45, 60];

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    return ListView(
      padding: const EdgeInsets.all(AppSpacing.screenPadding),
      children: <Widget>[
        const SizedBox(height: AppSpacing.xl),
        GlassCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              const Icon(
                Icons.flag_rounded,
                size: 32,
                color: AppColors.secondaryAccent,
              ),
              const SizedBox(height: AppSpacing.lg),
              Text(
                'Set your daily goal',
                style: textTheme.headlineSmall?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: AppSpacing.sm),
              Text(
                'Consistent short sessions beat cramming. You can adjust this anytime in Settings.',
                style: textTheme.bodyMedium?.copyWith(
                  color: AppColors.textSecondary,
                  height: 1.5,
                ),
              ),
              const SizedBox(height: AppSpacing.xl),
              Center(
                child: Text(
                  '$dailyGoalMinutes min / day',
                  style: textTheme.headlineMedium?.copyWith(
                    color: AppColors.primaryAccent,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              const SizedBox(height: AppSpacing.md),
              Slider(
                value: dailyGoalMinutes.toDouble(),
                min: AppConstants.minDailyGoalMinutes.toDouble(),
                max: AppConstants.maxDailyGoalMinutes.toDouble(),
                divisions: 22,
                label: '$dailyGoalMinutes min',
                onChanged: (value) => onChanged(value.round()),
              ),
              const SizedBox(height: AppSpacing.sm),
              Wrap(
                spacing: AppSpacing.sm,
                runSpacing: AppSpacing.sm,
                children: _presets.map((preset) {
                  final selected = preset == dailyGoalMinutes;
                  return ChoiceChip(
                    selected: selected,
                    showCheckmark: false,
                    label: Text('${preset}m'),
                    onSelected: (_) => onChanged(preset),
                  );
                }).toList(),
              ),
              const SizedBox(height: AppSpacing.xl),
              Row(
                children: <Widget>[
                  OutlinedButton(onPressed: onBack, child: const Text('Back')),
                  const SizedBox(width: AppSpacing.md),
                  Expanded(
                    child: FilledButton(
                      onPressed: isSaving ? null : onFinish,
                      child: isSaving
                          ? const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Text('Start Learning'),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }
}
