import 'package:flutter/material.dart';
import '../models/ai_model_info.dart';
import '../services/api_client.dart';
import '../services/counting_service.dart';
import '../services/history_service.dart';
import '../services/model_service.dart';
import '../services/preferences_service.dart';
import '../theme/app_theme.dart';
import '../widgets/fruit_ui.dart';

class SettingsScreen extends StatefulWidget {
  final ApiClient? apiClient;
  final ModelService? modelService;
  final HistoryService historyService;
  final CountingService? countingService;
  final AiModelType activeDefaultModel;
  final ValueChanged<AiModelType>? onDefaultModelChanged;
  final ValueChanged<bool>? onConnectionStatusChanged;
  final bool isBackendConnected;
  final PreferencesService preferencesService;

  const SettingsScreen({
    super.key,
    this.apiClient,
    this.modelService,
    required this.historyService,
    this.countingService,
    required this.activeDefaultModel,
    this.onDefaultModelChanged,
    this.onConnectionStatusChanged,
    required this.isBackendConnected,
    required this.preferencesService,
  });

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  bool _confirmClear = false;

  @override
  Widget build(BuildContext context) {
    final prefs = widget.preferencesService;
    final historyCount = widget.historyService.records.length;

    return Scaffold(
      backgroundColor: AppTheme.darkCanvas,
      body: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 28),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const PageHeader(
              eyebrow: 'Settings',
              title: 'Settings',
              subtitle: 'Preferences are saved automatically on this device.',
            ),
            const SizedBox(height: 16),
            LayoutBuilder(
              builder: (context, constraints) {
                final isWide = constraints.maxWidth >= 900;
                final col1 = [
                  _buildDisplayCard(context, prefs),
                  const SizedBox(height: 16),
                  _buildDetectionCard(context, prefs),
                ];
                final col2 = [
                  _buildHistoryCard(context, prefs, historyCount),
                  const SizedBox(height: 16),
                  _buildAboutCard(context),
                ];

                if (isWide) {
                  return Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(child: Column(children: col1)),
                      const SizedBox(width: 16),
                      Expanded(child: Column(children: col2)),
                    ],
                  );
                } else {
                  return Column(children: [...col1, const SizedBox(height: 16), ...col2]);
                }
              },
            ),
          ],
        ),
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // DISPLAY SECTION: Theme Mode & Larger Text
  // ---------------------------------------------------------------------------
  Widget _buildDisplayCard(BuildContext context, PreferencesService prefs) {
    final isDark = prefs.isDarkMode;

    return FruitCard(
      title: 'Display',
      subtitle: 'Theme and text size preferences',
      icon: const Icon(Icons.palette_outlined),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Theme Toggle
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: const [
                    Text(
                      'Dark theme',
                      style: TextStyle(color: Colors.white, fontSize: 14, fontWeight: FontWeight.bold),
                    ),
                    SizedBox(height: 2),
                    Text(
                      'Use dark obsidian palette for comfortable viewing',
                      style: TextStyle(color: AppTheme.textSlate500, fontSize: 11),
                    ),
                  ],
                ),
              ),
              Switch(
                value: isDark,
                activeThumbColor: AppTheme.lime300,
                activeTrackColor: AppTheme.lime300.withValues(alpha: 0.3),
                onChanged: (val) {
                  prefs.setThemeMode(val ? ThemeMode.dark : ThemeMode.light);
                  setState(() {});
                },
              ),
            ],
          ),
          const SizedBox(height: 16),
          Divider(color: Colors.white.withValues(alpha: 0.06), height: 1),
          const SizedBox(height: 16),

          // Larger Text Size Control
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: const [
                    Text(
                      'Larger text size',
                      style: TextStyle(color: Colors.white, fontSize: 14, fontWeight: FontWeight.bold),
                    ),
                    SizedBox(height: 2),
                    Text(
                      'Increases font scaling for easier outdoor reading',
                      style: TextStyle(color: AppTheme.textSlate500, fontSize: 11),
                    ),
                  ],
                ),
              ),
              Switch(
                value: prefs.largeText,
                activeThumbColor: AppTheme.lime300,
                activeTrackColor: AppTheme.lime300.withValues(alpha: 0.3),
                onChanged: (val) {
                  prefs.setLargeText(val);
                  setState(() {});
                },
              ),
            ],
          ),
        ],
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // CONFIDENCE THRESHOLD SECTION: Separate Section
  // ---------------------------------------------------------------------------
  Widget _buildDetectionCard(BuildContext context, PreferencesService prefs) {
    return FruitCard(
      title: 'Confidence threshold',
      subtitle: 'Filter out low-confidence bounding boxes',
      icon: const Icon(Icons.tune_rounded),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Expanded(
                child: Text(
                  'Threshold sensitivity',
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: Colors.white, fontSize: 14, fontWeight: FontWeight.bold),
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: AppTheme.lime300,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(
                  '${(prefs.confidenceThreshold * 100).toInt()}%',
                  style: const TextStyle(color: AppTheme.limeDarkText, fontWeight: FontWeight.bold, fontSize: 13),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Slider(
            value: prefs.confidenceThreshold,
            min: 0.10,
            max: 0.95,
            divisions: 17,
            label: '${(prefs.confidenceThreshold * 100).toInt()}%',
            activeColor: AppTheme.lime300,
            inactiveColor: Colors.white.withValues(alpha: 0.1),
            onChanged: (newVal) {
              prefs.setConfidenceThreshold(newVal);
              widget.countingService?.setConfidenceThreshold(newVal);
              setState(() {});
            },
          ),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: const [
              Flexible(
                child: Text(
                  '10% Min',
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: AppTheme.textSlate500, fontSize: 10.5),
                ),
              ),
              Flexible(
                child: Text(
                  '40% Default',
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: AppTheme.lime300, fontSize: 10.5, fontWeight: FontWeight.bold),
                ),
              ),
              Flexible(
                child: Text(
                  '95% Strict',
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: AppTheme.textSlate500, fontSize: 10.5),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // HISTORY & STORAGE SECTION
  // ---------------------------------------------------------------------------
  Widget _buildHistoryCard(BuildContext context, PreferencesService prefs, int count) {
    return FruitCard(
      title: 'History & Storage',
      subtitle: 'Scans are stored only on this device',
      icon: const Icon(Icons.history_rounded),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Save scans to History',
                      style: TextStyle(color: Colors.white, fontSize: 14, fontWeight: FontWeight.bold),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '$count scan${count == 1 ? '' : 's'} saved so far',
                      style: const TextStyle(color: AppTheme.textSlate500, fontSize: 11),
                    ),
                  ],
                ),
              ),
              Switch(
                value: prefs.autoSaveHistory,
                activeThumbColor: AppTheme.lime300,
                activeTrackColor: AppTheme.lime300.withValues(alpha: 0.3),
                onChanged: (val) {
                  prefs.setAutoSaveHistory(val);
                  setState(() {});
                },
              ),
            ],
          ),
          const SizedBox(height: 16),
          if (_confirmClear) ...[
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: AppTheme.rose.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: AppTheme.rose.withValues(alpha: 0.3)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    "Delete all saved scans? This cannot be undone.",
                    style: TextStyle(color: Colors.white, fontSize: 12),
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      ElevatedButton(
                        onPressed: () {
                          widget.historyService.clearAll();
                          setState(() => _confirmClear = false);
                        },
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppTheme.rose,
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                        ),
                        child: const Text('Yes, delete all'),
                      ),
                      const SizedBox(width: 8),
                      OutlinedButton(
                        onPressed: () => setState(() => _confirmClear = false),
                        style: OutlinedButton.styleFrom(
                          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                        ),
                        child: const Text('Keep them'),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ] else ...[
            OutlinedButton.icon(
              onPressed: count == 0 ? null : () => setState(() => _confirmClear = true),
              icon: const Icon(Icons.delete_outline_rounded, size: 16),
              label: const Text('Clear history'),
            ),
          ],
        ],
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // ABOUT FRUITSCAN SECTION
  // ---------------------------------------------------------------------------
  Widget _buildAboutCard(BuildContext context) {
    return FruitCard(
      title: 'About FruitScan',
      icon: const Icon(Icons.info_outline_rounded),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: const [
          Text(
            'FruitScan identifies watermelon, dragon fruit, kiwi and orange from a photo and compares three recognition models — MobileNetV3, EfficientNetB0 and ResNet50 — by accuracy and speed.',
            style: TextStyle(color: AppTheme.textSlate400, fontSize: 13, height: 1.5),
          ),
          SizedBox(height: 12),
          Text('Version 1.0', style: TextStyle(color: AppTheme.textSlate600, fontSize: 11)),
        ],
      ),
    );
  }
}
