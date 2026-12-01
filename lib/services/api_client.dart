import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import '../models/ai_model_info.dart';
import '../models/fruit_detection.dart';

class ApiResponse<T> {
  final bool isSuccess;
  final T? data;
  final String? errorMessage;
  final int? statusCode;

  const ApiResponse.success(this.data)
      : isSuccess = true,
        errorMessage = null,
        statusCode = 200;

  const ApiResponse.error(this.errorMessage, {this.statusCode})
      : isSuccess = false,
        data = null;
}

class ApiClient {
  String baseUrl;

  ApiClient({String? baseUrl}) : baseUrl = baseUrl ?? getDefaultBaseUrl();

  static String getDefaultBaseUrl() {
    if (kIsWeb) {
      final origin = Uri.base.origin;
      if (origin.isNotEmpty && !origin.startsWith('file:') && !origin.contains('null')) {
        if (Uri.base.port == 8000) {
          return '$origin/api';
        }
      }
    }
    return 'http://localhost:8000/api';
  }

  void setBaseUrl(String newUrl) => updateBaseUrl(newUrl);

  void updateBaseUrl(String newUrl) {
    baseUrl = newUrl.trim().replaceAll(RegExp(r'/+$'), '');
  }

  /// Ping backend /health endpoint to check if backend server is online
  Future<ApiResponse<Map<String, dynamic>>> checkHealth() async {
    try {
      final uri = Uri.parse('$baseUrl/health');
      final response = await http
          .get(uri)
          .timeout(const Duration(seconds: 4));

      if (response.statusCode >= 200 && response.statusCode < 300) {
        final decoded = json.decode(response.body) as Map<String, dynamic>;
        return ApiResponse.success(decoded);
      } else {
        return ApiResponse.error(
          'Backend returned HTTP ${response.statusCode}: ${response.reasonPhrase}',
          statusCode: response.statusCode,
        );
      }
    } catch (e) {
      return ApiResponse.error('Cannot connect to backend at $baseUrl ($e)');
    }
  }

  /// Send image to backend inference endpoint for fruit recognition and object detection
  Future<ApiResponse<FruitRecognitionResult>> countFruits({
    required Uint8List imageBytes,
    required String fileName,
    required AiModelType modelType,
    String? fruit,
    double threshold = 0.45,
  }) async {
    try {
      final uri = Uri.parse('$baseUrl/detect');
      final request = http.MultipartRequest('POST', uri);

      request.fields['model'] = modelType.id;
      request.fields['threshold'] = threshold.toString();
      if (fruit != null && fruit.isNotEmpty && fruit.toLowerCase() != 'all' && fruit.toLowerCase() != 'all fruits') {
        request.fields['fruit'] = fruit;
      }
      request.files.add(
        http.MultipartFile.fromBytes(
          'image',
          imageBytes,
          filename: fileName,
        ),
      );

      final streamedResponse =
          await request.send().timeout(const Duration(seconds: 30));
      final response = await http.Response.fromStream(streamedResponse);

      if (response.statusCode >= 200 && response.statusCode < 300) {
        final jsonMap = json.decode(response.body) as Map<String, dynamic>;
        final result = FruitRecognitionResult.fromJson(jsonMap, fallbackModel: modelType);
        return ApiResponse.success(result);
      } else {
        return ApiResponse.error(
          'Model inference failed with HTTP ${response.statusCode}: ${response.body}',
          statusCode: response.statusCode,
        );
      }
    } catch (e) {
      return ApiResponse.error(
        'Inference service unreachable at $baseUrl ($e)',
      );
    }
  }

  /// Run all three models (EfficientNet-B0, ResNet50, MobileNetV3) on the same image
  Future<ApiResponse<Map<String, dynamic>>> compareAllModels({
    required Uint8List imageBytes,
    required String fileName,
    double threshold = 0.45,
  }) async {
    try {
      final uri = Uri.parse('$baseUrl/compare');
      final request = http.MultipartRequest('POST', uri);

      request.fields['threshold'] = threshold.toString();
      request.files.add(
        http.MultipartFile.fromBytes(
          'image',
          imageBytes,
          filename: fileName,
        ),
      );

      final streamedResponse =
          await request.send().timeout(const Duration(seconds: 45));
      final response = await http.Response.fromStream(streamedResponse);

      if (response.statusCode >= 200 && response.statusCode < 300) {
        final jsonMap = json.decode(response.body) as Map<String, dynamic>;
        final rawModels = jsonMap['models'] as Map<String, dynamic>? ?? {};
        final Map<AiModelType, FruitRecognitionResult> parsedModels = {};

        for (final m in AiModelType.values) {
          if (rawModels.containsKey(m.id)) {
            parsedModels[m] = FruitRecognitionResult.fromJson(
              rawModels[m.id] as Map<String, dynamic>,
              fallbackModel: m,
            );
          }
        }

        return ApiResponse.success({
          'models': parsedModels,
          'summary': jsonMap['summary'] ?? {},
        });
      } else {
        return ApiResponse.error(
          'Comparison failed with HTTP ${response.statusCode}: ${response.body}',
          statusCode: response.statusCode,
        );
      }
    } catch (e) {
      return ApiResponse.error('Comparison service unreachable at $baseUrl ($e)');
    }
  }

  /// Fetch benchmark metrics from backend
  Future<ApiResponse<Map<AiModelType, ModelEvaluationMetrics>>> fetchBenchmarks() async {
    try {
      final uri = Uri.parse('$baseUrl/models/benchmark');
      final response = await http.get(uri).timeout(const Duration(seconds: 5));

      if (response.statusCode >= 200 && response.statusCode < 300) {
        final Map<String, dynamic> jsonMap =
            json.decode(response.body) as Map<String, dynamic>;
        final Map<AiModelType, ModelEvaluationMetrics> result = {};

        for (final model in AiModelType.values) {
          if (jsonMap.containsKey(model.id)) {
            result[model] = ModelEvaluationMetrics.fromJson(
              jsonMap[model.id] as Map<String, dynamic>,
            );
          }
        }
        return ApiResponse.success(result);
      } else {
        return ApiResponse.error(
          'Could not retrieve benchmark data (${response.statusCode})',
        );
      }
    } catch (e) {
      return ApiResponse.error('Backend benchmark endpoint not reachable: $e');
    }
  }

  /// Fetch model checkpoints status from backend
  Future<ApiResponse<Map<String, dynamic>>> fetchModelStatus() async {
    try {
      final uri = Uri.parse('$baseUrl/models/status');
      final response = await http.get(uri).timeout(const Duration(seconds: 5));

      if (response.statusCode >= 200 && response.statusCode < 300) {
        final decoded = json.decode(response.body) as Map<String, dynamic>;
        return ApiResponse.success(decoded);
      } else {
        return ApiResponse.error('HTTP ${response.statusCode}: ${response.body}');
      }
    } catch (e) {
      return ApiResponse.error('Failed to get model status: $e');
    }
  }
}
