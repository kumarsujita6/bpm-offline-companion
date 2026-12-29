import 'package:cupertino_ui/cupertino_ui.dart'
    show CupertinoDatePicker, CupertinoDatePickerMode, CupertinoTheme, CupertinoThemeData;
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../theme/app_theme.dart';
import '../utils/age_dob_utils.dart';
import 'motion_ui/motion_ui.dart';

/// Input mode for customer age entry.
enum AgeEntryMode { age, dob }

/// Segmented Age | Date of Birth input with manual `DD-MM-YYYY` auto-dash entry,
/// an iPhone-style [CupertinoDatePicker] modal sheet, and live ANB badge.
class AgeOrDobInput extends StatefulWidget {
  const AgeOrDobInput({
    super.key,
    required this.initialAge,
    required this.onEffectiveAgeChanged,
    this.ageLabel = 'Entry Age (Next Bday)',
    this.ageHelperText,
    this.referenceDate,
  });

  final int initialAge;
  final ValueChanged<int?> onEffectiveAgeChanged;
  final String ageLabel;
  final String? ageHelperText;
  final DateTime? referenceDate;

  @override
  State<AgeOrDobInput> createState() => _AgeOrDobInputState();
}

class _AgeOrDobInputState extends State<AgeOrDobInput> {
  AgeEntryMode _mode = AgeEntryMode.age;
  late final TextEditingController _ageCtrl;
  late final TextEditingController _dobCtrl;

  DateTime? _selectedDob;
  int? _computedAnb;
  String? _dobError;

  DateTime get _today {
    final ref = widget.referenceDate ?? DateTime.now();
    return DateTime(ref.year, ref.month, ref.day);
  }

  @override
  void initState() {
    super.initState();
    _ageCtrl = TextEditingController(text: widget.initialAge.toString());
    _dobCtrl = TextEditingController();
  }

  @override
  void dispose() {
    _ageCtrl.dispose();
    _dobCtrl.dispose();
    super.dispose();
  }

  void _onModeChanged(AgeEntryMode next) {
    if (next == _mode) return;
    HapticFeedback.selectionClick();
    setState(() {
      _mode = next;
      if (next == AgeEntryMode.age) {
        if (_computedAnb != null) {
          _ageCtrl.text = _computedAnb.toString();
        }
        widget.onEffectiveAgeChanged(int.tryParse(_ageCtrl.text.trim()));
      } else {
        if (_dobCtrl.text.trim().isEmpty) {
          widget.onEffectiveAgeChanged(null);
        } else {
          final parsed = parseDobDdmmyyyy(
            _dobCtrl.text,
            referenceDate: _today,
          );
          _selectedDob = parsed.date;
          _computedAnb = parsed.ageNextBirthday;
          _dobError = parsed.error;
          widget.onEffectiveAgeChanged(parsed.ageNextBirthday);
        }
      }
    });
  }

  void _onAgeChanged(String value) {
    final parsed = int.tryParse(value.trim());
    widget.onEffectiveAgeChanged(parsed);
  }

  void _onDobTextChanged(String value) {
    final parsed = parseDobDdmmyyyy(value, referenceDate: _today);
    setState(() {
      _selectedDob = parsed.date;
      _computedAnb = parsed.ageNextBirthday;
      _dobError = parsed.error;
    });
    widget.onEffectiveAgeChanged(parsed.ageNextBirthday);
  }

  Future<void> _openCupertinoDobPicker() async {
    FocusScope.of(context).unfocus();
    HapticFeedback.selectionClick();

    final maxDate = _today;
    final minDate = DateTime(1920, 1, 1);

    final fallbackAge =
        (int.tryParse(_ageCtrl.text.trim()) ?? widget.initialAge).clamp(1, 90);
    var pickerInitial =
        _selectedDob ?? DateTime(maxDate.year - fallbackAge, maxDate.month, maxDate.day);
    if (pickerInitial.isAfter(maxDate)) pickerInitial = maxDate;
    if (pickerInitial.isBefore(minDate)) pickerInitial = minDate;

    var tempDate = pickerInitial;

    final confirmedDate = await showAppGlassSheet<DateTime>(
      context: context,
      builder: (ctx) {
        final theme = Theme.of(ctx);
        final isDark = theme.brightness == Brightness.dark;
        final anbColor = isDark ? AppColors.goldDark : const Color(0xFFB91C1C);
        return StatefulBuilder(
          builder: (ctx, setSheetState) {
            final previewAnb = calculateAgeNextBirthday(
              tempDate,
              referenceDate: _today,
            );
            return Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Select Date of Birth',
                            style: theme.textTheme.titleMedium?.copyWith(
                              fontWeight: FontWeight.w800,
                              color: theme.colorScheme.onSurface,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            'Age Next Birthday: $previewAnb yrs',
                            style: AppTypography.tabular(
                              theme.textTheme.labelMedium?.copyWith(
                                color: anbColor,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    AppActionButton(
                      label: 'Done',
                      minHeight: 42,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 18,
                        vertical: 8,
                      ),
                      onPressed: () => Navigator.of(ctx).pop(tempDate),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                SizedBox(
                  height: 216,
                  child: CupertinoTheme(
                    data: CupertinoThemeData(
                      brightness: theme.brightness,
                    ),
                    child: CupertinoDatePicker(
                      mode: CupertinoDatePickerMode.date,
                      initialDateTime: pickerInitial,
                      minimumDate: minDate,
                      maximumDate: maxDate,
                      onDateTimeChanged: (date) {
                        setSheetState(() => tempDate = date);
                      },
                    ),
                  ),
                ),
              ],
            );
          },
        );
      },
    );

    if (confirmedDate == null || !mounted) return;
    final formatted = formatDobDdmmyyyy(confirmedDate);
    final anb = calculateAgeNextBirthday(confirmedDate, referenceDate: _today);
    setState(() {
      _dobCtrl.text = formatted;
      _dobCtrl.selection = TextSelection.collapsed(offset: formatted.length);
      _selectedDob = confirmedDate;
      _computedAnb = anb;
      _dobError = null;
    });
    widget.onEffectiveAgeChanged(anb);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AppSlidingPill(
          labels: const ['Age', 'Date of Birth'],
          selectedIndex: _mode == AgeEntryMode.dob ? 1 : 0,
          onChanged: (idx) =>
              _onModeChanged(idx == 1 ? AgeEntryMode.dob : AgeEntryMode.age),
        ),
        const SizedBox(height: 12),
        if (_mode == AgeEntryMode.age)
          TextField(
            controller: _ageCtrl,
            keyboardType: TextInputType.number,
            inputFormatters: [
              FilteringTextInputFormatter.digitsOnly,
              LengthLimitingTextInputFormatter(2),
            ],
            decoration: InputDecoration(
              labelText: widget.ageLabel,
              helperText: widget.ageHelperText,
              border: const OutlineInputBorder(),
            ),
            onChanged: _onAgeChanged,
          )
        else ...[
          TextField(
            controller: _dobCtrl,
            keyboardType: TextInputType.number,
            inputFormatters: [DdmmyyyyInputFormatter()],
            decoration: InputDecoration(
              labelText: 'Date of Birth (DD-MM-YYYY)',
              hintText: 'DD-MM-YYYY',
              helperText: widget.ageHelperText == null
                  ? 'Type DD-MM-YYYY or tap calendar wheel'
                  : '${widget.ageHelperText} • Type DD-MM-YYYY or tap wheel',
              errorText: _dobError,
              border: const OutlineInputBorder(),
              prefixIcon: const Icon(Icons.cake_outlined),
              suffixIcon: IconButton(
                tooltip: 'Open Date Wheel Picker',
                icon: Icon(
                  Icons.calendar_month_rounded,
                  color: Theme.of(context).brightness == Brightness.dark
                      ? const Color(0xFFE2E8F0)
                      : const Color(0xFF475569),
                ),
                onPressed: _openCupertinoDobPicker,
              ),
            ),
            onChanged: _onDobTextChanged,
          ),
          if (_computedAnb != null) ...[
            const SizedBox(height: 8),
            Align(
              alignment: Alignment.centerLeft,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                decoration: BoxDecoration(
                  color: Theme.of(context).brightness == Brightness.dark
                      ? AppColors.darkChipSelectedBg
                      : AppColors.lightChipSelectedBg,
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(
                    color: AppColors.darkChipSelectedBorder,
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.verified_outlined,
                      size: 16,
                      color: Theme.of(context).brightness == Brightness.dark
                          ? const Color(0xFFFCA5A5)
                          : const Color(0xFFB91C1C),
                    ),
                    const SizedBox(width: 6),
                    Text(
                      'Age Next Birthday: $_computedAnb yrs',
                      style: AppTypography.tabular(
                        theme.textTheme.labelLarge?.copyWith(
                          fontWeight: FontWeight.w800,
                          color: Theme.of(context).brightness == Brightness.dark
                              ? const Color(0xFFFEE2E2)
                              : const Color(0xFFB91C1C),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ],
      ],
    );
  }
}
