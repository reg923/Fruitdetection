import 'package:flutter/foundation.dart';
import '../models/ai_model_info.dart';
import 'api_client.dart';

class ModelService extends ChangeNotifier {
  final ApiClient apiClient;

  // Stored evaluation metrics for the three models.
  // Initially null / "Not Available" per project instructions:
  // "Do not invent or hardcode model performance values. Show 'Not Available' or 'Awaiting Evaluation' until actual evaluation data is connected."
  final Map<AiModelType, ModelEvaluationMetrics> _metrics = {
    AiModelType.resnet50: const ModelEvaluationMetrics(),
    AiModelType.efficientnetB0: const ModelEvaluationMetrics(),
    AiModelType.mobilenetV3: const ModelEvaluationMetrics(),
  };

  ModelService({required this.apiClient});

  Map<AiModelType, ModelEvaluationMetrics> get metrics =>
      Map.unmodifiable(_metrics);

  ModelEvaluationMetrics getMetricsFor(AiModelType type) =>
      _metrics[type] ?? const ModelEvaluationMetrics();

  bool get hasAnyMetrics =>
      _metrics.values.any((m) => m.hasMetrics);

  /// Model with the highest accuracy (or null if awaiting evaluation)
  AiModelType? get highestAccuracyModel {
    AiModelType? best;
    double highest = -1.0;
    for (final entry in _metrics.entries) {
      final acc = entry.value.accuracy;
      if (acc != null && acc > highest) {
        highest = acc;
        best = entry.key;
      }
    }
    return best;
  }

  /// Model with fastest inference speed (lowest ms per image, or null if awaiting evaluation)
  AiModelType? get fastestModel {
    AiModelType? best;
    double lowestTime = double.infinity;
    for (final entry in _metrics.entries) {
      final speed = entry.value.inferenceSpeedMs;
      if (speed != null && speed > 0 && speed < lowestTime) {
        lowestTime = speed;
        best = entry.key;
      }
    }
    return best;
  }

  /// Best overall performance based on harmonic F1-score & accuracy balance
  AiModelType? get bestOverallModel {
    AiModelType? best;
    double highestScore = -1.0;
    for (final entry in _metrics.entries) {
      final f1 = entry.value.f1Score;
      final acc = entry.value.accuracy;
      if (f1 != null && acc != null) {
        final score = (f1 + acc) / 2.0;
        if (score > highestScore) {
          highestScore = score;
          best = entry.key;
        }
      }
    }
    return best ?? highestAccuracyModel;
  }

  void updateMetrics(AiModelType model, ModelEvaluationMetrics newMetrics) {
    _metrics[model] = newMetrics;
    notifyListeners();
  }

  void resetModelMetrics(AiModelType model) {
    _metrics[model] = const ModelEvaluationMetrics();
    notifyListeners();
  }

  void resetMetricsToPending() {
    for (final type in AiModelType.values) {
      _metrics[type] = const ModelEvaluationMetrics();
    }
    notifyListeners();
  }

  Future<bool> syncFromBackend() async {
    final response = await apiClient.fetchBenchmarks();
    if (response.isSuccess && response.data != null) {
      for (final entry in response.data!.entries) {
        _metrics[entry.key] = entry.value;
      }
      notifyListeners();
      return true;
    }
    return false;
  }
}
