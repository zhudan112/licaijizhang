import 'dart:math' as math;
import 'dart:ui' show FontFeature;
import 'package:flutter/material.dart';

void main() => runApp(const FinanceBillApp());

class AppColors {
  static const profit = Color(0xFF2D9F6A);
  static const profitLight = Color(0xFFA7D7B8);
  static const profitDark = Color(0xFF1A6B47);
  static const loss = Color(0xFFD97A7A);
  static const lossLight = Color(0xFFE8B4B4);
  static const lossDark = Color(0xFF8F2A2A);
  static const neutral = Color(0xFFE5E7EB);
  static const textPrimary = Color(0xFF111827);
  static const textSecondary = Color(0xFF6B7280);
  static const background = Color(0xFFF9FAFB);
  static const card = Color(0xFFFFFFFF);
}

class Motion {
  static const numberRoll = Duration(milliseconds: 500);
  static const calendarPulse = Duration(milliseconds: 250);
  static const calendarDelay = Duration(milliseconds: 100);
  static const detailSheet = Duration(milliseconds: 150);
  static const easeOutCubic = Curves.easeOutCubic;
}

class AssetProfit {
  final String name;
  final double amount;
  const AssetProfit({required this.name, required this.amount});
}

class DailyProfit {
  final DateTime date;
  final double amount;
  final double rate;
  final List<AssetProfit> assets;
  const DailyProfit({
    required this.date,
    required this.amount,
    required this.rate,
    this.assets = const [],
  });
}

class ProfitProvider extends ChangeNotifier {
  List<DailyProfit> profits = [];
  bool loading = true;
  String? error;

  DailyProfit? get today => profits.isEmpty ? null : profits.last;
  double get yesterdayAmount =>
      profits.length < 2 ? 0 : profits[profits.length - 2].amount;

  double get monthTotal {
    final now = DateTime.now();
    return profits
        .where((p) => p.date.year == now.year && p.date.month == now.month)
        .fold(0.0, (s, p) => s + p.amount);
  }

  Future<void> load() async {
    loading = true;
    error = null;
    notifyListeners();
    await Future.delayed(const Duration(milliseconds: 400));
    try {
      profits = _mock();
    } catch (e) {
      error = '加载失败：$e';
    }
    loading = false;
    notifyListeners();
  }

  List<DailyProfit> _mock() {
    final now = DateTime.now();
    final start = now.subtract(const Duration(days: 180));
    var state = 42;
    double rnd() {
      state = (state * 1103515245 + 12345) & 0x7fffffff;
      return state / 0x7fffffff;
    }

    final list = <DailyProfit>[];
    for (var i = 0; i <= 180; i++) {
      final date = start.add(Duration(days: i));
      final base = rnd() * 200 - 60;
      final amount = (base * 100).round() / 100;
      final rate = amount / 10000;
      list.add(DailyProfit(
        date: date,
        amount: amount,
        rate: rate,
        assets: [
          AssetProfit(name: '稳健理财A', amount: (amount * 0.6 * 100).round() / 100),
          AssetProfit(name: '指数基金B', amount: (amount * 0.4 * 100).round() / 100),
        ],
      ));
    }
    return list;
  }
}

class TodayProfitCard extends StatelessWidget {
  final DailyProfit? today;
  final double monthTotal;
  final double yesterdayAmount;
  const TodayProfitCard({
    super.key,
    required this.today,
    required this.monthTotal,
    required this.yesterdayAmount,
  });

  @override
  Widget build(BuildContext context) {
    final amount = today?.amount ?? 0;
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: AppColors.card,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.04),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Text('今日收益',
                  style: TextStyle(fontSize: 14, color: AppColors.textSecondary)),
              const Spacer(),
              _TrendChip(amount: amount),
            ],
          ),
          const SizedBox(height: 12),
          TweenAnimationBuilder<double>(
            tween: Tween(begin: 0, end: amount),
            duration: Motion.numberRoll,
            curve: Motion.easeOutCubic,
            builder: (context, value, _) {
              final sign = value >= 0 ? '+' : '-';
              final color = value >= 0 ? AppColors.profit : AppColors.loss;
              return Text(
                '$sign¥${value.abs().toStringAsFixed(2)}',
                style: TextStyle(
                  fontSize: 40,
                  fontWeight: FontWeight.w700,
                  color: color,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              );
            },
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              _SubInfo(label: '昨日', amount: yesterdayAmount),
              const SizedBox(width: 24),
              _SubInfo(label: '本月累计', amount: monthTotal),
            ],
          ),
        ],
      ),
    );
  }
}

class _TrendChip extends StatelessWidget {
  final double amount;
  const _TrendChip({required this.amount});
  @override
  Widget build(BuildContext context) {
    final up = amount >= 0;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: (up ? AppColors.profit : AppColors.loss).withOpacity(0.1),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        up ? '▲ 盈利' : '▼ 亏损',
        style: TextStyle(
          fontSize: 12,
          color: up ? AppColors.profit : AppColors.loss,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}

class _SubInfo extends StatelessWidget {
  final String label;
  final double amount;
  const _SubInfo({required this.label, required this.amount});
  @override
  Widget build(BuildContext context) {
    final color = amount >= 0 ? AppColors.profit : AppColors.loss;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label,
            style: const TextStyle(fontSize: 12, color: AppColors.textSecondary)),
        const SizedBox(height: 2),
        Text(
          '${amount >= 0 ? '+' : '-'}¥${amount.abs().toStringAsFixed(2)}',
          style: TextStyle(
            fontSize: 15,
            fontWeight: FontWeight.w600,
            color: color,
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        ),
      ],
    );
  }
}

class ProfitCalendarHeatmap extends StatefulWidget {
  final List<DailyProfit> profits;
  final void Function(DailyProfit)? onTap;
  const ProfitCalendarHeatmap({super.key, required this.profits, this.onTap});

  @override
  State<ProfitCalendarHeatmap> createState() => _ProfitCalendarHeatmapState();
}

class _ProfitCalendarHeatmapState extends State<ProfitCalendarHeatmap>
    with SingleTickerProviderStateMixin {
  late AnimationController _pulseCtrl;
  late Animation<double> _pulse;
  bool _pulsed = false;
  late DateTime _today;

  @override
  void initState() {
    super.initState();
    _today = DateTime.now();
    _pulseCtrl = AnimationController(vsync: this, duration: Motion.calendarPulse);
    _pulse = TweenSequence<double>([
      TweenSequenceItem(tween: Tween(begin: 1.0, end: 1.08), weight: 50),
      TweenSequenceItem(tween: Tween(begin: 1.08, end: 1.0), weight: 50),
    ]).animate(CurvedAnimation(parent: _pulseCtrl, curve: Curves.easeOut));
    _schedulePulse();
  }

  void _schedulePulse() {
    if (_pulsed) return;
    _pulsed = true;
    Future.delayed(Motion.calendarDelay, () {
      if (mounted) _pulseCtrl.forward();
    });
  }

  @override
  void dispose() {
    _pulseCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final cutoff = _today.subtract(const Duration(days: 180));
    final recent = widget.profits.where((p) => p.date.isAfter(cutoff)).toList()
      ..sort((a, b) => a.date.compareTo(b.date));
    if (recent.isEmpty) {
      return const SizedBox(height: 120, child: Center(child: Text('暂无数据')));
    }

    final colorMap = _buildPercentileMap(recent);
    final leadingBlank = recent.first.date.weekday - 1;
    final todayKey = _dateKey(_today);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text('收益日历',
            style: TextStyle(fontSize: 14, color: AppColors.textSecondary)),
        const SizedBox(height: 12),
        LayoutBuilder(
          builder: (context, constraints) {
            const spacing = 4.0;
            final cellSize = (constraints.maxWidth - spacing * 6) / 7;
            final cells = <Widget>[];
            for (var i = 0; i < leadingBlank; i++) {
              cells.add(SizedBox(width: cellSize, height: cellSize));
            }
            for (final p in recent) {
              final isToday = _dateKey(p.date) == todayKey;
              final color = colorMap[DateTime(p.date.year, p.date.month, p.date.day)] ??
                  AppColors.neutral;
              final cell = GestureDetector(
                onTap: () => widget.onTap?.call(p),
                child: Container(
                  width: cellSize,
                  height: cellSize,
                  decoration: BoxDecoration(
                    color: color,
                    borderRadius: BorderRadius.circular(3),
                  ),
                ),
              );
              cells.add(isToday ? ScaleTransition(scale: _pulse, child: cell) : cell);
            }
            return Wrap(spacing: spacing, runSpacing: spacing, children: cells);
          },
        ),
      ],
    );
  }

  String _dateKey(DateTime d) =>
      '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  Map<DateTime, Color> _buildPercentileMap(List<DailyProfit> data) {
    final map = <DateTime, Color>{};
    final positives =
        data.where((p) => p.amount > 0).map((p) => p.rate).toList()..sort();
    final negatives = data
        .where((p) => p.amount < 0)
        .map((p) => p.rate.abs())
        .toList()
      ..sort();
    for (final p in data) {
      final d = DateTime(p.date.year, p.date.month, p.date.day);
      if (p.amount > 0) {
        map[d] = Color.lerp(
            AppColors.profitLight, AppColors.profitDark, _percentile(p.rate, positives))!;
      } else if (p.amount < 0) {
        map[d] = Color.lerp(AppColors.lossLight, AppColors.lossDark,
            _percentile(p.rate.abs(), negatives))!;
      } else {
        map[d] = AppColors.neutral;
      }
    }
    return map;
  }

  double _percentile(double v, List<double> sorted) {
    if (sorted.isEmpty) return 0.5;
    var lo = 0, hi = sorted.length - 1;
    while (lo <= hi) {
      final mid = (lo + hi) ~/ 2;
      if (sorted[mid] < v) {
        lo = mid + 1;
      } else {
        hi = mid - 1;
      }
    }
    return (lo / sorted.length).clamp(0.0, 1.0);
  }
}

enum TrendPeriod { week, month, year }

class ProfitTrendChart extends StatefulWidget {
  final List<DailyProfit> profits;
  const ProfitTrendChart({super.key, required this.profits});
  @override
  State<ProfitTrendChart> createState() => _ProfitTrendChartState();
}

class _ProfitTrendChartState extends State<ProfitTrendChart> {
  TrendPeriod _period = TrendPeriod.month;

  @override
  Widget build(BuildContext context) {
    final data = _slice(widget.profits, _period);
    final values = data.map((e) => e.amount).toList();
    final total = values.fold(0.0, (s, v) => s + v);
    final lineColor = total >= 0 ? AppColors.profit : AppColors.loss;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            const Text('收益趋势',
                style: TextStyle(fontSize: 14, color: AppColors.textSecondary)),
            const Spacer(),
            _PeriodToggle(
              period: _period,
              onChanged: (p) => setState(() => _period = p),
            ),
          ],
        ),
        const SizedBox(height: 12),
        SizedBox(
          height: 180,
          child: values.isEmpty
              ? const Center(child: Text('暂无数据'))
              : CustomPaint(
                  painter: _TrendPainter(values: values, lineColor: lineColor),
                  child: const SizedBox.expand(),
                ),
        ),
      ],
    );
  }

  List<DailyProfit> _slice(List<DailyProfit> all, TrendPeriod p) {
    final now = DateTime.now();
    final cutoff = switch (p) {
      TrendPeriod.week => now.subtract(const Duration(days: 7)),
      TrendPeriod.month => now.subtract(const Duration(days: 30)),
      TrendPeriod.year => now.subtract(const Duration(days: 365)),
    };
    return all.where((d) => d.date.isAfter(cutoff)).toList()
      ..sort((a, b) => a.date.compareTo(b.date));
  }
}

class _TrendPainter extends CustomPainter {
  final List<double> values;
  final Color lineColor;
  _TrendPainter({required this.values, required this.lineColor});

  @override
  void paint(Canvas canvas, Size size) {
    if (values.isEmpty) return;
    final minV = values.reduce(math.min);
    final maxV = values.reduce(math.max);
    final range = (maxV - minV).abs() < 0.0001 ? 1.0 : (maxV - minV);
    double yFor(double v) => size.height - ((v - minV) / range) * size.height;
    double xFor(int i) =>
        values.length == 1 ? size.width / 2 : i / (values.length - 1) * size.width;

    if (minV < 0 && maxV > 0) {
      final zeroY = yFor(0);
      final zeroPaint = Paint()
        ..color = AppColors.neutral
        ..strokeWidth = 1;
      canvas.drawLine(Offset(0, zeroY), Offset(size.width, zeroY), zeroPaint);
    }

    final path = Path();
    path.moveTo(xFor(0), yFor(values[0]));
    for (var i = 1; i < values.length; i++) {
      path.lineTo(xFor(i), yFor(values[i]));
    }

    final fillPath = Path.from(path)
      ..lineTo(xFor(values.length - 1), size.height)
      ..lineTo(xFor(0), size.height)
      ..close();
    final fillPaint = Paint()
      ..shader = LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [lineColor.withOpacity(0.25), lineColor.withOpacity(0.02)],
      ).createShader(Rect.fromLTWH(0, 0, size.width, size.height));
    canvas.drawPath(fillPath, fillPaint);

    final linePaint = Paint()
      ..color = lineColor
      ..strokeWidth = 2
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    canvas.drawPath(path, linePaint);
  }

  @override
  bool shouldRepaint(covariant _TrendPainter old) =>
      old.values != values || old.lineColor != lineColor;
}

class _PeriodToggle extends StatelessWidget {
  final TrendPeriod period;
  final ValueChanged<TrendPeriod> onChanged;
  const _PeriodToggle({required this.period, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: AppColors.neutral,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: TrendPeriod.values.map((p) {
          final active = p == period;
          return GestureDetector(
            onTap: () => onChanged(p),
            child: AnimatedContainer(
              duration: Motion.detailSheet,
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(
                color: active ? AppColors.card : Colors.transparent,
                borderRadius: BorderRadius.circular(8),
              ),
              child: Text(
                switch (p) {
                  TrendPeriod.week => '周',
                  TrendPeriod.month => '月',
                  TrendPeriod.year => '年',
                },
                style: TextStyle(
                  fontSize: 12,
                  color: active ? AppColors.textPrimary : AppColors.textSecondary,
                ),
              ),
            ),
          );
        }).toList(),
      ),
    );
  }
}

class DailyDetailSheet extends StatelessWidget {
  final DailyProfit profit;
  const DailyDetailSheet({super.key, required this.profit});

  @override
  Widget build(BuildContext context) {
    final color = profit.amount >= 0 ? AppColors.profit : AppColors.loss;
    final dateStr =
        '${profit.date.year}-${profit.date.month.toString().padLeft(2, '0')}-${profit.date.day.toString().padLeft(2, '0')}';
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(dateStr,
                style: const TextStyle(fontSize: 16, color: AppColors.textSecondary)),
            const SizedBox(height: 8),
            Text(
              '${profit.amount >= 0 ? '+' : '-'}¥${profit.amount.abs().toStringAsFixed(2)}',
              style: TextStyle(fontSize: 32, fontWeight: FontWeight.w700, color: color),
            ),
            const SizedBox(height: 4),
            Text(
              '收益率 ${(profit.rate * 100).toStringAsFixed(2)}%',
              style: const TextStyle(fontSize: 13, color: AppColors.textSecondary),
            ),
            const SizedBox(height: 20),
            const Divider(),
            for (final a in profit.assets)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Row(
                  children: [
                    Expanded(child: Text(a.name)),
                    Text(
                      '${a.amount >= 0 ? '+' : ''}¥${a.amount.toStringAsFixed(2)}',
                      style: TextStyle(
                          color: a.amount >= 0 ? AppColors.profit : AppColors.loss),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class HomePage extends StatefulWidget {
  const HomePage({super.key});
  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  final provider = ProfitProvider();

  @override
  void initState() {
    super.initState();
    provider.addListener(_onChange);
    provider.load();
  }

  void _onChange() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    provider.removeListener(_onChange);
    provider.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      body: SafeArea(
        child: RefreshIndicator(
          onRefresh: provider.load,
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              if (provider.loading)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 40),
                  child: Center(child: CircularProgressIndicator()),
                )
              else if (provider.error != null)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 40),
                  child: Center(child: Text(provider.error!)),
                )
              else ...[
                TodayProfitCard(
                  today: provider.today,
                  monthTotal: provider.monthTotal,
                  yesterdayAmount: provider.yesterdayAmount,
                ),
                const SizedBox(height: 16),
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: AppColors.card,
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: ProfitCalendarHeatmap(
                    profits: provider.profits,
                    onTap: _showDetail,
                  ),
                ),
                const SizedBox(height: 16),
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: AppColors.card,
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: ProfitTrendChart(profits: provider.profits),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  void _showDetail(DailyProfit p) {
    showModalBottomSheet(
      context: context,
      showDragHandle: true,
      builder: (_) => DailyDetailSheet(profit: p),
    );
  }
}

class FinanceBillApp extends StatelessWidget {
  const FinanceBillApp({super.key});
  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: '理财账单',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(useMaterial3: true, scaffoldBackgroundColor: AppColors.background),
      home: const HomePage(),
    );
  }
}
