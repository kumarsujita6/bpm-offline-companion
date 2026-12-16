import 'package:cupertino_ui/cupertino_ui.dart'
    show CupertinoDatePicker, CupertinoDatePickerMode;
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../utils/age_dob_utils.dart';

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

    final confirmedDate = await showModalBottomSheet<DateTime>(
      context: context,
      showDragHandle: true,
      builder: (ctx) {
        final theme = Theme.of(ctx);
        final cs = theme.colorScheme;
        return StatefulBuilder(
          builder: (ctx, setSheetState) {
            final previewAnb = calculateAgeNextBirthday(
              tempDate,
              referenceDate: _today,
            );
            return SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                child: Column(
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
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                'Age Next Birthday: $previewAnb yrs',
                                style: theme.textTheme.labelMedium?.copyWith(
                                  color: cs.primary,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ],
                          ),
                        ),
                        FilledButton(
                          onPressed: () => Navigator.of(ctx).pop(tempDate),
                          child: const Text('Done'),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    SizedBox(
                      height: 216,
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
                  ],
                ),
              ),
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
    final cs = theme.colorScheme;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SegmentedButton<AgeEntryMode>(
          showSelectedIcon: false,
          segments: const [
            ButtonSegment(
              value: AgeEntryMode.age,
              icon: Icon(Icons.person_outline, size: 18),
              label: Text('Age'),
            ),
            ButtonSegment(
              value: AgeEntryMode.dob,
              icon: Icon(Icons.cake_outlined, size: 18),
              label: Text('Date of Birth'),
            ),
          ],
          selected: {_mode},
          onSelectionChanged: (v) => _onModeChanged(v.first),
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
                icon: const Icon(Icons.calendar_month_rounded),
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
                  color: cs.primaryContainer.withValues(alpha: 0.65),
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: cs.primary.withValues(alpha: 0.35)),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.verified_outlined, size: 16, color: cs.primary),
                    const SizedBox(width: 6),
                    Text(
                      'Age Next Birthday: $_computedAnb yrs',
                      style: theme.textTheme.labelLarge?.copyWith(
                        fontWeight: FontWeight.w800,
                        color: cs.primary,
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
