import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../models/ai_model_info.dart';
import '../models/fruit_detection.dart';
import '../services/counting_service.dart';
import '../services/history_service.dart';
import '../services/image_service.dart';
import '../services/model_service.dart';
import '../services/preferences_service.dart';
import '../theme/app_theme.dart';
import '../widgets/bounding_box_painter.dart';
import '../widgets/fruit_ui.dart';

class DashboardScreen extends StatefulWidget {
  final CountingService countingService;
  final HistoryService historyService;
  final ModelService? modelService;
  final ImageService? imageService;
  final PreferencesService preferencesService;
  final ValueChanged<int> onNavigate;
  final bool isBackendConnected;

  const DashboardScreen({
    super.key,
    required this.countingService,
    required this.historyService,
    this.modelService,
    this.imageService,
    required this.preferencesService,
    required this.onNavigate,
    required this.isBackendConnected,
  });

  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen>
    with SingleTickerProviderStateMixin {
  late final ImageService _imageService;
  int? _imageWidth;
  int? _imageHeight;
  bool _showBoxes = true;
  int? _hoveredBoxIndex;
  String _resultCategoryFilter = 'All';
  late AnimationController _scanAnimController;

  @override
  void initState() {
    super.initState();
    _imageService = widget.imageService ?? ImageService();
    _scanAnimController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1200),
    )..repeat(reverse: true);

    if (widget.countingService.currentImage != null) {
      _updateImageDimensions(widget.countingService.currentImage!.bytes);
    }

    // Sync benchmark metrics from backend if available
    widget.modelService?.syncFromBackend();
  }

  @override
  void dispose() {
    _scanAnimController.dispose();
    super.dispose();
  }

  Future<void> _updateImageDimensions(Uint8List bytes) async {
    try {
      final img = await decodeImageFromList(bytes);
      if (mounted) {
        setState(() {
          _imageWidth = img.width;
          _imageHeight = img.height;
        });
      }
    } catch (_) {}
  }

  Future<void> _pickImage() async {
    final image = await _imageService.pickImageFromGallery();
    if (image != null) {
      _resultCategoryFilter = 'All';
      _hoveredBoxIndex = null;
      widget.countingService.setImage(image);
      _updateImageDimensions(image.bytes);
      await widget.countingService.detectWithModel();
      if (mounted) setState(() {});
    }
  }

  Future<void> _captureCamera() async {
    final image = await _imageService.captureImageFromCamera();
    if (image != null) {
      _resultCategoryFilter = 'All';
      _hoveredBoxIndex = null;
      widget.countingService.setImage(image);
      _updateImageDimensions(image.bytes);
      await widget.countingService.detectWithModel();
      if (mounted) setState(() {});
    }
  }

  String _getGreeting() {
    final h = DateTime.now().hour;
    if (h < 12) return 'Good morning';
    if (h < 18) return 'Good afternoon';
    return 'Good evening';
  }

  String _getEmojiFor(String? fruit) {
    if (fruit == null) return '🍎';
    final lower = fruit.toLowerCase();
    if (lower.contains('watermelon')) return '🍉';
    if (lower.contains('dragon')) return '🐉';
    if (lower.contains('kiwi')) return '🥝';
    if (lower.contains('orange')) return '🍊';
    return '🍎';
  }

  Widget _buildDashboardCapsule(String filterKey, String label, String emoji) {
    final isSelected = (_resultCategoryFilter == filterKey) ||
        (filterKey == 'All' && (_resultCategoryFilter == 'All' || _resultCategoryFilter.isEmpty));

    return InkWell(
      onTap: () {
        setState(() {
          _resultCategoryFilter = filterKey;
        });
      },
      borderRadius: BorderRadius.circular(999),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
        decoration: BoxDecoration(
          color: isSelected ? const Color(0xFF202A1C) : const Color(0xFF14181F),
          borderRadius: BorderRadius.circular(999),
          border: Border.all(
            color: isSelected ? AppTheme.lime300 : const Color(0xFF262C36),
            width: isSelected ? 1.6 : 1.0,
          ),
          boxShadow: isSelected
              ? [
                  BoxShadow(
                    color: AppTheme.lime300.withValues(alpha: 0.16),
                    blurRadius: 6,
                  ),
                ]
              : null,
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (emoji.isNotEmpty) ...[
              Text(emoji, style: const TextStyle(fontSize: 13)),
              const SizedBox(width: 6),
            ],
            Text(
              label,
              style: TextStyle(
                color: isSelected ? AppTheme.lime300 : const Color(0xFFCBD5E1),
                fontWeight: isSelected ? FontWeight.w800 : FontWeight.w600,
                fontSize: 12,
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final cs = widget.countingService;
    final pref = widget.preferencesService;
    final firstName = pref.userName.trim().isNotEmpty
        ? pref.userName.trim().split(' ').first
        : 'Farmer';
    final hasPhoto = cs.currentImage != null;
    final isProcessing = cs.isProcessing;
    final activeResult = cs.currentResult;
    final status = cs.status;

    // -------------------------------------------------------------------------
    // EXTRACT REAL MODEL INFERENCE DATA ACROSS ALL 3 PYTORCH MODELS
    // -------------------------------------------------------------------------
    final mobResult = cs.getResultFor(AiModelType.mobilenetV3);
    final effResult = cs.getResultFor(AiModelType.efficientnetB0);
    final resResult = cs.getResultFor(AiModelType.resnet50);

    final Map<AiModelType, FruitRecognitionResult?> modelResults = {
      AiModelType.mobilenetV3: mobResult,
      AiModelType.efficientnetB0: effResult,
      AiModelType.resnet50: resResult,
    };

    // Determine top fruit detected by each model
    final Map<AiModelType, String?> modelFruits = {};
    final Map<AiModelType, double?> modelConfs = {};
    final Map<AiModelType, double?> modelSpeeds = {};
    final Map<AiModelType, int> modelBoxCounts = {};

    for (final entry in modelResults.entries) {
      final res = entry.value;
      if (res != null && res.hasBoxes) {
        final topFruit = res.recognizedFruits.isNotEmpty
            ? res.recognizedFruits.first.fruitName
            : res.boundingBoxes.first.fruitType;
        modelFruits[entry.key] = topFruit;
        modelConfs[entry.key] = res.overallConfidence;
        modelSpeeds[entry.key] = res.inferenceDurationMs;
        modelBoxCounts[entry.key] = res.boundingBoxes.length;
      } else {
        modelFruits[entry.key] = null;
        modelConfs[entry.key] = null;
        modelSpeeds[entry.key] = res?.inferenceDurationMs;
        modelBoxCounts[entry.key] = res?.boundingBoxes.length ?? 0;
      }
    }

    // Tally votes across models for consensus
    final Map<String, int> fruitVotes = {};
    for (final fruit in modelFruits.values) {
      if (fruit != null) {
        fruitVotes[fruit] = (fruitVotes[fruit] ?? 0) + 1;
      }
    }

    String? consensusFruit;
    if (fruitVotes.isNotEmpty) {
      consensusFruit = fruitVotes.entries
          .reduce((a, b) => a.value >= b.value ? a : b)
          .key;
    } else if (activeResult != null && activeResult.hasBoxes) {
      consensusFruit = activeResult.boundingBoxes.first.fruitType;
    }

    return Scaffold(
      backgroundColor: AppTheme.darkCanvas,
      body: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 28),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Page Header (Greeting, Title, Subtitle, StatusChip)
            PageHeader(
              eyebrow: '$firstName, ${_getGreeting().toLowerCase()}',
              title: 'FruitScan AI Detection',
              subtitle: 'Take or upload a photo to identify fruits using your trained Faster R-CNN PyTorch models.',
              right: StatusChip(ready: widget.isBackendConnected),
            ),
            const SizedBox(height: 16),

            // Detection and Results Grid
            LayoutBuilder(
              builder: (context, constraints) {
                final isWide = constraints.maxWidth >= 900;
                final leftCard = _buildStep1PhotoCard(
                  context: context,
                  cs: cs,
                  hasPhoto: hasPhoto,
                  isProcessing: isProcessing,
                  activeResult: activeResult,
                  consensusFruit: consensusFruit,
                  modelResults: modelResults,
                  modelSpeeds: modelSpeeds,
                  modelBoxCounts: modelBoxCounts,
                );

                final rightCard = _buildStep2ResultCard(
                  context: context,
                  cs: cs,
                  status: status,
                  isProcessing: isProcessing,
                  hasPhoto: hasPhoto,
                  activeResult: activeResult,
                );

                if (isWide) {
                  return Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(child: leftCard),
                      const SizedBox(width: 16),
                      Expanded(child: rightCard),
                    ],
                  );
                } else {
                  return Column(
                    children: [leftCard, const SizedBox(height: 16), rightCard],
                  );
                }
              },
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildCompactModelButton({
    required AiModelType model,
    required String label,
    required String tag,
    required bool isSelected,
    required VoidCallback onTap,
  }) {
    return Expanded(
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(10),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 6),
          decoration: BoxDecoration(
            color: isSelected
                ? AppTheme.lime300.withValues(alpha: 0.16)
                : Colors.white.withValues(alpha: 0.03),
            borderRadius: BorderRadius.circular(10),
            border: Border.all(
              color: isSelected
                  ? AppTheme.lime300
                  : Colors.white.withValues(alpha: 0.08),
              width: isSelected ? 1.4 : 1.0,
            ),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                label,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: isSelected ? FontWeight.bold : FontWeight.w600,
                  color: isSelected ? AppTheme.lime300 : Colors.white,
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              const SizedBox(height: 1),
              Text(
                tag,
                style: TextStyle(
                  fontSize: 9.5,
                  color: isSelected
                      ? const Color(0xFFD9F99D)
                      : AppTheme.textSlate500,
                  fontWeight: isSelected ? FontWeight.w600 : FontWeight.normal,
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildFruitCountCard({
    required String fruitName,
    required String emoji,
    required int count,
    required Color accentColor,
  }) {
    final hasCount = count > 0;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: hasCount
            ? accentColor.withValues(alpha: 0.12)
            : Colors.white.withValues(alpha: 0.03),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: hasCount
              ? accentColor.withValues(alpha: 0.55)
              : Colors.white.withValues(alpha: 0.08),
          width: hasCount ? 1.5 : 1.0,
        ),
      ),
      child: Row(
        children: [
          Container(
            width: 42,
            height: 42,
            decoration: BoxDecoration(
              color: hasCount
                  ? accentColor.withValues(alpha: 0.20)
                  : Colors.white.withValues(alpha: 0.04),
              borderRadius: BorderRadius.circular(10),
            ),
            alignment: Alignment.center,
            child: Text(emoji, style: const TextStyle(fontSize: 22)),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  fruitName,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 13.5,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  hasCount ? '$count detected' : '0 detected',
                  style: TextStyle(
                    color: hasCount ? accentColor : AppTheme.textSlate500,
                    fontSize: 11,
                    fontWeight: hasCount ? FontWeight.bold : FontWeight.normal,
                  ),
                ),
              ],
            ),
          ),
          Text(
            '$count',
            style: TextStyle(
              color: hasCount ? Colors.white : AppTheme.textSlate500,
              fontSize: 24,
              fontWeight: FontWeight.w900,
            ),
          ),
        ],
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // STEP 1: PHOTO CAPTURE & ARCHITECTURE SELECTOR
  // ---------------------------------------------------------------------------
  Widget _buildStep1PhotoCard({
    required BuildContext context,
    required CountingService cs,
    required bool hasPhoto,
    required bool isProcessing,
    required FruitRecognitionResult? activeResult,
    required String? consensusFruit,
    required Map<AiModelType, FruitRecognitionResult?> modelResults,
    required Map<AiModelType, double?> modelSpeeds,
    required Map<AiModelType, int> modelBoxCounts,
  }) {
    return FruitCard(
      title: 'Photo & Detection',
      subtitle: 'Capture or upload image to analyze',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Photo Container (Aspect 4/3)
          AspectRatio(
            aspectRatio: 4 / 3,
            child: Container(
              decoration: BoxDecoration(
                color: const Color(0xFF0D1319),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(
                  color: hasPhoto
                      ? const Color(0x1FFFFFFF)
                      : const Color(0x26FFFFFF),
                  width: hasPhoto ? 1.5 : 1.5,
                ),
              ),
              clipBehavior: Clip.antiAlias,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  if (hasPhoto) ...[
                    // Render Image with Model's Bounding Boxes precisely aligned
                    Stack(
                      fit: StackFit.expand,
                      children: [
                        Image.memory(
                          cs.currentImage!.bytes,
                          fit: BoxFit.contain,
                        ),
                        if (_showBoxes &&
                            activeResult != null &&
                            activeResult.hasBoxes)
                          Positioned.fill(
                            child: CustomPaint(
                              foregroundPainter: BoundingBoxPainter(
                                boxes: activeResult.boundingBoxes,
                                imageWidth: _imageWidth,
                                imageHeight: _imageHeight,
                                showLabels: true,
                                hoveredIndex: _hoveredBoxIndex,
                                filterFruitType: _resultCategoryFilter,
                              ),
                            ),
                          ),
                      ],
                    ),

                    // Top floating glassmorphic toolbar
                    Positioned(
                      top: 10,
                      left: 10,
                      right: 10,
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          // Left pill: Detection count & Active model
                          if (activeResult != null && activeResult.hasBoxes)
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 11,
                                vertical: 6,
                              ),
                              decoration: BoxDecoration(
                                color: const Color(0xE6090D16),
                                borderRadius: BorderRadius.circular(20),
                                border: Border.all(
                                  color: AppTheme.lime300.withValues(
                                    alpha: 0.5,
                                  ),
                                ),
                                boxShadow: [
                                  BoxShadow(
                                    color: Colors.black.withValues(alpha: 0.5),
                                    blurRadius: 8,
                                    offset: const Offset(0, 2),
                                  ),
                                ],
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Container(
                                    width: 7,
                                    height: 7,
                                    decoration: const BoxDecoration(
                                      color: AppTheme.lime300,
                                      shape: BoxShape.circle,
                                    ),
                                  ),
                                  const SizedBox(width: 7),
                                  Text(
                                    '${activeResult.boundingBoxes.length} detected (${cs.selectedModel.displayName})',
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontSize: 11.5,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                ],
                              ),
                            )
                          else
                            const SizedBox.shrink(),

                          // Right controls: Toggle Boxes & Close photo
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              if (activeResult != null &&
                                  activeResult.hasBoxes) ...[
                                InkWell(
                                  onTap: () {
                                    setState(() {
                                      _showBoxes = !_showBoxes;
                                    });
                                  },
                                  borderRadius: BorderRadius.circular(20),
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 10,
                                      vertical: 6,
                                    ),
                                    decoration: BoxDecoration(
                                      color: const Color(0xE6090D16),
                                      borderRadius: BorderRadius.circular(20),
                                      border: Border.all(
                                        color: _showBoxes
                                            ? AppTheme.lime300.withValues(
                                                alpha: 0.5,
                                              )
                                            : Colors.white.withValues(
                                                alpha: 0.2,
                                              ),
                                      ),
                                      boxShadow: [
                                        BoxShadow(
                                          color: Colors.black.withValues(
                                            alpha: 0.5,
                                          ),
                                          blurRadius: 8,
                                          offset: const Offset(0, 2),
                                        ),
                                      ],
                                    ),
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Icon(
                                          _showBoxes
                                              ? Icons.visibility_rounded
                                              : Icons.visibility_off_rounded,
                                          color: _showBoxes
                                              ? AppTheme.lime300
                                              : Colors.white70,
                                          size: 14,
                                        ),
                                        const SizedBox(width: 5),
                                        Text(
                                          _showBoxes ? 'Boxes ON' : 'Boxes OFF',
                                          style: TextStyle(
                                            color: _showBoxes
                                                ? Colors.white
                                                : Colors.white70,
                                            fontSize: 11,
                                            fontWeight: FontWeight.bold,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 8),
                              ],
                              InkWell(
                                onTap: () {
                                  _resultCategoryFilter = 'All';
                                  _hoveredBoxIndex = null;
                                  cs.clearImage();
                                  setState(() {});
                                },
                                borderRadius: BorderRadius.circular(20),
                                child: Container(
                                  padding: const EdgeInsets.all(7),
                                  decoration: BoxDecoration(
                                    color: const Color(0xE6090D16),
                                    shape: BoxShape.circle,
                                    border: Border.all(
                                      color: Colors.white.withValues(
                                        alpha: 0.2,
                                      ),
                                    ),
                                    boxShadow: [
                                      BoxShadow(
                                        color: Colors.black.withValues(
                                          alpha: 0.5,
                                        ),
                                        blurRadius: 8,
                                        offset: const Offset(0, 2),
                                      ),
                                    ],
                                  ),
                                  child: const Icon(
                                    Icons.close_rounded,
                                    color: Colors.white,
                                    size: 15,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ] else ...[
                    // Clean, polished, and inviting empty state container for farmers
                    Container(
                      decoration: BoxDecoration(
                        gradient: const LinearGradient(
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                          colors: [Color(0xFF0F1722), Color(0xFF090D12)],
                        ),
                      ),
                      child: Center(
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 20),
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Container(
                                width: 68,
                                height: 68,
                                decoration: BoxDecoration(
                                  color: AppTheme.lime300.withValues(
                                    alpha: 0.12,
                                  ),
                                  shape: BoxShape.circle,
                                  border: Border.all(
                                    color: AppTheme.lime300.withValues(
                                      alpha: 0.35,
                                    ),
                                    width: 1.5,
                                  ),
                                ),
                                alignment: Alignment.center,
                                child: const Icon(
                                  Icons.add_a_photo_outlined,
                                  color: AppTheme.lime300,
                                  size: 30,
                                ),
                              ),
                              const SizedBox(height: 14),
                              const Text(
                                'No image selected',
                                style: TextStyle(
                                  color: Colors.white,
                                  fontSize: 16,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                              const SizedBox(height: 6),
                              const Text(
                                'Take a photo or upload an image to start recognizing fruits',
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  color: AppTheme.textSlate400,
                                  fontSize: 12.5,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ],

                  // Modern, realistic AI scanning animation covering the entire image container
                  if (isProcessing)
                    Positioned.fill(
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(16),
                        child: Stack(
                          fit: StackFit.expand,
                          children: [
                            // Dark ambient tint
                            Container(
                              color: Colors.black.withValues(alpha: 0.40),
                            ),
                            // Scanning beam sweeping across the full container height
                            AnimatedBuilder(
                              animation: _scanAnimController,
                              builder: (context, _) {
                                return LayoutBuilder(
                                  builder: (context, constraints) {
                                    final double h = constraints.maxHeight;
                                    final double scanY =
                                        (_scanAnimController.value * (h + 30)) -
                                        15;

                                    return Stack(
                                      children: [
                                        // Vertical gradient trailing laser beam
                                        Positioned(
                                          top: (scanY - 60).clamp(0.0, h),
                                          left: 0,
                                          right: 0,
                                          height: 60,
                                          child: Container(
                                            decoration: BoxDecoration(
                                              gradient: LinearGradient(
                                                begin: Alignment.topCenter,
                                                end: Alignment.bottomCenter,
                                                colors: [
                                                  AppTheme.lime300.withValues(
                                                    alpha: 0.0,
                                                  ),
                                                  AppTheme.lime300.withValues(
                                                    alpha: 0.22,
                                                  ),
                                                ],
                                              ),
                                            ),
                                          ),
                                        ),
                                        // Bright, crisp glowing scanning line across full width
                                        Positioned(
                                          top: scanY.clamp(0.0, h - 2.5),
                                          left: 0,
                                          right: 0,
                                          child: Container(
                                            height: 2.5,
                                            decoration: BoxDecoration(
                                              color: AppTheme.lime300,
                                              boxShadow: [
                                                BoxShadow(
                                                  color: AppTheme.lime300
                                                      .withValues(alpha: 0.9),
                                                  blurRadius: 10,
                                                  spreadRadius: 1.5,
                                                ),
                                              ],
                                            ),
                                          ),
                                        ),
                                      ],
                                    );
                                  },
                                );
                              },
                            ),
                            // Centered calm status card
                            Center(
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 18,
                                  vertical: 12,
                                ),
                                decoration: BoxDecoration(
                                  color: const Color(0xF2090D16),
                                  borderRadius: BorderRadius.circular(24),
                                  border: Border.all(
                                    color: AppTheme.lime300.withValues(
                                      alpha: 0.5,
                                    ),
                                    width: 1.2,
                                  ),
                                  boxShadow: [
                                    BoxShadow(
                                      color: Colors.black.withValues(
                                        alpha: 0.6,
                                      ),
                                      blurRadius: 16,
                                      offset: const Offset(0, 4),
                                    ),
                                  ],
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    const SizedBox(
                                      width: 16,
                                      height: 16,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2.2,
                                        color: AppTheme.lime300,
                                      ),
                                    ),
                                    const SizedBox(width: 10),
                                    Text(
                                      'Analyzing image with ${cs.selectedModel.displayName}...',
                                      style: const TextStyle(
                                        color: Colors.white,
                                        fontSize: 13,
                                        fontWeight: FontWeight.bold,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),

          const SizedBox(height: 14),

          // -------------------------------------------------------------------
          // AI MODEL SELECTOR (3 models + Compare All Three Models button below)
          // -------------------------------------------------------------------
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.03),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: Colors.white.withValues(alpha: 0.06)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Row(
                      children: const [
                        Icon(
                          Icons.psychology_outlined,
                          size: 15,
                          color: AppTheme.textSlate400,
                        ),
                        SizedBox(width: 6),
                        Text(
                          'AI MODEL',
                          style: TextStyle(
                            fontSize: 10.5,
                            fontWeight: FontWeight.bold,
                            color: AppTheme.textSlate400,
                            letterSpacing: 1.2,
                          ),
                        ),
                      ],
                    ),
                    Text(
                      cs.selectedModel.displayName,
                      style: const TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.bold,
                        color: AppTheme.lime300,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                // Three model selection buttons in row
                Row(
                  children: [
                    _buildCompactModelButton(
                      model: AiModelType.resnet50,
                      label: 'ResNet-50',
                      tag: 'High Precision',
                      isSelected: cs.selectedModel == AiModelType.resnet50,
                      onTap: () {
                        cs.setModel(AiModelType.resnet50);
                        if (hasPhoto &&
                            cs.getResultFor(AiModelType.resnet50) == null) {
                          cs.detectWithModel(model: AiModelType.resnet50);
                        }
                        setState(() {});
                      },
                    ),
                    const SizedBox(width: 8),
                    _buildCompactModelButton(
                      model: AiModelType.efficientnetB0,
                      label: 'EfficientNet-B0',
                      tag: 'Balanced',
                      isSelected:
                          cs.selectedModel == AiModelType.efficientnetB0,
                      onTap: () {
                        cs.setModel(AiModelType.efficientnetB0);
                        if (hasPhoto &&
                            cs.getResultFor(AiModelType.efficientnetB0) ==
                                null) {
                          cs.detectWithModel(model: AiModelType.efficientnetB0);
                        }
                        setState(() {});
                      },
                    ),
                    const SizedBox(width: 8),
                    _buildCompactModelButton(
                      model: AiModelType.mobilenetV3,
                      label: 'MobileNetV3',
                      tag: 'Lightweight',
                      isSelected: cs.selectedModel == AiModelType.mobilenetV3,
                      onTap: () {
                        cs.setModel(AiModelType.mobilenetV3);
                        if (hasPhoto &&
                            cs.getResultFor(AiModelType.mobilenetV3) == null) {
                          cs.detectWithModel(model: AiModelType.mobilenetV3);
                        }
                        setState(() {});
                      },
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                // Fourth Option: "Compare All Three Models" stretching across entire combined width
                InkWell(
                  onTap: () {
                    if (hasPhoto) {
                      cs.compareAllModels();
                    }
                    widget.onNavigate(
                      3,
                    ); // Navigates to Charts/Comparison screen
                  },
                  borderRadius: BorderRadius.circular(10),
                  child: Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(
                      vertical: 10,
                      horizontal: 12,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.04),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(
                        color: AppTheme.lime300.withValues(alpha: 0.35),
                        width: 1.0,
                      ),
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: const [
                        Icon(
                          Icons.compare_arrows_rounded,
                          size: 16,
                          color: AppTheme.lime300,
                        ),
                        SizedBox(width: 8),
                        Flexible(
                          child: Text(
                            'Compare All Three Models',
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: 12.5,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),

          if (hasPhoto) ...[
            const SizedBox(height: 12),
            // Primary Action: Detect using the SELECTED MODEL individually
            ElevatedButton.icon(
              onPressed: isProcessing ? null : () => cs.detectWithModel(),
              icon: isProcessing
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(
                        strokeWidth: 2.2,
                        color: AppTheme.limeDarkText,
                      ),
                    )
                  : const Icon(Icons.search_rounded, size: 20),
              label: Text(
                isProcessing
                    ? 'Detecting with ${cs.selectedModel.displayName}...'
                    : '✨ Analyze & Detect Fruits with ${cs.selectedModel.displayName}',
                style: const TextStyle(
                  fontWeight: FontWeight.bold,
                  fontSize: 15,
                ),
              ),
              style: ElevatedButton.styleFrom(
                backgroundColor: AppTheme.lime300,
                foregroundColor: AppTheme.limeDarkText,
                padding: const EdgeInsets.symmetric(vertical: 16),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
                elevation: 3,
              ),
            ),
          ],

          const SizedBox(height: 12),

          // Action Buttons: Take Photo & Upload Image
          Row(
            children: [
              Expanded(
                child: ElevatedButton.icon(
                  onPressed: isProcessing ? null : _captureCamera,
                  icon: const Icon(Icons.camera_alt_rounded, size: 18),
                  label: Text(hasPhoto ? 'Retake Photo' : 'Take Photo'),
                  style: ElevatedButton.styleFrom(
                    foregroundColor: hasPhoto
                        ? Colors.white
                        : AppTheme.limeDarkText,
                    backgroundColor: hasPhoto
                        ? Colors.white.withValues(alpha: 0.06)
                        : AppTheme.lime300,
                    side: BorderSide(
                      color: hasPhoto
                          ? const Color(0x26FFFFFF)
                          : AppTheme.lime300,
                    ),
                    padding: const EdgeInsets.symmetric(vertical: 15),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: isProcessing ? null : _pickImage,
                  icon: const Icon(Icons.upload_rounded, size: 18),
                  label: Text(hasPhoto ? 'Choose Another' : 'Upload Image'),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: Colors.white,
                    backgroundColor: Colors.white.withValues(alpha: 0.04),
                    side: const BorderSide(color: Color(0x26FFFFFF)),
                    padding: const EdgeInsets.symmetric(vertical: 15),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // DETECTION RESULTS & FRUIT COUNTS
  // ---------------------------------------------------------------------------
  Widget _buildStep2ResultCard({
    required BuildContext context,
    required CountingService cs,
    required CountingStatus status,
    required bool isProcessing,
    required bool hasPhoto,
    required FruitRecognitionResult? activeResult,
  }) {
    // Helper to calculate exact counts starting at 0
    int getFruitCount(String fruitName) {
      if (activeResult == null || !activeResult.hasBoxes) return 0;
      final lower = fruitName.toLowerCase();
      int count = 0;
      for (final b in activeResult.boundingBoxes) {
        if (b.fruitType.toLowerCase().contains(lower)) {
          count++;
        }
      }
      return count;
    }

    final wmCount = getFruitCount('Watermelon');
    final dfCount = getFruitCount('Dragon');
    final kiwiCount = getFruitCount('Kiwi');
    final orangeCount = getFruitCount('Orange');
    final totalFruitsDetected = wmCount + dfCount + kiwiCount + orangeCount;

    return FruitCard(
      title: 'Detection Results',
      subtitle: 'Detected fruits and counts',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // 4 FRUIT-COUNT CARDS IN 2-COLUMN, 2-ROW GRID
          Row(
            children: [
              Expanded(
                child: _buildFruitCountCard(
                  fruitName: 'Watermelon',
                  emoji: '🍉',
                  count: wmCount,
                  accentColor: AppTheme.fruitWatermelon,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _buildFruitCountCard(
                  fruitName: 'Dragon Fruit',
                  emoji: '🐉',
                  count: dfCount,
                  accentColor: AppTheme.fruitDragonFruit,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: _buildFruitCountCard(
                  fruitName: 'Kiwi',
                  emoji: '🥝',
                  count: kiwiCount,
                  accentColor: const Color(0xFF84CC16),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _buildFruitCountCard(
                  fruitName: 'Orange',
                  emoji: '🍊',
                  count: orangeCount,
                  accentColor: AppTheme.fruitOrange,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),

          // TOTAL FRUITS DETECTED COUNT (Calculated from the 4 fruit counts)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
            decoration: BoxDecoration(
              color: totalFruitsDetected > 0
                  ? AppTheme.lime300.withValues(alpha: 0.12)
                  : Colors.white.withValues(alpha: 0.03),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                color: totalFruitsDetected > 0
                    ? AppTheme.lime300.withValues(alpha: 0.5)
                    : Colors.white.withValues(alpha: 0.08),
                width: totalFruitsDetected > 0 ? 1.5 : 1.0,
              ),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Expanded(
                  child: Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(8),
                        decoration: BoxDecoration(
                          color: AppTheme.lime300.withValues(alpha: 0.2),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: const Icon(
                          Icons.verified_rounded,
                          color: AppTheme.lime300,
                          size: 20,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Text(
                              'Total Fruits Detected',
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: Colors.white,
                                fontSize: 14,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              totalFruitsDetected > 0
                                  ? 'Combined count from the four fruits above'
                                  : 'Counts update automatically upon detection',
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: AppTheme.textSlate400,
                                fontSize: 11.5,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 12),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: totalFruitsDetected > 0
                        ? AppTheme.lime300
                        : Colors.white.withValues(alpha: 0.06),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(
                    '$totalFruitsDetected',
                    style: TextStyle(
                      color: totalFruitsDetected > 0
                          ? AppTheme.limeDarkText
                          : AppTheme.textSlate400,
                      fontSize: 18,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                ),
              ],
            ),
          ),

          const SizedBox(height: 16),

          // DETECTED FRUITS SUMMARY (Strictly essentials: Name & Count)
          if (activeResult != null && activeResult.hasBoxes) ...[
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.02),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: Colors.white.withValues(alpha: 0.06)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Container(
                            width: 7,
                            height: 7,
                            decoration: const BoxDecoration(
                              color: AppTheme.lime300,
                              shape: BoxShape.circle,
                            ),
                          ),
                          const SizedBox(width: 6),
                          Text(
                            'MODEL: ${activeResult.modelType.displayName.toUpperCase()} (.PT)',
                            style: const TextStyle(
                              fontSize: 10.5,
                              fontWeight: FontWeight.bold,
                              color: AppTheme.lime300,
                              letterSpacing: 1.2,
                            ),
                          ),
                        ],
                      ),
                      Text(
                        '${activeResult.totalCount} items · ${activeResult.inferenceTimeDisplay}',
                        style: const TextStyle(
                          fontSize: 11,
                          color: AppTheme.textSlate400,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),

                  // Capsule Filter Options: All Fruits, Watermelon, Dragon Fruit, Kiwi, Orange
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    physics: const BouncingScrollPhysics(),
                    child: Row(
                      children: [
                        _buildDashboardCapsule('All', 'All Fruits', ''),
                        const SizedBox(width: 8),
                        _buildDashboardCapsule('Watermelon', 'Watermelon', '🍉'),
                        const SizedBox(width: 8),
                        _buildDashboardCapsule('Dragon Fruit', 'Dragon Fruit', '🐉'),
                        const SizedBox(width: 8),
                        _buildDashboardCapsule('Kiwi', 'Kiwi', '🥝'),
                        const SizedBox(width: 8),
                        _buildDashboardCapsule('Orange', 'Orange', '🍊'),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),

                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: (_resultCategoryFilter == 'All' || _resultCategoryFilter.isEmpty
                            ? activeResult.boundingBoxes
                            : activeResult.boundingBoxes.where((b) {
                                final f = _resultCategoryFilter.toLowerCase();
                                final bt = b.fruitType.toLowerCase();
                                if (f.contains('dragon') && bt.contains('dragon')) return true;
                                if (f.contains('water') && bt.contains('water')) return true;
                                if (f.contains('kiwi') && bt.contains('kiwi')) return true;
                                if (f.contains('orange') && bt.contains('orange')) return true;
                                return bt.contains(f);
                              }).toList())
                        .map((b) {
                      final fruitColor = AppTheme.getFruitColor(b.fruitType);
                      final boxNum = b.index ?? 1;
                      final confText = b.confidence != null
                          ? '${(b.confidence! * 100).toStringAsFixed(1)}%'
                          : null;
                      return Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 6,
                        ),
                        decoration: BoxDecoration(
                          color: fruitColor.withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(
                            color: fruitColor.withValues(alpha: 0.5),
                            width: 1.0,
                          ),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              '#$boxNum',
                              style: TextStyle(
                                color: fruitColor,
                                fontWeight: FontWeight.w900,
                                fontSize: 11,
                              ),
                            ),
                            const SizedBox(width: 6),
                            Text(
                              _getEmojiFor(b.fruitType),
                              style: const TextStyle(fontSize: 14),
                            ),
                            const SizedBox(width: 6),
                            Text(
                              b.fruitType,
                              style: const TextStyle(
                                color: Colors.white,
                                fontWeight: FontWeight.bold,
                                fontSize: 12,
                              ),
                            ),
                            if (confText != null) ...[
                              const SizedBox(width: 6),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 5,
                                  vertical: 1.5,
                                ),
                                decoration: BoxDecoration(
                                  color: Colors.black.withValues(alpha: 0.35),
                                  borderRadius: BorderRadius.circular(5),
                                ),
                                child: Text(
                                  confText,
                                  style: TextStyle(
                                    color: fruitColor,
                                    fontWeight: FontWeight.bold,
                                    fontSize: 10,
                                  ),
                                ),
                              ),
                            ],
                          ],
                        ),
                      );
                    }).toList(),
                  ),
                ],
              ),
            ),
          ] else ...[
            Container(
              padding: const EdgeInsets.symmetric(vertical: 36, horizontal: 20),
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.02),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: Colors.white.withValues(alpha: 0.06)),
              ),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: const [
                  Icon(
                    Icons.center_focus_strong_rounded,
                    color: AppTheme.textSlate500,
                    size: 32,
                  ),
                  SizedBox(height: 12),
                  Text(
                    'No fruits detected yet',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 14.5,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  SizedBox(height: 4),
                  Text(
                    'Take or upload a photo to see detected fruits and counts.',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: AppTheme.textSlate400,
                      fontSize: 12,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}
