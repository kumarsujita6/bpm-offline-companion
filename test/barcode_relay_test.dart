import 'package:barcode_widget/barcode_widget.dart';
import 'package:bpmhelper/screens/barcode_display_screen.dart';
import 'package:bpmhelper/screens/barcode_relay_screen.dart';
import 'package:bpmhelper/services/barcode_relay_service.dart';
import 'package:bpmhelper/utils/consignment_validator.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  group('ConsignmentValidator', () {
    test('normalizes, validates length/characters, and extracts from barcode/QR', () {
      expect(ConsignmentValidator.normalize('  ee123456789in  '), 'EE123456789IN');
      expect(ConsignmentValidator.validate(''), isNotNull);
      expect(
        ConsignmentValidator.validate('EE12345'),
        'Consignment number must be exactly 13 characters',
      );
      expect(
        ConsignmentValidator.validate('EE123456789IN0'),
        'Consignment number must be exactly 13 characters',
      );
      expect(ConsignmentValidator.validate('EE1234567-9IN'), isNotNull);
      expect(ConsignmentValidator.validate(' ee123456789in '), isNull);

      expect(ConsignmentValidator.isStandardUpuFormat('EE123456789IN'), isTrue);
      expect(ConsignmentValidator.isStandardUpuFormat('1234567890123'), isFalse);

      expect(ConsignmentValidator.extractFromBarcode(' rk987654321in '), 'RK987654321IN');
      expect(
        ConsignmentValidator.extractFromBarcode('https://indiapost.gov.in/track?no=CP112233445IN'),
        'CP112233445IN',
      );
    });
  });

  group('BarcodeRelayService Persistence & Deduplication', () {
    test('persists queue across reloads, prevents duplicates, tracks done state, and clears', () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final service = BarcodeRelayService(prefs: prefs);

      expect(service.loadBatch(), isEmpty);

      final r1 = await service.addArticle('  ee123456789in  ');
      expect(r1.status, BatchAddStatus.added);
      expect(r1.articleNumber, 'EE123456789IN');
      expect(r1.items.length, 1);

      // Duplicate via QR payload URL containing the same consignment number is blocked.
      final dup = await service.addArticle(
        'https://indiapost.gov.in/track?id=ee123456789in',
      );
      expect(dup.status, BatchAddStatus.duplicate);
      expect(dup.articleNumber, 'EE123456789IN');
      expect(dup.items.length, 1);

      // Manual rescue entry enforces strict 13-character validation.
      final badManual = await service.addArticle('SHORT123', strictThirteenChar: true);
      expect(badManual.status, BatchAddStatus.invalid);
      expect(badManual.errorMessage, 'Consignment number must be exactly 13 characters');

      final r2 = await service.addArticle('RK987654321IN', strictThirteenChar: true);
      expect(r2.status, BatchAddStatus.added);
      expect(r2.items.length, 2);

      // Reload from a fresh service instance backed by the same SharedPreferences.
      final reloadedService = BarcodeRelayService(prefs: prefs);
      final reloaded = reloadedService.loadBatch();
      expect(reloaded.map((e) => e.articleNumber).toList(), ['EE123456789IN', 'RK987654321IN']);

      // Mark first article done and confirm persistence.
      await reloadedService.setArticleDone('ee123456789in', isDone: true);
      expect(service.loadBatch().first.isDone, isTrue);
      expect(service.loadBatch().last.isDone, isFalse);

      // Remove one item and clear the rest.
      final afterRemove = await service.removeArticle('EE123456789IN');
      expect(afterRemove.length, 1);
      expect(afterRemove.single.articleNumber, 'RK987654321IN');

      await service.clearBatch();
      expect(service.loadBatch(), isEmpty);
    });
  });

  group('BarcodeRelayScreen & BarcodeDisplayScreen UI', () {
    test('configures MobileScannerController for low-heat scanning', () {
      final controller = BarcodeRelayScreen.createRelayScannerController();
      addTearDown(controller.dispose);
      expect(
        controller.formats,
        const [BarcodeFormat.code128, BarcodeFormat.qrCode],
      );
      expect(controller.detectionSpeed, DetectionSpeed.normal);
      expect(controller.detectionTimeoutMs, 750);
      expect(controller.cameraResolution, const Size(1280, 720));
    });

    testWidgets('adds manual rescue articles, prevents duplicates, and clears batch', (tester) async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final service = BarcodeRelayService(prefs: prefs);

      await tester.pumpWidget(
        MaterialApp(
          home: BarcodeRelayScreen(
            relayService: service,
            enableScanner: false,
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('0 articles scanned'), findsOneWidget);

      final manualField = find.widgetWithText(TextFormField, '13-Char Article No.');
      await tester.enterText(manualField, 'ee123456789in');
      await tester.pumpAndSettle();
      expect(find.text('EE123456789IN'), findsOneWidget);

      await tester.tap(find.text('Add'));
      await tester.pumpAndSettle();

      expect(find.text('1 article scanned'), findsOneWidget);
      expect(find.text('Queued Batch (1)'), findsOneWidget);
      expect(find.text('Start Office Scan Relay (1)'), findsOneWidget);

      // Re-adding the same code shows duplicate feedback without adding a second row.
      await tester.enterText(manualField, 'EE123456789IN');
      await tester.tap(find.text('Add'));
      await tester.pumpAndSettle();

      expect(find.text('Already scanned: EE123456789IN'), findsOneWidget);
      expect(find.text('1 scanned • 1 dup blocked'), findsOneWidget);

      // Clear Batch removes the queued article after confirmation.
      await tester.tap(find.text('Clear Batch'));
      await tester.pumpAndSettle();
      expect(find.text('Clear Current Batch?'), findsOneWidget);

      await tester.tap(find.widgetWithText(FilledButton, 'Clear Batch'));
      await tester.pumpAndSettle();

      expect(find.text('0 articles scanned'), findsOneWidget);
      expect(service.loadBatch(), isEmpty);
    });

    testWidgets('displays high-contrast white card in dark mode, switches Code 128 / QR, navigates, marks done, and auto-plays', (tester) async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final service = BarcodeRelayService(prefs: prefs);
      await service.addArticle('EE111111111IN');
      await service.addArticle('RK222222222IN');
      final items = service.loadBatch();

      await tester.pumpWidget(
        MaterialApp(
          themeMode: ThemeMode.dark,
          darkTheme: ThemeData.dark(useMaterial3: true),
          home: BarcodeDisplayScreen(
            relayService: service,
            initialItems: items,
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Article 1 of 2'), findsOneWidget);
      expect(find.text('0/2 scanned'), findsOneWidget);
      expect(find.text('EE111111111IN'), findsOneWidget);

      // Verify pure white background and black bars override dark mode.
      final barcodeWidget = tester.widget<BarcodeWidget>(find.byType(BarcodeWidget));
      expect(barcodeWidget.color, const Color(0xFF000000));
      expect(barcodeWidget.backgroundColor, const Color(0xFFFFFFFF));

      // Toggle symbology to QR Code and back.
      await tester.tap(find.text('QR Code'));
      await tester.pumpAndSettle();
      expect(find.byType(BarcodeWidget), findsOneWidget);

      await tester.tap(find.text('Code 128'));
      await tester.pumpAndSettle();

      // Mark current article scanned and verify persistence.
      await tester.tap(find.text('Mark Scanned'));
      await tester.pumpAndSettle();
      expect(find.text('1/2 scanned'), findsOneWidget);
      expect(find.text('Done / Scanned'), findsOneWidget);
      expect(service.loadBatch().first.isDone, isTrue);

      // Next & Previous navigation.
      await tester.tap(find.text('Next'));
      await tester.pumpAndSettle();
      expect(find.text('Article 2 of 2'), findsOneWidget);
      expect(find.text('RK222222222IN'), findsOneWidget);

      await tester.tap(find.text('Previous'));
      await tester.pumpAndSettle();
      expect(find.text('Article 1 of 2'), findsOneWidget);

      // Start 3s Auto-Play and verify advance after 3 seconds.
      await tester.tap(find.text('Auto'));
      await tester.pump();
      expect(find.text('Pause'), findsOneWidget);

      await tester.pump(const Duration(seconds: 3));
      await tester.pumpAndSettle();

      expect(find.text('Article 2 of 2'), findsOneWidget);
      expect(find.text('RK222222222IN'), findsOneWidget);
    });
  });
}
