import 'package:flutter/material.dart';

// ─── Public API ───────────────────────────────────────────────────────────────

/// Replacement for [showDatePicker] using a fully custom dialog.
///
/// Returns the selected [DateTime] (time stripped to midnight), `null` if the
/// user taps **Clear**, or `null` if the dialog is dismissed.
Future<DateTime?> showCustomDatePicker({
  required BuildContext context,
  DateTime? initialDate,
  DateTime? firstDate,
  DateTime? lastDate,
}) {
  return showDialog<DateTime>(
    context: context,
    builder: (_) => CustomWebDatePicker(
      initialDate: initialDate,
      firstDate: firstDate ?? DateTime(2000),
      lastDate: lastDate ?? DateTime(2100),
    ),
  );
}

// ─── Widget ───────────────────────────────────────────────────────────────────

class CustomWebDatePicker extends StatefulWidget {
  const CustomWebDatePicker({
    super.key,
    this.initialDate,
    required this.firstDate,
    required this.lastDate,
  });

  final DateTime? initialDate;
  final DateTime firstDate;
  final DateTime lastDate;

  @override
  State<CustomWebDatePicker> createState() => _CustomWebDatePickerState();
}

class _CustomWebDatePickerState extends State<CustomWebDatePicker> {
  late DateTime currentViewDate;
  DateTime? selectedDate;
  bool isSelectingMonthYear = false;

  late final ScrollController _yearScrollCtrl;

  static const double _kYearItemH = 38.0;

  static const _weekdays = ['Su', 'Mo', 'Tu', 'We', 'Th', 'Fr', 'Sa'];

  static const _monthShort = [
    'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
    'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
  ];

  static const _monthFull = [
    'January', 'February', 'March', 'April', 'May', 'June',
    'July', 'August', 'September', 'October', 'November', 'December',
  ];

  int get _firstYear => widget.firstDate.year;
  int get _lastYear => widget.lastDate.year;

  // ── Init / Dispose ───────────────────────────────────────────────────────────

  @override
  void initState() {
    super.initState();
    final ref = widget.initialDate ?? DateTime.now();
    selectedDate = widget.initialDate;
    currentViewDate = DateTime(ref.year, ref.month);

    final offset = ((ref.year - _firstYear) * _kYearItemH).clamp(0.0, double.infinity);
    _yearScrollCtrl = ScrollController(initialScrollOffset: offset);
  }

  @override
  void dispose() {
    _yearScrollCtrl.dispose();
    super.dispose();
  }

  // ── Helpers ──────────────────────────────────────────────────────────────────

  static int _daysInMonth(int year, int month) => DateTime(year, month + 1, 0).day;

  /// First weekday of the month — 0 = Sunday … 6 = Saturday.
  static int _startWeekday(int year, int month) => DateTime(year, month, 1).weekday % 7;

  static bool _sameDay(DateTime a, DateTime b) =>
      a.year == b.year && a.month == b.month && a.day == b.day;

  bool _isToday(int year, int month, int day) =>
      _sameDay(DateTime(year, month, day), DateTime.now());

  // ── Navigation ───────────────────────────────────────────────────────────────

  void _prevMonth() => setState(() {
        currentViewDate = DateTime(currentViewDate.year, currentViewDate.month - 1);
      });

  void _nextMonth() => setState(() {
        currentViewDate = DateTime(currentViewDate.year, currentViewDate.month + 1);
      });

  void _selectYear(int year) => setState(() {
        currentViewDate = DateTime(year, currentViewDate.month);
      });

  void _selectMonth(int month) => setState(() {
        currentViewDate = DateTime(currentViewDate.year, month);
        isSelectingMonthYear = false;
      });

  // ── Root build ───────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    return Dialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      insetPadding: const EdgeInsets.symmetric(horizontal: 36, vertical: 24),
      child: SizedBox(
        width: 320,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            _Header(
              label: '${_monthFull[currentViewDate.month - 1]} ${currentViewDate.year}',
              isSelectingMonthYear: isSelectingMonthYear,
              onToggleView: () =>
                  setState(() => isSelectingMonthYear = !isSelectingMonthYear),
              onPrevMonth: _prevMonth,
              onNextMonth: _nextMonth,
            ),
            const Divider(height: 1),
            AnimatedSwitcher(
              duration: const Duration(milliseconds: 180),
              transitionBuilder: (child, anim) =>
                  FadeTransition(opacity: anim, child: child),
              child: isSelectingMonthYear
                  ? _buildMonthYearView()
                  : _buildDayView(),
            ),
            const Divider(height: 1),
            _Actions(
              onClear: () => Navigator.of(context).pop(null),
              onToday: () {
                final t = DateTime.now();
                Navigator.of(context).pop(DateTime(t.year, t.month, t.day));
              },
            ),
          ],
        ),
      ),
    );
  }

  // ── Day View ─────────────────────────────────────────────────────────────────

  Widget _buildDayView() {
    final year = currentViewDate.year;
    final month = currentViewDate.month;
    final daysInMonth = _daysInMonth(year, month);
    final startWd = _startWeekday(year, month);
    final totalCells = ((startWd + daysInMonth) / 7).ceil() * 7;

    return Padding(
      key: const ValueKey('day'),
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          // Weekday header row
          Row(
            children: _weekdays
                .map(
                  (wd) => Expanded(
                    child: Center(
                      child: Text(
                        wd,
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: Colors.grey.shade500,
                        ),
                      ),
                    ),
                  ),
                )
                .toList(),
          ),
          const SizedBox(height: 6),
          // Day grid
          GridView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 7,
              mainAxisSpacing: 4,
              crossAxisSpacing: 4,
              childAspectRatio: 1.0,
            ),
            itemCount: totalCells,
            itemBuilder: (_, idx) {
              final dayNum = idx - startWd + 1;
              if (dayNum < 1 || dayNum > daysInMonth) return const SizedBox.shrink();

              final isSelected = selectedDate != null &&
                  selectedDate!.year == year &&
                  selectedDate!.month == month &&
                  selectedDate!.day == dayNum;

              return _DayCell(
                day: dayNum,
                isSelected: isSelected,
                isToday: _isToday(year, month, dayNum),
                onTap: () =>
                    Navigator.of(context).pop(DateTime(year, month, dayNum)),
              );
            },
          ),
        ],
      ),
    );
  }

  // ── Month / Year View ─────────────────────────────────────────────────────────

  Widget _buildMonthYearView() {
    final totalYears = _lastYear - _firstYear + 1;
    final scheme = Theme.of(context).colorScheme;

    return SizedBox(
      key: const ValueKey('monthyear'),
      height: 268,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // ── Year list ─────────────────────────────────────────────────────
          SizedBox(
            width: 82,
            child: ListView.builder(
              controller: _yearScrollCtrl,
              itemCount: totalYears,
              itemExtent: _kYearItemH,
              padding: const EdgeInsets.symmetric(vertical: 4),
              itemBuilder: (_, i) {
                final year = _firstYear + i;
                final isSelected = year == currentViewDate.year;
                return InkWell(
                  onTap: () => _selectYear(year),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 150),
                    alignment: Alignment.center,
                    margin: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                    decoration: BoxDecoration(
                      color: isSelected
                          ? scheme.primary.withValues(alpha: 0.12)
                          : Colors.transparent,
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Text(
                      '$year',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight:
                            isSelected ? FontWeight.w700 : FontWeight.w400,
                        color: isSelected ? scheme.primary : scheme.onSurface,
                      ),
                    ),
                  ),
                );
              },
            ),
          ),

          // Vertical divider
          const VerticalDivider(width: 1, thickness: 1),

          // ── Month grid (3 × 4) ────────────────────────────────────────────
          Expanded(
            child: Padding(
              padding: const EdgeInsets.all(10),
              child: GridView.builder(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: 3,
                  mainAxisSpacing: 8,
                  crossAxisSpacing: 8,
                  childAspectRatio: 1.8,
                ),
                itemCount: 12,
                itemBuilder: (_, i) {
                  final monthNum = i + 1;
                  final isViewMonth = monthNum == currentViewDate.month;
                  final isSelectedMonth = selectedDate != null &&
                      selectedDate!.year == currentViewDate.year &&
                      selectedDate!.month == monthNum;

                  Color bg = Colors.transparent;
                  Color textColor = scheme.onSurface;
                  FontWeight fw = FontWeight.w500;

                  if (isSelectedMonth) {
                    bg = const Color(0xFF37474F); // dark blue-grey
                    textColor = Colors.white;
                    fw = FontWeight.w700;
                  } else if (isViewMonth) {
                    bg = scheme.primary.withValues(alpha: 0.12);
                    textColor = scheme.primary;
                    fw = FontWeight.w700;
                  }

                  return InkWell(
                    onTap: () => _selectMonth(monthNum),
                    borderRadius: BorderRadius.circular(6),
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 120),
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: bg,
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text(
                        _monthShort[i],
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: fw,
                          color: textColor,
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ─── Header ───────────────────────────────────────────────────────────────────

class _Header extends StatelessWidget {
  const _Header({
    required this.label,
    required this.isSelectingMonthYear,
    required this.onToggleView,
    required this.onPrevMonth,
    required this.onNextMonth,
  });

  final String label;
  final bool isSelectingMonthYear;
  final VoidCallback onToggleView;
  final VoidCallback onPrevMonth;
  final VoidCallback onNextMonth;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
      child: Row(
        children: [
          // Prev month — invisible (not gone) in month/year view to keep layout stable
          AnimatedOpacity(
            opacity: isSelectingMonthYear ? 0 : 1,
            duration: const Duration(milliseconds: 150),
            child: IconButton(
              icon: const Icon(Icons.chevron_left),
              onPressed: isSelectingMonthYear ? null : onPrevMonth,
              tooltip: 'Previous month',
            ),
          ),

          // Month + Year label — tappable to toggle view
          Expanded(
            child: InkWell(
              onTap: onToggleView,
              borderRadius: BorderRadius.circular(8),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 10),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      label,
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(width: 4),
                    Icon(
                      isSelectingMonthYear
                          ? Icons.arrow_drop_up
                          : Icons.arrow_drop_down,
                      size: 22,
                    ),
                  ],
                ),
              ),
            ),
          ),

          // Next month — invisible in month/year view
          AnimatedOpacity(
            opacity: isSelectingMonthYear ? 0 : 1,
            duration: const Duration(milliseconds: 150),
            child: IconButton(
              icon: const Icon(Icons.chevron_right),
              onPressed: isSelectingMonthYear ? null : onNextMonth,
              tooltip: 'Next month',
            ),
          ),
        ],
      ),
    );
  }
}

// ─── Day Cell ─────────────────────────────────────────────────────────────────

class _DayCell extends StatelessWidget {
  const _DayCell({
    required this.day,
    required this.isSelected,
    required this.isToday,
    required this.onTap,
  });

  final int day;
  final bool isSelected;
  final bool isToday;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;

    Color? bg;
    Color textColor = scheme.onSurface;
    FontWeight fw = FontWeight.w400;

    if (isSelected) {
      bg = const Color(0xFF37474F); // dark blue-grey square
      textColor = Colors.white;
      fw = FontWeight.w700;
    } else if (isToday) {
      bg = scheme.primary.withValues(alpha: 0.12);
      textColor = scheme.primary;
      fw = FontWeight.w600;
    }

    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 100),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(6),
        ),
        child: Text(
          '$day',
          style: TextStyle(
            fontSize: 13,
            fontWeight: fw,
            color: textColor,
          ),
        ),
      ),
    );
  }
}

// ─── Actions ──────────────────────────────────────────────────────────────────

class _Actions extends StatelessWidget {
  const _Actions({required this.onClear, required this.onToday});

  final VoidCallback onClear;
  final VoidCallback onToday;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 4, 12, 4),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.end,
        children: [
          TextButton(onPressed: onClear, child: const Text('Clear')),
          TextButton(onPressed: onToday, child: const Text('Today')),
        ],
      ),
    );
  }
}
