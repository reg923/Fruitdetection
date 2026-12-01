import 'package:flutter/material.dart';
import '../models/ai_model_info.dart';
import '../services/model_service.dart';
import '../theme/app_theme.dart';
import 'status_badge.dart';

class ModelDetailSheet extends StatefulWidget {
  final AiModelType model;
  final ModelService modelService;
  final bool isSelected;
  final VoidCallback onSelectModel;

  const ModelDetailSheet({
    super.key,
    required this.model,
    required this.modelService,
    required this.isSelected,
    required this.onSelectModel,
  });

  static Future<void> show(
    BuildContext context, {
    required AiModelType model,
    required ModelService modelService,
    required bool isSelected,
    required VoidCallback onSelectModel,
  }) {
    return showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => ModelDetailSheet(
        model: model,
        modelService: modelService,
        isSelected: isSelected,
        onSelectModel: onSelectModel,
      ),
    );
  }

  @override
  State<ModelDetailSheet> createState() => _ModelDetailSheetState();
}

class _ModelDetailSheetState extends State<ModelDetailSheet> {
  void _openEditDialog() {
    final current = widget.modelService.getMetricsFor(widget.model);

    final accController = TextEditingController(
      text: current.accuracy != null ? current.accuracy.toString() : '',
    );
    final speedController = TextEditingController(
      text: current.inferenceSpeedMs != null
          ? current.inferenceSpeedMs.toString()
          : '',
    );
    final precController = TextEditingController(
      text: current.precision != null ? current.precision.toString() : '',
    );
    final recController = TextEditingController(
      text: current.recall != null ? current.recall.toString() : '',
    );
    final f1Controller = TextEditingController(
      text: current.f1Score != null ? current.f1Score.toString() : '',
    );
    final mapController = TextEditingController(
      text: current.mAP != null ? current.mAP.toString() : '',
    );

    showDialog(
      context: context,
      builder: (dialogCtx) => AlertDialog(
        title: Row(
          children: [
            const Icon(Icons.edit_note, color: AppTheme.primaryGreen),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                'Enter ${widget.model.displayName} Test Results',
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
        content: SizedBox(
          width: 440,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Enter actual validation numbers measured from your trained model tests.',
                  style: TextStyle(fontSize: 13, color: AppTheme.textSecondary),
                ),
                const SizedBox(height: 14),
                TextField(
                  controller: accController,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  decoration: const InputDecoration(
                    labelText: 'Accuracy (%)',
                    hintText: 'e.g. 96.2',
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: speedController,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  decoration: const InputDecoration(
                    labelText: 'Counting Speed (ms)',
                    hintText: 'e.g. 38.5',
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: precController,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  decoration: const InputDecoration(
                    labelText: 'Precision (%)',
                    hintText: 'e.g. 95.8',
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: recController,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  decoration: const InputDecoration(
                    labelText: 'Recall (%)',
                    hintText: 'e.g. 94.5',
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: f1Controller,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  decoration: const InputDecoration(
                    labelText: 'F1-Score (%)',
                    hintText: 'e.g. 95.1',
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: mapController,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  decoration: const InputDecoration(
                    labelText: 'mAP - Mean Average Precision (%)',
                    hintText: 'e.g. 92.4',
                  ),
                ),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () {
              widget.modelService.resetModelMetrics(widget.model);
              Navigator.pop(dialogCtx);
              setState(() {});
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(content: Text('${widget.model.displayName} reset to Awaiting Evaluation.')),
              );
            },
            child: const Text('Reset to Pending'),
          ),
          ElevatedButton(
            onPressed: () {
              final acc = double.tryParse(accController.text.trim());
              final speed = double.tryParse(speedController.text.trim());
              final prec = double.tryParse(precController.text.trim());
              final rec = double.tryParse(recController.text.trim());
              final f1 = double.tryParse(f1Controller.text.trim());
              final map = double.tryParse(mapController.text.trim());

              widget.modelService.updateMetrics(
                widget.model,
                ModelEvaluationMetrics(
                  accuracy: acc,
                  inferenceSpeedMs: speed,
                  precision: prec,
                  recall: rec,
                  f1Score: f1,
                  mAP: map,
                ),
              );

              Navigator.pop(dialogCtx);
              setState(() {});
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  content: Text('Saved test metrics for ${widget.model.displayName}.'),
                  backgroundColor: AppTheme.primaryGreen,
                ),
              );
            },
            child: const Text('Save Test Results'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final metrics = widget.modelService.getMetricsFor(widget.model);

    return Container(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.of(context).size.height * 0.88,
      ),
      decoration: const BoxDecoration(
        color: AppTheme.surfaceWhite,
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Drag handle
            Center(
              child: Container(
                margin: const EdgeInsets.only(top: 12, bottom: 8),
                width: 44,
                height: 5,
                decoration: BoxDecoration(
                  color: AppTheme.borderLight,
                  borderRadius: BorderRadius.circular(4),
                ),
              ),
            ),

            // Sheet Header
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
              child: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: AppTheme.primaryLight,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: const Icon(Icons.analytics, color: AppTheme.primaryGreen, size: 24),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Text(
                              widget.model.displayName,
                              style: const TextStyle(
                                fontSize: 20,
                                fontWeight: FontWeight.w900,
                                color: AppTheme.textPrimary,
                              ),
                            ),
                            const SizedBox(width: 8),
                            StatusBadge(
                              label: widget.model.category,
                              variant: widget.isSelected ? BadgeVariant.success : BadgeVariant.neutral,
                            ),
                          ],
                        ),
                        const SizedBox(height: 2),
                        Text(
                          widget.model.description,
                          style: const TextStyle(fontSize: 13, color: AppTheme.textSecondary),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close),
                    onPressed: () => Navigator.pop(context),
                  ),
                ],
              ),
            ),

            const Divider(height: 1),

            // Scrollable Metrics Explained Body
            Flexible(
              child: SingleChildScrollView(
                padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // Notice banner about metrics
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: AppTheme.surfaceMuted,
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: AppTheme.borderLight),
                      ),
                      child: const Row(
                        children: [
                          Icon(Icons.lightbulb_outline, color: AppTheme.accentAmber, size: 20),
                          SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              'Every metric below is explained in everyday farming terms. No fake or simulated numbers are shown.',
                              style: TextStyle(fontSize: 12, color: AppTheme.textSecondary),
                            ),
                          ),
                        ],
                      ),
                    ),

                    const SizedBox(height: 16),

                    // 1. Accuracy
                    _buildMetricCard(
                      title: 'Accuracy',
                      value: metrics.accuracyLabel,
                      icon: Icons.verified_outlined,
                      color: AppTheme.primaryGreen,
                      explanation: PlainMetricExplanation.all['accuracy']!,
                    ),

                    const SizedBox(height: 12),

                    // 2. Speed
                    _buildMetricCard(
                      title: 'Counting Speed',
                      value: metrics.inferenceSpeedLabel,
                      icon: Icons.speed,
                      color: AppTheme.accentOrange,
                      explanation: PlainMetricExplanation.all['speed']!,
                    ),

                    const SizedBox(height: 12),

                    // 3. Precision
                    _buildMetricCard(
                      title: 'Precision (Avoids False Alarms)',
                      value: metrics.precisionLabel,
                      icon: Icons.filter_center_focus,
                      color: const Color(0xFF0284C7),
                      explanation: PlainMetricExplanation.all['precision']!,
                    ),

                    const SizedBox(height: 12),

                    // 4. Recall
                    _buildMetricCard(
                      title: 'Recall (Finds Every Fruit)',
                      value: metrics.recallLabel,
                      icon: Icons.search_outlined,
                      color: const Color(0xFF7C3AED),
                      explanation: PlainMetricExplanation.all['recall']!,
                    ),

                    const SizedBox(height: 12),

                    // 5. F1-Score
                    _buildMetricCard(
                      title: 'F1-Score (Balanced Rating)',
                      value: metrics.f1ScoreLabel,
                      icon: Icons.balance,
                      color: const Color(0xFF059669),
                      explanation: PlainMetricExplanation.all['f1']!,
                    ),

                    const SizedBox(height: 12),

                    // 6. mAP (Mean Average Precision)
                    _buildMetricCard(
                      title: 'mAP (Box Placement Accuracy)',
                      value: metrics.mAPLabel,
                      icon: Icons.crop_free,
                      color: const Color(0xFFD97706),
                      explanation: PlainMetricExplanation.all['map']!,
                    ),
                  ],
                ),
              ),
            ),

            const Divider(height: 1),

            // Bottom Actions Bar
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
              child: Wrap(
                spacing: 12,
                runSpacing: 10,
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  OutlinedButton.icon(
                    onPressed: _openEditDialog,
                    icon: const Icon(Icons.edit, size: 16),
                    label: const Text('Enter Test Results'),
                  ),
                  if (!widget.isSelected)
                    ElevatedButton.icon(
                      onPressed: () {
                        widget.onSelectModel();
                        Navigator.pop(context);
                      },
                      icon: const Icon(Icons.check, size: 18),
                      label: Text('Use ${widget.model.displayName}'),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppTheme.primaryGreen,
                      ),
                    )
                  else
                    const StatusBadge(
                      label: 'Active Model',
                      variant: BadgeVariant.success,
                      icon: Icons.check,
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildMetricCard({
    required String title,
    required String value,
    required IconData icon,
    required Color color,
    required PlainMetricExplanation explanation,
  }) {
    final isAwaiting = value.toLowerCase().contains('not available') ||
        value.toLowerCase().contains('awaiting');

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: isAwaiting ? AppTheme.surfaceMuted : color.withValues(alpha: 0.05),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: isAwaiting ? AppTheme.borderLight : color.withValues(alpha: 0.3),
          width: 1.2,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: 20, color: isAwaiting ? AppTheme.textMuted : color),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  title,
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w800,
                    color: isAwaiting ? AppTheme.textPrimary : color,
                  ),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: isAwaiting ? AppTheme.surfaceWhite : color.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(
                    color: isAwaiting ? AppTheme.borderLight : color.withValues(alpha: 0.4),
                  ),
                ),
                child: Text(
                  value,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w900,
                    color: isAwaiting ? AppTheme.textMuted : color,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            explanation.simpleDefinition,
            style: const TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: AppTheme.textPrimary,
            ),
          ),
          const SizedBox(height: 4),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('🚜 ', style: TextStyle(fontSize: 12)),
              Expanded(
                child: Text(
                  explanation.farmerAnalogy,
                  style: const TextStyle(
                    fontSize: 12,
                    color: AppTheme.textSecondary,
                    height: 1.3,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
