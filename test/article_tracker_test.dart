import 'package:bpmhelper/constants/app_info.dart';
import 'package:bpmhelper/models/article_tracking.dart';
import 'package:bpmhelper/screens/article_tracker_screen.dart';
import 'package:bpmhelper/services/article_tracking_service.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';

void main() {
  group('ConsignmentValidator', () {
    test('normalizes, validates length/characters, and extracts from barcode/QR', () {
      expect(ConsignmentValidator.normalize('  ee123456789in  '), 'EE123456789IN');
      expect(ConsignmentValidator.validate(''), isNotNull);
      expect(ConsignmentValidator.validate('EE12345'), 'Consignment number must be exactly 13 characters');
      expect(ConsignmentValidator.validate('EE123456789IN0'), 'Consignment number must be exactly 13 characters');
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

  group('Status Classification & Share Formatting', () {
    test('classifies status tones, sorts events newest-first, and formats share text', () {
      final result = ArticleTrackingResult.fromJson({
        'consignmentNumber': 'ee123456789in',
        'customerNote': 'Suresh - Aadhaar',
        'summary': {
          'bookedAt': 'KabiSuryanagar SO',
          'bookedOn': '10/12/2026 10:15:00',
          'destinationPincode': '761104',
          'tariff': '41.30',
          'articleType': 'Inland Speed Post',
          'deliveryLocation': 'Ghodapalan BO',
        },
        'events': [
          {
            'date': '10/12/2026',
            'time': '10:15:00',
            'office': 'KabiSuryanagar SO',
            'event': 'Item Booked',
          },
          {
            'date': '12/12/2026',
            'time': '09:30:00',
            'office': 'Ghodapalan BO',
            'event': 'Out for Delivery',
          },
          {
            'date': '12/12/2026',
            'time': '14:20:00',
            'office': 'Ghodapalan BO',
            'event': 'Item Delivered(Addressee)',
          },
        ],
        'fetchedAt': '2026-12-12T15:00:00.000',
      });

      expect(result.consignmentNumber, 'EE123456789IN');
      expect(result.effectiveStatus, 'Item Delivered(Addressee)');
      expect(result.events.first.event, 'Item Delivered(Addressee)');
      expect(result.events.last.event, 'Item Booked');

      expect(classifyTrackingStatus(result.effectiveStatus), TrackingStatusTone.delivered);
      expect(classifyTrackingStatus('Out for Delivery'), TrackingStatusTone.outForDelivery);
      expect(classifyTrackingStatus('Door Locked - Not Delivered'), TrackingStatusTone.exception);
      expect(classifyTrackingStatus('Item Dispatched'), TrackingStatusTone.inTransit);

      final share = result.buildShareText();
      expect(share, contains('EE123456789IN'));
      expect(share, contains('Suresh - Aadhaar'));
      expect(share, contains('Item Delivered(Addressee)'));
      expect(share, contains('KabiSuryanagar SO -> Ghodapalan BO - PIN 761104'));
      expect(share, contains(AppInfo.slipFooter));
    });
  });

  group('ArticleTrackingService Offline Cache', () {
    test('persists, reloads, preserves notes and cached summaries, and deletes entries', () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final service = ArticleTrackingService(prefs: prefs);

      final item1 = ArticleTrackingResult(
        consignmentNumber: 'EE111111111IN',
        customerNote: 'Sita Devi',
        summary: const TrackingSummary(
          bookedAt: 'Berhampur HO',
          deliveryLocation: 'Ghodapalan BO',
          articleType: 'Speed Post',
          currentStatus: 'Item Dispatched',
        ),
        events: const [
          TrackingEvent(
            date: '14/12/2026',
            time: '08:00:00',
            office: 'Berhampur RMS',
            event: 'Item Dispatched',
          ),
        ],
        fetchedAt: DateTime(2026, 12, 14, 9, 0),
      );
      await service.saveResult(item1);

      expect(service.loadHistory().length, 1);
      final cached = service.getCachedResult('ee111111111in');
      expect(cached, isNotNull);
      expect(cached!.customerNote, 'Sita Devi');

      // Re-saving via saveOfflineEntry updates note without wiping cached details.
      await service.saveOfflineEntry(
        consignmentNumber: 'EE111111111IN',
        customerNote: 'Sita Devi - Passbook',
      );
      final updated = service.getCachedResult('EE111111111IN')!;
      expect(updated.customerNote, 'Sita Devi - Passbook');
      expect(updated.effectiveStatus, 'Item Dispatched');
      expect(updated.events.length, 1);

      // Saving a fresh offline entry stores an empty summary with 'Saved Offline' status.
      await service.saveOfflineEntry(
        consignmentNumber: 'RK999999999IN',
        customerNote: 'Ramesh',
      );
      final fresh = service.getCachedResult('RK999999999IN')!;
      expect(fresh.effectiveStatus, 'Saved Offline');
      expect(fresh.customerNote, 'Ramesh');

      await service.deleteEntry('EE111111111IN');
      await service.deleteEntry('RK999999999IN');
      expect(service.loadHistory(), isEmpty);
    });
  });

  group('ArticleTrackerScreen Chrome Custom Tabs Flow', () {
    testWidgets('saves offline, copies to clipboard, shows snackbar, and launches Chrome Custom Tabs from form, history, and fallback link', (tester) async {
      String? copiedText;
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(SystemChannels.platform, (call) async {
        if (call.method == 'Clipboard.setData') {
          final args = call.arguments as Map<dynamic, dynamic>;
          copiedText = args['text']?.toString();
        }
        return null;
      });
      addTearDown(() {
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(SystemChannels.platform, null);
      });

      final launchedCalls = <(Uri, LaunchMode)>[];
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final service = ArticleTrackingService(prefs: prefs);

      await tester.pumpWidget(
        MaterialApp(
          home: ArticleTrackerScreen(
            trackingService: service,
            urlLauncher: (uri, mode) async {
              launchedCalls.add((uri, mode));
              return true;
            },
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Save Offline persists entry without launching browser.
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Consignment Number'),
        'rk111111111in',
      );
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Customer Name / Note (Optional)'),
        'Kishore',
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Save Offline'));
      await tester.pumpAndSettle();

      expect(find.text('Saved RK111111111IN offline.'), findsOneWidget);
      expect(launchedCalls, isEmpty);
      expect(service.getCachedResult('RK111111111IN')?.customerNote, 'Kishore');

      // Track on India Post from form: saves/updates, copies to clipboard, shows snackbar, launches Custom Tabs.
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Consignment Number'),
        'ee123456789in',
      );
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Customer Name / Note (Optional)'),
        'Ramesh - Aadhaar',
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Track on India Post'));
      await tester.pumpAndSettle();

      expect(copiedText, 'EE123456789IN');
      expect(
        find.text('EE123456789IN copied! Paste it on the India Post page.'),
        findsOneWidget,
      );
      expect(launchedCalls.length, 1);
      expect(
        launchedCalls.last.$1.toString(),
        'https://www.indiapost.gov.in/_layouts/15/DOP.Portal.Tracking/TrackConsignment.aspx',
      );
      expect(launchedCalls.last.$2, LaunchMode.inAppBrowserView);
      expect(service.getCachedResult('EE123456789IN')?.customerNote, 'Ramesh - Aadhaar');

      // Wait for floating snackbar to dismiss (simulating returning from Chrome Custom Tabs),
      // then scroll to the second saved history card and tap its Track button.
      await tester.pump(const Duration(seconds: 5));
      await tester.pumpAndSettle();
      await tester.drag(find.byType(ListView), const Offset(0, -350));
      await tester.pumpAndSettle();

      final historyTrackButtons = find.text('Track');
      expect(historyTrackButtons, findsNWidgets(2));
      await tester.tap(historyTrackButtons.last);
      await tester.pumpAndSettle();

      expect(copiedText, 'RK111111111IN');
      expect(
        find.text('RK111111111IN copied! Paste it on the India Post page.'),
        findsOneWidget,
      );
      expect(launchedCalls.length, 2);
      expect(
        launchedCalls.last.$1.toString(),
        'https://www.indiapost.gov.in/_layouts/15/DOP.Portal.Tracking/TrackConsignment.aspx',
      );
      expect(launchedCalls.last.$2, LaunchMode.inAppBrowserView);

      // Subtle fallback link opens https://www.indiapost.gov.in/ via Chrome Custom Tabs.
      await tester.drag(find.byType(ListView), const Offset(0, 350));
      await tester.pumpAndSettle();
      final fallbackLink = find.text('Direct link not loading? Open indiapost.gov.in');
      await tester.ensureVisible(fallbackLink);
      await tester.tap(fallbackLink);
      await tester.pumpAndSettle();

      expect(launchedCalls.length, 3);
      expect(launchedCalls.last.$1.toString(), 'https://www.indiapost.gov.in/');
      expect(launchedCalls.last.$2, LaunchMode.inAppBrowserView);
    });
  });
}
