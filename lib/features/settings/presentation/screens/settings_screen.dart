import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/constants/app_constants.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/widgets/ambient_background.dart';
import '../../../../core/widgets/glass_card.dart';
import '../../../today/presentation/controllers/today_dashboard_controller.dart';
import '../controllers/settings_controller.dart';

/// Secondary Settings screen launched from Today's top-right app bar.
class SettingsScreen extends ConsumerStatefulWidget {
  const SettingsScreen({super.key});

  @override
  ConsumerState<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends ConsumerState<SettingsScreen> {
  static const String _customModelValue = '__custom__';

  final TextEditingController _apiKeyController = TextEditingController();
  final TextEditingController _customModelController = TextEditingController();
  bool _initializedKeyText = false;
  bool _obscureKey = true;
  bool _showCustomModelField = false;

  bool _isBusyDataAction = false;

  @override
  void dispose() {
    _apiKeyController.dispose();
    _customModelController.dispose();
    super.dispose();
  }

  Future<void> _handleImportDictionaryDb(
    BuildContext context,
    SettingsController controller,
  ) async {
    setState(() => _isBusyDataAction = true);
    final result = await controller.importOfflineDictionaryDb();
    if (!context.mounted) {
      return;
    }
    setState(() => _isBusyDataAction = false);
    result.when(
      success: (imported) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Imported ${imported.addedCount} entries (${imported.skippedCount} skipped).',
            ),
          ),
        );
      },
      failure: (failure) {
        if (failure.message != 'Import cancelled.') {
          ScaffoldMessenger.of(context)
              .showSnackBar(SnackBar(content: Text(failure.message)));
        }
      },
    );
  }

  Future<void> _handleExportBackup(
    BuildContext context,
    SettingsController controller,
  ) async {
    setState(() => _isBusyDataAction = true);
    final result = await controller.exportBackupToFile();
    if (!context.mounted) {
      return;
    }
    setState(() => _isBusyDataAction = false);
    result.when(
      success: (fileName) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Backup saved as $fileName.')));
      },
      failure: (failure) {
        if (failure.message != 'Export cancelled.') {
          ScaffoldMessenger.of(context)
              .showSnackBar(SnackBar(content: Text(failure.message)));
        }
      },
    );
  }

  Future<void> _handleImportBackup(
    BuildContext context,
    SettingsController controller,
  ) async {
    final picked = await controller.pickBackupJsonFile();
    final rawJson = picked.valueOrNull;
    if (!context.mounted) {
      return;
    }
    if (rawJson == null) {
      final msg = picked.failureOrNull?.message;
      if (msg != null && msg != 'Import cancelled.') {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(msg)));
      }
      return;
    }

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: AppColors.surfaceElevated,
        title: const Text('Restore JSON Backup?'),
        content: const Text(
          'This will replace your current Leitner cards, study sessions, exams, and weaknesses with the backup file. Your Gemini API key will remain untouched.',
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Restore'),
          ),
        ],
      ),
    );
    if (confirmed != true || !context.mounted) {
      return;
    }

    setState(() => _isBusyDataAction = true);
    final result = await controller.restoreBackupJson(rawJson);
    if (!context.mounted) {
      return;
    }
    setState(() => _isBusyDataAction = false);
    result.when(
      success: (summary) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(summary.toSummaryMessage())));
      },
      failure: (failure) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(failure.message)));
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final settingsAsync = ref.watch(settingsControllerProvider);
    final wordCountAsync = ref.watch(dictionaryWordCountProvider);
    final lektionsAsync = ref.watch(activeBookLektionsProvider);

    return Scaffold(
      extendBodyBehindAppBar: true,
      appBar: AppBar(title: const Text('Settings')),
      body: AmbientBackground(
        child: SafeArea(
          child: settingsAsync.when(
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (error, _) =>
                Center(child: Text('Failed to load settings: $error')),
            data: (settings) {
              if (!_initializedKeyText) {
                _apiKeyController.text = settings.apiKey;
                _initializedKeyText = true;
              }
              final controller = ref.read(settingsControllerProvider.notifier);

              return ListView(
                padding: const EdgeInsets.all(AppSpacing.screenPadding),
                children: <Widget>[
                  // Gemini AI Configuration
                  const _SectionLabel(title: 'Gemini AI'),
                  const SizedBox(height: AppSpacing.sm),
                  TranslucentListCard(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        TextField(
                          controller: _apiKeyController,
                          obscureText: _obscureKey,
                          autocorrect: false,
                          enableSuggestions: false,
                          decoration: InputDecoration(
                            labelText: 'Gemini API Key',
                            hintText: 'Stored in flutter_secure_storage',
                            suffixIcon: IconButton(
                              tooltip: _obscureKey ? 'Show key' : 'Hide key',
                              icon: Icon(
                                _obscureKey
                                    ? Icons.visibility_outlined
                                    : Icons.visibility_off_outlined,
                              ),
                              onPressed: () {
                                setState(() => _obscureKey = !_obscureKey);
                              },
                            ),
                          ),
                        ),
                        const SizedBox(height: AppSpacing.md),
                        Builder(
                          builder: (context) {
                            final modelIds = settings.availableModels
                                .map((m) => m.id)
                                .toSet();
                            final isCurrentInList = modelIds.contains(
                              settings.geminiModel,
                            );
                            final showCustom =
                                _showCustomModelField || !isCurrentInList;
                            final dropdownValue = showCustom
                                ? _customModelValue
                                : settings.geminiModel;

                            return Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: <Widget>[
                                Row(
                                  crossAxisAlignment: CrossAxisAlignment.center,
                                  children: <Widget>[
                                    Expanded(
                                      child: DropdownButtonFormField<String>(
                                        key: ValueKey<String>(
                                          '$dropdownValue:${settings.availableModels.length}',
                                        ),
                                        initialValue: dropdownValue,
                                        isExpanded: true,
                                        dropdownColor:
                                            AppColors.surfaceElevated,
                                        decoration: const InputDecoration(
                                          labelText: 'Default Model',
                                        ),
                                        items: <DropdownMenuItem<String>>[
                                          ...settings.availableModels.map(
                                            (model) => DropdownMenuItem<String>(
                                              value: model.id,
                                              child: Text(
                                                model.displayName == model.id
                                                    ? model.id
                                                    : '${model.id} (${model.displayName})',
                                                overflow: TextOverflow.ellipsis,
                                              ),
                                            ),
                                          ),
                                          const DropdownMenuItem<String>(
                                            value: _customModelValue,
                                            child: Text('Custom Model ID...'),
                                          ),
                                        ],
                                        onChanged: (value) {
                                          if (value == null) {
                                            return;
                                          }
                                          if (value == _customModelValue) {
                                            _customModelController.text =
                                                settings.geminiModel;
                                            setState(
                                              () =>
                                                  _showCustomModelField = true,
                                            );
                                          } else {
                                            setState(
                                              () =>
                                                  _showCustomModelField = false,
                                            );
                                            controller.setGeminiModel(value);
                                          }
                                        },
                                      ),
                                    ),
                                    const SizedBox(width: AppSpacing.xs),
                                    IconButton(
                                      tooltip: 'Refresh Models',
                                      onPressed:
                                          settings.isRefreshingModels ||
                                              settings.isTestingConnection
                                          ? null
                                          : () => controller
                                                .refreshAvailableModels(
                                                  _apiKeyController.text,
                                                ),
                                      icon: settings.isRefreshingModels
                                          ? const SizedBox(
                                              width: 18,
                                              height: 18,
                                              child: CircularProgressIndicator(
                                                strokeWidth: 2,
                                              ),
                                            )
                                          : const Icon(
                                              Icons.refresh_rounded,
                                              color: AppColors.primaryAccent,
                                            ),
                                    ),
                                  ],
                                ),
                                if (showCustom) ...<Widget>[
                                  const SizedBox(height: AppSpacing.sm),
                                  Row(
                                    children: <Widget>[
                                      Expanded(
                                        child: TextField(
                                          controller: _customModelController,
                                          autocorrect: false,
                                          enableSuggestions: false,
                                          decoration: InputDecoration(
                                            labelText: 'Custom Model ID',
                                            hintText: settings.geminiModel,
                                          ),
                                        ),
                                      ),
                                      const SizedBox(width: AppSpacing.sm),
                                      OutlinedButton(
                                        onPressed: () {
                                          final text = _customModelController
                                              .text
                                              .trim();
                                          if (text.isNotEmpty) {
                                            controller.setGeminiModel(text);
                                          }
                                        },
                                        child: const Text('Apply'),
                                      ),
                                    ],
                                  ),
                                ],
                              ],
                            );
                          },
                        ),
                        if (settings.connectionMessage != null) ...<Widget>[
                          const SizedBox(height: AppSpacing.sm),
                          Text(
                            settings.connectionMessage!,
                            style: Theme.of(context).textTheme.bodySmall
                                ?.copyWith(
                                  color: settings.connectionSucceeded == null
                                      ? AppColors.textSecondary
                                      : (settings.connectionSucceeded!
                                            ? AppColors.success
                                            : AppColors.error),
                                ),
                          ),
                        ],
                        const SizedBox(height: AppSpacing.md),
                        Row(
                          children: <Widget>[
                            Expanded(
                              child: OutlinedButton(
                                onPressed: settings.isTestingConnection
                                    ? null
                                    : () => controller.testConnection(
                                        _apiKeyController.text,
                                      ),
                                child: settings.isTestingConnection
                                    ? const SizedBox(
                                        width: 18,
                                        height: 18,
                                        child: CircularProgressIndicator(
                                          strokeWidth: 2,
                                        ),
                                      )
                                    : const Text('Test Connection'),
                              ),
                            ),
                            const SizedBox(width: AppSpacing.sm),
                            Expanded(
                              child: FilledButton(
                                onPressed: () => controller.saveApiKey(
                                  _apiKeyController.text,
                                ),
                                child: const Text('Save Key'),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: AppSpacing.xl),

                  // Study & Reminders
                  const _SectionLabel(title: 'Study & Reminders'),
                  const SizedBox(height: AppSpacing.sm),
                  TranslucentListCard(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: <Widget>[
                            const Text('Daily Study Goal'),
                            Text(
                              '${settings.dailyGoalMinutes} min',
                              style: const TextStyle(
                                fontWeight: FontWeight.w600,
                                color: AppColors.primaryAccent,
                              ),
                            ),
                          ],
                        ),
                        Slider(
                          value: settings.dailyGoalMinutes.toDouble(),
                          min: AppConstants.minDailyGoalMinutes.toDouble(),
                          max: AppConstants.maxDailyGoalMinutes.toDouble(),
                          divisions: 22,
                          onChanged: (value) {
                            controller.setDailyGoalMinutes(value.round());
                          },
                        ),
                        const Divider(height: AppSpacing.xl),
                        lektionsAsync.when(
                          data: (lektions) {
                            if (lektions.isEmpty) {
                              return const SizedBox.shrink();
                            }
                            final selectedValue =
                                lektions.any(
                                  (l) =>
                                      l.number == settings.currentLektionNumber,
                                )
                                ? settings.currentLektionNumber
                                : lektions.first.number;
                            return DropdownButtonFormField<int>(
                              key: ValueKey<String>(
                                '$selectedValue:${lektions.length}:${lektions.first.id}',
                              ),
                              initialValue: selectedValue,
                              dropdownColor: AppColors.surfaceElevated,
                              decoration: const InputDecoration(
                                labelText: 'Current Lektion',
                              ),
                              items: lektions
                                  .map(
                                    (lektion) => DropdownMenuItem<int>(
                                      value: lektion.number,
                                      child: Text(
                                        'L${lektion.number} · ${lektion.title}',
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ),
                                  )
                                  .toList(),
                              onChanged: (value) {
                                if (value != null) {
                                  controller.setCurrentLektion(value);
                                }
                              },
                            );
                          },
                          loading: () => const SizedBox.shrink(),
                          error: (_, _) => const SizedBox.shrink(),
                        ),
                        const Divider(height: AppSpacing.xl),
                        SwitchListTile(
                          contentPadding: EdgeInsets.zero,
                          title: const Text('Daily Review Reminder'),
                          subtitle: Text(
                            'At ${_formatTime(settings.dailyReminderHour, settings.dailyReminderMinute)}',
                            style: const TextStyle(
                              color: AppColors.textSecondary,
                            ),
                          ),
                          value: settings.dailyReminderEnabled,
                          onChanged: controller.toggleDailyReminder,
                        ),
                        if (settings.dailyReminderEnabled)
                          Align(
                            alignment: Alignment.centerLeft,
                            child: TextButton.icon(
                              onPressed: () async {
                                final picked = await showTimePicker(
                                  context: context,
                                  initialTime: TimeOfDay(
                                    hour: settings.dailyReminderHour,
                                    minute: settings.dailyReminderMinute,
                                  ),
                                );
                                if (picked != null) {
                                  await controller.setDailyReminderTime(
                                    hour: picked.hour,
                                    minute: picked.minute,
                                  );
                                }
                              },
                              icon: const Icon(Icons.schedule_rounded),
                              label: const Text('Change Reminder Time'),
                            ),
                          ),
                        SwitchListTile(
                          contentPadding: EdgeInsets.zero,
                          title: const Text('Weekly Mini-Exam Reminder'),
                          subtitle: const Text(
                            'Sundays at 18:00',
                            style: TextStyle(color: AppColors.textSecondary),
                          ),
                          value: settings.weeklyExamReminderEnabled,
                          onChanged: controller.toggleWeeklyExamReminder,
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: AppSpacing.xl),

                  // Speech (TTS)
                  const _SectionLabel(title: 'German Speech (TTS)'),
                  const SizedBox(height: AppSpacing.sm),
                  TranslucentListCard(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: <Widget>[
                            const Text('Playback Speed'),
                            Text(
                              '${settings.ttsSpeed.toStringAsFixed(2).replaceAll(RegExp(r'0$'), '')}x',
                              style: const TextStyle(
                                fontWeight: FontWeight.w600,
                                color: AppColors.primaryAccent,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: AppSpacing.sm),
                        Wrap(
                          spacing: AppSpacing.sm,
                          children: AppConstants.ttsSpeedPresets.map((speed) {
                            final isSelected =
                                (settings.ttsSpeed - speed).abs() < 0.01;
                            return ChoiceChip(
                              selected: isSelected,
                              showCheckmark: false,
                              label: Text('${speed}x'),
                              onSelected: (_) => controller.setTtsSpeed(speed),
                            );
                          }).toList(),
                        ),
                        const SizedBox(height: AppSpacing.md),
                        SizedBox(
                          width: double.infinity,
                          child: OutlinedButton.icon(
                            onPressed: controller.testTtsVoice,
                            icon: const Icon(Icons.volume_up_rounded),
                            label: const Text('Test German Voice'),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: AppSpacing.xl),

                  // Data & Offline Dictionary
                  const _SectionLabel(title: 'Data & Offline Dictionary'),
                  const SizedBox(height: AppSpacing.sm),
                  TranslucentListCard(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Row(
                          children: <Widget>[
                            const Icon(
                              Icons.storage_rounded,
                              color: AppColors.secondaryAccent,
                              size: 20,
                            ),
                            const SizedBox(width: AppSpacing.sm),
                            Expanded(
                              child: Text(
                                'Offline Dictionary Entries',
                                style: Theme.of(context).textTheme.bodyMedium,
                              ),
                            ),
                            Text(
                              wordCountAsync.value?.toString() ?? '0',
                              style: const TextStyle(
                                fontWeight: FontWeight.w700,
                                color: AppColors.textPrimary,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: AppSpacing.md),
                        SizedBox(
                          width: double.infinity,
                          child: OutlinedButton.icon(
                            onPressed: _isBusyDataAction
                                ? null
                                : () => _handleImportDictionaryDb(
                                    context,
                                    controller,
                                  ),
                            icon: const Icon(Icons.download_rounded),
                            label: const Text('Import Offline Dictionary DB'),
                          ),
                        ),
                        const SizedBox(height: AppSpacing.sm),
                        Row(
                          children: <Widget>[
                            Expanded(
                              child: OutlinedButton.icon(
                                onPressed: _isBusyDataAction
                                    ? null
                                    : () => _handleExportBackup(
                                        context,
                                        controller,
                                      ),
                                icon: const Icon(Icons.upload_file_rounded),
                                label: const Text('Export JSON'),
                              ),
                            ),
                            const SizedBox(width: AppSpacing.sm),
                            Expanded(
                              child: OutlinedButton.icon(
                                onPressed: _isBusyDataAction
                                    ? null
                                    : () => _handleImportBackup(
                                        context,
                                        controller,
                                      ),
                                icon: const Icon(Icons.restore_rounded),
                                label: const Text('Import JSON'),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: AppSpacing.xxl),
                ],
              );
            },
          ),
        ),
      ),
    );
  }

  String _formatTime(int hour, int minute) {
    final hh = hour.toString().padLeft(2, '0');
    final mm = minute.toString().padLeft(2, '0');
    return '$hh:$mm';
  }
}

class _SectionLabel extends StatelessWidget {
  const _SectionLabel({required this.title});

  final String title;

  @override
  Widget build(BuildContext context) {
    return Text(
      title.toUpperCase(),
      style: Theme.of(context).textTheme.labelSmall?.copyWith(
        color: AppColors.textSecondary,
        fontWeight: FontWeight.w700,
        letterSpacing: 1.0,
      ),
    );
  }
}
