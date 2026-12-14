import 'dart:convert';

import 'package:bpmhelper/constants/app_info.dart';
import 'package:bpmhelper/models/article_tracking.dart';
import 'package:bpmhelper/services/article_tracking_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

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

  group('TrackingJsonParser & Status Classification', () {
    test('parses base64 image CAPTCHA and math/text CAPTCHA payloads cleanly', () {
      final samplePng = base64Encode([137, 80, 78, 71, 13, 10, 26, 10]);
      final imgMsg = TrackingJsonParser.parseBridgePayload(
        jsonEncode({
          'type': 'captcha',
          'mode': 'image',
          'imageDataUrl': 'data:image/png;base64,$samplePng',
          'promptText': 'Enter characters shown',
          'ready': true,
        }),
      );
      expect(imgMsg, isA<BridgeCaptchaMessage>());
      final captcha = (imgMsg! as BridgeCaptchaMessage).prompt;
      expect(captcha.mode, 'image');
      expect(captcha.decodeImageBytes(), equals([137, 80, 78, 71, 13, 10, 26, 10]));

      final mathMsg = TrackingJsonParser.parseBridgePayload(
        jsonEncode({
          'type': 'captcha',
          'mode': 'math',
          'promptText': 'Evaluate: 8 + 4',
          'ready': true,
        }),
      );
      expect(mathMsg, isA<BridgeCaptchaMessage>());
      expect((mathMsg! as BridgeCaptchaMessage).prompt.promptText, 'Evaluate: 8 + 4');
    });

    test('parses result summary, sorts timeline newest-on-top, and formats share text', () {
      final rawPayload = jsonEncode({
        'type': 'result',
        'consignmentNumber': 'ee123456789in',
        'summary': {
          'bookedAt': 'KabiSuryanagar SO',
          'bookedOn': '10/12/2026 10:15:00',
          'destinationPincode': '761104',
          'tariff': '41.30',
          'articleType': 'Inland Speed Post',
          'deliveryLocation': 'Ghodapalan BO',
        },
        // Supply oldest-first rows to confirm parser reverses cleanly to newest-first.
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
      });

      final msg = TrackingJsonParser.parseBridgePayload(
        rawPayload,
        customerNote: 'Suresh - Aadhaar',
        now: DateTime(2026, 12, 12, 15, 0),
      );
      expect(msg, isA<BridgeResultMessage>());
      final res = (msg! as BridgeResultMessage).result;

      expect(res.consignmentNumber, 'EE123456789IN');
      expect(res.customerNote, 'Suresh - Aadhaar');
      expect(res.summary.articleType, 'Inland Speed Post');
      expect(res.summary.destinationPincode, '761104');
      expect(res.summary.deliveryLocation, 'Ghodapalan BO');
      expect(res.effectiveStatus, 'Item Delivered(Addressee)');
      expect(res.events.length, 3);
      expect(res.events.first.event, 'Item Delivered(Addressee)');
      expect(res.events.last.event, 'Item Booked');

      expect(classifyTrackingStatus(res.effectiveStatus), TrackingStatusTone.delivered);
      expect(classifyTrackingStatus('Out for Delivery'), TrackingStatusTone.outForDelivery);
      expect(classifyTrackingStatus('Door Locked - Not Delivered'), TrackingStatusTone.exception);
      expect(classifyTrackingStatus('Item Dispatched'), TrackingStatusTone.inTransit);

      final share = res.buildShareText();
      expect(share, contains('EE123456789IN'));
      expect(share, contains('Suresh - Aadhaar'));
      expect(share, contains('Item Delivered(Addressee)'));
      expect(share, contains('KabiSuryanagar SO -> Ghodapalan BO - PIN 761104'));
      expect(share, contains(AppInfo.slipFooter));
    });

    test('parses error payloads and ignores malformed JSON safely', () {
      final errMsg = TrackingJsonParser.parseBridgePayload(
        jsonEncode({
          'type': 'error',
          'message': 'Invalid Captcha! Please try again.',
          'shouldRefreshCaptcha': true,
        }),
      );
      expect(errMsg, isA<BridgeErrorMessage>());
      final err = errMsg! as BridgeErrorMessage;
      expect(err.message, 'Invalid Captcha! Please try again.');
      expect(err.shouldRefreshCaptcha, isTrue);

      expect(TrackingJsonParser.parseBridgePayload('not json'), isNull);
    });
  });

  group('ArticleTrackingService Offline Cache', () {
    test('persists, reloads, preserves notes, and deletes cached tracking results', () async {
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

      // Re-tracking without typing a note preserves the saved customer note.
      final updatedItem1 = item1.copyWith(
        customerNote: '',
        summary: item1.summary.copyWith(currentStatus: 'Item Delivered(Addressee)'),
        fetchedAt: DateTime(2026, 12, 14, 15, 0),
      );
      await service.saveResult(updatedItem1);

      final reloaded = service.getCachedResult('EE111111111IN');
      expect(reloaded!.customerNote, 'Sita Devi');
      expect(reloaded.effectiveStatus, 'Item Delivered(Addressee)');

      await service.updateNote('EE111111111IN', 'Sita Devi - Passbook');
      expect(service.getCachedResult('EE111111111IN')!.customerNote, 'Sita Devi - Passbook');

      await service.deleteEntry('EE111111111IN');
      expect(service.loadHistory(), isEmpty);
    });
  });
}
