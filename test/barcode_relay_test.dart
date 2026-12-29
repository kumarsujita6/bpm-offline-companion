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
      expect(ConsignmentValidator.isStandardUpuFormat('RO012345678IN'), isTrue);
      expect(ConsignmentValidator.isStandardUpuFormat('CO987654321IN'), isTrue);
      expect(ConsignmentValidator.isStandardUpuFormat('EO112233445IN'), isTrue);
      expect(ConsignmentValidator.isStandardUpuFormat('1234567890123'), isFalse);

      // Mail bag labels and non-blocking classifier
      expect(ConsignmentValidator.isMailBagLabel('LBK1234567890'), isTrue);
      expect(ConsignmentValidator.isMailBagLabel('CB12345678901'), isTrue);
      expect(ConsignmentValidator.validate('LBK1234567890'), isNull);
      expect(ConsignmentValidator.validate('CB12345678901'), isNull);
      expect(ConsignmentValidator.classifyLabel('EE123456789IN'), 'S10 Article');
      expect(ConsignmentValidator.classifyLabel('LBK1234567890'), 'Mail Bag');
      expect(ConsignmentValidator.classifyLabel('12345678'), 'Postal Code');

      // Code 39 asterisk-wrapped values, control chars, whitespace, and lowercase
      expect(ConsignmentValidator.normalize('*RO123456789IN*'), 'RO123456789IN');
      expect(
        ConsignmentValidator.normalize('  *ee123456789in*\r\n\x1d '),
        'EE123456789IN',
      );
      expect(ConsignmentValidator.validate('*EE123456789IN*'), isNull);
      expect(ConsignmentValidator.validate('EE*123456789IN'), isNotNull);
      expect(
        ConsignmentValidator.extractFromBarcode(' *RO123456789IN* '),
        'RO123456789IN',
      );
      expect(
        ConsignmentValidator.extractFromBarcode('*lbk1234567890*\n'),
        'LBK1234567890',
      );

      expect(ConsignmentValidator.extractFromBarcode(' rk987654321in '), 'RK987654321IN');
      expect(
        ConsignmentValidator.extractFromBarcode('https://indiapost.gov.in/track?no=CP112233445IN'),
        'CP112233445IN',
      );
    });

    test('debounces repeated scans of the same code while accepting new codes immediately', () {
      final tracker = ScanCooldownTracker(cooldown: const Duration(seconds: 2));
      final t0 = DateTime(2026, 12, 29, 10, 0, 0);

      expect(tracker.shouldEmit('EE123456789IN', now: t0), isTrue);
      // Same code within 2s cooldown is suppressed
      expect(
        tracker.shouldEmit('EE123456789IN', now: t0.add(const Duration(milliseconds: 500))),
        isFalse,
      );
      // Different code in batch mode is accepted immediately
      expect(
        tracker.shouldEmit('RO012345678IN', now: t0.add(const Duration(milliseconds: 600))),
        isTrue,
      );
      // First code still within its 2s cooldown even after another code scanned
      expect(
        tracker.shouldEmit('EE123456789IN', now: t0.add(const Duration(milliseconds: 1500))),
        isFalse,
      );
      // After 2s cooldown expires, same code is allowed again
      expect(
        tracker.shouldEmit('EE123456789IN', now: t0.add(const Duration(seconds: 2))),
        isTrue,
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

    test('accepts Code 39 asterisk-wrapped S10, mail bag labels, and domestic postal slips while rejecting noise', () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final service = BarcodeRelayService(prefs: prefs);

      final s10 = await service.addArticle('*RO123456789IN*');
      expect(s10.status, BatchAddStatus.added);
      expect(s10.articleNumber, 'RO123456789IN');

      final bag1 = await service.addArticle('*lbk1234567890*\n');
      expect(bag1.status, BatchAddStatus.added);
      expect(bag1.articleNumber, 'LBK1234567890');

      final bag2 = await service.addArticle('CB12345678901');
      expect(bag2.status, BatchAddStatus.added);
      expect(bag2.articleNumber, 'CB12345678901');

      final domestic = await service.addArticle('EMO/2026:01');
      expect(domestic.status, BatchAddStatus.added);
      expect(domestic.articleNumber, 'EMO/2026:01');

      final shortNoise = await service.addArticle('12');
      expect(shortNoise.status, BatchAddStatus.invalid);
    });
  });

  group('BarcodeRelayScreen & BarcodeDisplayScreen UI', () {
    test('configures MobileScannerController with all 1D postal & 2D formats and responsive timing', () {
      final controller = BarcodeRelayScreen.createRelayScannerController();
      addTearDown(controller.dispose);
      expect(
        controller.formats,
        containsAll(const [
          BarcodeFormat.code128,
          BarcodeFormat.code39,
          BarcodeFormat.code93,
          BarcodeFormat.itf14,
          BarcodeFormat.codabar,
          BarcodeFormat.ean13,
          BarcodeFormat.ean8,
          BarcodeFormat.qrCode,
          BarcodeFormat.dataMatrix,
        ]),
      );
      expect(controller.detectionSpeed, DetectionSpeed.normal);
      expect(controller.detectionTimeoutMs, 250);
      expect(controller.cameraResolution, const Size(1280, 720));
      expect(controller.autoZoom, isFalse);

      final frontController = BarcodeRelayScreen.createRelayScannerController(
        facing: CameraFacing.front,
      );
      addTearDown(frontController.dispose);
      expect(frontController.facing, CameraFacing.front);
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

      // Toggle symbology to Code 39, QR Code, and back to Code 128.
      await tester.tap(find.text('Code 39'));
      await tester.pumpAndSettle();
      final code39Widget = tester.widget<BarcodeWidget>(find.byType(BarcodeWidget));
      expect(code39Widget.color, const Color(0xFF000000));
      expect(code39Widget.backgroundColor, const Color(0xFFFFFFFF));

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
