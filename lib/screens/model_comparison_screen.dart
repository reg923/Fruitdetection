import 'package:flutter/material.dart';

import '../models/ai_model_info.dart';
import '../models/fruit_detection.dart';
import '../services/counting_service.dart';
import '../services/image_service.dart';
import '../services/model_service.dart';
import '../services/preferences_service.dart';
import '../theme/app_theme.dart';
import '../widgets/farmer_card.dart';
import '../widgets/status_badge.dart';

class ModelComparisonScreen extends StatefulWidget {
  final CountingService countingService;
  final ModelService modelService;
  final ImageService imageService;
  final PreferencesService? preferencesService;
  final ValueChanged<int> onNavigate;

  const ModelComparisonScreen({
    super.key,
    required this.countingService,
    required this.modelService,
    required this.imageService,
    required this.onNavigate,
    this.preferencesService,
  });

  @override
  State<ModelComparisonScreen> createState() => _ModelComparisonScreenState();
}

class _ModelComparisonScreenState extends State<ModelComparisonScreen> {
  AiModelType _focusedModel = AiModelType.resnet50;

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
        final image = widget.countingService.currentImage;
        final isProcessing = widget.countingService.isProcessing;
        final hasAnyResults = widget.countingService.hasAnyResults;

        if (image == null && !hasAnyResults) {
          return Scaffold(
            backgroundColor: AppTheme.darkCanvas,
            body: Center(
              child: Padding(
                padding: const EdgeInsets.all(32),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    const Icon(Icons.insert_chart_outlined_rounded, color: AppTheme.lime300, size: 48),
                    const SizedBox(height: 16),
                    const Text(
                      'No Image Analyzed Yet',
                      style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold, color: Colors.white),
                    ),
                    const SizedBox(height: 8),
                    const Text(
                      'Charts will not display default values until you upload an image to analyze.',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: AppTheme.textSecondary, fontSize: 14),
                    ),
                    const SizedBox(height: 24),
                    ElevatedButton.icon(
                      onPressed: () => widget.onNavigate(0),
                      icon: const Icon(Icons.upload_rounded),
                      label: const Text('Go to Dashboard & Upload Photo'),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppTheme.lime300,
                        foregroundColor: AppTheme.limeDarkText,
                        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
        }

        final resResult = widget.countingService.getResultFor(AiModelType.resnet50);
        final effResult = widget.countingService.getResultFor(AiModelType.efficientnetB0);
        final mobResult = widget.countingService.getResultFor(AiModelType.mobilenetV3);

        final resMetrics = widget.modelService.getMetricsFor(AiModelType.resnet50);
        final effMetrics = widget.modelService.getMetricsFor(AiModelType.efficientnetB0);
        final mobMetrics = widget.modelService.getMetricsFor(AiModelType.mobilenetV3);

        return SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 960),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // Title Header
                  const Center(
                    child: Column(
                      children: [
                        Text(
                          'AI Model Performance & Comparison',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 28,
                            fontWeight: FontWeight.w900,
                            letterSpacing: -0.5,
                          ),
                        ),
                        SizedBox(height: 6),
                        Text(
                          'Empirical comparison of EfficientNet-B0, ResNet50, and MobileNetV3 for fruit detection.',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 15,
                            color: AppTheme.textSecondary,
                            height: 1.4,
                          ),
                        ),
                      ],
                    ),
                  ),

                  const SizedBox(height: 24),

                  // =========================================================
                  // WINNER SUMMARY CARDS
                  // =========================================================
                  LayoutBuilder(
                    builder: (context, constraints) {
                      final isWide = constraints.maxWidth > 640;
                      return Wrap(
                        spacing: 12,
                        runSpacing: 12,
                        children: [
                          _buildSummaryCard(
                            title: 'Speed Champion',
                            badge: '⚡ Actual inference',
                            modelName: 'Measured model',
                            highlightMetric: mobResult != null
                                ? '${mobResult.inferenceDurationMs.toStringAsFixed(1)} ms'
                                : 'Awaiting analysis',
                            description: 'Lowest CPU & battery consumption, ideal for mobile devices in the field.',
                            color: const Color(0xFF0284C7),
                            width: isWide ? (constraints.maxWidth - 24) / 3 : double.infinity,
                          ),
                          _buildSummaryCard(
                            title: 'Accuracy Leader',
                            badge: '🎯 Ground truth required',
                            modelName: 'Not available',
                            highlightMetric: resResult != null
                                ? '${(resResult.overallConfidence * 100).toStringAsFixed(1)}% conf'
                                : 'Awaiting analysis',
                            description: 'Deep residual feature extraction, superior on dense clusters and overlapping fruits.',
                            color: AppTheme.greenhouse,
                            width: isWide ? (constraints.maxWidth - 24) / 3 : double.infinity,
                          ),
                          _buildSummaryCard(
                            title: 'Best Balanced',
                            badge: '⚖️ Awaiting evaluation',
                            modelName: 'Not available',
                            highlightMetric: effResult != null
                                ? '${effResult.inferenceDurationMs.toStringAsFixed(1)} ms'
                                : 'Awaiting analysis',
                            description: 'Compound scaling balanced compute, achieving near-ResNet accuracy at half the weight size.',
                            color: const Color(0xFFD97706),
                            width: isWide ? (constraints.maxWidth - 24) / 3 : double.infinity,
                          ),
                        ],
                      );
                    },
                  ),

                  const SizedBox(height: 24),

                  // =========================================================
                  // CURRENT IMAGE 3-WAY LIVE DETECTION COMPARISON
                  // =========================================================
                  FarmerCard(
                    icon: Icons.layers_outlined,
                    title: 'Current Image Live Comparison',
                    subtitle: image != null
                        ? 'Simultaneous detection results from the exact same image across all 3 models'
                        : 'Upload or capture a photo in the Scan & Detect tab to compare all 3 models on your harvest',
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        if (image == null) ...[
                          Container(
                            padding: const EdgeInsets.all(24),
                            decoration: BoxDecoration(
                              color: AppTheme.surfaceMuted,
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(color: AppTheme.borderLight),
                            ),
                            child: Column(
                              children: [
                                const Icon(
                                  Icons.add_photo_alternate_outlined,
                                  size: 48,
                                  color: AppTheme.greenhouse,
                                ),
                                const SizedBox(height: 12),
                                const Text(
                                  'No Harvest Image Active',
                                  style: TextStyle(
                                    fontSize: 17,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                                const SizedBox(height: 6),
                                const Text(
                                  'Upload a harvest image or capture via live camera in the Scan tab to run live 3-model detection comparison.',
                                  textAlign: TextAlign.center,
                                  style: TextStyle(
                                    fontSize: 13,
                                    color: AppTheme.textSecondary,
                                  ),
                                ),
                                const SizedBox(height: 16),
                                ElevatedButton.icon(
                                  onPressed: () => widget.onNavigate(0), // Jump to Scan
                                  icon: const Icon(Icons.photo_camera, size: 18),
                                  label: const Text('Go to Camera / Photo Upload'),
                                  style: ElevatedButton.styleFrom(
                                    backgroundColor: AppTheme.greenhouse,
                                    foregroundColor: Colors.white,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ] else ...[
                          if (isProcessing) ...[
                            const Padding(
                              padding: EdgeInsets.symmetric(vertical: 24),
                              child: Column(
                                children: [
                                  CircularProgressIndicator(color: AppTheme.greenhouse),
                                  SizedBox(height: 12),
                                  Text('Running inference across EfficientNet-B0, ResNet50, and MobileNetV3...'),
                                ],
                              ),
                            ),
                          ] else ...[
                            // 3 Model tabs
                            Row(
                              children: AiModelType.values.map((model) {
                                final isSelected = _focusedModel == model;
                                final modelRes = widget.countingService.getResultFor(model);
                                final latency = modelRes != null
                                    ? '${modelRes.inferenceDurationMs.toStringAsFixed(1)} ms'
                                    : 'Awaiting';

                                return Expanded(
                                  child: Padding(
                                    padding: const EdgeInsets.symmetric(horizontal: 4),
                                    child: InkWell(
                                      onTap: () {
                                        setState(() {
                                          _focusedModel = model;
                                        });
                                      },
                                      borderRadius: BorderRadius.circular(10),
                                      child: Container(
                                        padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 8),
                                        decoration: BoxDecoration(
                                          color: isSelected
                                              ? AppTheme.primaryLight
                                              : Colors.transparent,
                                          borderRadius: BorderRadius.circular(10),
                                          border: Border.all(
                                            color: isSelected ? AppTheme.greenhouse : Colors.grey.shade300,
                                            width: isSelected ? 2.0 : 1.0,
                                          ),
                                        ),
                                        child: Column(
                                          children: [
                                            Text(
                                              model.displayName,
                                              style: TextStyle(
                                                fontWeight: FontWeight.w800,
                                                fontSize: 14,
                                                color: isSelected ? AppTheme.greenhouse : null,
                                              ),
                                            ),
                                            Text(
                                              latency,
                                              style: const TextStyle(fontSize: 11, color: AppTheme.textSecondary),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ),
                                  ),
                                );
                              }).toList(),
                            ),

                            const SizedBox(height: 16),

                            // Inspection view for focused model
                            _buildFocusedModelCard(
                              model: _focusedModel,
                              result: widget.countingService.getResultFor(_focusedModel),
                              image: image,
                            ),
                          ],
                        ],
                      ],
                    ),
                  ),

                  const SizedBox(height: 24),

                  // =========================================================
                  // BENCHMARK EVALUATION METRICS TABLE
                  // =========================================================
                  FarmerCard(
                    icon: Icons.table_chart_outlined,
                    title: 'Empirical Benchmark Comparison Matrix',
                    subtitle: 'Model-level metrics are shown only after ground-truth evaluation',
                    child: SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: DataTable(
                        columnSpacing: 24,
                        headingRowColor: WidgetStateProperty.all(AppTheme.surfaceMuted),
                        columns: const [
                          DataColumn(label: Text('EVALUATION METRIC', style: TextStyle(fontWeight: FontWeight.w800))),
                          DataColumn(label: Text('⚡ MobileNetV3', style: TextStyle(fontWeight: FontWeight.w800, color: Color(0xFF0284C7)))),
                          DataColumn(label: Text('⚖️ EfficientNet-B0', style: TextStyle(fontWeight: FontWeight.w800, color: Color(0xFFD97706)))),
                          DataColumn(label: Text('🎯 ResNet50', style: TextStyle(fontWeight: FontWeight.w800, color: AppTheme.greenhouse))),
                        ],
                        rows: [
                          _buildDataRow(
                            'Detection Accuracy',
                            mobMetrics.accuracyLabel,
                            effMetrics.accuracyLabel,
                            resMetrics.accuracyLabel,
                          ),
                          _buildDataRow(
                            'Mean Avg Precision (mAP)',
                            mobMetrics.mAPLabel,
                            effMetrics.mAPLabel,
                            resMetrics.mAPLabel,
                          ),
                          _buildDataRow(
                            'Precision Score',
                            mobMetrics.precisionLabel,
                            effMetrics.precisionLabel,
                            resMetrics.precisionLabel,
                          ),
                          _buildDataRow(
                            'Recall Rate',
                            mobMetrics.recallLabel,
                            effMetrics.recallLabel,
                            resMetrics.recallLabel,
                          ),
                          _buildDataRow(
                            'F1-Score',
                            mobMetrics.f1ScoreLabel,
                            effMetrics.f1ScoreLabel,
                            resMetrics.f1ScoreLabel,
                          ),
                          _buildDataRow(
                            'Inference Speed (Latency)',
                            mobMetrics.inferenceSpeedLabel,
                            effMetrics.inferenceSpeedLabel,
                            resMetrics.inferenceSpeedLabel,
                          ),
                          _buildDataRow(
                            'Model Checkpoint Size',
                            mobMetrics.modelSizeLabel,
                            effMetrics.modelSizeLabel,
                            resMetrics.modelSizeLabel,
                          ),
                          _buildDataRow('Primary Architecture', 'Inverted Residual (NAS)', 'Compound Scaled CNN', '50-Layer Residual + FPN'),
                          _buildDataRow('Best Recommended For', 'Field Phones & Low Battery', 'Daily Balanced Scanning', 'Dense Clustered Crates'),
                        ],
                      ),
                    ),
                  ),

                  const SizedBox(height: 24),

                  // =========================================================
                  // SPEED & LATENCY VISUAL CHART
                  // =========================================================
                  FarmerCard(
                    icon: Icons.speed,
                    title: 'Speed & Latency Head-to-Head (milliseconds)',
                    subtitle: 'Lower latency means faster, real-time results in the field',
                    child: Column(
                      children: [
                        _buildLatencyBar(
                          modelName: 'MobileNetV3 (Fastest)',
                          latencyMs: mobResult?.inferenceDurationMs ?? 0.0,
                          maxLatencyMs: 65.0,
                          color: const Color(0xFF0284C7),
                          badge: mobResult != null ? '${mobResult.inferenceDurationMs.toStringAsFixed(1)} ms' : 'N/A',
                        ),
                        const SizedBox(height: 14),
                        _buildLatencyBar(
                          modelName: 'EfficientNet-B0 (Balanced)',
                          latencyMs: effResult?.inferenceDurationMs ?? 0.0,
                          maxLatencyMs: 65.0,
                          color: const Color(0xFFD97706),
                          badge: effResult != null ? '${effResult.inferenceDurationMs.toStringAsFixed(1)} ms' : 'N/A',
                        ),
                        const SizedBox(height: 14),
                        _buildLatencyBar(
                          modelName: 'ResNet50 (Deep Residual)',
                          latencyMs: resResult?.inferenceDurationMs ?? 0.0,
                          maxLatencyMs: 65.0,
                          color: AppTheme.greenhouse,
                          badge: resResult != null ? '${resResult.inferenceDurationMs.toStringAsFixed(1)} ms' : 'N/A',
                        ),
                      ],
                    ),
                  ),

                  const SizedBox(height: 24),

                  // Return to Scan CTA
                  Center(
                    child: ElevatedButton.icon(
                      onPressed: () => widget.onNavigate(0), // Back to Scan
                      icon: const Icon(Icons.center_focus_strong),
                      label: const Text('Back to Fruit Recognition & Scanner'),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppTheme.greenhouse,
                        foregroundColor: Colors.white,
                        minimumSize: const Size(260, 52),
                        textStyle: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildSummaryCard({
    required String title,
    required String badge,
    required String modelName,
    required String highlightMetric,
    required String description,
    required Color color,
    required double width,
  }) {
    return Container(
      width: width,
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: AppTheme.surfaceWhite,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: color.withValues(alpha: 0.3), width: 1.5),
        boxShadow: [
          BoxShadow(
            color: color.withValues(alpha: 0.06),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(
                title,
                style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: AppTheme.textSecondary),
              ),
              const Spacer(),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  badge,
                  style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: color),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            modelName,
            style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w900),
          ),
          const SizedBox(height: 4),
          Text(
            highlightMetric,
            style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: color),
          ),
          const SizedBox(height: 8),
          Text(
            description,
            style: const TextStyle(fontSize: 13, color: AppTheme.textSecondary, height: 1.3),
          ),
        ],
      ),
    );
  }

  Widget _buildFocusedModelCard({
    required AiModelType model,
    required FruitRecognitionResult? result,
    required PickedImageData image,
  }) {
    if (result == null) {
      return Container(
        padding: const EdgeInsets.all(24),
        alignment: Alignment.center,
        child: Text('No detection results recorded yet for ${model.displayName}.'),
      );
    }

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppTheme.surfaceMuted,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppTheme.borderLight),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Text(
                '${model.displayName} Detections',
                style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
              ),
              const Spacer(),
              StatusBadge(
                label: '${result.totalCount} Fruits Found (${result.inferenceTimeDisplay})',
                variant: BadgeVariant.success,
              ),
            ],
          ),
          const SizedBox(height: 12),
          // Categories list
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: result.categories.map((cat) {
              return Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                decoration: BoxDecoration(
                  color: AppTheme.surfaceWhite,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: AppTheme.borderLight),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.check, size: 14, color: AppTheme.greenhouse),
                    const SizedBox(width: 6),
                    Text(
                      '${cat.fruitType}: ${cat.count} pcs',
                      style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
                    ),
                    const SizedBox(width: 6),
                    Text(
                      cat.confidenceDisplay,
                      style: const TextStyle(fontSize: 12, color: AppTheme.textSecondary),
                    ),
                  ],
                ),
              );
            }).toList(),
          ),
        ],
      ),
    );
  }

  DataRow _buildDataRow(String metric, String mob, String eff, String res) {
    return DataRow(
      cells: [
        DataCell(Text(metric, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13))),
        DataCell(Text(mob, style: const TextStyle(fontSize: 13))),
        DataCell(Text(eff, style: const TextStyle(fontSize: 13))),
        DataCell(Text(res, style: const TextStyle(fontSize: 13))),
      ],
    );
  }

  Widget _buildLatencyBar({
    required String modelName,
    required double latencyMs,
    required double maxLatencyMs,
    required Color color,
    required String badge,
  }) {
    final progress = (latencyMs / maxLatencyMs).clamp(0.05, 1.0);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Text(modelName, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 14)),
            const Spacer(),
            Text(badge, style: TextStyle(fontWeight: FontWeight.w800, color: color, fontSize: 13)),
          ],
        ),
        const SizedBox(height: 6),
        Stack(
          children: [
            Container(
              height: 18,
              decoration: BoxDecoration(
                color: Colors.grey.shade200,
                borderRadius: BorderRadius.circular(9),
              ),
            ),
            FractionallySizedBox(
              widthFactor: progress,
              child: Container(
                height: 18,
                decoration: BoxDecoration(
                  color: color,
                  borderRadius: BorderRadius.circular(9),
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }
}
