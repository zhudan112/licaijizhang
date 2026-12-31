import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' show FontFeature, ImageFilter;
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:open_filex/open_filex.dart';
import 'package:path_provider/path_provider.dart';

void main() => runApp(const FinanceBillApp());

const String kRepo = 'zhudan112/licaijizhang';
const String kReleaseApi = 'https://api.github.com/repos/$kRepo/releases/latest';
const String kLatestApkUrl =
    'https://github.com/$kRepo/releases/latest/download/app-release.apk';

class AppColors {
  static const paper = Color(0xFFF6F4EF);
  static const paperDeep = Color(0xFFECE8DF);
  static const card = Color(0xFFFFFFFF);
  static const ink = Color(0xFF1B1D21);
  static const sub = Color(0xFF74777F);
  static const line = Color(0xFFE4E0D6);

  static const profit = Color(0xFF2F7D62);
  static const profitSoft = Color(0xFF7FAE9B);
  static const profitDeep = Color(0xFF1E5542);

  static const loss = Color(0xFFB4564E);
  static const lossSoft = Color(0xFFD89B95);
  static const lossDeep = Color(0xFF7E332D);

  static const glassBlue = Color(0xFFAFC3D9);
  static const glassGray = Color(0xFFB9BDC4);
}

class AssetProfit {
  final String name;
  final double amount;
  final String tag;
  const AssetProfit({required this.name, required this.amount, required this.tag});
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
    required this.assets,
  });

  bool get up => amount >= 0;
  String get dateKey =>
      '${date.year}.${date.month.toString().padLeft(2, '0')}.${date.day.toString().padLeft(2, '0')}';
  String get cnDate => '${date.month}月${date.day}日';
}

class ProfitStore extends ChangeNotifier {
  List<DailyProfit> profits = [];
  bool loading = true;

  double get monthTotal {
    if (profits.isEmpty) return 0;
    final now = profits.last.date;
    return profits
        .where((p) => p.date.year == now.year && p.date.month == now.month)
        .fold(0.0, (s, p) => s + p.amount);
  }

  Future<void> load() async {
    loading = true;
    notifyListeners();
    await Future.delayed(const Duration(milliseconds: 300));
    profits = _mock();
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
      final base = rnd() * 220 - 65;
      final amount = (base * 100).round() / 100;
      final rate = amount / 10000;
      final a1 = (amount * 0.58 * 100).round() / 100;
      final a2 = (amount * 0.27 * 100).round() / 100;
      final a3 = ((amount - a1 - a2) * 100).round() / 100;
      list.add(DailyProfit(
        date: date,
        amount: amount,
        rate: rate,
        assets: [
          AssetProfit(name: '稳健理财 A', amount: a1, tag: '固收'),
          AssetProfit(name: '指数基金 B', amount: a2, tag: '权益'),
          AssetProfit(name: '现金管理 C', amount: a3, tag: '活期'),
        ],
      ));
    }
    return list;
  }
}

class FinanceBillApp extends StatelessWidget {
  const FinanceBillApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: '每日营收',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        useMaterial3: true,
        scaffoldBackgroundColor: AppColors.paper,
        fontFamilyFallback: const ['PingFang SC', 'Noto Sans SC'],
      ),
      home: const OrbisRevenuePage(),
    );
  }
}

class OrbisRevenuePage extends StatefulWidget {
  const OrbisRevenuePage({super.key});

  @override
  State<OrbisRevenuePage> createState() => _OrbisRevenuePageState();
}

class _OrbisRevenuePageState extends State<OrbisRevenuePage>
    with TickerProviderStateMixin {
  final store = ProfitStore();
  int _index = 0;
  int _tab = 0;
  double _dragX = 0;

  late AnimationController _ambientCtrl;
  late AnimationController _enterCtrl;
  late Animation<double> _ambient;
  late Animation<double> _enter;

  bool _checkingUpdate = false;
  bool _downloading = false;
  double _downloadProgress = 0;
  String _latestTag = '';

  @override
  void initState() {
    super.initState();
    _ambientCtrl = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 5),
    )..repeat(reverse: true);
    _ambient = CurvedAnimation(parent: _ambientCtrl, curve: Curves.easeInOut);

    _enterCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 900),
    );
    _enter = CurvedAnimation(parent: _enterCtrl, curve: Curves.easeOutCubic);

    store.addListener(_onStore);
    store.load().then((_) {
      if (!mounted) return;
      setState(() => _index = store.profits.length - 1);
      _enterCtrl.forward();
      Future.delayed(const Duration(milliseconds: 900), _autoCheckUpdate);
    });
  }

  void _onStore() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    store.removeListener(_onStore);
    store.dispose();
    _ambientCtrl.dispose();
    _enterCtrl.dispose();
    super.dispose();
  }

  void _stepCard(int delta) {
    if (store.profits.isEmpty) return;
    final next = (_index + delta).clamp(0, store.profits.length - 1);
    if (next != _index) setState(() => _index = next);
  }

  // ==================== 自动检查更新 ====================
  Future<void> _autoCheckUpdate() async {
    try {
      final res = await http.get(
        Uri.parse(kReleaseApi),
        headers: {'User-Agent': 'licaijizhang-app'},
      ).timeout(const Duration(seconds: 6));
      if (res.statusCode != 200) return;
      final data = jsonDecode(res.body) as Map<String, dynamic>;
      final tag = (data['tag_name'] ?? '').toString();
      if (tag.isEmpty || !mounted) return;
      _latestTag = tag;
      _showUpdateDialog(tag);
    } catch (_) {
      // 国内网络偶尔连不上 API 时静默忽略，可点右上角手动检查
    }
  }

  Future<void> _manualCheckUpdate() async {
    if (_checkingUpdate || _downloading) return;
    setState(() => _checkingUpdate = true);
    try {
      final res = await http.get(
        Uri.parse(kReleaseApi),
        headers: {'User-Agent': 'licaijizhang-app'},
      ).timeout(const Duration(seconds: 8));
      if (res.statusCode == 200) {
        final data = jsonDecode(res.body) as Map<String, dynamic>;
        final tag = (data['tag_name'] ?? 'latest').toString();
        _latestTag = tag;
        if (mounted) _showUpdateDialog(tag);
      } else {
        if (mounted) _showUpdateDialog('latest');
      }
    } catch (_) {
      if (mounted) _showUpdateDialog('latest');
    } finally {
      if (mounted) setState(() => _checkingUpdate = false);
    }
  }

  void _showUpdateDialog(String tag) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.paper,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
        title: const Text('发现新版本', style: TextStyle(fontWeight: FontWeight.w800)),
        content: Text('最新构建：$tag\n\n点击「立即更新」将自动下载 APK 并拉起安装，无需去网页解压。'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('稍后', style: TextStyle(color: AppColors.sub)),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: AppColors.ink),
            onPressed: () {
              Navigator.pop(ctx);
              _startDownloadAndInstall();
            },
            child: const Text('立即更新'),
          ),
        ],
      ),
    );
  }

  Future<void> _startDownloadAndInstall() async {
    if (_downloading) return;
    setState(() {
      _downloading = true;
      _downloadProgress = 0;
    });

    final candidates = <String>[
      kLatestApkUrl,
      'https://gh-proxy.com/$kLatestApkUrl',
      'https://ghfast.top/$kLatestApkUrl',
    ];

    Object? lastError;
    for (final url in candidates) {
      try {
        await _downloadFrom(url);
        return;
      } catch (e) {
        lastError = e;
      }
    }

    if (mounted) {
      setState(() => _downloading = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('更新下载失败：$lastError')),
      );
    }
  }

  Future<void> _downloadFrom(String url) async {
    final client = http.Client();
    try {
      final req = http.Request('GET', Uri.parse(url));
      final res = await client.send(req).timeout(const Duration(seconds: 20));
      if (res.statusCode != 200) {
        throw Exception('HTTP ${res.statusCode}');
      }
      final dir = await getTemporaryDirectory();
      final file = File('${dir.path}/app-release.apk');
      if (await file.exists()) await file.delete();

      final total = res.contentLength ?? 0;
      var received = 0;
      final sink = file.openWrite();
      await for (final chunk in res.stream) {
        sink.add(chunk);
        received += chunk.length;
        if (mounted && total > 0) {
          setState(() => _downloadProgress = received / total);
        }
      }
      await sink.close();

      if (received < 10000) {
        throw Exception('下载文件异常');
      }

      if (mounted) setState(() => _downloading = false);
      await OpenFilex.open(file.path);
    } finally {
      client.close();
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.paper,
      body: Stack(
        children: [
          Positioned.fill(child: CustomPaint(painter: _PaperWatermarkPainter())),
          SafeArea(
            child: store.loading || store.profits.isEmpty
                ? const Center(child: CircularProgressIndicator(color: AppColors.profit))
                : _buildBody(),
          ),
          if (!store.loading && store.profits.isNotEmpty)
            Positioned(
              right: 12,
              top: 0,
              bottom: 0,
              child: Center(child: _buildFloatingRail()),
            ),
          if (_downloading)
            Positioned.fill(
              child: Container(
                color: Colors.black54,
                child: Center(
                  child: Container(
                    width: 260,
                    padding: const EdgeInsets.all(22),
                    decoration: BoxDecoration(
                      color: AppColors.paper,
                      borderRadius: BorderRadius.circular(22),
                    ),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Text('正在下载更新',
                            style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
                        const SizedBox(height: 16),
                        LinearProgressIndicator(
                          value: _downloadProgress > 0 ? _downloadProgress : null,
                          color: AppColors.profit,
                          backgroundColor: AppColors.line,
                        ),
                        const SizedBox(height: 10),
                        Text(
                          '${(_downloadProgress * 100).clamp(0, 100).toStringAsFixed(0)}%',
                          style: const TextStyle(fontSize: 13, color: AppColors.sub),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildBody() {
    final current = store.profits[_index];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const Text(
                        '每日营收',
                        style: TextStyle(
                          fontSize: 26,
                          fontWeight: FontWeight.w800,
                          color: AppColors.ink,
                          letterSpacing: -0.5,
                        ),
                      ),
                      const SizedBox(width: 4),
                      Icon(Icons.keyboard_arrow_down,
                          size: 20, color: AppColors.ink.withOpacity(0.7)),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(
                    '— ${store.profits.length} 天记录 · 本月 ${_signed(store.monthTotal)}',
                    style: const TextStyle(
                      fontSize: 12,
                      color: AppColors.sub,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ],
              ),
              const Spacer(),
              GestureDetector(
                onTap: _manualCheckUpdate,
                child: _roundHeaderBtn(
                  _checkingUpdate ? Icons.sync_rounded : Icons.system_update_alt_rounded,
                ),
              ),
              const SizedBox(width: 8),
              _roundHeaderBtn(Icons.search_rounded),
            ],
          ),
        ),
        const SizedBox(height: 8),
        Expanded(
          child: AnimatedSwitcher(
            duration: const Duration(milliseconds: 280),
            child: _tab == 0
                ? _buildSpatialRack(current)
                : _tab == 1
                    ? _buildCalendarRack()
                    : _tab == 2
                        ? _buildTrendPanel()
                        : _buildLedgerPanel(current),
          ),
        ),
      ],
    );
  }

  Widget _roundHeaderBtn(IconData icon) {
    return Container(
      width: 40,
      height: 40,
      decoration: BoxDecoration(
        color: Colors.white.withOpacity(0.82),
        shape: BoxShape.circle,
        border: Border.all(color: AppColors.line),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.04),
            blurRadius: 10,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Icon(icon, size: 19, color: AppColors.ink),
    );
  }

  Widget _buildSpatialRack(DailyProfit current) {
    final prev = _index > 0 ? store.profits[_index - 1] : null;
    final prev2 = _index > 1 ? store.profits[_index - 2] : null;
    final next = _index < store.profits.length - 1 ? store.profits[_index + 1] : null;
    final next2 = _index < store.profits.length - 2 ? store.profits[_index + 2] : null;

    final dragRatio = (_dragX / 220).clamp(-1.0, 1.0);
    final floatY = (1 - _enter.value) * 36 + math.sin(_ambient.value * math.pi * 2) * 3;

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onHorizontalDragStart: (_) {},
      onHorizontalDragUpdate: (d) => setState(() => _dragX += d.delta.dx),
      onHorizontalDragEnd: (d) {
        final v = d.velocity.pixelsPerSecond.dx;
        if (_dragX < -55 || v < -350) {
          _stepCard(1);
        } else if (_dragX > 55 || v > 350) {
          _stepCard(-1);
        }
        setState(() => _dragX = 0);
      },
      child: Column(
        children: [
          const SizedBox(height: 4),
          SizedBox(
            height: 108,
            child: Stack(
              alignment: Alignment.center,
              children: [
                if (prev2 != null)
                  Positioned(
                    top: 6,
                    child: _FrostedSlab(
                      label: '前日 · ${prev2.cnDate}',
                      value: _signed(prev2.amount),
                      width: 245,
                      height: 26,
                      tint: AppColors.glassBlue,
                      angleX: 1.16,
                      angleZ: -0.06,
                      shift: dragRatio * 16,
                    ),
                  ),
                if (prev != null)
                  Positioned(
                    top: 34,
                    child: _FrostedSlab(
                      label: '昨日 · ${prev.cnDate}',
                      value: _signed(prev.amount),
                      width: 280,
                      height: 32,
                      tint: prev.up ? AppColors.profitSoft : AppColors.lossSoft,
                      angleX: 1.12,
                      angleZ: -0.03,
                      shift: dragRatio * 24,
                      onTap: () => _stepCard(-1),
                    ),
                  ),
              ],
            ),
          ),
          Expanded(
            child: Center(
              child: Transform.translate(
                offset: Offset(dragRatio * 18, floatY),
                child: Transform(
                  alignment: Alignment.center,
                  transform: Matrix4.identity()
                    ..setEntry(3, 2, 0.0012)
                    ..rotateX(0.09 + dragRatio.abs() * 0.04)
                    ..rotateY(-dragRatio * 0.24)
                    ..rotateZ(-dragRatio * 0.03),
                  child: _RevenueCoverCard(profit: current),
                ),
              ),
            ),
          ),
          SizedBox(
            height: 92,
            child: Stack(
              alignment: Alignment.center,
              children: [
                if (next != null)
                  Positioned(
                    top: 16,
                    child: _FrostedSlab(
                      label: '次日 · ${next.cnDate}',
                      value: _signed(next.amount),
                      width: 280,
                      height: 30,
                      tint: next.up ? AppColors.glassBlue : AppColors.lossSoft,
                      angleX: -1.12,
                      angleZ: 0.03,
                      shift: -dragRatio * 24,
                      onTap: () => _stepCard(1),
                    ),
                  ),
                if (next2 != null)
                  Positioned(
                    top: 48,
                    child: _FrostedSlab(
                      label: '后日 · ${next2.cnDate}',
                      value: _signed(next2.amount),
                      width: 240,
                      height: 24,
                      tint: AppColors.glassGray,
                      angleX: -1.16,
                      angleZ: 0.05,
                      shift: -dragRatio * 16,
                    ),
                  ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(22, 4, 76, 18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'LEDGER / ${current.dateKey}',
                  style: const TextStyle(
                    fontSize: 11,
                    letterSpacing: 1.2,
                    color: AppColors.sub,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  '${current.cnDate} · 净营收 ${_signed(current.amount)}',
                  style: const TextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.w800,
                    color: AppColors.ink,
                    letterSpacing: -0.4,
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 4),
                Text(
                  current.assets
                      .map((a) => '${a.name} ${_signed(a.amount)}')
                      .join(' · '),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 12, color: AppColors.sub),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    _PulsingRing(color: current.up ? AppColors.profit : AppColors.loss),
                    const SizedBox(width: 8),
                    Container(width: 46, height: 1, color: AppColors.line),
                    const SizedBox(width: 8),
                    Text(
                      '${(_index + 1).toString().padLeft(2, '0')} / ${store.profits.length.toString().padLeft(2, '0')}',
                      style: const TextStyle(
                        fontSize: 12,
                        color: AppColors.sub,
                        fontFeatures: [FontFeature.tabularFigures()],
                      ),
                    ),
                    const SizedBox(width: 12),
                    const Expanded(
                      child: Text(
                        '左右滑动切换每日',
                        style: TextStyle(fontSize: 11, color: AppColors.sub),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCalendarRack() {
    final recent = store.profits.length > 70
        ? store.profits.sublist(store.profits.length - 70)
        : store.profits;
    final positives =
        recent.where((e) => e.amount > 0).map((e) => e.rate).toList()..sort();
    final negatives =
        recent.where((e) => e.amount < 0).map((e) => e.rate.abs()).toList()..sort();

    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 8, 76, 24),
      children: [
        Container(
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(
            color: Colors.white.withOpacity(0.88),
            borderRadius: BorderRadius.circular(24),
            border: Border.all(color: Colors.white),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withOpacity(0.05),
                blurRadius: 24,
                offset: const Offset(0, 10),
              ),
            ],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'DAILY RACK / 收益日历架',
                style: TextStyle(
                  fontSize: 11,
                  letterSpacing: 1.1,
                  fontWeight: FontWeight.w700,
                  color: AppColors.sub,
                ),
              ),
              const SizedBox(height: 6),
              const Text(
                '近 70 天营收热力',
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w800,
                  color: AppColors.ink,
                ),
              ),
              const SizedBox(height: 14),
              LayoutBuilder(
                builder: (context, c) {
                  const gap = 6.0;
                  final size = (c.maxWidth - gap * 6) / 7;
                  return Wrap(
                    spacing: gap,
                    runSpacing: gap,
                    children: recent.map((p) {
                      final color = _heatColor(p, positives, negatives);
                      final selected = p.dateKey == store.profits[_index].dateKey;
                      return GestureDetector(
                        onTap: () {
                          final idx = store.profits.indexOf(p);
                          if (idx >= 0) {
                            setState(() {
                              _index = idx;
                              _tab = 0;
                            });
                          }
                        },
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 180),
                          width: size,
                          height: size,
                          decoration: BoxDecoration(
                            color: color,
                            borderRadius: BorderRadius.circular(6),
                            border: selected
                                ? Border.all(color: AppColors.ink, width: 2)
                                : Border.all(color: Colors.white.withOpacity(0.65)),
                            boxShadow: [
                              BoxShadow(
                                color: color.withOpacity(0.28),
                                blurRadius: selected ? 8 : 3,
                                offset: const Offset(0, 2),
                              ),
                            ],
                          ),
                        ),
                      );
                    }).toList(),
                  );
                },
              ),
            ],
          ),
        ),
      ],
    );
  }

  Color _heatColor(DailyProfit p, List<double> pos, List<double> neg) {
    if (p.amount > 0) {
      return Color.lerp(AppColors.profitSoft, AppColors.profitDeep, _pct(p.rate, pos))!;
    } else if (p.amount < 0) {
      return Color.lerp(
          AppColors.lossSoft, AppColors.lossDeep, _pct(p.rate.abs(), neg))!;
    }
    return AppColors.line;
  }

  double _pct(double v, List<double> list) {
    if (list.isEmpty) return 0.5;
    var lo = 0, hi = list.length - 1;
    while (lo <= hi) {
      final mid = (lo + hi) ~/ 2;
      if (list[mid] < v) {
        lo = mid + 1;
      } else {
        hi = mid - 1;
      }
    }
    return (lo / list.length).clamp(0.0, 1.0);
  }

  Widget _buildTrendPanel() {
    final data = store.profits.length > 30
        ? store.profits.sublist(store.profits.length - 30)
        : store.profits;
    final values = data.map((e) => e.amount).toList();
    final total = values.fold(0.0, (s, v) => s + v);
    final color = total >= 0 ? AppColors.profit : AppColors.loss;

    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 8, 76, 24),
      children: [
        Container(
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(
            color: Colors.white.withOpacity(0.9),
            borderRadius: BorderRadius.circular(24),
            border: Border.all(color: Colors.white),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withOpacity(0.05),
                blurRadius: 24,
                offset: const Offset(0, 10),
              ),
            ],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'TREND / 近30日营收曲线',
                style: TextStyle(
                  fontSize: 11,
                  letterSpacing: 1.1,
                  fontWeight: FontWeight.w700,
                  color: AppColors.sub,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                '区间累计 ${_signed(total)}',
                style: TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.w800,
                  color: color,
                ),
              ),
              const SizedBox(height: 16),
              SizedBox(
                height: 190,
                child: CustomPaint(
                  painter: _SmoothTrendPainter(values: values, color: color),
                  child: const SizedBox.expand(),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildLedgerPanel(DailyProfit current) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 8, 76, 24),
      children: [
        Container(
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(
            color: Colors.white.withOpacity(0.9),
            borderRadius: BorderRadius.circular(24),
            border: Border.all(color: Colors.white),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'DETAIL / ${current.dateKey}',
                style: const TextStyle(
                  fontSize: 11,
                  letterSpacing: 1.1,
                  fontWeight: FontWeight.w700,
                  color: AppColors.sub,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                _signed(current.amount),
                style: TextStyle(
                  fontSize: 32,
                  fontWeight: FontWeight.w800,
                  color: current.up ? AppColors.profit : AppColors.loss,
                ),
              ),
              Text(
                '当日收益率 ${(current.rate * 100).toStringAsFixed(2)}%',
                style: const TextStyle(fontSize: 12, color: AppColors.sub),
              ),
              const SizedBox(height: 16),
              const Divider(color: AppColors.line),
              ...current.assets.map((a) => Padding(
                    padding: const EdgeInsets.symmetric(vertical: 10),
                    child: Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                          decoration: BoxDecoration(
                            color: AppColors.paperDeep,
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Text(a.tag,
                              style: const TextStyle(fontSize: 11, color: AppColors.sub)),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            a.name,
                            style: const TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w600,
                              color: AppColors.ink,
                            ),
                          ),
                        ),
                        Text(
                          _signed(a.amount),
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w700,
                            color: a.amount >= 0 ? AppColors.profit : AppColors.loss,
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                        ),
                      ],
                    ),
                  )),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildFloatingRail() {
    final items = [
      (Icons.layers_rounded, '日卡'),
      (Icons.grid_view_rounded, '日历'),
      (Icons.show_chart_rounded, '趋势'),
      (Icons.receipt_long_rounded, '明细'),
    ];
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 6),
      decoration: BoxDecoration(
        color: Colors.white.withOpacity(0.84),
        borderRadius: BorderRadius.circular(32),
        border: Border.all(color: Colors.white),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.08),
            blurRadius: 20,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: List.generate(items.length, (i) {
          final active = _tab == i;
          return GestureDetector(
            onTap: () => setState(() => _tab = i),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 6),
              child: Column(
                children: [
                  AnimatedContainer(
                    duration: const Duration(milliseconds: 200),
                    padding: const EdgeInsets.all(7),
                    decoration: BoxDecoration(
                      color: active ? AppColors.ink : Colors.transparent,
                      shape: BoxShape.circle,
                    ),
                    child: Icon(
                      items[i].$1,
                      size: 18,
                      color: active ? Colors.white : AppColors.ink,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    items[i].$2,
                    style: TextStyle(
                      fontSize: 10,
                      fontWeight: active ? FontWeight.w700 : FontWeight.w500,
                      color: active ? AppColors.ink : AppColors.sub,
                    ),
                  ),
                ],
              ),
            ),
          );
        }),
      ),
    );
  }

  String _signed(double v) =>
      '${v >= 0 ? '+' : '-'}¥${v.abs().toStringAsFixed(2)}';
}

class _FrostedSlab extends StatelessWidget {
  final String label;
  final String value;
  final double width;
  final double height;
  final Color tint;
  final double angleX;
  final double angleZ;
  final double shift;
  final VoidCallback? onTap;

  const _FrostedSlab({
    required this.label,
    required this.value,
    required this.width,
    required this.height,
    required this.tint,
    required this.angleX,
    required this.angleZ,
    this.shift = 0,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Transform.translate(
        offset: Offset(shift, 0),
        child: Transform(
          alignment: Alignment.center,
          transform: Matrix4.identity()
            ..setEntry(3, 2, 0.0011)
            ..rotateX(angleX)
            ..rotateZ(angleZ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(10),
            child: BackdropFilter(
              filter: ImageFilter.blur(sigmaX: 8, sigmaY: 8),
              child: Container(
                width: width,
                height: height,
                padding: const EdgeInsets.symmetric(horizontal: 12),
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: [
                      tint.withOpacity(0.55),
                      Colors.white.withOpacity(0.72),
                      tint.withOpacity(0.38),
                    ],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: Colors.white.withOpacity(0.85), width: 1.2),
                  boxShadow: [
                    BoxShadow(
                      color: tint.withOpacity(0.25),
                      blurRadius: 12,
                      offset: const Offset(0, 6),
                    ),
                  ],
                ),
                child: Row(
                  children: [
                    Container(
                      width: 6,
                      height: 6,
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        label,
                        style: const TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: AppColors.ink,
                        ),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    Text(
                      value,
                      style: const TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w800,
                        color: AppColors.ink,
                        fontFeatures: [FontFeature.tabularFigures()],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _RevenueCoverCard extends StatelessWidget {
  final DailyProfit profit;
  const _RevenueCoverCard({required this.profit});

  @override
  Widget build(BuildContext context) {
    final borderColor = profit.up ? AppColors.profit : AppColors.loss;
    final softColor = profit.up ? const Color(0xFFDDEBE4) : const Color(0xFFF3DDD9);

    return SizedBox(
      width: 246,
      height: 308,
      child: Stack(
        alignment: Alignment.center,
        children: [
          Positioned(
            bottom: 2,
            child: Container(
              width: 170,
              height: 22,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(100),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withOpacity(0.18),
                    blurRadius: 22,
                    spreadRadius: 2,
                  ),
                ],
              ),
            ),
          ),
          Container(
            decoration: BoxDecoration(
              color: borderColor,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: Colors.white.withOpacity(0.35), width: 1),
              boxShadow: [
                BoxShadow(
                  color: borderColor.withOpacity(0.24),
                  blurRadius: 28,
                  offset: const Offset(0, 16),
                ),
                BoxShadow(
                  color: Colors.black.withOpacity(0.12),
                  blurRadius: 12,
                  offset: const Offset(0, 6),
                ),
              ],
            ),
            padding: const EdgeInsets.fromLTRB(12, 10, 12, 14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Text(
                      profit.up ? 'PROFIT / DAILY' : 'LOSS / DAILY',
                      style: TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 1.2,
                        color: Colors.white.withOpacity(0.92),
                      ),
                    ),
                    const Spacer(),
                    Text(
                      profit.dateKey,
                      style: TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.w600,
                        color: Colors.white.withOpacity(0.85),
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Expanded(
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(8),
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        CustomPaint(
                          painter: _CoverArtPainter(
                            up: profit.up,
                            seed: profit.date.day + profit.date.month * 31,
                          ),
                        ),
                        Padding(
                          padding: const EdgeInsets.all(14),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Container(
                                padding:
                                    const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                                decoration: BoxDecoration(
                                  color: Colors.black.withOpacity(0.22),
                                  borderRadius: BorderRadius.circular(20),
                                ),
                                child: Text(
                                  profit.up ? '▲ 今日盈利' : '▼ 今日回撤',
                                  style: const TextStyle(
                                    fontSize: 10,
                                    fontWeight: FontWeight.w700,
                                    color: Colors.white,
                                  ),
                                ),
                              ),
                              const Spacer(),
                              TweenAnimationBuilder<double>(
                                key: ValueKey(profit.dateKey),
                                tween: Tween(begin: 0, end: profit.amount),
                                duration: const Duration(milliseconds: 650),
                                curve: Curves.easeOutCubic,
                                builder: (context, v, _) {
                                  return Text(
                                    '${v >= 0 ? '+' : '-'}¥${v.abs().toStringAsFixed(2)}',
                                    style: const TextStyle(
                                      fontSize: 32,
                                      fontWeight: FontWeight.w900,
                                      color: Colors.white,
                                      letterSpacing: -1,
                                      shadows: [
                                        Shadow(
                                          color: Colors.black26,
                                          blurRadius: 10,
                                          offset: Offset(0, 3),
                                        ),
                                      ],
                                      fontFeatures: [FontFeature.tabularFigures()],
                                    ),
                                  );
                                },
                              ),
                              const SizedBox(height: 4),
                              Row(
                                children: [
                                  Text(
                                    '收益率 ${(profit.rate * 100).toStringAsFixed(2)}%',
                                    style: const TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w600,
                                      color: Colors.white,
                                    ),
                                  ),
                                  const Spacer(),
                                  Text(
                                    profit.cnDate,
                                    style: TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w600,
                                      color: Colors.white.withOpacity(0.9),
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Container(
                      width: 7,
                      height: 7,
                      decoration: BoxDecoration(color: softColor, shape: BoxShape.circle),
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        profit.assets.first.name,
                        style: TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.w600,
                          color: Colors.white.withOpacity(0.88),
                        ),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    Text(
                      'ORBIS LEDGER',
                      style: TextStyle(
                        fontSize: 9,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 1.1,
                        color: Colors.white.withOpacity(0.75),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _CoverArtPainter extends CustomPainter {
  final bool up;
  final int seed;
  _CoverArtPainter({required this.up, required this.seed});

  @override
  void paint(Canvas canvas, Size size) {
    final bg = Paint()
      ..shader = LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: up
            ? const [Color(0xFF6A4B3A), Color(0xFF9B6E51), Color(0xFFC99C73)]
            : const [Color(0xFF4A3231), Color(0xFF7A4A45), Color(0xFFB07C74)],
      ).createShader(Rect.fromLTWH(0, 0, size.width, size.height));
    canvas.drawRect(Offset.zero & size, bg);

    final sunCenter = Offset(size.width * 0.66, size.height * 0.36);
    canvas.drawCircle(
      sunCenter,
      size.width * 0.21,
      Paint()..color = const Color(0xFFF3D9B1).withOpacity(0.92),
    );

    final hill1 = Path()
      ..moveTo(0, size.height * 0.62)
      ..quadraticBezierTo(
          size.width * 0.32, size.height * 0.48, size.width * 0.62, size.height * 0.64)
      ..quadraticBezierTo(
          size.width * 0.84, size.height * 0.74, size.width, size.height * 0.58)
      ..lineTo(size.width, size.height)
      ..lineTo(0, size.height)
      ..close();
    canvas.drawPath(
      hill1,
      Paint()..color = up ? const Color(0xFFB58A68) : const Color(0xFF9A6A63),
    );

    final hill2 = Path()
      ..moveTo(0, size.height * 0.76)
      ..quadraticBezierTo(
          size.width * 0.42, size.height * 0.62, size.width * 0.78, size.height * 0.78)
      ..quadraticBezierTo(
          size.width * 0.9, size.height * 0.83, size.width, size.height * 0.76)
      ..lineTo(size.width, size.height)
      ..lineTo(0, size.height)
      ..close();
    canvas.drawPath(
      hill2,
      Paint()..color = up ? const Color(0xFFD2A77E) : const Color(0xFFBA857B),
    );

    final stepPaint = Paint()
      ..color = Colors.white.withOpacity(0.22)
      ..strokeWidth = 1.5;
    for (var i = 0; i < 7; i++) {
      final y = size.height * 0.68 + i * 5;
      final halfW = (i % 3 + 1) * 8.0;
      canvas.drawLine(
        Offset(size.width / 2 - halfW, y),
        Offset(size.width / 2 + halfW, y),
        stepPaint,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _CoverArtPainter old) =>
      old.up != up || old.seed != seed;
}

class _SmoothTrendPainter extends CustomPainter {
  final List<double> values;
  final Color color;
  _SmoothTrendPainter({required this.values, required this.color});

  @override
  void paint(Canvas canvas, Size size) {
    if (values.isEmpty) return;
    final minV = values.reduce(math.min);
    final maxV = values.reduce(math.max);
    final range = (maxV - minV).abs() < 0.0001 ? 1.0 : (maxV - minV);
    double x(int i) =>
        values.length == 1 ? size.width / 2 : i / (values.length - 1) * size.width;
    double y(double v) => size.height - ((v - minV) / range) * (size.height - 16) - 8;

    if (minV < 0 && maxV > 0) {
      final zy = y(0);
      canvas.drawLine(
        Offset(0, zy),
        Offset(size.width, zy),
        Paint()
          ..color = AppColors.line
          ..strokeWidth = 1,
      );
    }

    final path = Path()..moveTo(x(0), y(values[0]));
    for (var i = 0; i < values.length - 1; i++) {
      final x1 = x(i);
      final y1 = y(values[i]);
      final x2 = x(i + 1);
      final y2 = y(values[i + 1]);
      final cx = (x1 + x2) / 2;
      path.cubicTo(cx, y1, cx, y2, x2, y2);
    }

    final fill = Path.from(path)
      ..lineTo(size.width, size.height)
      ..lineTo(0, size.height)
      ..close();

    canvas.drawPath(
      fill,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [color.withOpacity(0.28), color.withOpacity(0.01)],
        ).createShader(Offset.zero & size),
    );

    canvas.drawPath(
      path,
      Paint()
        ..color = color
        ..strokeWidth = 2.6
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round,
    );
  }

  @override
  bool shouldRepaint(covariant _SmoothTrendPainter old) =>
      old.values != values || old.color != color;
}

class _PaperWatermarkPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = const Color(0xFFDAD4C8).withOpacity(0.34)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1;

    const step = 58.0;
    for (double y = 30; y < size.height; y += step) {
      for (double x = 24; x < size.width; x += step) {
        final idx = ((x + y) / step).round() % 3;
        if (idx == 0) {
          canvas.drawCircle(Offset(x, y), 9, paint);
        } else if (idx == 1) {
          canvas.drawRRect(
            RRect.fromRectAndRadius(
              Rect.fromCenter(center: Offset(x, y), width: 16, height: 12),
              const Radius.circular(3),
            ),
            paint,
          );
        } else {
          final p = Path()
            ..moveTo(x - 8, y + 5)
            ..lineTo(x, y - 7)
            ..lineTo(x + 8, y + 5);
          canvas.drawPath(p, paint);
        }
      }
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class _PulsingRing extends StatefulWidget {
  final Color color;
  const _PulsingRing({required this.color});

  @override
  State<_PulsingRing> createState() => _PulsingRingState();
}

class _PulsingRingState extends State<_PulsingRing>
    with SingleTickerProviderStateMixin {
  late AnimationController ctrl;
  @override
  void initState() {
    super.initState();
    ctrl = AnimationController(vsync: this, duration: const Duration(milliseconds: 900))
      ..repeat();
  }

  @override
  void dispose() {
    ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: ctrl,
      builder: (_, __) => Transform.rotate(
        angle: ctrl.value * math.pi * 2,
        child: CustomPaint(
          size: const Size(14, 14),
          painter: _RingPainter(color: widget.color),
        ),
      ),
    );
  }
}

class _RingPainter extends CustomPainter {
  final Color color;
  _RingPainter({required this.color});
  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()
      ..color = color.withOpacity(0.85)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.6
      ..strokeCap = StrokeCap.round;
    canvas.drawArc(
      Rect.fromLTWH(1, 1, size.width - 2, size.height - 2),
      -math.pi * 0.6,
      math.pi * 1.15,
      false,
      p,
    );
  }

  @override
  bool shouldRepaint(covariant _RingPainter old) => old.color != color;
}
