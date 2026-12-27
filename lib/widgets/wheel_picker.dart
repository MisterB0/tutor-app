// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../l10n/app_localizations.dart';
import '../theme/app_theme.dart';
import '../util/haptics.dart';

/// Asks for a time of day with two wheels; `null` when the sheet is dismissed.
Future<TimeOfDay?> pickTime(BuildContext context, TimeOfDay initial) =>
    showModalBottomSheet<TimeOfDay>(
      context: context,
      isScrollControlled: true,
      builder: (context) => _TimeWheels(initial),
    );

class _TimeWheels extends StatefulWidget {
  const _TimeWheels(this.initial);

  final TimeOfDay initial;

  @override
  State<_TimeWheels> createState() => _TimeWheelsState();
}

class _TimeWheelsState extends State<_TimeWheels> {
  late int _hour = widget.initial.hour;
  late int _minute = widget.initial.minute;
  late final _hours = FixedExtentScrollController(initialItem: _hour);
  late final _minutes = FixedExtentScrollController(initialItem: _minute);

  static const double _row = 64;

  @override
  void dispose() {
    _hours.dispose();
    _minutes.dispose();
    super.dispose();
  }

  Widget _wheel(
    FixedExtentScrollController controller,
    int count,
    int selected,
    ValueChanged<int> onChanged,
  ) {
    final scheme = context.scheme;
    return SizedBox(
      width: 108,
      height: _row * 3,
      child: Stack(
        alignment: Alignment.center,
        children: [
          Container(
            height: _row + 8,
            decoration: BoxDecoration(
              color: scheme.primary,
              borderRadius: BorderRadius.circular(28),
            ),
          ),
          ListWheelScrollView.useDelegate(
            controller: controller,
            itemExtent: _row,
            diameterRatio: 2.4,
            physics: const FixedExtentScrollPhysics(),
            onSelectedItemChanged: (value) {
              Haptics.select();
              onChanged(value);
            },
            childDelegate: ListWheelChildLoopingListDelegate(
              children: [
                for (var value = 0; value < count; value++)
                  Center(
                    child: Text(
                      '$value'.padLeft(2, '0'),
                      style: TextStyle(
                        fontSize: value == selected ? 40 : 24,
                        fontWeight: FontWeight.w800,
                        color: value == selected
                            ? scheme.onPrimary
                            : scheme.onSurfaceVariant,
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) => SafeArea(
    child: SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            context.l10n.t('Reminder time'),
            style: Theme.of(context).textTheme.titleLarge,
          ),
          const SizedBox(height: 12),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              // A looping wheel counts on past its ends.
              _wheel(
                _hours,
                24,
                _hour,
                (value) => setState(() => _hour = value % 24),
              ),
              const Padding(
                padding: EdgeInsets.symmetric(horizontal: 8),
                child: Text(
                  ':',
                  style: TextStyle(fontSize: 36, fontWeight: FontWeight.w800),
                ),
              ),
              _wheel(
                _minutes,
                60,
                _minute,
                (value) => setState(() => _minute = value % 60),
              ),
            ],
          ),
          const SizedBox(height: 16),
          FilledButton(
            style: FilledButton.styleFrom(
              minimumSize: const Size.fromHeight(56),
            ),
            onPressed: () =>
                Navigator.pop(context, TimeOfDay(hour: _hour, minute: _minute)),
            child: Text(context.l10n.t('Done')),
          ),
        ],
      ),
    ),
  );
}
