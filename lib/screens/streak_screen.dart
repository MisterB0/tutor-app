// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../data/local_learning_store.dart';
import '../l10n/app_localizations.dart';
import '../theme/app_theme.dart';
import '../util/streak_stats.dart';
import '../widgets/expressive_progress.dart';
import '../widgets/figma_asset.dart';

/// Full-screen streak overview: current streak, calendar and a personal goal.
///
/// Loads the stored learning days, then hands them to [StreakView].
class StreakScreen extends StatefulWidget {
  const StreakScreen({
    required this.store,
    required this.streakCount,
    required this.onClose,
    super.key,
  });

  final LocalLearningStore store;

  /// Already-known streak, shown while the calendar data loads.
  final int streakCount;

  final VoidCallback onClose;

  @override
  State<StreakScreen> createState() => _StreakScreenState();
}

class _StreakScreenState extends State<StreakScreen> {
  static const goalOptions = [7, 14, 30, 100];

  StreakStats _stats = StreakStats.empty;
  int _goal = 7;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final days = await widget.store.learningDayKeys();
      final savedGoal = int.tryParse(
        await widget.store.getSetting('streak_goal') ?? '',
      );
      if (!mounted) return;
      setState(() {
        _stats = computeStreakStats(days, DateTime.now());
        _goal = goalOptions.contains(savedGoal) ? savedGoal! : 7;
        _loading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _stats = computeStreakStats(const [], DateTime.now());
        _loading = false;
      });
    }
  }

  Future<void> _selectGoal(int goal) async {
    if (goal == _goal) return;
    setState(() => _goal = goal);
    try {
      await widget.store.setSetting('streak_goal', '$goal');
    } catch (_) {
      // The choice still applies for this visit.
    }
  }

  @override
  Widget build(BuildContext context) {
    return StreakView(
      stats: _stats,
      goal: _goal,
      loading: _loading,
      streakFallback: widget.streakCount,
      onClose: widget.onClose,
      onGoalChanged: _selectGoal,
    );
  }
}

/// Presentational streak page. Kept separate from storage so every theme can be
/// rendered and tested without a database.
class StreakView extends StatefulWidget {
  const StreakView({
    required this.stats,
    required this.goal,
    required this.onClose,
    required this.onGoalChanged,
    this.loading = false,
    this.streakFallback = 0,
    this.initialMonth,
    this.now,
    super.key,
  });

  final StreakStats stats;
  final int goal;
  final VoidCallback onClose;
  final ValueChanged<int> onGoalChanged;
  final bool loading;

  /// Shown instead of [stats].current while [loading] is true.
  final int streakFallback;

  /// First month shown; defaults to the current one.
  final DateTime? initialMonth;

  /// Overrides "today" so tests do not depend on the machine's clock.
  final DateTime? now;

  @override
  State<StreakView> createState() => _StreakViewState();
}

class _StreakViewState extends State<StreakView> {
  static const _goalOptions = [7, 14, 30, 100];
  static const _monthNames = [
    'January',
    'February',
    'March',
    'April',
    'May',
    'June',
    'July',
    'August',
    'September',
    'October',
    'November',
    'December',
  ];
  static const _weekdays = ['Su', 'Mo', 'Tu', 'We', 'Th', 'Fr', 'Sa'];

  late DateTime _month = widget.initialMonth ?? widget.now ?? DateTime.now();

  DateTime get _now => widget.now ?? DateTime.now();

  int get _current =>
      widget.loading ? widget.streakFallback : widget.stats.current;

  double get _goalProgress => widget.goal <= 0
      ? 0
      : (_current / widget.goal).clamp(0.0, 1.0).toDouble();

  bool get _canGoForward {
    final now = _now;
    return _month.year < now.year ||
        (_month.year == now.year && _month.month < now.month);
  }

  bool get _isCurrentMonth {
    final now = _now;
    return _month.year == now.year && _month.month == now.month;
  }

  /// Days studied in the month the calendar is showing, not always "now".
  int get _daysInShownMonth => widget.stats.activeDays
      .where((day) => day.year == _month.year && day.month == _month.month)
      .length;

  String get _monthStatLabel => _isCurrentMonth
      ? context.l10n.t('This month')
      : context.l10n.t(_monthNames[_month.month - 1]);

  void _shiftMonth(int delta) {
    final next = DateTime(_month.year, _month.month + delta);
    if (delta > 0 && !_canGoForward) return;
    setState(() => _month = next);
  }

  @override
  Widget build(BuildContext context) {
    final scheme = context.scheme;
    // The streak page is an overlay, not a route, so it handles the system back
    // gesture itself instead of leaving the app.
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, result) {
        if (!didPop) widget.onClose();
      },
      child: ColoredBox(
        color: scheme.surface,
        child: Stack(
          fit: StackFit.expand,
          children: [
            SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(20, 56, 20, 32),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _buildHero(context),
                  const SizedBox(height: 12),
                  _buildMessage(context),
                  const SizedBox(height: 18),
                  _buildCalendar(context),
                  const SizedBox(height: 12),
                  _buildStats(context),
                  const SizedBox(height: 12),
                  _buildGoal(context),
                ],
              ),
            ),
            Positioned(
              left: 17,
              top: 8,
              width: 368,
              height: 38,
              child: _StreakHeader(onClose: widget.onClose),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildHero(BuildContext context) {
    final scheme = context.scheme;
    final onPrimary = scheme.onPrimary;
    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: scheme.primary,
        borderRadius: BorderRadius.circular(36),
      ),
      child: Stack(
        children: [
          Positioned(
            right: -34,
            top: -46,
            child: _bubble(132, onPrimary.withValues(alpha: 0.09)),
          ),
          Positioned(
            left: -30,
            bottom: -54,
            child: _bubble(120, onPrimary.withValues(alpha: 0.07)),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(22, 20, 18, 22),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        context.l10n.t('CURRENT STREAK'),
                        style: TextStyle(
                          color: onPrimary.withValues(alpha: 0.8),
                          fontSize: 11,
                          letterSpacing: 1.4,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 6),
                      TweenAnimationBuilder<double>(
                        tween: Tween<double>(
                          begin: 0,
                          end: _current.toDouble(),
                        ),
                        duration: const Duration(milliseconds: 750),
                        curve: Curves.easeOutCubic,
                        builder: (context, value, _) => Text(
                          '${value.round()}',
                          style: TextStyle(
                            color: onPrimary,
                            fontSize: 62,
                            height: 0.95,
                            letterSpacing: -1.5,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        _current == 0
                            ? context.l10n.t('Start your streak!')
                            : context.l10n.t(
                                _current == 1 ? 'day streak!' : 'days streak!',
                              ),
                        style: TextStyle(
                          color: onPrimary,
                          fontSize: 17,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                ProgressRing(
                  value: _goalProgress,
                  size: 104,
                  strokeWidth: 8,
                  color: onPrimary,
                  trackColor: onPrimary.withValues(alpha: 0.22),
                  child: Container(
                    width: 78,
                    height: 78,
                    decoration: BoxDecoration(
                      color: onPrimary.withValues(alpha: 0.16),
                      shape: BoxShape.circle,
                    ),
                    child: Center(
                      child: FigmaAsset(
                        'assets/icons/fire_fill.svg',
                        width: 46,
                        height: 46,
                        color: onPrimary,
                      ),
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

  Widget _bubble(double size, Color color) => Container(
    width: size,
    height: size,
    decoration: BoxDecoration(color: color, shape: BoxShape.circle),
  );

  Widget _buildMessage(BuildContext context) {
    final scheme = context.scheme;
    final x = context.x;
    final String message;
    if (widget.loading) {
      message = context.l10n.t('Checking your learning days…');
    } else if (_current == 0) {
      message = context.l10n.t(
        'No streak yet. Ask Tutor one question today to light the flame.',
      );
    } else if (widget.stats.todayActive) {
      final remaining = widget.goal - _current;
      message = remaining > 0
          ? context.l10n.t('You studied today. {days} to reach your goal.', {
              'days': context.l10n.count(
                '{count} day',
                '{count} days',
                remaining,
              ),
            })
          : context.l10n.t(
              'You studied today and reached your goal. Keep the flame alive!',
            );
    } else {
      message = context.l10n.t(
        'Study today to keep your {count}-day streak alive. One question is enough.',
        {'count': _current},
      );
    }
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: x.tile,
        borderRadius: BorderRadius.circular(28),
      ),
      child: Row(
        children: [
          Container(
            width: 42,
            height: 42,
            decoration: BoxDecoration(
              color: scheme.primary.withValues(alpha: 0.14),
              shape: BoxShape.circle,
            ),
            child: Icon(
              _current > 0 && widget.stats.todayActive
                  ? Icons.bolt_rounded
                  : Icons.local_fire_department_rounded,
              size: 24,
              color: scheme.primary,
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Text(
              message,
              style: TextStyle(
                color: x.ink,
                fontSize: 14.5,
                height: 1.3,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCalendar(BuildContext context) {
    final scheme = context.scheme;
    final x = context.x;
    final cells = monthGrid(_month);
    final rows = <Widget>[];
    for (var index = 0; index < cells.length; index += 7) {
      rows.add(
        Row(
          children: [
            for (var column = 0; column < 7; column++)
              Expanded(child: _dayCell(context, cells[index + column])),
          ],
        ),
      );
    }
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 14, 14, 16),
      decoration: BoxDecoration(
        color: x.tile,
        borderRadius: BorderRadius.circular(28),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              _MonthButton(
                icon: Icons.chevron_left_rounded,
                tooltip: context.l10n.t('Previous month'),
                onTap: () => _shiftMonth(-1),
              ),
              Expanded(
                child: AnimatedSwitcher(
                  duration: const Duration(milliseconds: 220),
                  child: Text(
                    '${context.l10n.t(_monthNames[_month.month - 1])} ${_month.year}',
                    key: ValueKey('${_month.year}-${_month.month}'),
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: scheme.onSurface,
                      fontSize: 16,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
              ),
              _MonthButton(
                icon: Icons.chevron_right_rounded,
                tooltip: context.l10n.t('Next month'),
                onTap: _canGoForward ? () => _shiftMonth(1) : null,
              ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              for (final label in _weekdays)
                Expanded(
                  child: Center(
                    child: Text(
                      context.l10n.t(label),
                      style: TextStyle(
                        color: scheme.onSurfaceVariant,
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 4),
          ...rows,
        ],
      ),
    );
  }

  Widget _dayCell(BuildContext context, DateTime? day) {
    if (day == null) return const SizedBox(height: 38);
    final scheme = context.scheme;
    final now = _now;
    final today = DateTime.utc(now.year, now.month, now.day);
    final isToday =
        day.year == today.year &&
        day.month == today.month &&
        day.day == today.day;
    final active = widget.stats.activeDays.contains(day);
    final isFuture = day.isAfter(today);

    final Color textColor;
    Color? fill;
    BoxBorder? border;
    if (active) {
      fill = scheme.primary;
      textColor = scheme.onPrimary;
    } else if (isToday) {
      textColor = scheme.primary;
      border = Border.all(color: scheme.primary, width: 1.6);
    } else if (isFuture) {
      textColor = scheme.onSurfaceVariant.withValues(alpha: 0.38);
    } else {
      textColor = scheme.onSurface;
    }

    return SizedBox(
      height: 38,
      child: Center(
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 220),
          width: 34,
          height: 34,
          decoration: BoxDecoration(
            color: fill,
            shape: BoxShape.circle,
            border: border,
          ),
          child: Center(
            child: Text(
              '${day.day}',
              style: TextStyle(
                color: textColor,
                fontSize: 13,
                fontWeight: active || isToday
                    ? FontWeight.w800
                    : FontWeight.w600,
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildStats(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: _StatBlock(
            value: widget.stats.longest,
            label: context.l10n.t('Best streak'),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: _StatBlock(value: _daysInShownMonth, label: _monthStatLabel),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: _StatBlock(
            value: widget.stats.totalDays,
            label: context.l10n.t('Total days'),
          ),
        ),
      ],
    );
  }

  Widget _buildGoal(BuildContext context) {
    final scheme = context.scheme;
    final x = context.x;
    return Container(
      padding: const EdgeInsets.fromLTRB(18, 18, 18, 20),
      decoration: BoxDecoration(
        color: x.tileAlt,
        borderRadius: BorderRadius.circular(28),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  context.l10n.t('Streak goal'),
                  style: TextStyle(
                    color: x.ink,
                    fontSize: 18,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              Text(
                context.l10n.t('{current} / {goal} days', {
                  'current': _current,
                  'goal': widget.goal,
                }),
                style: TextStyle(
                  color: x.ink.withValues(alpha: 0.75),
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          WavyProgressIndicator(
            value: _goalProgress,
            color: scheme.primary,
            trackColor: scheme.primary.withValues(alpha: 0.18),
            height: 16,
            strokeWidth: 7,
          ),
          const SizedBox(height: 16),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final goal in _goalOptions) _goalChip(context, goal),
            ],
          ),
        ],
      ),
    );
  }

  Widget _goalChip(BuildContext context, int goal) {
    final scheme = context.scheme;
    final x = context.x;
    final selected = goal == widget.goal;
    return Semantics(
      button: true,
      selected: selected,
      label: context.l10n.t('{count} day goal', {'count': goal}),
      child: GestureDetector(
        key: ValueKey('streak-goal-$goal'),
        behavior: HitTestBehavior.opaque,
        onTap: () => widget.onGoalChanged(goal),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 240),
          curve: Curves.easeOutBack,
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 9),
          decoration: BoxDecoration(
            color: selected ? scheme.primary : x.tile,
            borderRadius: BorderRadius.circular(24),
            border: Border.all(
              color: selected
                  ? scheme.primary
                  : scheme.outlineVariant.withValues(alpha: 0.8),
            ),
          ),
          child: Text(
            '$goal',
            style: TextStyle(
              color: selected ? scheme.onPrimary : x.ink,
              fontSize: 14,
              fontWeight: FontWeight.w800,
            ),
          ),
        ),
      ),
    );
  }
}

class _StreakHeader extends StatelessWidget {
  const _StreakHeader({required this.onClose});

  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    final scheme = context.scheme;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: scheme.secondary,
        borderRadius: const BorderRadius.all(Radius.circular(45)),
      ),
      child: Stack(
        children: [
          Center(
            child: Text(
              context.l10n.t('Streak'),
              style: TextStyle(
                color: scheme.onSecondary,
                fontSize: 20,
                height: 1.2,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
          Positioned(
            left: 8,
            top: 0,
            bottom: 0,
            width: 40,
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: onClose,
              child: Semantics(
                button: true,
                label: context.l10n.t('Close streak page'),
                child: Center(
                  child: Icon(
                    Icons.close_rounded,
                    size: 22,
                    color: scheme.onSecondary,
                  ),
                ),
              ),
            ),
          ),
          Positioned(
            right: 8,
            top: 2,
            bottom: 2,
            width: 34,
            child: Center(
              child: Container(
                width: 32,
                height: 32,
                decoration: BoxDecoration(
                  color: scheme.primary,
                  shape: BoxShape.circle,
                ),
                child: Center(
                  child: FigmaAsset(
                    'assets/icons/fire_fill.svg',
                    width: 18,
                    height: 18,
                    color: scheme.onPrimary,
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _MonthButton extends StatelessWidget {
  const _MonthButton({
    required this.icon,
    required this.tooltip,
    required this.onTap,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = context.scheme;
    final x = context.x;
    final enabled = onTap != null;
    return Semantics(
      button: true,
      enabled: enabled,
      label: tooltip,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Container(
          width: 36,
          height: 36,
          decoration: BoxDecoration(
            color: enabled
                ? x.tileAlt.withValues(alpha: 0.7)
                : x.tileAlt.withValues(alpha: 0.28),
            shape: BoxShape.circle,
          ),
          child: Icon(
            icon,
            size: 22,
            color: enabled
                ? scheme.primary
                : scheme.onSurfaceVariant.withValues(alpha: 0.35),
          ),
        ),
      ),
    );
  }
}

class _StatBlock extends StatelessWidget {
  const _StatBlock({required this.value, required this.label});

  final int value;
  final String label;

  @override
  Widget build(BuildContext context) {
    final scheme = context.scheme;
    final x = context.x;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
      decoration: BoxDecoration(
        color: x.tile,
        borderRadius: BorderRadius.circular(22),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          TweenAnimationBuilder<double>(
            tween: Tween<double>(begin: 0, end: value.toDouble()),
            duration: const Duration(milliseconds: 700),
            curve: Curves.easeOutCubic,
            builder: (context, number, _) => Text(
              '${number.round()}',
              style: TextStyle(
                color: scheme.primary,
                fontSize: 24,
                height: 1,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
          const SizedBox(height: 5),
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: scheme.onSurfaceVariant,
              fontSize: 11,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }
}
