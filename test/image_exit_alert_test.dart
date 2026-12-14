import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:docan/screens/desktop/desktop_image_screen.dart';
import 'package:docan/services/chat_service.dart';
import 'package:docan/services/image_generation_service.dart';
import 'package:docan/services/storage_service.dart';

/// Service setup runs via tester.runAsync in the tests: the secure-storage
/// probe needs real async to deliver its MissingPluginException, after
/// which the storage falls back to shared preferences only.
/// A valid 1x1 PNG so Image.memory can decode the test thumbnails
const tinyPng = 'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNk+M9QDwADhgGAWjR9awAAAABJRU5ErkJggg==';

Future<ImageGenerationService> makeService(Directory tempDir) async {
  SharedPreferences.setMockInitialValues({});
  final storage = await StorageService.getInstance();
  final service = ImageGenerationService(storage);
  await service.initialize();
  await service.setSaveFolderOverride(tempDir.path);
  return service;
}

Future<void> pumpScreen(
  WidgetTester tester,
  ImageGenerationService service,
) async {
  await tester.pumpWidget(
    MultiProvider(
      providers: [
        ChangeNotifierProvider<ImageGenerationService>.value(value: service),
        ChangeNotifierProvider<ChatService>.value(
          value: ChatService(await StorageService.getInstance()),
        ),
      ],
      child: const MaterialApp(home: DesktopImageScreen()),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  late Directory tempDir;

  setUp(() {
    TestWidgetsFlutterBinding.ensureInitialized();
    tempDir = Directory.systemTemp.createTempSync('docan_exit');
  });

  void useDesktopSurface(WidgetTester tester) {
    // A desktop-sized surface so the toolbar is fully onscreen
    tester.view.physicalSize = const Size(1600, 1000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });
  }
  tearDown(() => tempDir.deleteSync(recursive: true));

  testWidgets('leaving after saving every session image shows no alert', (
    tester,
  ) async {
    useDesktopSurface(tester);
    final service = (await tester.runAsync(() => makeService(tempDir)))!;
    final first = GeneratedImage(
      prompt: 'first image',
      imageData: base64Decode(tinyPng),
      provider: ImageGenProvider.gemini,
      model: 'm',
    );
    final second = GeneratedImage(
      prompt: 'second image',
      imageData: base64Decode(tinyPng),
      provider: ImageGenProvider.gemini,
      model: 'm',
    );
    service.addGeneratedImageForTest(first);
    service.addGeneratedImageForTest(second);
    // Mark both saved through the service (no file I/O needed here)
    service.markSavedForTest(first);
    service.markSavedForTest(second);
    await pumpScreen(tester, service);

    await tester.tap(find.byTooltip('Back to Chat'));
    await tester.pumpAndSettle();

    expect(find.text('Select and save images or Exit'), findsNothing);
    expect(find.byType(DesktopImageScreen), findsNothing);
  });

  testWidgets(
    'leaving with an unsaved session image shows the alert and '
    '"Select and save" keeps the screen open',
    (tester) async {
      useDesktopSurface(tester);
      final service = (await tester.runAsync(() => makeService(tempDir)))!;
      service.addGeneratedImageForTest(
        GeneratedImage(
          prompt: 'unsaved image',
          imageData: base64Decode(tinyPng),
          provider: ImageGenProvider.gemini,
          model: 'm',
        ),
      );
      await pumpScreen(tester, service);

      await tester.tap(find.byTooltip('Back to Chat'));
      await tester.pumpAndSettle();

      expect(find.text('Select and save images or Exit'), findsOneWidget);

      await tester.tap(find.text('Select and save'));
      await tester.pumpAndSettle();

      expect(find.text('Select and save images or Exit'), findsNothing);
      expect(find.byType(DesktopImageScreen), findsOneWidget);
    },
  );
}
