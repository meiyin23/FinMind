import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';

import 'finance_repository.dart';
import 'models.dart';

class SpendingTrendScreen extends StatelessWidget {
  const SpendingTrendScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final repository = FinanceRepository();
    final scheme = Theme.of(context).colorScheme;

    return Scaffold(
      appBar: AppBar(title: const Text('Spending Trend')),
      body: StreamBuilder<List<TransactionModel>>(
        stream: repository.currentMonthTransactions(),
        builder: (context, snap) {
          final transactions = snap.data ?? const <TransactionModel>[];
          final today = DateTime.now();
          final dailySpend = List<double>.filled(today.day, 0);
          for (final t in transactions) {
            if (t.transactionType != TransactionType.expense ||
                t.pendingConversion) {
              continue;
            }
            dailySpend[t.transactionDate.day - 1] += t.netAmount;
          }
          return Padding(
            padding: const EdgeInsets.all(20),
            child: SpendingTrendChart(
              dailySpend: dailySpend,
              scheme: scheme,
              height: 420,
            ),
          );
        },
      ),
    );
  }
}

class SpendingTrendChart extends StatelessWidget {
  final List<double> dailySpend;
  final ColorScheme scheme;
  final double height;
  const SpendingTrendChart({
    super.key,
    required this.dailySpend,
    required this.scheme,
    this.height = 234,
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

    final now = DateTime.now();
    var weekdayTotal = 0.0,
        weekdayCount = 0,
        weekendTotal = 0.0,
        weekendCount = 0;
    final weekendDays = <int>[];
    for (var day = 1; day <= lastDay; day++) {
      final isWeekend =
          DateTime(now.year, now.month, day).weekday >= DateTime.saturday;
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
                        minX: 1,
                        maxX: lastDay.toDouble(),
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
                              reservedSize: 24,
                              getTitlesWidget: (value, meta) {
                                final day = value.round();
                                if (day < 1 ||
                                    day > lastDay ||
                                    day % labelInterval != 0) {
                                  return const SizedBox.shrink();
                                }
                                return Padding(
                                  padding: const EdgeInsets.only(top: 6),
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
                                    DateTime.now().year,
                                    DateTime.now().month,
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
