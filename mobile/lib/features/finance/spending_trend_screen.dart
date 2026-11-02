import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';

import '../../core/semantic_colors.dart';
import 'category.dart';
import 'finance_repository.dart';
import 'models.dart';
import 'transaction_tile.dart';

class SpendingTrendScreen extends StatefulWidget {
  const SpendingTrendScreen({super.key});

  @override
  State<SpendingTrendScreen> createState() => _SpendingTrendScreenState();
}

class _SpendingTrendScreenState extends State<SpendingTrendScreen> {
  final _repository = FinanceRepository();
  late DateTime _selectedMonth = DateTime(
    DateTime.now().year,
    DateTime.now().month,
  );
  DateTime? _earliestMonth;

  @override
  void initState() {
    super.initState();
    _repository.earliestTransactionMonth().then((month) {
      if (mounted) setState(() => _earliestMonth = month);
    });
  }

  bool get _isCurrentMonth {
    final now = DateTime.now();
    return _selectedMonth.year == now.year && _selectedMonth.month == now.month;
  }

  bool get _canGoPrev {
    final earliest = _earliestMonth;
    if (earliest == null) return false;
    return _selectedMonth.isAfter(DateTime(earliest.year, earliest.month));
  }

  bool get _canGoNext => !_isCurrentMonth;

  void _goToPrevMonth() {
    setState(
      () => _selectedMonth = DateTime(
        _selectedMonth.year,
        _selectedMonth.month - 1,
      ),
    );
  }

  void _goToNextMonth() {
    setState(
      () => _selectedMonth = DateTime(
        _selectedMonth.year,
        _selectedMonth.month + 1,
      ),
    );
  }

  int get _daysInSelectedMonth {
    if (_isCurrentMonth) return DateTime.now().day;
    final nextMonth = DateTime(_selectedMonth.year, _selectedMonth.month + 1);
    return nextMonth.subtract(const Duration(days: 1)).day;
  }

  @override
  Widget build(BuildContext context) {
    final repository = _repository;
    final scheme = Theme.of(context).colorScheme;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Spending Trend'),
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(44),
          child: Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: _MonthNavBar(
              label:
                  '${SpendingTrendChart._months[_selectedMonth.month - 1]} ${_selectedMonth.year}',
              canGoPrev: _canGoPrev,
              canGoNext: _canGoNext,
              onPrevMonth: _goToPrevMonth,
              onNextMonth: _goToNextMonth,
              scheme: scheme,
            ),
          ),
        ),
      ),
      body: StreamBuilder<List<TransactionModel>>(
        stream: repository.transactionsForMonth(
          _selectedMonth.year,
          _selectedMonth.month,
        ),
        builder: (context, snap) {
          final transactions = snap.data ?? const <TransactionModel>[];
          final dailySpend = List<double>.filled(_daysInSelectedMonth, 0);
          final categoryTotals = <ExpenseCategory, double>{};
          for (final t in transactions) {
            if (t.transactionType != TransactionType.expense ||
                t.pendingConversion) {
              continue;
            }
            dailySpend[t.transactionDate.day - 1] += t.netAmount;
            final category = ExpenseCategory.fromId(t.categoryID);
            categoryTotals[category] =
                (categoryTotals[category] ?? 0) + t.netAmount;
          }
          var topDay = 0;
          var topDaySpend = 0.0;
          for (var i = 0; i < dailySpend.length; i++) {
            if (dailySpend[i] > topDaySpend) {
              topDaySpend = dailySpend[i];
              topDay = i + 1;
            }
          }
          final sortedCategories = categoryTotals.entries.toList()
            ..sort((a, b) => b.value.compareTo(a.value));
          final totalCategorySpend = categoryTotals.values.fold<double>(
            0,
            (sum, v) => sum + v,
          );

          return ListView(
            padding: const EdgeInsets.all(20),
            children: [
              SpendingTrendChart(
                dailySpend: dailySpend,
                scheme: scheme,
                height: 420,
                monthDate: _selectedMonth,
                isLive: _isCurrentMonth,
                onDayTap: (day) =>
                    _showDayTransactions(context, scheme, transactions, day),
              ),
              if (topDaySpend > 0) ...[
                const SizedBox(height: 20),
                _InsightTile(
                  icon: Icons.local_fire_department_rounded,
                  label: 'Top spending day',
                  value:
                      '${SpendingTrendChart._months[_selectedMonth.month - 1]} '
                      '$topDay · RM ${topDaySpend.toStringAsFixed(2)}',
                  scheme: scheme,
                ),
              ],
              if (sortedCategories.isNotEmpty) ...[
                const SizedBox(height: 20),
                _CategoryInsights(
                  sortedCategories: sortedCategories,
                  totalSpend: totalCategorySpend,
                  scheme: scheme,
                  isCurrentMonth: _isCurrentMonth,
                ),
              ],
            ],
          );
        },
      ),
    );
  }

  void _showDayTransactions(
    BuildContext context,
    ColorScheme scheme,
    List<TransactionModel> transactions,
    int day,
  ) {
    final dayTransactions =
        transactions
            .where(
              (t) =>
                  t.transactionType == TransactionType.expense &&
                  !t.pendingConversion &&
                  t.transactionDate.year == _selectedMonth.year &&
                  t.transactionDate.month == _selectedMonth.month &&
                  t.transactionDate.day == day,
            )
            .toList()
          ..sort((a, b) => b.transactionDate.compareTo(a.transactionDate));
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: scheme.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (context) => _DayTransactionsSheet(
        day: day,
        monthDate: _selectedMonth,
        transactions: dayTransactions,
        scheme: scheme,
      ),
    );
  }
}

class _MonthNavBar extends StatelessWidget {
  final String label;
  final bool canGoPrev;
  final bool canGoNext;
  final VoidCallback onPrevMonth;
  final VoidCallback onNextMonth;
  final ColorScheme scheme;
  const _MonthNavBar({
    required this.label,
    required this.canGoPrev,
    required this.canGoNext,
    required this.onPrevMonth,
    required this.onNextMonth,
    required this.scheme,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        IconButton(
          onPressed: canGoPrev ? onPrevMonth : null,
          icon: const Icon(Icons.chevron_left_rounded),
        ),
        Text(
          label,
          style: TextStyle(
            fontWeight: FontWeight.w700,
            color: scheme.onSurface,
          ),
        ),
        IconButton(
          onPressed: canGoNext ? onNextMonth : null,
          icon: const Icon(Icons.chevron_right_rounded),
        ),
      ],
    );
  }
}

class _InsightTile extends StatelessWidget {
  final IconData icon;
  final String label;
  final String value;
  final ColorScheme scheme;
  const _InsightTile({
    required this.icon,
    required this.label,
    required this.value,
    required this.scheme,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        children: [
          Icon(icon, color: scheme.onSurfaceVariant, size: 20),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label.toUpperCase(),
                  style: TextStyle(
                    color: scheme.onSurfaceVariant,
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.4,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  value,
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _CategoryInsights extends StatelessWidget {
  final List<MapEntry<ExpenseCategory, double>> sortedCategories;
  final double totalSpend;
  final ColorScheme scheme;
  final bool isCurrentMonth;
  const _CategoryInsights({
    required this.sortedCategories,
    required this.totalSpend,
    required this.scheme,
    required this.isCurrentMonth,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            isCurrentMonth
                ? 'TOP CATEGORIES THIS MONTH'
                : 'TOP CATEGORIES THAT MONTH',
            style: TextStyle(
              color: scheme.onSurfaceVariant,
              fontSize: 11,
              fontWeight: FontWeight.w700,
              letterSpacing: 0.4,
            ),
          ),
          const SizedBox(height: 12),
          for (final entry in sortedCategories.take(5))
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Row(
                children: [
                  Icon(entry.key.icon, color: entry.key.color, size: 18),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      entry.key.label,
                      style: const TextStyle(fontWeight: FontWeight.w600),
                    ),
                  ),
                  Text(
                    'RM ${entry.value.toStringAsFixed(2)}',
                    style: TextStyle(
                      color: scheme.onSurfaceVariant,
                      fontWeight: FontWeight.w600,
                      fontSize: 13,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Text(
                    '${totalSpend <= 0 ? 0 : (entry.value / totalSpend * 100).round()}%',
                    style: const TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: 13,
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

class _DayTransactionsSheet extends StatelessWidget {
  final int day;
  final DateTime monthDate;
  final List<TransactionModel> transactions;
  final ColorScheme scheme;
  const _DayTransactionsSheet({
    required this.day,
    required this.monthDate,
    required this.transactions,
    required this.scheme,
  });

  @override
  Widget build(BuildContext context) {
    final total = transactions.fold<double>(0, (sum, t) => sum + t.netAmount);
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
              child: Container(
                width: 36,
                height: 4,
                margin: const EdgeInsets.only(bottom: 16),
                decoration: BoxDecoration(
                  color: scheme.outlineVariant,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            Row(
              children: [
                Text(
                  '${SpendingTrendChart._months[monthDate.month - 1]} $day',
                  style: Theme.of(
                    context,
                  ).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800),
                ),
                const Spacer(),
                if (transactions.isNotEmpty)
                  Text(
                    'RM ${total.toStringAsFixed(2)}',
                    style: const TextStyle(
                      color: expenseColor,
                      fontWeight: FontWeight.w700,
                      fontSize: 16,
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 12),
            if (transactions.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 24),
                child: Text(
                  'No transactions on this day',
                  style: TextStyle(color: scheme.onSurfaceVariant),
                ),
              )
            else
              ConstrainedBox(
                constraints: BoxConstraints(
                  maxHeight: MediaQuery.of(context).size.height * 0.5,
                ),
                child: ListView.separated(
                  shrinkWrap: true,
                  itemCount: transactions.length,
                  separatorBuilder: (_, _) =>
                      Divider(color: scheme.outlineVariant, height: 1),
                  itemBuilder: (context, i) => TransactionTile(
                    transaction: transactions[i],
                    scheme: scheme,
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class SpendingTrendChart extends StatelessWidget {
  final List<double> dailySpend;
  final ColorScheme scheme;
  final double height;
  final ValueChanged<int>? onDayTap;
  final DateTime? monthDate;
  final bool isLive;
  const SpendingTrendChart({
    super.key,
    required this.dailySpend,
    required this.scheme,
    this.height = 234,
    this.onDayTap,
    this.monthDate,
    this.isLive = true,
  });

  static const _panelColor = Color(0xFF060A14);
  static const _gridColor = Color(0x1FFFFFFF);
  static const _labelColor = Color(0xFFB7C0D8);
  static const _months = [
    'Jan',
    'Feb',
    'Mar',
    'Apr',
    'May',
    'Jun',
    'Jul',
    'Aug',
    'Sep',
    'Oct',
    'Nov',
    'Dec',
  ];

  @override
  Widget build(BuildContext context) {
    final spots = [
      for (var i = 0; i < dailySpend.length; i++)
        FlSpot((i + 1).toDouble(), dailySpend[i]),
    ];
    final maxSpend = dailySpend.fold<double>(0, (m, v) => v > m ? v : m);
    final maxY = maxSpend <= 0 ? 10.0 : maxSpend * 1.2;
    final totalSpend = dailySpend.fold<double>(0, (a, b) => a + b);
    final lastDay = dailySpend.length;
    final labelInterval = lastDay <= 7 ? 1.0 : (lastDay / 5).ceilToDouble();
    final glow = Color.lerp(scheme.primary, Colors.white, 0.35)!;

    final chartMonth = monthDate ?? DateTime.now();
    var weekdayTotal = 0.0,
        weekdayCount = 0,
        weekendTotal = 0.0,
        weekendCount = 0;
    final weekendDays = <int>[];
    for (var day = 1; day <= lastDay; day++) {
      final isWeekend =
          DateTime(chartMonth.year, chartMonth.month, day).weekday >=
          DateTime.saturday;
      if (isWeekend) {
        weekendTotal += dailySpend[day - 1];
        weekendCount++;
        weekendDays.add(day);
      } else {
        weekdayTotal += dailySpend[day - 1];
        weekdayCount++;
      }
    }
    final weekdayAvg = weekdayCount == 0 ? 0.0 : weekdayTotal / weekdayCount;
    final weekendAvg = weekendCount == 0 ? 0.0 : weekendTotal / weekendCount;

    return Container(
      height: height,
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 8),
      decoration: BoxDecoration(
        color: _panelColor,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: scheme.primary.withValues(alpha: 0.25),
            blurRadius: 24,
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              if (isLive) ...[
                _PulseDot(color: glow),
                const SizedBox(width: 6),
                const Text(
                  'LIVE',
                  style: TextStyle(
                    fontFamily: 'monospace',
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: Colors.white,
                    letterSpacing: 1.5,
                  ),
                ),
              ] else
                Text(
                  '${_months[chartMonth.month - 1]} ${chartMonth.year}',
                  style: const TextStyle(
                    fontFamily: 'monospace',
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: Colors.white,
                    letterSpacing: 1.5,
                  ),
                ),
              const Spacer(),
              Text(
                'TOTAL RM ${totalSpend.toStringAsFixed(2)}',
                style: TextStyle(
                  fontFamily: 'monospace',
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  color: glow,
                  letterSpacing: 0.5,
                ),
              ),
            ],
          ),
          const SizedBox(height: 3),
          Text(
            'WEEKDAY AVG RM ${weekdayAvg.toStringAsFixed(2)}   '
            'WEEKEND AVG RM ${weekendAvg.toStringAsFixed(2)}',
            style: const TextStyle(
              fontFamily: 'monospace',
              fontSize: 9,
              color: _labelColor,
              letterSpacing: 0.3,
            ),
          ),
          const SizedBox(height: 8),
          Expanded(
            child: Stack(
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(6),
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      border: Border.all(color: _gridColor),
                    ),
                    child: LineChart(
                      LineChartData(
                        minX: 0.5,
                        maxX: lastDay + 0.5,
                        minY: 0,
                        maxY: maxY,
                        gridData: FlGridData(
                          horizontalInterval: maxY / 4,
                          drawVerticalLine: false,
                          getDrawingHorizontalLine: (_) => const FlLine(
                            color: _gridColor,
                            strokeWidth: 0.6,
                            dashArray: [4, 4],
                          ),
                        ),
                        titlesData: FlTitlesData(
                          topTitles: const AxisTitles(),
                          rightTitles: const AxisTitles(),
                          leftTitles: const AxisTitles(),
                          bottomTitles: AxisTitles(
                            sideTitles: SideTitles(
                              showTitles: true,
                              interval: labelInterval,
                              reservedSize: 30,
                              getTitlesWidget: (value, meta) {
                                final day = value.round();
                                if (day < 1 ||
                                    day > lastDay ||
                                    day % labelInterval != 0) {
                                  return const SizedBox.shrink();
                                }
                                return Padding(
                                  padding: const EdgeInsets.only(top: 4),
                                  child: Text(
                                    '$day',
                                    style: const TextStyle(
                                      fontSize: 10,
                                      color: _labelColor,
                                      fontFamily: 'monospace',
                                      letterSpacing: 0.5,
                                    ),
                                  ),
                                );
                              },
                            ),
                          ),
                        ),
                        borderData: FlBorderData(show: false),
                        rangeAnnotations: RangeAnnotations(
                          verticalRangeAnnotations: [
                            for (final day in weekendDays)
                              VerticalRangeAnnotation(
                                x1: day - 0.5,
                                x2: day + 0.5,
                                color: glow.withValues(alpha: 0.07),
                              ),
                          ],
                        ),
                        lineTouchData: LineTouchData(
                          touchTooltipData: LineTouchTooltipData(
                            getTooltipColor: (_) => Colors.black87,
                            fitInsideHorizontally: true,
                            fitInsideVertically: true,
                            getTooltipItems: (touchedSpots) =>
                                touchedSpots.map((s) {
                                  final date = DateTime(
                                    chartMonth.year,
                                    chartMonth.month,
                                    s.x.round(),
                                  );
                                  return LineTooltipItem(
                                    '${_months[date.month - 1]} ${date.day} · '
                                    'RM ${s.y.toStringAsFixed(2)}',
                                    const TextStyle(
                                      color: Colors.white,
                                      fontSize: 12,
                                      fontWeight: FontWeight.w600,
                                      fontFamily: 'monospace',
                                    ),
                                  );
                                }).toList(),
                          ),
                          touchCallback: onDayTap == null
                              ? null
                              : (event, response) {
                                  if (event is! FlTapUpEvent) return;
                                  final spots = response?.lineBarSpots;
                                  if (spots == null || spots.isEmpty) return;
                                  final day = spots.first.x.round();
                                  if (day < 1 || day > lastDay) return;
                                  onDayTap!(day);
                                },
                        ),
                        lineBarsData: [
                          LineChartBarData(
                            spots: spots,
                            isCurved: true,
                            curveSmoothness: 0.2,
                            color: glow,
                            barWidth: 1.3,
                            shadow: Shadow(
                              color: glow.withValues(alpha: 0.75),
                              blurRadius: 10,
                            ),
                            dotData: FlDotData(
                              show: true,
                              getDotPainter: (spot, percent, bar, index) =>
                                  spot.x == lastDay
                                  ? FlDotCirclePainter(
                                      radius: 2.2,
                                      color: Colors.white,
                                      strokeWidth: 0,
                                    )
                                  : FlDotSquarePainter(
                                      size: 2,
                                      color: glow,
                                      strokeWidth: 0,
                                    ),
                            ),
                            belowBarData: BarAreaData(
                              show: true,
                              gradient: LinearGradient(
                                begin: Alignment.topCenter,
                                end: Alignment.bottomCenter,
                                colors: [
                                  scheme.primary.withValues(alpha: 0.28),
                                  scheme.primary.withValues(alpha: 0),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                Positioned.fill(
                  child: IgnorePointer(
                    child: CustomPaint(painter: _CornerBracketsPainter(glow)),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _PulseDot extends StatefulWidget {
  final Color color;
  const _PulseDot({required this.color});

  @override
  State<_PulseDot> createState() => _PulseDotState();
}

class _PulseDotState extends State<_PulseDot>
    with SingleTickerProviderStateMixin {
  late final _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1400),
  )..repeat(reverse: true);

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, _) {
        final t = Curves.easeInOut.transform(_controller.value);
        return Container(
          width: 7,
          height: 7,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: widget.color.withValues(alpha: 0.5 + t * 0.5),
            boxShadow: [
              BoxShadow(
                color: widget.color.withValues(alpha: t * 0.5),
                blurRadius: 6 * t,
                spreadRadius: 1 * t,
              ),
            ],
          ),
        );
      },
    );
  }
}

class _CornerBracketsPainter extends CustomPainter {
  final Color color;
  _CornerBracketsPainter(this.color);

  static const _armLength = 12.0;
  static const _inset = 6.0;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color.withValues(alpha: 0.6)
      ..strokeWidth = 1.5
      ..style = PaintingStyle.stroke;

    void bracket(Offset corner, Offset armX, Offset armY) {
      canvas.drawLine(corner, corner + armX, paint);
      canvas.drawLine(corner, corner + armY, paint);
    }

    bracket(
      const Offset(_inset, _inset),
      const Offset(_armLength, 0),
      const Offset(0, _armLength),
    );
    bracket(
      Offset(size.width - _inset, _inset),
      const Offset(-_armLength, 0),
      const Offset(0, _armLength),
    );
    bracket(
      Offset(_inset, size.height - _inset),
      const Offset(_armLength, 0),
      const Offset(0, -_armLength),
    );
    bracket(
      Offset(size.width - _inset, size.height - _inset),
      const Offset(-_armLength, 0),
      const Offset(0, -_armLength),
    );
  }

  @override
  bool shouldRepaint(covariant _CornerBracketsPainter oldDelegate) =>
      oldDelegate.color != color;
}
