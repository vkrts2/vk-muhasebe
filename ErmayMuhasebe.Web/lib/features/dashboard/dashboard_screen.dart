import 'dart:math' as math;
import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../core/models/app_models.dart';
import '../../core/services/supabase_service.dart';
import '../ortak/fatura_siparis_detay_view.dart';

class DashboardScreen extends StatefulWidget {
  final void Function(int index, String title)? onNavigate;
  const DashboardScreen({super.key, this.onNavigate});

  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen> {
  final currencyFormat = NumberFormat.currency(
    locale: 'tr_TR',
    symbol: '₺',
    decimalDigits: 2,
  );

  bool _isLoading = true;
  Widget? _activeSubView;
  bool _isWeeklyGoal = true;
  int _activeRightTab = 0; // 0: Son İşlemler, 1: Alacak Takibi, 2: Borç Takibi

  double gunlukCiro = 0.0;
  double toplamAlacak = 0.0;
  double toplamBorc = 0.0;
  double netBakiye = 0.0;

  double hedefTutar = 0.0;
  double gerceklesenTutar = 0.0;
  List<SatisHedefi> _monthlyTargets = [];
  List<HaftalikSatisHedefi> _weeklyTargets = [];
  List<Fatura> _faturalarCache = [];
  List<String> _goalLabels = const ['1 H', '2 H', '3 H', '4 H'];
  List<double> _goalTargets = const [0, 0, 0, 0];
  List<double> _goalActuals = const [0, 0, 0, 0];

  List<Fatura> recentTransactions = [];
  List<CariKart> riskyCaris = [];
  List<CariKart> payableCaris = [];

  @override
  void initState() {
    super.initState();
    SupabaseService().fiscalYearNotifier.addListener(_onFiscalYearChanged);
    SupabaseService().budgetUpdateNotifier.addListener(_onFiscalYearChanged);
    _loadDashboardData();
  }

  @override
  void dispose() {
    SupabaseService().fiscalYearNotifier.removeListener(_onFiscalYearChanged);
    SupabaseService().budgetUpdateNotifier.removeListener(_onFiscalYearChanged);
    super.dispose();
  }

  void _onFiscalYearChanged() {
    if (mounted) _loadDashboardData();
  }

  Future<void> _loadDashboardData() async {
    setState(() => _isLoading = true);
    try {
      final service = SupabaseService();
      final activeYear = service.currentFiscalYear;
      final cariler = await service.fetchCariler();
      final faturalar = await service.fetchFaturalar();
      var monthlyTargets = await service.fetchSatisHedefleri(activeYear);
      var weeklyTargets = await service.fetchHaftalikSatisHedefleri(activeYear);
      final annualTarget = await service.fetchYillikSatisHedefi(activeYear);

      // Hedef tablosu boş ama yıllık hedef varsa, 12 aya otomatik böl
      if (monthlyTargets.isEmpty && annualTarget != null && annualTarget > 0) {
        final perMonth = annualTarget / 12;
        monthlyTargets = List.generate(12, (i) => SatisHedefi(
          id: '',
          uuid: 'SH-$activeYear-${i + 1}',
          maliYil: activeYear,
          ay: i + 1,
          hedefTutar: perMonth,
        ));
      }

      double alacak = 0;
      double borc = 0;
      List<CariKart> alacaklilar = [];
      List<CariKart> borclular = [];

      for (final c in cariler) {
        if (c.bakiye > 0) {
          alacak += c.bakiye;
          alacaklilar.add(c);
        } else if (c.bakiye < 0) {
          borc += c.bakiye.abs();
          borclular.add(c);
        }
      }

      double bugunCiro = 0;
      double buAySatis = 0;
      final now = DateTime.now();

      for (final f in faturalar) {
        if (f.tur.toLowerCase().contains('sat')) {
          if (f.tarih.year == now.year &&
              f.tarih.month == now.month &&
              f.tarih.day == now.day) {
            bugunCiro += f.genelToplam;
          }
          if (f.tarih.year == now.year && f.tarih.month == now.month) {
            buAySatis += f.genelToplam;
          }
        }
      }

      alacaklilar.sort((a, b) => b.bakiye.compareTo(a.bakiye));
      borclular.sort((a, b) => b.bakiye.abs().compareTo(a.bakiye.abs()));

      if (mounted) {
        setState(() {
          gunlukCiro = bugunCiro;
          toplamAlacak = alacak;
          toplamBorc = borc;
          netBakiye = alacak - borc;
          gerceklesenTutar = buAySatis;
          recentTransactions = faturalar.take(10).toList();
          riskyCaris = alacaklilar.take(10).toList();
          payableCaris = borclular.take(10).toList();
          _monthlyTargets = monthlyTargets;
          _weeklyTargets = weeklyTargets;
          _faturalarCache = faturalar;
          _recalculateGoalChart();
          _isLoading = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  int _isoWeekOfYear(DateTime date) {
    final dayOfYear = int.parse(DateFormat('D').format(date));
    final woy = ((dayOfYear - date.weekday + 10) / 7).floor();
    if (woy < 1) return 52;
    if (woy > 52) return 52;
    return woy;
  }

  void _recalculateGoalChart() {
    final now = DateTime.now();
    final activeYear = SupabaseService().currentFiscalYear;
    final sales = _faturalarCache.where((f) {
      final t = f.turu.toLowerCase();
      return t.contains('sat') && !t.contains('iade') && f.tarih.year == activeYear;
    }).toList();

    if (!_isWeeklyGoal) {
      const monthNames = [
        'Oca', 'Şub', 'Mar', 'Nis', 'May', 'Haz',
        'Tem', 'Ağu', 'Eyl', 'Eki', 'Kas', 'Ara',
      ];
      final labels = <String>[];
      final targets = <double>[];
      final actuals = <double>[];
      for (int m = 1; m <= 12; m++) {
        labels.add(monthNames[m - 1]);
        final mt = _monthlyTargets.where((x) => x.ay == m).firstOrNull;
        targets.add(mt?.hedefTutar ?? 0.0);
        final act = sales
            .where((f) => f.tarih.month == m)
            .fold<double>(0.0, (s, f) => s + f.genelToplam);
        actuals.add(act);
      }
      final curIdx = (now.month - 1).clamp(0, 11);
      _goalLabels = labels;
      _goalTargets = targets;
      _goalActuals = actuals;
      hedefTutar = targets[curIdx];
      gerceklesenTutar = actuals[curIdx];
      return;
    }

    // Haftalık: Aktif ayın ISO haftaları
    final daysInMonth = DateTime(activeYear, now.month + 1, 0).day;
    final weeksInMonth = <int>[];
    for (int d = 1; d <= daysInMonth; d++) {
      final w = _isoWeekOfYear(DateTime(activeYear, now.month, d));
      if (!weeksInMonth.contains(w)) weeksInMonth.add(w);
    }
    final curMonthTarget = _monthlyTargets.where((x) => x.ay == now.month).firstOrNull;
    final fallbackWeekly = (curMonthTarget != null && weeksInMonth.isNotEmpty)
        ? (curMonthTarget.hedefTutar / weeksInMonth.length)
        : 0.0;

    final labels = <String>[];
    final targets = <double>[];
    final actuals = <double>[];
    for (final w in weeksInMonth) {
      labels.add('$w H');
      final wt = _weeklyTargets.where((x) => x.hafta == w).firstOrNull;
      final tVal = (wt != null && wt.hedefTutari > 0) ? wt.hedefTutari : fallbackWeekly;
      targets.add(tVal);
      final act = sales
          .where((f) => _isoWeekOfYear(f.tarih) == w)
          .fold<double>(0.0, (s, f) => s + f.genelToplam);
      actuals.add(act);
    }

    final currentWeek = _isoWeekOfYear(now);
    final curWeekIdx = weeksInMonth.indexOf(currentWeek);
    final idx = curWeekIdx >= 0 ? curWeekIdx : (weeksInMonth.isNotEmpty ? 0 : -1);
    _goalLabels = labels;
    _goalTargets = targets;
    _goalActuals = actuals;
    hedefTutar = idx >= 0 ? targets[idx] : 0.0;
    gerceklesenTutar = idx >= 0 ? actuals[idx] : 0.0;
  }

  @override
  Widget build(BuildContext context) {
    if (_activeSubView != null) {
      return _activeSubView!;
    }

    if (_isLoading) {
      return const Center(
        child: CircularProgressIndicator(color: Color(0xFF007AFF)),
      );
    }

    final netColor = netBakiye >= 0 ? const Color(0xFF10B981) : const Color(0xFFEF4444);
    final netPrefix = netBakiye >= 0 ? '+' : '';
    final completionRate = hedefTutar > 0
        ? math.min(100.0, (gerceklesenTutar / hedefTutar) * 100).toInt()
        : 0;
    final diff = gerceklesenTutar - hedefTutar;

    return LayoutBuilder(
      builder: (context, constraints) {
        final screenWidth = constraints.maxWidth;
        final screenHeight = constraints.maxHeight;
        // Masaüstü tam ekran düzeni: Ekranın tüm yüksekliğini doldurur, altta boşluk bırakmaz
        final isDesktopLayout = screenWidth >= 880 && screenHeight >= 450;

        Widget buildContent() {
          if (isDesktopLayout) {
            return Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _buildQuickActionsRow(isWide: true),
                  const SizedBox(height: 10),
                  _buildStatCardsRow(isWide: true, netColor: netColor, netPrefix: netPrefix),
                  const SizedBox(height: 10),
                  Expanded(
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Expanded(
                          flex: 6,
                          child: _buildGoalAndTargetCard(completionRate: completionRate, diff: diff),
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          flex: 4,
                          child: _buildRightTabsCard(),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            );
          } else {
            return SingleChildScrollView(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _buildQuickActionsRow(isWide: screenWidth >= 650),
                  const SizedBox(height: 10),
                  _buildStatCardsRow(isWide: screenWidth >= 700, netColor: netColor, netPrefix: netPrefix),
                  const SizedBox(height: 14),
                  if (screenWidth >= 900)
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          flex: 6,
                          child: SizedBox(
                            height: 480,
                            child: _buildGoalAndTargetCard(completionRate: completionRate, diff: diff),
                          ),
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          flex: 4,
                          child: SizedBox(
                            height: 480,
                            child: _buildRightTabsCard(),
                          ),
                        ),
                      ],
                    )
                  else ...[
                    SizedBox(
                      height: 460,
                      child: _buildGoalAndTargetCard(completionRate: completionRate, diff: diff),
                    ),
                    const SizedBox(height: 14),
                    SizedBox(
                      height: 440,
                      child: _buildRightTabsCard(),
                    ),
                  ],
                ],
              ),
            );
          }
        }

        return buildContent();
      },
    );
  }

  Widget _buildQuickActionsRow({required bool isWide}) {
    final alisBtn = _buildQuickActionButton(
      title: 'Alış',
      subtitle: 'Fatura Girişi',
      icon: CupertinoIcons.cart_fill,
      gradientColors: const [Color(0xFFEF4444), Color(0xFFDC2626)],
      onTap: () {
        setState(() {
          _activeSubView = FaturaSiparisDetayView(
            mode: 'Alış',
            onClose: () => setState(() => _activeSubView = null),
            onSaved: _loadDashboardData,
          );
        });
      },
    );

    final satisBtn = _buildQuickActionButton(
      title: 'Satış',
      subtitle: 'Yeni Satış',
      icon: CupertinoIcons.tag_fill,
      gradientColors: const [Color(0xFF10B981), Color(0xFF059669)],
      onTap: () {
        setState(() {
          _activeSubView = FaturaSiparisDetayView(
            mode: 'Satış',
            onClose: () => setState(() => _activeSubView = null),
            onSaved: _loadDashboardData,
          );
        });
      },
    );

    final siparisBtn = _buildQuickActionButton(
      title: 'Sipariş',
      subtitle: 'Sipariş Yaz',
      icon: CupertinoIcons.doc_text_fill,
      gradientColors: const [Color(0xFFF97316), Color(0xFFEA580C)],
      onTap: () {
        setState(() {
          _activeSubView = FaturaSiparisDetayView(
            mode: 'Sipariş',
            onClose: () => setState(() => _activeSubView = null),
            onSaved: _loadDashboardData,
          );
        });
      },
    );

    final teklifBtn = _buildQuickActionButton(
      title: 'Teklif',
      subtitle: 'Teklif Hazırla',
      icon: CupertinoIcons.tag,
      gradientColors: const [Color(0xFF007ACC), Color(0xFF005A9E)],
      onTap: () {
        setState(() {
          _activeSubView = FaturaSiparisDetayView(
            mode: 'Teklif',
            onClose: () => setState(() => _activeSubView = null),
            onSaved: _loadDashboardData,
          );
        });
      },
    );

    if (isWide) {
      return Row(
        children: [
          Expanded(child: alisBtn),
          const SizedBox(width: 10),
          Expanded(child: satisBtn),
          const SizedBox(width: 10),
          Expanded(child: siparisBtn),
          const SizedBox(width: 10),
          Expanded(child: teklifBtn),
        ],
      );
    } else {
      return Column(
        children: [
          Row(
            children: [
              Expanded(child: alisBtn),
              const SizedBox(width: 10),
              Expanded(child: satisBtn),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(child: siparisBtn),
              const SizedBox(width: 10),
              Expanded(child: teklifBtn),
            ],
          ),
        ],
      );
    }
  }

  Widget _buildStatCardsRow({
    required bool isWide,
    required Color netColor,
    required String netPrefix,
  }) {
    final ciroCard = _buildStatCard(
      title: 'Günlük Ciro',
      value: currencyFormat.format(gunlukCiro),
      icon: CupertinoIcons.money_dollar_circle_fill,
      color: const Color(0xFFFACC15),
      bgGlow: const Color(0x20FACC15),
    );

    final alacakCard = _buildStatCard(
      title: 'Toplam Alacak',
      value: currencyFormat.format(toplamAlacak),
      icon: CupertinoIcons.chart_bar_alt_fill,
      color: const Color(0xFF0EA5E9),
      bgGlow: const Color(0x200EA5E9),
    );

    final borcCard = _buildStatCard(
      title: 'Toplam Borç',
      value: currencyFormat.format(toplamBorc),
      icon: CupertinoIcons.exclamationmark_triangle_fill,
      color: const Color(0xFFEF4444),
      bgGlow: const Color(0x20EF4444),
    );

    final netCard = _buildStatCard(
      title: 'Net',
      value: '$netPrefix${currencyFormat.format(netBakiye)}',
      icon: CupertinoIcons.money_dollar,
      color: netColor,
      bgGlow: netColor.withValues(alpha: 0.15),
    );

    if (isWide) {
      return Row(
        children: [
          Expanded(child: ciroCard),
          const SizedBox(width: 12),
          Expanded(child: alacakCard),
          const SizedBox(width: 12),
          Expanded(child: borcCard),
          const SizedBox(width: 12),
          Expanded(child: netCard),
        ],
      );
    } else {
      return Column(
        children: [
          Row(
            children: [
              Expanded(child: ciroCard),
              const SizedBox(width: 10),
              Expanded(child: alacakCard),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(child: borcCard),
              const SizedBox(width: 10),
              Expanded(child: netCard),
            ],
          ),
        ],
      );
    }
  }

  Widget _buildGoalAndTargetCard({
    required int completionRate,
    required double diff,
  }) {
    final maxTarget = _goalTargets.isNotEmpty ? _goalTargets.reduce(math.max) : 0.0;
    final maxActual = _goalActuals.isNotEmpty ? _goalActuals.reduce(math.max) : 0.0;
    final calculatedMax = math.max(maxTarget, maxActual);
    final chartMaxY = calculatedMax <= 0 ? 100.0 : (calculatedMax * 1.15);
    final chartInterval = math.max(1.0, (chartMaxY / 4).ceilToDouble());

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: const Color(0xFF161B22),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFF262C38), width: 1.5),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Başlık ve Hafta / Ay Butonları (Wrap ile responsive)
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            runSpacing: 8,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 32,
                    height: 32,
                    decoration: BoxDecoration(
                      color: const Color(0xFF10B981).withValues(alpha: 0.15),
                      borderRadius: BorderRadius.circular(9),
                    ),
                    child: const Icon(CupertinoIcons.scope, color: Color(0xFF10B981), size: 18),
                  ),
                  const SizedBox(width: 8),
                  const Text(
                    'Hedef & Gerçekleşme',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 15,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ],
              ),
              Container(
                decoration: BoxDecoration(
                  color: const Color(0xFF212631),
                  borderRadius: BorderRadius.circular(8),
                ),
                padding: const EdgeInsets.all(3),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    _buildPeriodBtn('Hafta', _isWeeklyGoal, () => setState(() {
                      _isWeeklyGoal = true;
                      _recalculateGoalChart();
                    })),
                    _buildPeriodBtn('Ay', !_isWeeklyGoal, () => setState(() {
                      _isWeeklyGoal = false;
                      _recalculateGoalChart();
                    })),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),

          // Alt: Sol Apple Radial Ring + Sağ Çift Kolon Bar Grafiği (Responsive LayoutBuilder)
          Expanded(
            child: LayoutBuilder(
              builder: (context, cardConstraints) {
                final isNarrowCard = cardConstraints.maxWidth < 450;
                final ringWidth = isNarrowCard ? cardConstraints.maxWidth : 148.0;

                final ringWidget = Container(
                  width: ringWidth,
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.02),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: Colors.white10),
                  ),
                  child: Center(
                    child: SingleChildScrollView(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          SizedBox(
                            width: 85,
                            height: 85,
                            child: Stack(
                              alignment: Alignment.center,
                              children: [
                                SizedBox.expand(
                                  child: CircularProgressIndicator(
                                    value: 1.0,
                                    strokeWidth: 8,
                                    valueColor: AlwaysStoppedAnimation(Colors.white.withValues(alpha: 0.08)),
                                  ),
                                ),
                                SizedBox.expand(
                                  child: CircularProgressIndicator(
                                    value: (completionRate / 100.0).clamp(0.0, 1.0),
                                    strokeWidth: 8,
                                    strokeCap: StrokeCap.round,
                                    valueColor: const AlwaysStoppedAnimation(Color(0xFF10B981)),
                                  ),
                                ),
                                Column(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Text(
                                      '%$completionRate',
                                      style: const TextStyle(
                                        color: Colors.white,
                                        fontSize: 16,
                                        fontWeight: FontWeight.w900,
                                      ),
                                    ),
                                    const Text(
                                      'Tamamlandı',
                                      style: TextStyle(color: Colors.white54, fontSize: 9.5),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 12),

                          // Metrikler
                          _buildGoalMetricRow('Hedef:', '₺ ${currencyFormat.format(hedefTutar).replaceAll('₺', '').trim()}', const Color(0xFF10B981), Colors.white),
                          const SizedBox(height: 6),
                          _buildGoalMetricRow('Gerçekleşen:', '₺ ${currencyFormat.format(gerceklesenTutar).replaceAll('₺', '').trim()}', const Color(0xFFEF4444), const Color(0xFFEF4444)),
                          const SizedBox(height: 6),
                          _buildGoalMetricRow('Fark:', '₺ ${currencyFormat.format(diff).replaceAll('₺', '').trim()}', const Color(0xFFEF4444), const Color(0xFFEF4444)),
                        ],
                      ),
                    ),
                  ),
                );

                final chartWidget = Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Expanded(
                      child: BarChart(
                        BarChartData(
                          alignment: BarChartAlignment.spaceAround,
                          maxY: chartMaxY,
                          gridData: FlGridData(
                            show: true,
                            drawVerticalLine: false,
                            horizontalInterval: chartInterval,
                            getDrawingHorizontalLine: (value) => FlLine(
                              color: Colors.white.withValues(alpha: 0.08),
                              strokeWidth: 1,
                            ),
                          ),
                          titlesData: FlTitlesData(
                            show: true,
                            topTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
                            rightTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
                            leftTitles: AxisTitles(
                              sideTitles: SideTitles(
                                showTitles: true,
                                reservedSize: 42,
                                interval: chartInterval,
                                getTitlesWidget: (val, _) {
                                  String label;
                                  if (val >= 1000000) {
                                    label = '${(val / 1000000).toStringAsFixed(1)}M';
                                  } else if (val >= 1000) {
                                    label = '${(val / 1000).toStringAsFixed(0)}K';
                                  } else {
                                    label = '${val.toInt()}';
                                  }
                                  return Text(
                                    '$label ₺',
                                    style: const TextStyle(color: Colors.white38, fontSize: 10),
                                  );
                                },
                              ),
                            ),
                            bottomTitles: AxisTitles(
                              sideTitles: SideTitles(
                                showTitles: true,
                                getTitlesWidget: (val, _) {
                                  if (val.toInt() >= 0 && val.toInt() < _goalLabels.length) {
                                    return Padding(
                                      padding: const EdgeInsets.only(top: 6),
                                      child: Text(
                                        _goalLabels[val.toInt()],
                                        style: const TextStyle(color: Colors.white54, fontSize: 10),
                                      ),
                                    );
                                  }
                                  return const SizedBox.shrink();
                                },
                              ),
                            ),
                          ),
                          borderData: FlBorderData(show: false),
                          barGroups: List.generate(
                            _goalLabels.length,
                            (i) => _buildBarGroup(
                              i,
                              i < _goalTargets.length ? _goalTargets[i] : 0.0,
                              i < _goalActuals.length ? _goalActuals[i] : 0.0,
                            ),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 8),

                    // Lejant
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        _buildLegendItem('Hedef', const Color(0xFF10B981)),
                        const SizedBox(width: 16),
                        _buildLegendItem('Gerçekleşen', const Color(0xFFEF4444)),
                      ],
                    ),
                  ],
                );

                if (isNarrowCard) {
                  return Column(
                    children: [
                      SizedBox(height: 150, child: ringWidget),
                      const SizedBox(height: 10),
                      Expanded(child: chartWidget),
                    ],
                  );
                }

                return Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    ringWidget,
                    const SizedBox(width: 14),
                    Expanded(child: chartWidget),
                  ],
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildRightTabsCard() {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xFF161B22),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFF262C38), width: 1.5),
      ),
      child: Column(
        children: [
          // Sekme Başlıkları
          Row(
            children: [
              _buildRightTabHeader('Son İşlemler', 0),
              const SizedBox(width: 12),
              _buildRightTabHeader('Alacak Takibi', 1),
              const SizedBox(width: 12),
              _buildRightTabHeader('Borç Takibi', 2),
            ],
          ),
          const Divider(color: Colors.white12, height: 16),

          // Sekme İçerik Listesi
          Expanded(
            child: _buildActiveTabContent(),
          ),
        ],
      ),
    );
  }

  Widget _buildQuickActionButton({
    required String title,
    required String subtitle,
    required IconData icon,
    required List<Color> gradientColors,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(14),
      child: Container(
        height: 62,
        padding: const EdgeInsets.symmetric(horizontal: 14),
        decoration: BoxDecoration(
          gradient: LinearGradient(
            colors: gradientColors,
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
          borderRadius: BorderRadius.circular(14),
          boxShadow: [
            BoxShadow(
              color: gradientColors.first.withValues(alpha: 0.35),
              blurRadius: 8,
              offset: const Offset(0, 3),
            ),
          ],
        ),
        child: Row(
          children: [
            Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.25),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(icon, color: Colors.white, size: 20),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 15,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                  Text(
                    subtitle,
                    style: TextStyle(
                      color: Colors.white.withValues(alpha: 0.9),
                      fontSize: 10.5,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildStatCard({
    required String title,
    required String value,
    required IconData icon,
    required Color color,
    required Color bgGlow,
  }) {
    return Container(
      height: 68,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
      decoration: BoxDecoration(
        color: const Color(0xFF161B22),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: color.withValues(alpha: 0.6), width: 1.5),
        boxShadow: [
          BoxShadow(
            color: bgGlow,
            blurRadius: 10,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Row(
        children: [
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              color: bgGlow,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(icon, color: color, size: 20),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  value,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 17,
                    fontWeight: FontWeight.w900,
                    letterSpacing: -0.3,
                  ),
                ),
                Text(
                  title,
                  style: TextStyle(
                    color: color,
                    fontSize: 11,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildPeriodBtn(String label, bool isSelected, VoidCallback onTap) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(6),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
        decoration: BoxDecoration(
          color: isSelected ? const Color(0xFF007AFF) : Colors.transparent,
          borderRadius: BorderRadius.circular(6),
        ),
        child: Text(
          label,
          style: TextStyle(
            color: isSelected ? Colors.white : Colors.white60,
            fontSize: 12,
            fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
          ),
        ),
      ),
    );
  }

  Widget _buildGoalMetricRow(String label, String value, Color dotColor, Color valueColor) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Row(
          children: [
            Container(width: 7, height: 7, decoration: BoxDecoration(color: dotColor, shape: BoxShape.circle)),
            const SizedBox(width: 6),
            Text(label, style: const TextStyle(color: Colors.white60, fontSize: 11)),
          ],
        ),
        Text(value, style: TextStyle(color: valueColor, fontSize: 11, fontWeight: FontWeight.bold)),
      ],
    );
  }

  BarChartGroupData _buildBarGroup(int x, double val1, double val2) {
    return BarChartGroupData(
      x: x,
      barRods: [
        BarChartRodData(
          toY: val1,
          color: const Color(0xFF10B981),
          width: 8,
          borderRadius: BorderRadius.circular(2),
        ),
        BarChartRodData(
          toY: val2,
          color: const Color(0xFFEF4444),
          width: 8,
          borderRadius: BorderRadius.circular(2),
        ),
      ],
    );
  }

  Widget _buildLegendItem(String text, Color color) {
    return Row(
      children: [
        Container(width: 8, height: 8, decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(2))),
        const SizedBox(width: 6),
        Text(text, style: const TextStyle(color: Colors.white60, fontSize: 11)),
      ],
    );
  }

  Widget _buildRightTabHeader(String text, int tabIndex) {
    final isSelected = _activeRightTab == tabIndex;
    return InkWell(
      onTap: () => setState(() => _activeRightTab = tabIndex),
      child: Container(
        padding: const EdgeInsets.only(bottom: 6),
        decoration: BoxDecoration(
          border: Border(
            bottom: BorderSide(
              color: isSelected ? const Color(0xFF007AFF) : Colors.transparent,
              width: 2.5,
            ),
          ),
        ),
        child: Text(
          text,
          style: TextStyle(
            color: isSelected ? Colors.white : Colors.white54,
            fontWeight: isSelected ? FontWeight.w900 : FontWeight.normal,
            fontSize: 13,
          ),
        ),
      ),
    );
  }

  Widget _buildActiveTabContent() {
    if (_activeRightTab == 0) {
      if (recentTransactions.isEmpty) {
        return const Center(child: Text('Henüz işlem bulunmuyor.', style: TextStyle(color: Colors.white38, fontSize: 12)));
      }
      return ListView.separated(
        itemCount: recentTransactions.length,
        separatorBuilder: (_, __) => const SizedBox(height: 8),
        itemBuilder: (context, idx) {
          final f = recentTransactions[idx];
          return Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: const Color(0xFF10141A),
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: Colors.white10),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(f.faturaNo, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 12)),
                    Text(f.cariUnvan, style: const TextStyle(color: Colors.white60, fontSize: 11)),
                  ],
                ),
                Text(
                  '${currencyFormat.format(f.genelToplam)}',
                  style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 13),
                ),
              ],
            ),
          );
        },
      );
    } else if (_activeRightTab == 1) {
      if (riskyCaris.isEmpty) {
        return const Center(child: Text('Alacaklı cari bulunmuyor.', style: TextStyle(color: Colors.white38, fontSize: 12)));
      }
      return ListView.separated(
        itemCount: riskyCaris.length,
        separatorBuilder: (_, __) => const SizedBox(height: 8),
        itemBuilder: (context, idx) {
          final c = riskyCaris[idx];
          return Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: const Color(0xFF10141A),
              borderRadius: BorderRadius.circular(8),
              border: const Border(left: BorderSide(color: Color(0xFF0EA5E9), width: 3)),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(c.unvan, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 12)),
                Text(
                  '${currencyFormat.format(c.bakiye)}',
                  style: const TextStyle(color: Color(0xFF0EA5E9), fontWeight: FontWeight.bold, fontSize: 13),
                ),
              ],
            ),
          );
        },
      );
    } else {
      if (payableCaris.isEmpty) {
        return const Center(child: Text('Borçlu cari bulunmuyor.', style: TextStyle(color: Colors.white38, fontSize: 12)));
      }
      return ListView.separated(
        itemCount: payableCaris.length,
        separatorBuilder: (_, __) => const SizedBox(height: 8),
        itemBuilder: (context, idx) {
          final c = payableCaris[idx];
          return Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: const Color(0xFF10141A),
              borderRadius: BorderRadius.circular(8),
              border: const Border(left: BorderSide(color: Color(0xFFEF4444), width: 3)),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(c.unvan, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 12)),
                Text(
                  '${currencyFormat.format(c.bakiye.abs())}',
                  style: const TextStyle(color: Color(0xFFEF4444), fontWeight: FontWeight.bold, fontSize: 13),
                ),
              ],
            ),
          );
        },
      );
    }
  }
}
