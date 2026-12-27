import 'package:fl_chart/fl_chart.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/widgets/glass_card.dart';
import '../../../practice/domain/entities/weekly_exam_models.dart';
import '../../domain/entities/analytics_models.dart';

/// 4-skill Radar Chart comparing latest and average exam scores.
class SkillRadarChartCard extends StatelessWidget {
  const SkillRadarChartCard({
    required this.latest,
    required this.average,
    required this.hasExams,
    super.key,
  });

  final SkillSnapshot latest;
  final SkillSnapshot average;
  final bool hasExams;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;

    return GlassCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text(
            '4-Skill Overview',
            style: textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 2),
          Text(
            'Latest vs. average exam scores (Lesen, Hören, Schreiben, Sprechen)',
            style: textTheme.bodySmall?.copyWith(
              color: AppColors.textSecondary,
            ),
          ),
          const SizedBox(height: AppSpacing.lg),
          if (!hasExams)
            const _ChartEmptyHint(
              message: 'Complete a Mini-Goethe Weekly Exam to unlock your 4-skill radar.',
            )
          else ...<Widget>[
            SizedBox(
              height: 220,
              child: RadarChart(
                RadarChartData(
                  radarBackgroundColor: Colors.transparent,
                  borderData: FlBorderData(show: false),
                  radarBorderData: BorderSide(color: AppColors.glassBorder),
                  tickCount: 4,
                  ticksTextStyle: const TextStyle(
                    fontSize: 9,
                    color: AppColors.textMuted,
                  ),
                  tickBorderData: BorderSide(color: AppColors.glassBorder),
                  gridBorderData: BorderSide(color: AppColors.glassBorder),
                  titlePositionPercentageOffset: 0.2,
                  titleTextStyle: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: AppColors.textPrimary,
                  ),
                  getTitle: (index, _) => RadarChartTitle(
                    text: switch (index) {
                      0 => 'Lesen',
                      1 => 'Hören',
                      2 => 'Schreiben',
                      _ => 'Sprechen',
                    },
                  ),
                  dataSets: <RadarDataSet>[
                    RadarDataSet(
                      fillColor: AppColors.secondaryAccent.withValues(
                        alpha: 0.14,
                      ),
                      borderColor: AppColors.secondaryAccent,
                      borderWidth: 1.8,
                      entryRadius: 3,
                      dataEntries: <RadarEntry>[
                        RadarEntry(value: average.lesen),
                        RadarEntry(value: average.hoeren),
                        RadarEntry(value: average.schreiben),
                        RadarEntry(value: average.sprechen),
                      ],
                    ),
                    RadarDataSet(
                      fillColor: AppColors.primaryAccent.withValues(
                        alpha: 0.24,
                      ),
                      borderColor: AppColors.primaryAccent,
                      borderWidth: 2.2,
                      entryRadius: 3.5,
                      dataEntries: <RadarEntry>[
                        RadarEntry(value: latest.lesen),
                        RadarEntry(value: latest.hoeren),
                        RadarEntry(value: latest.schreiben),
                        RadarEntry(value: latest.sprechen),
                      ],
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: AppSpacing.md),
            const Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: <Widget>[
                _LegendDot(color: AppColors.primaryAccent, label: 'Latest'),
                SizedBox(width: AppSpacing.lg),
                _LegendDot(color: AppColors.secondaryAccent, label: 'Average'),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

/// Line chart displaying weekly exam overall average progression over time.
class ExamTrendLineChartCard extends StatelessWidget {
  const ExamTrendLineChartCard({required this.exams, super.key});

  final List<WeeklyExamRecord> exams;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final spots = <FlSpot>[];
    for (var i = 0; i < exams.length; i++) {
      final avg = exams[i].averageScore.clamp(0.0, 100.0);
      spots.add(FlSpot(i.toDouble(), avg));
    }

    return TranslucentListCard(
      padding: const EdgeInsets.all(AppSpacing.xl),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text(
            'Weekly Exam Trend',
            style: textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: AppSpacing.md),
          if (spots.isEmpty)
            const _ChartEmptyHint(
              message: 'Take at least one exam to start tracking score trends.',
            )
          else
            SizedBox(
              height: 190,
              child: LineChart(
                LineChartData(
                  minY: 0,
                  maxY: 100,
                  gridData: FlGridData(
                    show: true,
                    drawVerticalLine: false,
                    horizontalInterval: 25,
                    getDrawingHorizontalLine: (_) =>
                        FlLine(color: AppColors.glassBorder, strokeWidth: 1),
                  ),
                  borderData: FlBorderData(show: false),
                  titlesData: FlTitlesData(
                    topTitles: const AxisTitles(),
                    rightTitles: const AxisTitles(),
                    leftTitles: AxisTitles(
                      sideTitles: SideTitles(
                        showTitles: true,
                        reservedSize: 32,
                        interval: 25,
                        getTitlesWidget: (value, meta) => SideTitleWidget(
                          meta: meta,
                          child: Text(
                            '${value.toInt()}',
                            style: const TextStyle(
                              fontSize: 10,
                              color: AppColors.textMuted,
                            ),
                          ),
                        ),
                      ),
                    ),
                    bottomTitles: AxisTitles(
                      sideTitles: SideTitles(
                        showTitles: true,
                        interval: 1,
                        getTitlesWidget: (value, meta) {
                          final idx = value.toInt();
                          if (idx < 0 || idx >= exams.length) {
                            return const SizedBox.shrink();
                          }
                          return SideTitleWidget(
                            meta: meta,
                            child: Text(
                              'E${idx + 1}',
                              style: const TextStyle(
                                fontSize: 10,
                                color: AppColors.textSecondary,
                              ),
                            ),
                          );
                        },
                      ),
                    ),
                  ),
                  lineTouchData: LineTouchData(
                    touchTooltipData: LineTouchTooltipData(
                      getTooltipColor: (_) => AppColors.surfaceElevated,
                    ),
                  ),
                  lineBarsData: <LineChartBarData>[
                    LineChartBarData(
                      spots: spots,
                      isCurved: true,
                      color: AppColors.primaryAccent,
                      barWidth: 3,
                      dotData: const FlDotData(show: true),
                      belowBarData: BarAreaData(
                        show: true,
                        color: AppColors.primaryAccent.withValues(alpha: 0.14),
                      ),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// Stacked bar chart visualizing daily study minutes over the last 7 days.
class WeeklyStudyBarChartCard extends StatelessWidget {
  const WeeklyStudyBarChartCard({required this.days, super.key});

  final List<DailyStudyBreakdown> days;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final hasData = days.any((day) => day.totalMinutes > 0);
    final maxMinutes = days.fold<double>(
      30,
      (prev, day) => day.totalMinutes > prev ? day.totalMinutes : prev,
    );

    return TranslucentListCard(
      padding: const EdgeInsets.all(AppSpacing.xl),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text(
            'Weekly Study Time',
            style: textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 2),
          Text(
            'Minutes logged over the last 7 days by category',
            style: textTheme.bodySmall?.copyWith(
              color: AppColors.textSecondary,
            ),
          ),
          const SizedBox(height: AppSpacing.md),
          if (!hasData)
            const _ChartEmptyHint(
              message: 'Use the Study Timer on Today to visualize your weekly habit.',
            )
          else ...<Widget>[
            SizedBox(
              height: 190,
              child: BarChart(
                BarChartData(
                  maxY: (maxMinutes * 1.15).ceilToDouble(),
                  borderData: FlBorderData(show: false),
                  gridData: FlGridData(
                    show: true,
                    drawVerticalLine: false,
                    getDrawingHorizontalLine: (_) =>
                        FlLine(color: AppColors.glassBorder, strokeWidth: 1),
                  ),
                  titlesData: FlTitlesData(
                    topTitles: const AxisTitles(),
                    rightTitles: const AxisTitles(),
                    leftTitles: AxisTitles(
                      sideTitles: SideTitles(
                        showTitles: true,
                        reservedSize: 30,
                        getTitlesWidget: (value, meta) => SideTitleWidget(
                          meta: meta,
                          child: Text(
                            '${value.toInt()}m',
                            style: const TextStyle(
                              fontSize: 10,
                              color: AppColors.textMuted,
                            ),
                          ),
                        ),
                      ),
                    ),
                    bottomTitles: AxisTitles(
                      sideTitles: SideTitles(
                        showTitles: true,
                        getTitlesWidget: (value, meta) {
                          final idx = value.toInt();
                          if (idx < 0 || idx >= days.length) {
                            return const SizedBox.shrink();
                          }
                          return SideTitleWidget(
                            meta: meta,
                            child: Text(
                              days[idx].dayLabel,
                              style: const TextStyle(
                                fontSize: 10.5,
                                color: AppColors.textSecondary,
                              ),
                            ),
                          );
                        },
                      ),
                    ),
                  ),
                  barTouchData: BarTouchData(
                    touchTooltipData: BarTouchTooltipData(
                      getTooltipColor: (_) => AppColors.surfaceElevated,
                    ),
                  ),
                  barGroups: List<BarChartGroupData>.generate(days.length, (i) {
                    final day = days[i];
                    final y1 = day.bookMinutes;
                    final y2 = y1 + day.vocabMinutes;
                    final y3 = y2 + day.speakingMinutes;
                    final y4 = y3 + day.examMinutes;
                    return BarChartGroupData(
                      x: i,
                      barRods: <BarChartRodData>[
                        BarChartRodData(
                          toY: y4,
                          width: 16,
                          borderRadius: BorderRadius.circular(6),
                          rodStackItems: <BarChartRodStackItem>[
                            BarChartRodStackItem(
                              0,
                              y1,
                              AppColors.primaryAccent,
                            ),
                            BarChartRodStackItem(y1, y2, AppColors.articleDas),
                            BarChartRodStackItem(
                              y2,
                              y3,
                              AppColors.secondaryAccent,
                            ),
                            BarChartRodStackItem(y3, y4, AppColors.warning),
                          ],
                        ),
                      ],
                    );
                  }),
                ),
              ),
            ),
            const SizedBox(height: AppSpacing.md),
            const Wrap(
              alignment: WrapAlignment.center,
              spacing: 12,
              runSpacing: 6,
              children: <Widget>[
                _LegendDot(color: AppColors.primaryAccent, label: 'Book'),
                _LegendDot(color: AppColors.articleDas, label: 'Vocab'),
                _LegendDot(color: AppColors.secondaryAccent, label: 'Speaking'),
                _LegendDot(color: AppColors.warning, label: 'Exam'),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

class _ChartEmptyHint extends StatelessWidget {
  const _ChartEmptyHint({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.xl),
      child: Center(
        child: Text(
          message,
          textAlign: TextAlign.center,
          style: const TextStyle(
            fontSize: 13,
            color: AppColors.textSecondary,
            height: 1.45,
          ),
        ),
      ),
    );
  }
}

class _LegendDot extends StatelessWidget {
  const _LegendDot({required this.color, required this.label});

  final Color color;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        Container(
          width: 8,
          height: 8,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        const SizedBox(width: 5),
        Text(
          label,
          style: const TextStyle(
            fontSize: 11.5,
            color: AppColors.textSecondary,
          ),
        ),
      ],
    );
  }
}
