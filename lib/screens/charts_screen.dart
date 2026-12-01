import 'dart:math' as math;
import 'package:flutter/material.dart';

import '../models/ai_model_info.dart';
import '../models/fruit_detection.dart';
import '../services/counting_service.dart';
import '../services/model_service.dart';
import '../services/preferences_service.dart';
import '../theme/app_theme.dart';
import '../widgets/fruit_ui.dart';

class ChartsScreen extends StatefulWidget {
  final CountingService countingService;
  final ModelService modelService;
  final PreferencesService? preferencesService;
  final ValueChanged<int> onNavigate;

  const ChartsScreen({
    super.key,
    required this.countingService,
    required this.modelService,
    this.preferencesService,
    required this.onNavigate,
  });

  @override
  State<ChartsScreen> createState() => _ChartsScreenState();
}

class _ChartsScreenState extends State<ChartsScreen> {
  @override
  Widget build(BuildContext context) {
    final listenables = <Listenable>[
      widget.countingService,
      widget.modelService,
    ];
    if (widget.preferencesService != null) {
      listenables.add(widget.preferencesService!);
    }

    return AnimatedBuilder(
      animation: Listenable.merge(listenables),
      builder: (context, _) {
        final cs = widget.countingService;
        final hasImage = cs.hasImage;
        final hasAnyResults = cs.hasAnyResults;
        final isProcessing = cs.isProcessing;

        // If no image has been uploaded or analyzed yet, show the empty state.
        // Charts MUST NOT have default or hardcoded values.
        if (!hasImage && !hasAnyResults) {
          return _buildEmptyState(context);
        }

        final resResult = cs.getResultFor(AiModelType.resnet50);
        final effResult = cs.getResultFor(AiModelType.efficientnetB0);
        final mobResult = cs.getResultFor(AiModelType.mobilenetV3);

        final activeResults = <AiModelType, FruitRecognitionResult>{};
        if (resResult != null) activeResults[AiModelType.resnet50] = resResult;
        if (effResult != null) activeResults[AiModelType.efficientnetB0] = effResult;
        if (mobResult != null) activeResults[AiModelType.mobilenetV3] = mobResult;

        return Scaffold(
          backgroundColor: AppTheme.darkCanvas,
          body: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 28),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // Page Header
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Expanded(
                      child: PageHeader(
                        eyebrow: 'Charts',
                        title: 'Model Performance & Charts',
                        subtitle:
                            'Real empirical comparison from your analyzed fruit image. No hardcoded or simulated values.',
                      ),
                    ),
                    if (hasImage)
                      ElevatedButton.icon(
                        onPressed: isProcessing ? null : () => cs.compareAllModels(),
                        icon: isProcessing
                            ? const SizedBox(
                                width: 14,
                                height: 14,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: AppTheme.limeDarkText,
                                ),
                              )
                            : const Icon(Icons.refresh_rounded, size: 16),
                        label: Text(isProcessing ? 'Analyzing...' : 'Re-Analyze All 3'),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppTheme.lime300,
                          foregroundColor: AppTheme.limeDarkText,
                          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                          textStyle: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 16),

                // If currently processing all models
                if (isProcessing) ...[
                  Container(
                    padding: const EdgeInsets.all(20),
                    decoration: BoxDecoration(
                      color: AppTheme.lime300.withValues(alpha: 0.08),
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: AppTheme.lime300.withValues(alpha: 0.3)),
                    ),
                    child: Row(
                      children: [
                        const SizedBox(
                          width: 22,
                          height: 22,
                          child: CircularProgressIndicator(
                            strokeWidth: 2.4,
                            color: AppTheme.lime300,
                          ),
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Text(
                            cs.statusMessage ??
                                'Analyzing image across ResNet-50, EfficientNet-B0, and MobileNet-V3...',
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 13,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),
                ] else if (hasImage && activeResults.length < 3) ...[
                  // Prompt to run 3-model comparison if only 1 model was run on dashboard
                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.03),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: Colors.white.withValues(alpha: 0.08)),
                    ),
                    child: Row(
                      children: [
                        const Icon(Icons.info_outline_rounded, color: AppTheme.lime300, size: 20),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Text(
                            'Image analyzed with ${activeResults.keys.map((m) => m.displayName).join(", ")}. Compare all 3 models to view the full side-by-side benchmark.',
                            style: const TextStyle(color: Colors.white70, fontSize: 12.5),
                          ),
                        ),
                        const SizedBox(width: 12),
                        OutlinedButton.icon(
                          onPressed: () => cs.compareAllModels(),
                          icon: const Icon(Icons.compare_arrows_rounded, size: 16),
                          label: const Text('Compare All 3'),
                          style: OutlinedButton.styleFrom(
                            foregroundColor: AppTheme.lime300,
                            side: const BorderSide(color: AppTheme.lime300),
                            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                            textStyle: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),
                ],

                // 1. Dynamic Champion Cards (Computed strictly from active real results)
                if (activeResults.isNotEmpty) ...[
                  _buildDynamicChampionCards(activeResults),
                  const SizedBox(height: 20),

                  // 2. Real Latency & Speed Chart Card
                  _buildRealLatencyChart(activeResults),
                  const SizedBox(height: 20),

                  // 3. Real Detection Confidence Chart Card
                  _buildRealConfidenceChart(activeResults),
                  const SizedBox(height: 20),

                  // 4. Real Fruit Detection Counts Table (by Model)
                  _buildRealFruitCountTable(activeResults),
                  const SizedBox(height: 24),
                ],
              ],
            ),
          ),
        );
      },
    );
  }

  // ---------------------------------------------------------------------------
  // EMPTY STATE: No Image Analyzed Yet (No Hardcoded / Default Values)
  // ---------------------------------------------------------------------------
  Widget _buildEmptyState(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.darkCanvas,
      body: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 40),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 640),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const PageHeader(
                  eyebrow: 'Charts',
                  title: 'Model Performance & Charts',
                  subtitle:
                      'Head-to-head empirical comparison of ResNet-50, EfficientNet-B0, and MobileNet-V3.',
                ),
                const SizedBox(height: 48),
                Container(
                  padding: const EdgeInsets.all(36),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.02),
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: Colors.white.withValues(alpha: 0.08)),
                  ),
                  child: Column(
                    children: [
                      Container(
                        width: 72,
                        height: 72,
                        decoration: BoxDecoration(
                          color: AppTheme.lime300.withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(20),
                        ),
                        alignment: Alignment.center,
                        child: const Icon(
                          Icons.insert_chart_outlined_rounded,
                          color: AppTheme.lime300,
                          size: 36,
                        ),
                      ),
                      const SizedBox(height: 20),
                      const Text(
                        'No Image Analyzed Yet',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 20,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 10),
                      const Text(
                        'Charts will not display default or hardcoded values.\n\nUpload or take a fruit photo on the Dashboard and analyze it across the models to generate real, empirical performance charts.',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: AppTheme.textSlate400,
                          fontSize: 14,
                          height: 1.5,
                        ),
                      ),
                      const SizedBox(height: 28),
                      ElevatedButton.icon(
                        onPressed: () => widget.onNavigate(0),
                        icon: const Icon(Icons.upload_rounded, size: 18),
                        label: const Text('Go to Dashboard & Upload Photo'),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppTheme.lime300,
                          foregroundColor: AppTheme.limeDarkText,
                          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 14),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                          textStyle: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // DYNAMIC CHAMPION CARDS (Computed strictly from live model outputs)
  // ---------------------------------------------------------------------------
  Widget _buildDynamicChampionCards(Map<AiModelType, FruitRecognitionResult> results) {
    // Find fastest model among analyzed results
    final fastestEntry = results.entries.reduce(
      (a, b) => a.value.inferenceDurationMs < b.value.inferenceDurationMs ? a : b,
    );
    // Find highest confidence model among analyzed results
    final highestConfEntry = results.entries.reduce(
      (a, b) => a.value.overallConfidence > b.value.overallConfidence ? a : b,
    );
    // Find total detected fruits
    final totalDetectedAcrossModels = results.values.fold<int>(
      0,
      (maxCount, r) => math.max(maxCount, r.totalCount),
    );

    return LayoutBuilder(
      builder: (context, constraints) {
        final isWide = constraints.maxWidth >= 720;
        final cards = [
          _buildSummaryCard(
            title: 'Speed Leader',
            badge: '⚡ Fastest',
            modelName: fastestEntry.key.displayName,
            highlightMetric: '${fastestEntry.value.inferenceDurationMs.toStringAsFixed(1)} ms',
            description: 'Lowest measured inference latency on the uploaded harvest image.',
            accentColor: AppTheme.teal,
          ),
          _buildSummaryCard(
            title: 'Confidence Leader',
            badge: '🎯 Highest Conf',
            modelName: highestConfEntry.key.displayName,
            highlightMetric:
                '${(highestConfEntry.value.overallConfidence * 100).toStringAsFixed(1)}%',
            description: 'Highest average recognition certainty across detected fruits.',
            accentColor: AppTheme.lime300,
          ),
          _buildSummaryCard(
            title: 'Max Fruits Counted',
            badge: '🧺 Peak Detection',
            modelName: '${results.length} Model(s) Active',
            highlightMetric: '$totalDetectedAcrossModels fruit(s)',
            description: 'Peak fruit count identified from the authentic .pt model proposal boxes.',
            accentColor: AppTheme.amber,
          ),
        ];

        if (isWide) {
          return Row(
            children: cards
                .map((c) => Expanded(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 6),
                        child: c,
                      ),
                    ))
                .toList(),
          );
        } else {
          return Column(
            children: cards
                .map((c) => Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: c,
                    ))
                .toList(),
          );
        }
      },
    );
  }

  // ---------------------------------------------------------------------------
  // REAL LATENCY & SPEED BAR CHART (Zero hardcoded values)
  // ---------------------------------------------------------------------------
  Widget _buildRealLatencyChart(Map<AiModelType, FruitRecognitionResult> results) {
    final maxLatency = results.values.fold<double>(
      10.0,
      (maxVal, r) => math.max(maxVal, r.inferenceDurationMs),
    );

    return FruitCard(
      title: 'Measured Inference Latency (milliseconds)',
      subtitle: 'Real time measured per model on your uploaded photo (lower is faster)',
      icon: const Icon(Icons.speed_rounded),
      child: Column(
        children: results.entries.map((entry) {
          final model = entry.key;
          final res = entry.value;
          final color = _getColorForModel(model);

          return Padding(
            padding: const EdgeInsets.only(bottom: 14),
            child: _buildLatencyBar(
              modelName: model.displayName,
              latencyMs: res.inferenceDurationMs,
              maxLatencyMs: maxLatency * 1.15,
              color: color,
              badge: '${res.inferenceDurationMs.toStringAsFixed(1)} ms',
            ),
          );
        }).toList(),
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // REAL CONFIDENCE COMPARISON CHART (Zero hardcoded values)
  // ---------------------------------------------------------------------------
  Widget _buildRealConfidenceChart(Map<AiModelType, FruitRecognitionResult> results) {
    return FruitCard(
      title: 'Overall Detection Confidence (%)',
      subtitle: 'Average neural network certainty for detected fruits on this photo',
      icon: const Icon(Icons.analytics_rounded),
      child: Column(
        children: results.entries.map((entry) {
          final model = entry.key;
          final res = entry.value;
          final color = _getColorForModel(model);
          final confPct = res.overallConfidence.clamp(0.0, 1.0);

          return Padding(
            padding: const EdgeInsets.only(bottom: 14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      model.displayName,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    Text(
                      '${(confPct * 100).toStringAsFixed(1)}%',
                      style: TextStyle(
                        color: color,
                        fontSize: 12,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                ClipRRect(
                  borderRadius: BorderRadius.circular(6),
                  child: LinearProgressIndicator(
                    value: confPct,
                    backgroundColor: Colors.white.withValues(alpha: 0.06),
                    valueColor: AlwaysStoppedAnimation<Color>(color),
                    minHeight: 10,
                  ),
                ),
              ],
            ),
          );
        }).toList(),
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // REAL FRUIT COUNTS TABLE BY MODEL (Strictly from real bounding box detections)
  // ---------------------------------------------------------------------------
  Widget _buildRealFruitCountTable(Map<AiModelType, FruitRecognitionResult> results) {
    const fruits = ['Watermelon', 'Dragon Fruit', 'Kiwi', 'Orange'];

    int getFruitCount(FruitRecognitionResult r, String fruitName) {
      final q = fruitName.toLowerCase();
      int count = 0;
      for (final b in r.boundingBoxes) {
        if (b.fruitType.toLowerCase().contains(q)) {
          count++;
        }
      }
      return count;
    }

    final models = results.keys.toList();

    return FruitCard(
      title: 'Fruit Detection Breakdown by Model',
      subtitle: 'Real counts detected per fruit class for the uploaded harvest image',
      icon: const Icon(Icons.table_chart_outlined),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: DataTable(
          columnSpacing: 28,
          headingRowColor: WidgetStateProperty.all(Colors.white.withValues(alpha: 0.04)),
          columns: [
            const DataColumn(
              label: Text(
                'FRUIT CLASS',
                style: TextStyle(
                  fontWeight: FontWeight.bold,
                  color: AppTheme.textSlate400,
                  fontSize: 11,
                ),
              ),
            ),
            ...models.map((m) {
              final color = _getColorForModel(m);
              return DataColumn(
                label: Text(
                  m.displayName,
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    color: color,
                    fontSize: 12,
                  ),
                ),
              );
            }),
          ],
          rows: [
            ...fruits.map((fruitName) {
              final emoji = _getEmojiForFruit(fruitName);
              return DataRow(
                cells: [
                  DataCell(
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(emoji, style: const TextStyle(fontSize: 14)),
                        const SizedBox(width: 8),
                        Text(
                          fruitName,
                          style: const TextStyle(
                            fontWeight: FontWeight.w600,
                            color: Colors.white,
                            fontSize: 12.5,
                          ),
                        ),
                      ],
                    ),
                  ),
                  ...models.map((m) {
                    final res = results[m]!;
                    final count = getFruitCount(res, fruitName);
                    return DataCell(
                      Text(
                        count.toString(),
                        style: TextStyle(
                          color: count > 0 ? Colors.white : AppTheme.textSlate500,
                          fontWeight: count > 0 ? FontWeight.bold : FontWeight.normal,
                          fontSize: 12.5,
                        ),
                      ),
                    );
                  }),
                ],
              );
            }),
            // Total Row
            DataRow(
              color: WidgetStateProperty.all(Colors.white.withValues(alpha: 0.03)),
              cells: [
                const DataCell(
                  Text(
                    'TOTAL FRUITS',
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      color: AppTheme.lime300,
                      fontSize: 12,
                      letterSpacing: 0.5,
                    ),
                  ),
                ),
                ...models.map((m) {
                  final res = results[m]!;
                  return DataCell(
                    Text(
                      '${res.totalCount}',
                      style: const TextStyle(
                        fontWeight: FontWeight.bold,
                        color: AppTheme.lime300,
                        fontSize: 13,
                      ),
                    ),
                  );
                }),
              ],
            ),
          ],
        ),
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // HELPER WIDGETS & METHODS
  // ---------------------------------------------------------------------------
  Widget _buildSummaryCard({
    required String title,
    required String badge,
    required String modelName,
    required String highlightMetric,
    required String description,
    required Color accentColor,
  }) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppTheme.darkCardBg,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: accentColor.withValues(alpha: 0.3), width: 1.2),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.3),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                title,
                style: const TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.bold,
                  color: AppTheme.textSlate400,
                  letterSpacing: 1.0,
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                decoration: BoxDecoration(
                  color: accentColor.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  badge,
                  style: TextStyle(color: accentColor, fontWeight: FontWeight.bold, fontSize: 10.5),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            modelName,
            style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: Colors.white),
          ),
          const SizedBox(height: 4),
          Text(
            highlightMetric,
            style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: accentColor),
          ),
          const SizedBox(height: 6),
          Text(
            description,
            style: const TextStyle(fontSize: 11.5, color: AppTheme.textSlate400, height: 1.35),
          ),
        ],
      ),
    );
  }

  Widget _buildLatencyBar({
    required String modelName,
    required double latencyMs,
    required double maxLatencyMs,
    required Color color,
    required String badge,
  }) {
    final pct = (latencyMs / (maxLatencyMs > 0 ? maxLatencyMs : 1.0)).clamp(0.04, 1.0);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              modelName,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 13,
                fontWeight: FontWeight.w600,
              ),
            ),
            Text(
              badge,
              style: TextStyle(color: color, fontSize: 12, fontWeight: FontWeight.bold),
            ),
          ],
        ),
        const SizedBox(height: 6),
        ClipRRect(
          borderRadius: BorderRadius.circular(6),
          child: LinearProgressIndicator(
            value: pct,
            backgroundColor: Colors.white.withValues(alpha: 0.06),
            valueColor: AlwaysStoppedAnimation<Color>(color),
            minHeight: 10,
          ),
        ),
      ],
    );
  }

  Color _getColorForModel(AiModelType model) {
    switch (model) {
      case AiModelType.resnet50:
        return AppTheme.lime300;
      case AiModelType.efficientnetB0:
        return AppTheme.amber;
      case AiModelType.mobilenetV3:
        return AppTheme.teal;
    }
  }

  String _getEmojiForFruit(String fruitName) {
    final lower = fruitName.toLowerCase();
    if (lower.contains('watermelon')) return '🍉';
    if (lower.contains('dragon')) return '🐉';
    if (lower.contains('kiwi')) return '🥝';
    if (lower.contains('orange')) return '🍊';
    return '🍎';
  }
}
