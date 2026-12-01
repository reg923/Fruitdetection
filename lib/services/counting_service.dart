import 'package:flutter/foundation.dart';

import '../models/ai_model_info.dart';
import '../models/fruit_detection.dart';
import '../models/history_record.dart';
import 'api_client.dart';
import 'history_service.dart';
import 'image_service.dart';

enum CountingStatus {
  idle,
  imageReady,
  processing,
  notConnected,
  success,
  error,
}

/// Fruit Recognition, Object Detection & 3-Model Comparison Service
class CountingService extends ChangeNotifier {
  final ApiClient apiClient;
  final HistoryService historyService;

  PickedImageData? _selectedImage;
  AiModelType _selectedModel = AiModelType.resnet50;
  CountingStatus _status = CountingStatus.idle;
  FruitRecognitionResult? _currentResult;
  String? _statusMessage;
  bool _isSavedToHistory = false;
  double _confidenceThreshold = 0.45;

  Map<String, dynamic>? _lastComparisonSummary;

  String _selectedFruitFilter = 'All';

  final Map<AiModelType, FruitRecognitionResult?> _modelResults = {
    AiModelType.resnet50: null,
    AiModelType.efficientnetB0: null,
    AiModelType.mobilenetV3: null,
  };

  CountingService({required this.apiClient, required this.historyService});

  PickedImageData? get selectedImage => _selectedImage;
  PickedImageData? get currentImage => _selectedImage;
  bool get hasImage => _selectedImage != null;
  AiModelType get selectedModel => _selectedModel;
  String get selectedFruitFilter => _selectedFruitFilter;
  CountingStatus get status => _status;
  bool get isProcessing => _status == CountingStatus.processing;
  FruitRecognitionResult? get currentResult => _currentResult;
  FruitRecognitionResult? get lastResult => _currentResult;
  String? get statusMessage => _statusMessage;
  bool get isSavedToHistory => _isSavedToHistory;
  double get confidenceThreshold => _confidenceThreshold;
  Map<String, dynamic>? get lastComparisonSummary => _lastComparisonSummary;

  void setConfidenceThreshold(double value) {
    _confidenceThreshold = value;
    notifyListeners();
  }

  void setFruitFilter(String filter) {
    _selectedFruitFilter = filter;
    notifyListeners();
  }

  FruitRecognitionResult? getResultFor(AiModelType model) =>
      _modelResults[model];

  bool get hasAnyResults =>
      _modelResults.values.any((r) => r != null) || _currentResult != null;

  void setImage(PickedImageData image) {
    _selectedImage = image;
    _currentResult = null;
    _lastComparisonSummary = null;
    for (final m in AiModelType.values) {
      _modelResults[m] = null;
    }
    _status = CountingStatus.imageReady;
    _statusMessage = null;
    _isSavedToHistory = false;
    notifyListeners();
  }

  void clearImage() {
    _selectedImage = null;
    _currentResult = null;
    _lastComparisonSummary = null;
    for (final m in AiModelType.values) {
      _modelResults[m] = null;
    }
    _status = CountingStatus.idle;
    _statusMessage = null;
    _isSavedToHistory = false;
    notifyListeners();
  }

  void setModel(AiModelType model) {
    _selectedModel = model;
    _currentResult = _modelResults[model];
    notifyListeners();
  }

  /// Run fruit recognition and object detection using an INDIVIDUAL model
  /// (e.g. ResNet-50, EfficientNet-B0, or MobileNet-V3) for fast and targeted inference.
  Future<void> detectWithModel({
    AiModelType? model,
    String? fruitFilter,
  }) async {
    if (_selectedImage == null) {
      _status = CountingStatus.error;
      _statusMessage = 'Please select or capture a fruit image first.';
      notifyListeners();
      return;
    }

    if (model != null) {
      _selectedModel = model;
    }
    final targetFruit = fruitFilter ?? _selectedFruitFilter;

    _status = CountingStatus.processing;
    _statusMessage =
        'Running PyTorch Faster R-CNN detection with ${_selectedModel.displayName}...';
    notifyListeners();

    try {
      final response = await apiClient.countFruits(
        imageBytes: _selectedImage!.bytes,
        fileName: _selectedImage!.name,
        modelType: _selectedModel,
        fruit: targetFruit,
        threshold: _confidenceThreshold,
      );

      if (response.isSuccess && response.data != null) {
        _currentResult = response.data;
        _modelResults[_selectedModel] = response.data;
        _status = CountingStatus.success;
        _statusMessage =
            'PyTorch .pt model detection complete with ${_selectedModel.displayName}.';
        saveToHistory();
        notifyListeners();
        return;
      } else {
        final err = response.errorMessage ?? '';
        final isUnreachable =
            err.contains('unreachable') ||
            err.contains('SocketException') ||
            err.contains('Connection') ||
            err.contains('HTTP 400') ||
            response.statusCode == 400 ||
            response.statusCode == null ||
            response.statusCode == 0;
        if (isUnreachable) {
          _status = CountingStatus.notConnected;
          _statusMessage = 'AI Model Not Connected Yet.';
        } else {
          _status = CountingStatus.error;
          _statusMessage =
              response.errorMessage ?? 'Model inference failed on backend.';
        }
        notifyListeners();
        return;
      }
    } catch (e) {
      debugPrint('Live backend inference error: $e');
    }

    // Backend not connected
    _status = CountingStatus.notConnected;
    _statusMessage =
        'Backend server not reachable at ${apiClient.baseUrl}. Please start the backend server: python backend/server.py';
    notifyListeners();
  }

  /// Run fruit recognition and object detection across all three models:
  /// EfficientNet-B0, ResNet50, and MobileNetV3
  Future<void> startCounting() async {
    if (_selectedImage == null) {
      _status = CountingStatus.error;
      _statusMessage = 'Please select or capture a fruit image first.';
      notifyListeners();
      return;
    }

    _status = CountingStatus.processing;
    _statusMessage = 'Running Faster R-CNN detection with EfficientNet-B0, ResNet50, and MobileNetV3...';
    notifyListeners();

    // 1. First attempt: Call live backend server with PyTorch models
    try {
      final response = await apiClient.compareAllModels(
        imageBytes: _selectedImage!.bytes,
        fileName: _selectedImage!.name,
        threshold: _confidenceThreshold,
      );

      if (response.isSuccess && response.data != null) {
        final modelsData =
            response.data!['models']
                as Map<AiModelType, FruitRecognitionResult>? ??
            {};
        final summary =
            response.data!['summary'] as Map<String, dynamic>? ?? {};

        for (final m in AiModelType.values) {
          _modelResults[m] = modelsData[m];
        }
        _lastComparisonSummary = summary;

        // Auto-select model with active detections if current model found 0 boxes
        if (_modelResults[_selectedModel]?.hasBoxes != true) {
          for (final m in AiModelType.values) {
            if (_modelResults[m]?.hasBoxes == true) {
              _selectedModel = m;
              break;
            }
          }
        }
        _currentResult = _modelResults[_selectedModel];

        _status = CountingStatus.success;
        _statusMessage = 'Object detection complete across all 3 models.';
        saveToHistory();
        notifyListeners();
        return;
      } else {
        final err = response.errorMessage ?? '';
        final isUnreachable =
            err.contains('unreachable') ||
            err.contains('SocketException') ||
            err.contains('Connection') ||
            err.contains('HTTP 400') ||
            response.statusCode == 400 ||
            response.statusCode == null ||
            response.statusCode == 0;
        if (isUnreachable) {
          _status = CountingStatus.notConnected;
          _statusMessage = 'AI Model Not Connected Yet.';
        } else {
          _status = CountingStatus.error;
          _statusMessage =
              response.errorMessage ?? 'Model inference failed on backend.';
        }
        notifyListeners();
        return;
      }
    } catch (e) {
      debugPrint('Live backend inference error: $e');
    }

    // Backend not connected
    _status = CountingStatus.notConnected;
    _statusMessage =
        'Backend server not reachable at ${apiClient.baseUrl}. Please start the backend server: python backend/server.py';
    notifyListeners();
  }

  void saveToHistory() {
    if (_currentResult == null || _selectedImage == null) return;
    if (_isSavedToHistory) return;

    final record = FruitRecognitionHistoryRecord.fromResult(
      result: _currentResult!,
      imageBytes: _selectedImage!.bytes,
      imageName: _selectedImage!.name,
    );

    historyService.addRecord(record);
    _isSavedToHistory = true;
    notifyListeners();
  }

  void saveCurrentResult() => saveToHistory();

  Future<void> compareAllModels() => startCounting();
}
