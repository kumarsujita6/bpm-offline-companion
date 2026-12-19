import 'dart:convert';
import 'dart:io';

import 'package:bpmhelper/models/barcode_relay_item.dart';
import 'package:bpmhelper/models/barcode_relay_session.dart';
import 'package:bpmhelper/models/rates_config.dart';
import 'package:bpmhelper/models/saved_quote.dart';
import 'package:bpmhelper/models/td_commission_bill.dart';
import 'package:bpmhelper/services/app_preferences.dart';
import 'package:bpmhelper/services/atomic_json_store.dart';
import 'package:bpmhelper/services/barcode_relay_service.dart';
import 'package:bpmhelper/services/local_data_repository.dart';
import 'package:bpmhelper/services/td_commission_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('AtomicJsonStore writes atomically and recovers cleanly from .bak on corruption', () async {
    final tmpDir = await Directory.systemTemp.createTemp('poc_atomic_test_');
    addTearDown(() => tmpDir.delete(recursive: true));

    final store = AtomicJsonStore(baseDirectory: tmpDir);
    await store.writeJson('sample.json', {'count': 1});
    await store.writeJson('sample.json', {'count': 2});

    // Corrupt primary file; store must recover from .bak
    final primary = File('${tmpDir.path}${Platform.pathSeparator}sample.json');
    await primary.writeAsString('{broken json');

    final recovered = await store.readJsonData('sample.json');
    expect(recovered, {'count': 1});
  });

  test('migrates v1.4.1 SharedPreferences drafts/profile cleanly and supports full JSON backup & restore', () async {
    final tmpDir = await Directory.systemTemp.createTemp('poc_repo_test_');
    addTearDown(() => tmpDir.delete(recursive: true));

    final legacyEntry = TdCommissionEntry(
      id: 'e1',
      accountNo: '9988776655',
      prNo: 'PR-101',
      date: DateTime(2026, 12, 5),
      depositorName: 'Synthetic User',
      depositAmount: 20000,
      term: TdTermOption.fiveYear,
    );

    SharedPreferences.setMockInitialValues({
      'bpm_td_office_profile_v1': jsonEncode(
        const OfficeProfile(
          boName: 'Sample BO',
          soName: 'Sample SO',
          hoName: 'Sample HO',
        ).toJson(),
      ),
      'bpm_td_monthly_drafts_v1': jsonEncode({
        'December 2026': [legacyEntry.toJson()],
      }),
    });

    final prefs = await SharedPreferences.getInstance();
    final appPrefs = AppPreferences(prefs: prefs);
    await appPrefs.ensureMigrated();
    // Existing v1.4.1 user skips onboarding automatically
    expect(appPrefs.isOnboardingComplete, isTrue);

    await appPrefs.setBpmName('Test BPM');
    await appPrefs.setThemeMode(ThemeMode.dark);
    await appPrefs.setDefaultIsOdia(true);
    await appPrefs.setDefaultCamera('front');

    final repo = LocalDataRepository(prefs: prefs, storageDirectory: tmpDir);
    await repo.initialize();

    final tdService = TdCommissionService(prefs: prefs, repository: repo);
    expect(tdService.loadEntriesForMonth('December 2026').length, 1);
    expect(tdService.loadEntriesForMonth('December 2026').first.accountNo, '9988776655');

    // Save zero-PII quote
    await repo.saveQuote(
      SavedQuote(
        id: 'q1',
        nickname: 'Daughter SSA age 5',
        kind: 'small_savings',
        schemeKey: 'ssa',
        title: 'Sukanya Samriddhi Account (SSA)',
        params: const {'amount': 10000, 'isMonthly': false},
        payDisplay: '₹1,50,000',
        getDisplay: '₹4,78,808',
        quarterLabel: 'Q3 FY 2026-27',
        effectiveFrom: '2026-10-01',
        createdAt: DateTime(2026, 12, 15),
      ),
    );

    // Save barcode relay session & test CSV/PDF manifest
    final items = [
      BarcodeRelayItem(
        articleNumber: 'EE123456789IN',
        scannedAt: DateTime(2026, 12, 15, 10, 30),
        isDone: true,
      ),
    ];
    await repo.saveBarcodeSession(
      BarcodeRelaySession(
        id: 's1',
        title: 'Morning Dispatch',
        createdAt: DateTime(2026, 12, 15, 10, 35),
        items: items,
        duplicatesBlocked: 2,
      ),
    );
    final csv = BarcodeRelayService.buildManifestCsv(items);
    expect(csv, contains('EE123456789IN'));
    expect(csv, contains('YES'));
    final manifestPdf = await BarcodeRelayService.buildManifestPdfBytes(
      items,
      duplicatesBlocked: 2,
    );
    expect(String.fromCharCodes(manifestPdf.take(5)), '%PDF-');

    // Record rate snapshot
    final ratesRaw = File('assets/data/rates.json').readAsStringSync();
    final rates = RatesConfig.parseAndValidate(ratesRaw);
    await repo.recordRateSnapshot(rates);
    expect(repo.loadRateSnapshots().length, 1);

    // Export full backup and restore into a brand-new clean instance
    final backupJson = repo.buildFullBackupJson();
    final restoreDir = await Directory.systemTemp.createTemp('poc_restore_test_');
    addTearDown(() => restoreDir.delete(recursive: true));
    SharedPreferences.setMockInitialValues({});
    final cleanPrefs = await SharedPreferences.getInstance();
    final restoredRepo = LocalDataRepository(prefs: cleanPrefs, storageDirectory: restoreDir);
    await restoredRepo.initialize();

    final summary = await restoredRepo.restoreFullBackupJson(backupJson);
    expect(summary.tdMonths, 1);
    expect(summary.quotes, 1);
    expect(summary.sessions, 1);
    expect(restoredRepo.loadSavedQuotes().first.nickname, 'Daughter SSA age 5');
    expect(restoredRepo.loadBarcodeSessions().first.duplicatesBlocked, 2);
    expect(restoredRepo.loadRateSnapshots().length, 1);

    final restoredPrefs = AppPreferences(prefs: cleanPrefs);
    expect(restoredPrefs.bpmName, 'Test BPM');
    expect(restoredPrefs.themeMode, ThemeMode.dark);
    expect(restoredPrefs.defaultIsOdia, isTrue);
    expect(restoredPrefs.defaultCamera, 'front');
  });
}
