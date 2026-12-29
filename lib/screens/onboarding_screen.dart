import 'package:material_ui/material_ui.dart';

import '../constants/app_info.dart';
import '../models/td_commission_bill.dart';
import '../services/app_preferences.dart';
import '../services/td_commission_service.dart';
import '../theme/app_theme.dart';
import '../widgets/motion_ui/motion_ui.dart';

/// First-run setup wizard for brand-new colleague installs (never pre-fills personal
/// office names like Ghodapalan BO; existing v1.4.1 users skip this automatically).
class OnboardingScreen extends StatefulWidget {
  const OnboardingScreen({
    super.key,
    required this.appPrefs,
    required this.tdService,
    required this.onCompleted,
  });

  final AppPreferences appPrefs;
  final TdCommissionService tdService;
  final VoidCallback onCompleted;

  @override
  State<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends State<OnboardingScreen> {
  final _nameCtrl = TextEditingController();
  final _boCtrl = TextEditingController();
  final _soCtrl = TextEditingController();
  final _hoCtrl = TextEditingController();

  bool _isOdia = false;
  String _defaultCamera = 'rear';
  bool _saving = false;

  @override
  void dispose() {
    _nameCtrl.dispose();
    _boCtrl.dispose();
    _soCtrl.dispose();
    _hoCtrl.dispose();
    super.dispose();
  }

  Future<void> _finish({required bool saveProfile}) async {
    if (_saving) return;
    setState(() => _saving = true);
    try {
      await widget.appPrefs.setDefaultIsOdia(_isOdia);
      await widget.appPrefs.setDefaultCamera(_defaultCamera);
      if (saveProfile) {
        await widget.appPrefs.setBpmName(_nameCtrl.text);
        if (_boCtrl.text.trim().isNotEmpty ||
            _soCtrl.text.trim().isNotEmpty ||
            _hoCtrl.text.trim().isNotEmpty) {
          await widget.tdService.saveOfficeProfile(
            OfficeProfile(
              boName: _boCtrl.text.trim(),
              soName: _soCtrl.text.trim(),
              hoName: _hoCtrl.text.trim(),
            ),
          );
        }
      }
      await widget.appPrefs.setOnboardingComplete(true);
      if (mounted) widget.onCompleted();
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;

    return Scaffold(
      body: AppAmbientBackdrop(
        child: BackdropGroup(
          child: SafeArea(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(20, 24, 20, 28),
              children: [
                MotionEnter(
                  offsetY: 10,
                  child: Row(
                    children: [
                      Container(
                        width: 50,
                        height: 50,
                        decoration: BoxDecoration(
                          color: cs.primary,
                          borderRadius: BorderRadius.circular(16),
                        ),
                        child: const Icon(
                          Icons.markunread_mailbox_rounded,
                          color: Colors.white,
                          size: 28,
                        ),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Welcome to ${AppInfo.appName}',
                              style: theme.textTheme.titleLarge?.copyWith(
                                fontWeight: FontWeight.w900,
                                letterSpacing: -0.35,
                              ),
                            ),
                            Text(
                              '100% offline setup — takes under 1 minute',
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: cs.onSurfaceVariant,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 18),
                MotionEnter(
                  delay: const Duration(milliseconds: 35),
                  offsetY: 12,
                  child: AppGlassCard(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text(
                          'Office Profile (Optional)',
                          style: theme.textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          'Used to auto-fill TD Commission Bills and Customer Pitch Slip footers.',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: cs.onSurfaceVariant,
                          ),
                        ),
                        const SizedBox(height: 14),
                        TextField(
                          controller: _nameCtrl,
                          textCapitalization: TextCapitalization.words,
                          decoration: const InputDecoration(
                            labelText: 'BPM Name',
                            isDense: true,
                          ),
                        ),
                        const SizedBox(height: 10),
                        TextField(
                          controller: _boCtrl,
                          textCapitalization: TextCapitalization.words,
                          decoration: const InputDecoration(
                            labelText: 'BO Name (Branch Office)',
                            isDense: true,
                          ),
                        ),
                        const SizedBox(height: 10),
                        Row(
                          children: [
                            Expanded(
                              child: TextField(
                                controller: _soCtrl,
                                textCapitalization: TextCapitalization.words,
                                decoration: const InputDecoration(
                                  labelText: 'SO Name',
                                  isDense: true,
                                ),
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: TextField(
                                controller: _hoCtrl,
                                textCapitalization: TextCapitalization.words,
                                decoration: const InputDecoration(
                                  labelText: 'HO Name',
                                  isDense: true,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 16),
                        Text(
                          'Preferred Language',
                          style: theme.textTheme.labelLarge?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 8),
                        AppSlidingPill(
                          labels: const ['English', 'ଓଡ଼ିଆ (Odia)'],
                          selectedIndex: _isOdia ? 1 : 0,
                          onChanged: (idx) => setState(() => _isOdia = idx == 1),
                        ),
                        const SizedBox(height: 16),
                        Text(
                          'Default Barcode Scanner Camera',
                          style: theme.textTheme.labelLarge?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 8),
                        AppSlidingPill(
                          labels: const ['Rear', 'Front'],
                          selectedIndex: _defaultCamera == 'front' ? 1 : 0,
                          onChanged: (idx) => setState(
                            () => _defaultCamera = idx == 1 ? 'front' : 'rear',
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 14),
                MotionEnter(
                  delay: const Duration(milliseconds: 70),
                  offsetY: 12,
                  child: AppGlassCard(
                    padding: const EdgeInsets.all(14),
                    tintColor: cs.secondaryContainer,
                    tintOpacity: theme.brightness == Brightness.dark ? 0.55 : 0.72,
                    borderColor: AppColors.amberAccent.withValues(alpha: 0.35),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Icon(
                              Icons.info_outline,
                              size: 18,
                              color: cs.onSecondaryContainer,
                            ),
                            const SizedBox(width: 6),
                            Text(
                              'Important Disclaimer',
                              style: theme.textTheme.labelLarge?.copyWith(
                                fontWeight: FontWeight.w800,
                                color: cs.onSecondaryContainer,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 6),
                        Text(
                          _isOdia ? AppInfo.disclaimerOr : AppInfo.disclaimerEn,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: cs.onSecondaryContainer,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 18),
                MotionEnter(
                  delay: const Duration(milliseconds: 100),
                  offsetY: 10,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      AppActionButton(
                        label: 'Save & Get Started',
                        icon: const Icon(Icons.check_circle_outline),
                        onPressed:
                            _saving ? null : () => _finish(saveProfile: true),
                      ),
                      const SizedBox(height: 8),
                      TextButton(
                        onPressed:
                            _saving ? null : () => _finish(saveProfile: false),
                        child: const Text('Skip for now'),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
