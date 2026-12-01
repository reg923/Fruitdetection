import 'package:flutter/material.dart';
import '../models/ai_model_info.dart';
import '../theme/app_theme.dart';

class ComparisonChartWidget extends StatelessWidget {
  final Map<AiModelType, ModelEvaluationMetrics> metrics;

  const ComparisonChartWidget({
    super.key,
    required this.metrics,
  });

  @override
  Widget build(BuildContext context) {
    final models = [
      AiModelType.mobilenetV3,
      AiModelType.efficientnetB0,
      AiModelType.resnet50,
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Legend & Header
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            const Text(
              'Awaiting ground-truth evaluation and measured inference runs',
              style: TextStyle(fontSize: 12, color: AppTheme.textSlate500),
            ),
            Row(
              children: [
                Row(
                  children: [
                    Container(width: 10, height: 10, decoration: BoxDecoration(color: AppTheme.lime300, borderRadius: BorderRadius.circular(2))),
                    const SizedBox(width: 6),
                    const Text('Accuracy · taller is better', style: TextStyle(fontSize: 12, color: AppTheme.textSlate400)),
                  ],
                ),
                const SizedBox(width: 16),
                Row(
                  children: [
                    Container(width: 10, height: 10, decoration: BoxDecoration(color: AppTheme.teal, borderRadius: BorderRadius.circular(2))),
                    const SizedBox(width: 6),
                    const Text('Speed · taller is faster', style: TextStyle(fontSize: 12, color: AppTheme.textSlate400)),
                  ],
                ),
              ],
            ),
          ],
        ),

        const SizedBox(height: 12),
        Container(height: 1, color: Colors.white.withValues(alpha: 0.06)),
        const SizedBox(height: 16),

        // Dual Bar Chart
        SizedBox(
          height: 220,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: models.map((m) {
              final mMetric = metrics[m];
              final acc = mMetric?.accuracy ?? 0.0;
              final speedMs = mMetric?.inferenceTimeMs ?? 0.0;
              final speedPct = speedMs > 0
                  ? (100.0 / (1.0 + speedMs / 20.0)).clamp(10.0, 95.0)
                  : 0.0;
              final accPct = acc.clamp(10.0, 100.0);

              return Expanded(
                child: Container(
                  margin: const EdgeInsets.symmetric(horizontal: 6),
                  padding: const EdgeInsets.only(top: 12, bottom: 8),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.02),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: Colors.white.withValues(alpha: 0.04)),
                  ),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      Expanded(
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.end,
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            // Accuracy Bar (Lime)
                            _buildBar(
                              heightPct: accPct / 100.0,
                              label: '${acc.toStringAsFixed(1)}%',
                              color: AppTheme.lime300,
                            ),
                            const SizedBox(width: 10),
                            // Speed Bar (Teal)
                            _buildBar(
                              heightPct: speedPct / 100.0,
                              label: '${speedMs.toStringAsFixed(1)} ms',
                              color: AppTheme.teal,
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 12),
                      Text(
                        m.displayName,
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.bold,
                          color: Colors.white,
                        ),
                      ),
                    ],
                  ),
                ),
              );
            }).toList(),
          ),
        ),
      ],
    );
  }

  Widget _buildBar({
    required double heightPct,
    required String label,
    required Color color,
  }) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final totalH = constraints.maxHeight;
        final barH = (totalH * heightPct).clamp(24.0, totalH);

        return Column(
          mainAxisAlignment: MainAxisAlignment.end,
          children: [
            Text(
              label,
              style: const TextStyle(
                fontSize: 10.5,
                fontWeight: FontWeight.bold,
                color: Colors.white,
              ),
            ),
            const SizedBox(height: 4),
            Container(
              width: 36,
              height: barH - 20,
              decoration: BoxDecoration(
                color: color,
                borderRadius: const BorderRadius.vertical(top: Radius.circular(6)),
                boxShadow: [
                  BoxShadow(
                    color: color.withValues(alpha: 0.28),
                    blurRadius: 10,
                  ),
                ],
              ),
            ),
          ],
        );
      },
    );
  }
}
