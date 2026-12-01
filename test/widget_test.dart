import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fruitrecognition/main.dart';
import 'package:fruitrecognition/models/ai_model_info.dart';
import 'package:fruitrecognition/models/user_preferences.dart';
import 'package:fruitrecognition/services/api_client.dart';
import 'package:fruitrecognition/services/counting_service.dart';
import 'package:fruitrecognition/services/history_service.dart';
import 'package:fruitrecognition/services/image_service.dart';
import 'package:fruitrecognition/services/model_service.dart';
import 'package:fruitrecognition/services/preferences_service.dart';

final kValidTestPng = Uint8List.fromList(const [
  0x89,
  0x50,
  0x4E,
  0x47,
  0x0D,
  0x0A,
  0x1A,
  0x0A,
  0x00,
  0x00,
  0x00,
  0x0D,
  0x49,
  0x48,
  0x44,
  0x52,
  0x00,
  0x00,
  0x00,
  0x01,
  0x00,
  0x00,
  0x00,
  0x01,
  0x08,
  0x06,
  0x00,
  0x00,
  0x00,
  0x1F,
  0x15,
  0xC4,
  0x89,
  0x00,
  0x00,
  0x00,
  0x0A,
  0x49,
  0x44,
  0x41,
  0x54,
  0x78,
  0x9C,
  0x63,
  0x00,
  0x01,
  0x00,
  0x00,
  0x05,
  0x00,
  0x01,
  0x0D,
  0x0A,
  0x2D,
  0xB4,
  0x00,
  0x00,
  0x00,
  0x00,
  0x49,
  0x45,
  0x4E,
  0x44,
  0xAE,
  0x42,
  0x60,
  0x82,
]);

void main() {
  testWidgets('FruitScan desktop navigation and photo-first flow test', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() => tester.view.resetPhysicalSize());

    // Build FruitScan App
    await tester.pumpWidget(const FruitCountApp());
    await tester.pump();

    // Verify Brand title & Page 1: Dashboard is active by default
    expect(find.text('FRUITSCAN'), findsWidgets);
    expect(find.text('FRUIT RECOGNITION AI'), findsWidgets);
    expect(find.text('FruitScan AI Detection'), findsOneWidget);

    // Initial empty state: ONLY basic actions Take Photo & Upload Image
    expect(find.text('No image selected'), findsOneWidget);
    expect(find.text('Take Photo'), findsWidgets);
    expect(find.text('Upload Image'), findsOneWidget);

    // Model selection is present
    expect(find.text('ResNet-50'), findsWidgets);
    expect(find.text('EfficientNet-B0'), findsWidgets);
    expect(find.text('MobileNetV3'), findsWidgets);
    expect(find.text('Compare All Three Models'), findsOneWidget);

    // Navigate to Page 2: History
    await tester.tap(find.text('History').first);
    await tester.pump();
    expect(find.text('Your past scans'), findsOneWidget);
    expect(find.text('No scans yet'), findsOneWidget);

    // Navigate to Page 3: Settings
    await tester.tap(find.text('Settings').first);
    await tester.pump();
    expect(find.text('Settings'), findsWidgets);
    expect(find.text('About FruitScan'), findsOneWidget);

    // Navigate back to Dashboard
    await tester.tap(find.text('Dashboard').first);
    await tester.pump();
    expect(find.text('FruitScan AI Detection'), findsOneWidget);
  });

  testWidgets(
    'FruitScan photo ready reveals retake, choose another, and model controls',
    (WidgetTester tester) async {
      tester.view.physicalSize = const Size(1280, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() => tester.view.resetPhysicalSize());

      final apiClient = ApiClient();
      final historyService = HistoryService();
      final countingService = CountingService(
        apiClient: apiClient,
        historyService: historyService,
      );
      final modelService = ModelService(apiClient: apiClient);

      // Set a valid test image so the photo is ready
      countingService.setImage(
        PickedImageData(
          name: 'harvest_photo.png',
          bytes: kValidTestPng,
          sizeInBytes: kValidTestPng.length,
        ),
      );

      await tester.pumpWidget(
        FruitCountApp(
          apiClient: apiClient,
          historyService: historyService,
          countingService: countingService,
          modelService: modelService,
        ),
      );
      await tester.pump();

      // Verify photo is ready state actions
      expect(find.text('Retake Photo'), findsOneWidget);
      expect(find.text('Choose Another'), findsOneWidget);
      expect(find.text('Compare All Three Models'), findsOneWidget);
      expect(find.text('ResNet-50'), findsWidgets);
      expect(find.text('EfficientNet-B0'), findsWidgets);
      expect(find.text('MobileNetV3'), findsWidgets);

      // Tap to select another model (e.g. EfficientNet-B0)
      await tester.tap(find.text('EfficientNet-B0').first);
      await tester.pump();
      expect(countingService.selectedModel, AiModelType.efficientnetB0);
    },
  );

  testWidgets('FruitScan theme and preferences toggle test', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() => tester.view.resetPhysicalSize());

    final preferencesService = PreferencesService(
      initialPreferences: const UserPreferences(themeMode: ThemeMode.dark),
    );

    await tester.pumpWidget(
      FruitCountApp(preferencesService: preferencesService),
    );
    await tester.pump();

    expect(preferencesService.isDarkMode, isTrue);

    // Go to Settings
    await tester.tap(find.text('Settings').first);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));

    expect(find.text('About FruitScan'), findsOneWidget);
  });

  testWidgets(
    'FruitScan mobile viewport (400x840) responsive navigation test',
    (WidgetTester tester) async {
      tester.view.physicalSize = const Size(400, 840);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() => tester.view.resetPhysicalSize());

      // Build FruitScan on mobile viewport
      await tester.pumpWidget(const FruitCountApp());
      await tester.pump();

      // Verify Main Dashboard loaded without overflow
      expect(find.text('FruitScan AI Detection'), findsOneWidget);
      expect(find.text('No image selected'), findsOneWidget);
      expect(find.text('Take Photo'), findsWidgets);
      expect(find.text('Upload Image'), findsOneWidget);

      // Navigate to History via bottom NavigationBar
      await tester.tap(find.byType(NavigationDestination).at(1));
      await tester.pump();
      expect(find.text('Your past scans'), findsOneWidget);

      // Navigate to Settings via bottom NavigationBar
      await tester.tap(find.byType(NavigationDestination).at(2));
      await tester.pump();
      expect(find.text('Settings'), findsWidgets);
      expect(find.text('About FruitScan'), findsOneWidget);

      // Switch back to Dashboard
      await tester.tap(find.byType(NavigationDestination).at(0));
      await tester.pump();
      expect(find.text('FruitScan AI Detection'), findsOneWidget);
    },
  );
}
