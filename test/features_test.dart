import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:fruitrecognition/models/ai_model_info.dart';
import 'package:fruitrecognition/services/counting_service.dart';
import 'package:fruitrecognition/services/history_service.dart';
import 'package:fruitrecognition/services/image_service.dart';
import 'package:fruitrecognition/services/model_service.dart';
import 'package:fruitrecognition/services/api_client.dart';

final kValidTestPng = Uint8List.fromList(const [
  0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A, 0x00, 0x00, 0x00, 0x0D, 0x49,
  0x48, 0x44, 0x52, 0x00, 0x00, 0x00, 0x01, 0x00, 0x00, 0x00, 0x01, 0x08, 0x06,
  0x00, 0x00, 0x00, 0x1F, 0x15, 0xC4, 0x89, 0x00, 0x00, 0x00, 0x0A, 0x49, 0x44,
  0x41, 0x54, 0x78, 0x9C, 0x63, 0x00, 0x01, 0x00, 0x00, 0x05, 0x00, 0x01, 0x0D,
  0x0A, 0x2D, 0xB4, 0x00, 0x00, 0x00, 0x00, 0x49, 0x45, 0x4E, 0x44, 0xAE, 0x42,
  0x60, 0x82,
]);

void main() {
  testWidgets('Model benchmarks and metrics update test', (
    WidgetTester tester,
  ) async {
    final apiClient = ApiClient();
    final modelService = ModelService(apiClient: apiClient);

    // Initial state: all null
    expect(modelService.highestAccuracyModel, isNull);
    expect(modelService.fastestModel, isNull);
    expect(modelService.bestOverallModel, isNull);

    // Update ResNet50
    modelService.updateMetrics(
      AiModelType.resnet50,
      const ModelEvaluationMetrics(
        accuracy: 95.8,
        precision: 96.2,
        recall: 95.1,
        f1Score: 95.6,
        mAP: 92.5,
        inferenceSpeedMs: 55.4,
      ),
    );

    expect(modelService.highestAccuracyModel, AiModelType.resnet50);
    expect(modelService.fastestModel, AiModelType.resnet50);

    // Update MobileNetV3 with faster speed
    modelService.updateMetrics(
      AiModelType.mobilenetV3,
      const ModelEvaluationMetrics(
        accuracy: 89.6,
        precision: 88.9,
        recall: 87.5,
        f1Score: 88.2,
        mAP: 84.1,
        inferenceSpeedMs: 18.2,
      ),
    );

    expect(modelService.highestAccuracyModel, AiModelType.resnet50);
    expect(modelService.fastestModel, AiModelType.mobilenetV3);

    // Reset metrics
    modelService.resetMetricsToPending();
    expect(modelService.highestAccuracyModel, isNull);
    expect(modelService.fastestModel, isNull);
  });

  testWidgets(
    'Offline counting behavior displays "AI Model Not Connected Yet."',
    (WidgetTester tester) async {
      final apiClient = ApiClient(baseUrl: 'http://127.0.0.1:9999/invalid');
      final historyService = HistoryService();
      final countingService = CountingService(
        apiClient: apiClient,
        historyService: historyService,
      );

      // Provide a valid test image to test offline flow
      countingService.setImage(
        PickedImageData(
          name: 'fruits_harvest.png',
          bytes: kValidTestPng,
          sizeInBytes: kValidTestPng.length,
        ),
      );

      // Try counting
      await countingService.startCounting();

      // Verify status is notConnected
      expect(countingService.status, CountingStatus.notConnected);
      expect(countingService.statusMessage, 'AI Model Not Connected Yet.');
    },
  );

  testWidgets('ModelService ranking logic handles null benchmarks correctly', (
    WidgetTester tester,
  ) async {
    final apiClient = ApiClient();
    final modelService = ModelService(apiClient: apiClient);

    // Initial state: all null
    expect(modelService.highestAccuracyModel, isNull);
    expect(modelService.fastestModel, isNull);
    expect(modelService.bestOverallModel, isNull);

    // Update MobileNetV3 with benchmark
    modelService.updateMetrics(
      AiModelType.mobilenetV3,
      const ModelEvaluationMetrics(
        accuracy: 91.5,
        precision: 90.0,
        recall: 89.5,
        f1Score: 89.7,
        mAP: 88.0,
        inferenceSpeedMs: 18.2,
      ),
    );

    expect(modelService.highestAccuracyModel, AiModelType.mobilenetV3);
    expect(modelService.fastestModel, AiModelType.mobilenetV3);

    // Update EfficientNetB0 with higher accuracy
    modelService.updateMetrics(
      AiModelType.efficientnetB0,
      const ModelEvaluationMetrics(
        accuracy: 94.8,
        precision: 94.1,
        recall: 93.8,
        f1Score: 93.9,
        mAP: 91.2,
        inferenceSpeedMs: 32.0,
      ),
    );

    expect(modelService.highestAccuracyModel, AiModelType.efficientnetB0);
    expect(modelService.fastestModel, AiModelType.mobilenetV3); // still fastest

    // Reset to pending
    modelService.resetMetricsToPending();
    expect(modelService.highestAccuracyModel, isNull);
    expect(modelService.fastestModel, isNull);
  });

  testWidgets(
    'CountingService image selection, model switching, and history records test',
    (WidgetTester tester) async {
      final apiClient = ApiClient();
      final historyService = HistoryService();
      final countingService = CountingService(
        apiClient: apiClient,
        historyService: historyService,
      );

      // Supply a test image
      countingService.setImage(
        PickedImageData(
          name: 'dragon_fruit_sample.png',
          bytes: kValidTestPng,
          sizeInBytes: kValidTestPng.length,
        ),
      );

      expect(countingService.hasImage, isTrue);
      expect(countingService.status, CountingStatus.imageReady);

      // Switch model
      countingService.setModel(AiModelType.efficientnetB0);
      expect(countingService.selectedModel, AiModelType.efficientnetB0);

      countingService.setModel(AiModelType.mobilenetV3);
      expect(countingService.selectedModel, AiModelType.mobilenetV3);

      countingService.setModel(AiModelType.resnet50);
      expect(countingService.selectedModel, AiModelType.resnet50);

      // Clear image
      countingService.clearImage();
      expect(countingService.hasImage, isFalse);
      expect(countingService.status, CountingStatus.idle);
    },
  );
}
