import 'dart:math' as math;
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:intl/intl.dart';
import '../../core/models/app_models.dart';
import '../../core/services/supabase_service.dart';

// MASAÜSTÜ BİREBİR: ButcePlanlamaView.axaml & ButcePlanlamaViewModel.cs Klonu
class AylikPlanItem {
  final int ayIndex; // 1 - 12
  final String ayAdi;
  double hedef;
  double gerceklesen;

  AylikPlanItem({
    required this.ayIndex,
    required this.ayAdi,
    required this.hedef,
    required this.gerceklesen,
  });

  double get fark => gerceklesen - hedef;
  double get yuzde => hedef > 0 ? (gerceklesen / hedef * 100) : 0;
  Color get renk => yuzde >= 100
      ? const Color(0xFF10B981)
      : (yuzde >= 70 ? const Color(0xFF3B82F6) : const Color(0xFFEF4444));
}

class HaftalikPlanItem {
  final int haftaNo; // ISO Week 1 - 53
  final String haftaAdi;
  double hedef;
  double gerceklesen;

  HaftalikPlanItem({
    required this.haftaNo,
    required this.haftaAdi,
    required this.hedef,
    required this.gerceklesen,
  });

  double get fark => gerceklesen - hedef;
  double get yuzde => hedef > 0 ? (gerceklesen / hedef * 100) : 0;
  Color get renk => yuzde >= 100
      ? const Color(0xFF10B981)
      : (yuzde >= 70
          ? const Color(0xFF3B82F6)
          : (yuzde >= 50 ? const Color(0xFFF59E0B) : const Color(0xFFEF4444)));
}

class ButcePlanlamaView extends StatefulWidget {
  final List<Fatura>? faturalar;
  final VoidCallback? onBudgetSaved;

  const ButcePlanlamaView({super.key, this.faturalar, this.onBudgetSaved});

  @override
  State<ButcePlanlamaView> createState() => _ButcePlanlamaViewState();
}

class _ButcePlanlamaViewState extends State<ButcePlanlamaView> {
  final SupabaseService _db = SupabaseService();
  final NumberFormat _currFormat =
      NumberFormat.currency(locale: 'tr_TR', symbol: '₺', decimalDigits: 0);

  final List<int> _availableYears = [2024, 2025, 2026, 2027];
  int _selectedYear = 2026;

  bool _isEditMode = false;
  bool _isLoading = true;
  bool _isSaving = false;
  String _statusMessage = '';

  double _yillikHedef = 12000000;
  List<AylikPlanItem> _aylikPlanlar = [];
  AylikPlanItem? _selectedAylikPlan;
  List<HaftalikPlanItem> _haftalikPlanlar = [];
  List<Fatura> _cachedInvoices = [];
  List<HaftalikSatisHedefi> _cachedWeeklyDb = [];

  final List<String> _ayAdlari = [
    'Ocak', 'Şubat', 'Mart', 'Nisan', 'Mayıs', 'Haziran',
    'Temmuz', 'Ağustos', 'Eylül', 'Ekim', 'Kasım', 'Aralık',
  ];

  late TextEditingController _yillikHedefCtrl;
  final Map<int, TextEditingController> _monthlyControllers = {};

  @override
  void initState() {
    super.initState();
    _selectedYear = _db.currentFiscalYear;
    _yillikHedefCtrl = TextEditingController(text: _yillikHedef.toStringAsFixed(0));
    _loadData();
  }

  @override
  void dispose() {
    _yillikHedefCtrl.dispose();
    for (final c in _monthlyControllers.values) {
      c.dispose();
    }
    super.dispose();
  }

  // ISO Standartlarına Göre Hafta ve Ay Eşleştirmeleri (Avalonia Paritesi)
  int _isoWeekOfYear(DateTime date) {
    final dayOfYear = int.parse(DateFormat('D').format(date));
    final woy = ((dayOfYear - date.weekday + 10) / 7).floor();
    if (woy < 1) return 52;
    if (woy > 52) return 52;
    return woy;
  }

  int _getWeeksInYear(int year) {
    final dec28 = DateTime(year, 12, 28);
    final dayOfYear = int.parse(DateFormat('D').format(dec28));
    return ((dayOfYear - dec28.weekday + 10) / 7).floor();
  }

  DateTime _isoWeekToDateTime(int year, int week, int weekday) {
    final jan4 = DateTime(year, 1, 4);
    final jan4Weekday = jan4.weekday;
    final firstMonday = jan4.subtract(Duration(days: jan4Weekday - 1));
    return firstMonday.add(Duration(days: (week - 1) * 7 + (weekday - 1)));
  }

  List<int> _getWeeksInMonth(int year, int month) {
    final weeks = <int>[];
    final totalWeeks = _getWeeksInYear(year);
    for (int w = 1; w <= totalWeeks; w++) {
      final thursday = _isoWeekToDateTime(year, w, 4);
      if (thursday.month == month && thursday.year == year) {
        weeks.add(w);
      }
    }
    return weeks;
  }

  Future<void> _loadData() async {
    setState(() => _isLoading = true);

    try {
      // 1. Faturaları Al (Gerçekleşen Satış Ciroları)
      _cachedInvoices = widget.faturalar ?? [];
      if (_cachedInvoices.isEmpty) {
        _cachedInvoices = await _db.fetchFaturalar();
      }

      // 2. Supabase'den Kayıtlı Hedefleri Al
      final savedMonthly = await _db.fetchSatisHedefleri(_selectedYear);
      _cachedWeeklyDb = await _db.fetchHaftalikSatisHedefleri(_selectedYear);
      final savedAnnual = await _db.fetchYillikSatisHedefi(_selectedYear);

      // Satış faturalarından aylık ciroları topla
      final monthlyActuals = List<double>.filled(12, 0.0);
      for (final inv in _cachedInvoices) {
        final t = inv.turu.toLowerCase();
        if (inv.tarih.year == _selectedYear &&
            t.contains('sat') &&
            !t.contains('iade')) {
          final mIdx = inv.tarih.month - 1;
          if (mIdx >= 0 && mIdx < 12) {
            monthlyActuals[mIdx] += inv.genelToplam;
          }
        }
      }

      // 12 Aylık Plan Listesini Oluştur
      final list = <AylikPlanItem>[];
      double totalMonthlyTargets = 0.0;

      for (int i = 0; i < 12; i++) {
        final ayNo = i + 1;
        final targetRec = savedMonthly.where((t) => t.ay == ayNo).firstOrNull;
        final target = (targetRec != null && targetRec.hedefTutar > 0)
            ? targetRec.hedefTutar
            : 0.0;

        totalMonthlyTargets += target;

        list.add(AylikPlanItem(
          ayIndex: ayNo,
          ayAdi: _ayAdlari[i],
          hedef: target,
          gerceklesen: monthlyActuals[i],
        ));

        _monthlyControllers[ayNo] =
            TextEditingController(text: target > 0 ? target.toStringAsFixed(0) : '0');
      }

      _aylikPlanlar = list;
      _yillikHedef = (savedAnnual != null && savedAnnual > 0)
          ? savedAnnual
          : (totalMonthlyTargets > 0 ? totalMonthlyTargets : 12000000.0);
      _yillikHedefCtrl.text = _yillikHedef.toStringAsFixed(0);

      // Seçili ayı aktif aya ya da Ocak'a ayarla
      final curMonth = DateTime.now().month;
      final targetMonthItem = _aylikPlanlar.firstWhere(
        (m) => m.ayIndex == curMonth,
        orElse: () => _aylikPlanlar.first,
      );
      _selectMonth(targetMonthItem);
    } catch (e) {
      debugPrint('[ButcePlanlamaView] Load error: $e');
    } finally {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  void _selectMonth(AylikPlanItem monthItem) {
    setState(() {
      _selectedAylikPlan = monthItem;

      final weeksInMonth = _getWeeksInMonth(_selectedYear, monthItem.ayIndex);
      final weeksList = <HaftalikPlanItem>[];

      final sales = _cachedInvoices.where((inv) {
        final t = inv.turu.toLowerCase();
        return inv.tarih.year == _selectedYear &&
            t.contains('sat') &&
            !t.contains('iade');
      }).toList();

      final autoPerWeek = weeksInMonth.isNotEmpty
          ? (monthItem.hedef / weeksInMonth.length)
          : 0.0;

      for (final wk in weeksInMonth) {
        final dbWk = _cachedWeeklyDb.where((w) => w.hafta == wk).firstOrNull;
        final wkTarget = (dbWk != null && dbWk.hedefTutari > 0)
            ? dbWk.hedefTutari
            : autoPerWeek;

        final startOfWeek = _isoWeekToDateTime(_selectedYear, wk, 1);
        final endOfWeek = startOfWeek.add(const Duration(days: 6));
        final startFmt = DateFormat('dd MMM', 'tr_TR').format(startOfWeek);
        final endFmt = DateFormat('dd MMM', 'tr_TR').format(endOfWeek);
        final haftaAdi = '$wk. Hafta ($startFmt - $endFmt)';

        final wkActual = sales
            .where((f) => _isoWeekOfYear(f.tarih) == wk)
            .fold<double>(0.0, (acc, f) => acc + f.genelToplam);

        weeksList.add(HaftalikPlanItem(
          haftaNo: wk,
          haftaAdi: haftaAdi,
          hedef: wkTarget,
          gerceklesen: wkActual,
        ));
      }

      _haftalikPlanlar = weeksList;
    });
  }

  double get _yillikGerceklesen =>
      _aylikPlanlar.fold(0.0, (acc, item) => acc + item.gerceklesen);

  double get _yillikYuzde =>
      _yillikHedef > 0 ? (_yillikGerceklesen / _yillikHedef * 100) : 0;

  void _otomatikDoldur() {
    final aylikBolum = _yillikHedef / 12;
    setState(() {
      for (final item in _aylikPlanlar) {
        item.hedef = aylikBolum;
        _monthlyControllers[item.ayIndex]?.text = aylikBolum.toStringAsFixed(0);
      }
      if (_selectedAylikPlan != null) {
        _selectMonth(_selectedAylikPlan!);
      }
      _statusMessage = 'Yıllık hedef aylara ve haftalara eşit dağıtıldı.';
    });
  }

  Future<void> _kaydetAylikPlanlar() async {
    if (_isSaving) return;
    setState(() {
      _isSaving = true;
      _statusMessage = 'Kayıt Başlatılıyor...';
    });

    try {
      // 1. Yıllık Hedefi Kaydet
      await _db.saveYillikSatisHedefi(
        yil: _selectedYear,
        hedefTutari: _yillikHedef,
        aciklama: '$_selectedYear Yılı Bütçe Planı',
      );

      // 2. 12 Aylık Hedefi Kaydet
      int count = 0;
      for (final item in _aylikPlanlar) {
        count++;
        setState(() => _statusMessage = 'Kaydediliyor: ${item.ayAdi} ($count/12)...');

        await _db.saveSatisHedefi(SatisHedefi(
          id: '',
          uuid: 'SH-$_selectedYear-${item.ayIndex}',
          maliYil: _selectedYear,
          ay: item.ayIndex,
          hedefTutar: item.hedef,
          gerceklesenTutar: item.gerceklesen,
        ));

        // 3. Haftalık Alt Dağıtımı Kaydet
        final weeks = _getWeeksInMonth(_selectedYear, item.ayIndex);
        if (weeks.isNotEmpty) {
          final perWeek = item.hedef / weeks.length;
          for (final wk in weeks) {
            await _db.saveHaftalikSatisHedefi(HaftalikSatisHedefi(
              id: '',
              uuid: 'HSH-$_selectedYear-$wk',
              yil: _selectedYear,
              hafta: wk,
              hedefTutari: perWeek,
            ));
          }
        }
      }

      setState(() {
        _isEditMode = false;
        _statusMessage = 'Kayıt Başarılı!';
      });

      widget.onBudgetSaved?.call();

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Bütçe hedefleri başarıyla kaydedildi ve senkronize edildi.'),
            backgroundColor: Color(0xFF10B981),
            duration: Duration(seconds: 3),
          ),
        );
      }

      await Future.delayed(const Duration(milliseconds: 500));
      await _loadData();
    } catch (e) {
      setState(() => _statusMessage = 'HATA: $e');
      debugPrint('[ButcePlanlamaView] Save error: $e');
    } finally {
      if (mounted) {
        setState(() => _isSaving = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final screenWidth = constraints.maxWidth;
        final isCompact = screenWidth < 950;

        return SingleChildScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // 1. Üst Başlık & Yıllık Özet Kartı (Avalonia ButcePlanlamaView.axaml Birebir)
              _buildHeaderSection(isCompact),
              const SizedBox(height: 16),

              // 2. Ana İçerik: Sol 12 Ay Tablosu & Sağ Trend Grafiği + Haftalık Detay
              if (_isLoading)
                const Center(
                  child: Padding(
                    padding: EdgeInsets.all(40),
                    child: CircularProgressIndicator(color: Color(0xFF007AFF)),
                  ),
                )
              else if (isCompact) ...[
                // Kompakt Düzen (Alt alta)
                _buildAylikTableCard(),
                const SizedBox(height: 16),
                _buildChartCard(),
                const SizedBox(height: 16),
                _buildHaftalikTableCard(),
              ] else ...[
                // Geniş Ekran Düzeni (Yan yana: Sol 4 flex, Sağ 6 flex)
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      flex: 4,
                      child: _buildAylikTableCard(),
                    ),
                    const SizedBox(width: 16),
                    Expanded(
                      flex: 6,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          _buildChartCard(),
                          const SizedBox(height: 16),
                          _buildHaftalikTableCard(),
                        ],
                      ),
                    ),
                  ],
                ),
              ],
            ],
          ),
        );
      },
    );
  }

  // 1. Header (Mali Yıl Seçici + Büyük Metrik Kutusu + Aksiyonlar)
  Widget _buildHeaderSection(bool isCompact) {
    final titleBlock = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 48,
          height: 48,
          decoration: BoxDecoration(
            color: const Color(0x2660A5FA),
            borderRadius: BorderRadius.circular(12),
          ),
          child: const Icon(CupertinoIcons.chart_bar_square_fill,
              color: Color(0xFF60A5FA), size: 26),
        ),
        const SizedBox(width: 14),
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text(
              'Bütçe Planlama Merkezi',
              style: TextStyle(
                color: Colors.white,
                fontSize: 18,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 3),
            Row(
              children: [
                const Text('Mali Yıl: ',
                    style: TextStyle(color: Color(0xFF9CA3AF), fontSize: 12)),
                Container(
                  height: 28,
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  decoration: BoxDecoration(
                    color: const Color(0xFF161B22),
                    borderRadius: BorderRadius.circular(6),
                    border: Border.all(color: const Color(0xFF30363D)),
                  ),
                  child: DropdownButtonHideUnderline(
                    child: DropdownButton<int>(
                      value: _selectedYear,
                      dropdownColor: const Color(0xFF161B22),
                      style: const TextStyle(
                          color: Colors.white,
                          fontSize: 12,
                          fontWeight: FontWeight.bold),
                      items: _availableYears
                          .map((y) => DropdownMenuItem(value: y, child: Text('$y')))
                          .toList(),
                      onChanged: (v) {
                        if (v != null) {
                          setState(() => _selectedYear = v);
                          _loadData();
                        }
                      },
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ],
    );

    final summaryBox = Container(
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
      decoration: BoxDecoration(
        color: const Color(0x11FFFFFF),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0x22FFFFFF)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text('YILLIK HEDEF',
                  style: TextStyle(
                      color: Color(0xFF9CA3AF),
                      fontSize: 10.5,
                      fontWeight: FontWeight.bold)),
              const SizedBox(height: 3),
              _isEditMode
                  ? SizedBox(
                      width: 140,
                      height: 32,
                      child: TextField(
                        controller: _yillikHedefCtrl,
                        style: const TextStyle(
                            color: Colors.white,
                            fontSize: 16,
                            fontWeight: FontWeight.bold),
                        keyboardType: TextInputType.number,
                        onChanged: (v) {
                          final d = double.tryParse(v);
                          if (d != null) setState(() => _yillikHedef = d);
                        },
                        decoration: InputDecoration(
                          contentPadding:
                              const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                          filled: true,
                          fillColor: const Color(0xFF0D1117),
                          border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(6)),
                        ),
                      ),
                    )
                  : Text(
                      _currFormat.format(_yillikHedef),
                      style: const TextStyle(
                          color: Colors.white,
                          fontSize: 20,
                          fontWeight: FontWeight.bold),
                    ),
            ],
          ),
          const SizedBox(width: 24),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text('GERÇEKLEŞEN',
                  style: TextStyle(
                      color: Color(0xFF9CA3AF),
                      fontSize: 10.5,
                      fontWeight: FontWeight.bold)),
              const SizedBox(height: 3),
              Text(
                _currFormat.format(_yillikGerceklesen),
                style: const TextStyle(
                    color: Color(0xFF10B981),
                    fontSize: 20,
                    fontWeight: FontWeight.bold),
              ),
            ],
          ),
          const SizedBox(width: 20),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
            decoration: BoxDecoration(
              color: const Color(0x20FFFFFF),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Text(
              '%${_yillikYuzde.toStringAsFixed(1)}',
              style: const TextStyle(
                  color: Color(0xFFF59E0B),
                  fontSize: 16,
                  fontWeight: FontWeight.bold),
            ),
          ),
        ],
      ),
    );

    final actions = Wrap(
      spacing: 8,
      runSpacing: 8,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        if (!_isEditMode)
          ElevatedButton.icon(
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFF007AFF),
              foregroundColor: Colors.white,
              minimumSize: const Size(140, 38),
              shape:
                  RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
            ),
            onPressed: () => setState(() => _isEditMode = true),
            icon: const Icon(CupertinoIcons.pencil, size: 15),
            label: const Text('Hedefleri Düzenle',
                style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
          )
        else ...[
          ElevatedButton.icon(
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFF007AFF),
              foregroundColor: Colors.white,
              minimumSize: const Size(130, 38),
              shape:
                  RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
            ),
            onPressed: _otomatikDoldur,
            icon: const Icon(CupertinoIcons.wand_stars, size: 15),
            label: const Text('Otomatik Doldur',
                style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600)),
          ),
          ElevatedButton.icon(
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFF10B981),
              foregroundColor: Colors.white,
              minimumSize: const Size(100, 38),
              shape:
                  RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
            ),
            onPressed: _isSaving ? null : _kaydetAylikPlanlar,
            icon: _isSaving
                ? const SizedBox(
                    width: 14,
                    height: 14,
                    child: CircularProgressIndicator(
                        strokeWidth: 2, color: Colors.white),
                  )
                : const Icon(CupertinoIcons.checkmark_alt, size: 15),
            label: Text(_isSaving ? 'Kaydediliyor' : 'Kaydet',
                style: const TextStyle(
                    fontSize: 11, fontWeight: FontWeight.bold)),
          ),
          TextButton(
            onPressed: () {
              setState(() {
                _isEditMode = false;
                _statusMessage = '';
              });
              _loadData();
            },
            child: const Text('İptal',
                style: TextStyle(color: Colors.white70, fontSize: 12)),
          ),
        ],
        if (_statusMessage.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(left: 6),
            child: Text(
              _statusMessage,
              style: const TextStyle(
                  color: Color(0xFFF59E0B),
                  fontSize: 11,
                  fontWeight: FontWeight.bold),
            ),
          ),
      ],
    );

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: const Color(0xFF161B22),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFF30363D)),
      ),
      child: isCompact
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                titleBlock,
                const SizedBox(height: 14),
                summaryBox,
                const SizedBox(height: 14),
                actions,
              ],
            )
          : Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                titleBlock,
                summaryBox,
                actions,
              ],
            ),
    );
  }

  // 2. Sol 12 Aylık Hedef ve Gerçekleşme Tablosu
  Widget _buildAylikTableCard() {
    return Container(
      decoration: BoxDecoration(
        color: const Color(0xFF161B22),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFF30363D)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.all(14),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text(
                  '12 Aylık Satış Hedef Matrisi',
                  style: TextStyle(
                      color: Colors.white,
                      fontSize: 14,
                      fontWeight: FontWeight.bold),
                ),
                Text(
                  _isEditMode ? 'DÜZENLEME MODU' : 'Bir ay seçin',
                  style: TextStyle(
                    color: _isEditMode
                        ? const Color(0xFFEF4444)
                        : const Color(0xFF9CA3AF),
                    fontSize: 11,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ],
            ),
          ),
          const Divider(height: 1, color: Color(0xFF30363D)),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: DataTable(
              headingRowColor: WidgetStateProperty.all(const Color(0xFF0D1117)),
              headingRowHeight: 38,
              dataRowMinHeight: 38,
              dataRowMaxHeight: 44,
              horizontalMargin: 12,
              columnSpacing: 16,
              columns: const [
                DataColumn(
                    label: Text('AY',
                        style: TextStyle(
                            color: Colors.white70,
                            fontSize: 11,
                            fontWeight: FontWeight.bold))),
                DataColumn(
                    label: Text('HEDEF',
                        style: TextStyle(
                            color: Colors.white70,
                            fontSize: 11,
                            fontWeight: FontWeight.bold))),
                DataColumn(
                    label: Text('GERÇEKLEŞEN',
                        style: TextStyle(
                            color: Colors.white70,
                            fontSize: 11,
                            fontWeight: FontWeight.bold))),
                DataColumn(
                    label: Text('DURUM',
                        style: TextStyle(
                            color: Colors.white70,
                            fontSize: 11,
                            fontWeight: FontWeight.bold))),
              ],
              rows: _aylikPlanlar.map((item) {
                final isSelected = _selectedAylikPlan?.ayIndex == item.ayIndex;

                return DataRow(
                  selected: isSelected,
                  color: isSelected
                      ? WidgetStateProperty.all(const Color(0x223B82F6))
                      : null,
                  onSelectChanged: (_) => _selectMonth(item),
                  cells: [
                    DataCell(Text(item.ayAdi,
                        style: TextStyle(
                            color: isSelected
                                ? const Color(0xFF60A5FA)
                                : Colors.white,
                            fontSize: 12,
                            fontWeight: FontWeight.bold))),
                    DataCell(
                      _isEditMode
                          ? SizedBox(
                              width: 100,
                              height: 30,
                              child: TextField(
                                controller: _monthlyControllers[item.ayIndex],
                                style: const TextStyle(
                                    color: Colors.white, fontSize: 12),
                                keyboardType: TextInputType.number,
                                onChanged: (v) {
                                  final d = double.tryParse(v);
                                  if (d != null) {
                                    item.hedef = d;
                                    _yillikHedef = _aylikPlanlar.fold(
                                        0.0, (acc, x) => acc + x.hedef);
                                    _yillikHedefCtrl.text =
                                        _yillikHedef.toStringAsFixed(0);
                                    setState(() {});
                                  }
                                },
                                decoration: const InputDecoration(
                                  contentPadding: EdgeInsets.symmetric(
                                      horizontal: 6, vertical: 4),
                                  filled: true,
                                  fillColor: Color(0xFF0D1117),
                                  border: OutlineInputBorder(),
                                ),
                              ),
                            )
                          : Text(_currFormat.format(item.hedef),
                              style: const TextStyle(
                                  color: Colors.white70, fontSize: 12)),
                    ),
                    DataCell(Text(_currFormat.format(item.gerceklesen),
                        style: const TextStyle(
                            color: Color(0xFF10B981),
                            fontSize: 12,
                            fontWeight: FontWeight.bold))),
                    DataCell(
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 6, vertical: 2),
                        decoration: BoxDecoration(
                          color: item.renk.withOpacity(0.18),
                          borderRadius: BorderRadius.circular(4),
                        ),
                        child: Text(
                          '%${item.yuzde.toStringAsFixed(0)}',
                          style: TextStyle(
                              color: item.renk,
                              fontWeight: FontWeight.bold,
                              fontSize: 10.5),
                        ),
                      ),
                    ),
                  ],
                );
              }).toList(),
            ),
          ),
        ],
      ),
    );
  }

  // 3. Sağ Trend Grafiği (Hedef vs Gerçekleşen)
  Widget _buildChartCard() {
    final maxTarget = _aylikPlanlar.isNotEmpty
        ? _aylikPlanlar.map((e) => e.hedef).reduce(math.max)
        : 0.0;
    final maxActual = _aylikPlanlar.isNotEmpty
        ? _aylikPlanlar.map((e) => e.gerceklesen).reduce(math.max)
        : 0.0;
    final calculatedMax = math.max(maxTarget, maxActual);
    final chartMaxY = calculatedMax <= 0 ? 100.0 : (calculatedMax * 1.2);
    final chartInterval = math.max(1.0, (chartMaxY / 4).ceilToDouble());

    return Container(
      height: 280,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: const Color(0xFF161B22),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFF30363D)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text(
                'Hedef & Gerçekleşme Trendi',
                style: TextStyle(
                    color: Colors.white,
                    fontSize: 14,
                    fontWeight: FontWeight.bold),
              ),
              Row(
                children: [
                  _buildLegendItem('Hedef', const Color(0xFF60A5FA)),
                  const SizedBox(width: 14),
                  _buildLegendItem('Gerçekleşen', const Color(0xFF10B981)),
                ],
              ),
            ],
          ),
          const SizedBox(height: 12),
          Expanded(
            child: BarChart(
              BarChartData(
                alignment: BarChartAlignment.spaceAround,
                maxY: chartMaxY,
                barTouchData: BarTouchData(
                  touchTooltipData: BarTouchTooltipData(
                    getTooltipItem: (group, groupIndex, rod, rodIndex) {
                      final month = _ayAdlari[groupIndex];
                      final isTarget = rodIndex == 0;
                      return BarTooltipItem(
                        '$month\n${isTarget ? "Hedef" : "Gerçekleşen"}: ${_currFormat.format(rod.toY)}',
                        const TextStyle(color: Colors.white, fontSize: 11),
                      );
                    },
                  ),
                ),
                titlesData: FlTitlesData(
                  show: true,
                  bottomTitles: AxisTitles(
                    sideTitles: SideTitles(
                      showTitles: true,
                      getTitlesWidget: (val, meta) {
                        final idx = val.toInt();
                        if (idx >= 0 && idx < 12) {
                          return Padding(
                            padding: const EdgeInsets.only(top: 4),
                            child: Text(
                              _ayAdlari[idx].substring(0, 3),
                              style: const TextStyle(
                                  color: Colors.white60, fontSize: 10),
                            ),
                          );
                        }
                        return const SizedBox();
                      },
                    ),
                  ),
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
                          style: const TextStyle(
                              color: Colors.white38, fontSize: 9.5),
                        );
                      },
                    ),
                  ),
                  rightTitles: const AxisTitles(
                      sideTitles: SideTitles(showTitles: false)),
                  topTitles: const AxisTitles(
                      sideTitles: SideTitles(showTitles: false)),
                ),
                gridData: FlGridData(
                  show: true,
                  drawVerticalLine: false,
                  horizontalInterval: chartInterval,
                  getDrawingHorizontalLine: (value) => FlLine(
                    color: Colors.white.withOpacity(0.06),
                    strokeWidth: 1,
                  ),
                ),
                borderData: FlBorderData(show: false),
                barGroups: List.generate(12, (i) {
                  final item = _aylikPlanlar[i];
                  return BarChartGroupData(
                    x: i,
                    barRods: [
                      BarChartRodData(
                        toY: item.hedef,
                        color: const Color(0xFF60A5FA),
                        width: 7,
                        borderRadius: BorderRadius.circular(2),
                      ),
                      BarChartRodData(
                        toY: item.gerceklesen,
                        color: const Color(0xFF10B981),
                        width: 7,
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ],
                  );
                }),
              ),
            ),
          ),
        ],
      ),
    );
  }

  // 4. Sağ Alt: Haftalık Alt Kırılım Tablosu (Avalonia Paritesi)
  Widget _buildHaftalikTableCard() {
    return Container(
      decoration: BoxDecoration(
        color: const Color(0xFF161B22),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFF30363D)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.all(14),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  _selectedAylikPlan == null
                      ? 'Finansal Özet & Haftalık Kırılım'
                      : '${_selectedAylikPlan!.ayAdi} Ayı Haftalık Detay',
                  style: const TextStyle(
                      color: Colors.white,
                      fontSize: 14,
                      fontWeight: FontWeight.bold),
                ),
                if (_selectedAylikPlan != null)
                  Text(
                    'Toplam Gerçekleşen: ${_currFormat.format(_selectedAylikPlan!.gerceklesen)}',
                    style: const TextStyle(
                        color: Color(0xFF10B981),
                        fontSize: 12,
                        fontWeight: FontWeight.bold),
                  ),
              ],
            ),
          ),
          const Divider(height: 1, color: Color(0xFF30363D)),
          if (_selectedAylikPlan == null || _haftalikPlanlar.isEmpty)
            const Padding(
              padding: EdgeInsets.all(24),
              child: Text(
                '* Detaylı haftalık analiz için sol tablodan bir ay seçiniz.',
                style: TextStyle(color: Color(0xFFF59E0B), fontSize: 12),
              ),
            )
          else
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: DataTable(
                headingRowColor: WidgetStateProperty.all(const Color(0xFF0D1117)),
                headingRowHeight: 36,
                dataRowMinHeight: 36,
                dataRowMaxHeight: 42,
                horizontalMargin: 12,
                columnSpacing: 16,
                columns: const [
                  DataColumn(
                      label: Text('HAFTA',
                          style: TextStyle(
                              color: Colors.white70,
                              fontSize: 11,
                              fontWeight: FontWeight.bold))),
                  DataColumn(
                      label: Text('HEDEF',
                          style: TextStyle(
                              color: Colors.white70,
                              fontSize: 11,
                              fontWeight: FontWeight.bold))),
                  DataColumn(
                      label: Text('GERÇEKLEŞEN',
                          style: TextStyle(
                              color: Colors.white70,
                              fontSize: 11,
                              fontWeight: FontWeight.bold))),
                  DataColumn(
                      label: Text('DURUM',
                          style: TextStyle(
                              color: Colors.white70,
                              fontSize: 11,
                              fontWeight: FontWeight.bold))),
                ],
                rows: _haftalikPlanlar.map((w) {
                  return DataRow(
                    cells: [
                      DataCell(Text(w.haftaAdi,
                          style: const TextStyle(
                              color: Colors.white, fontSize: 11.5))),
                      DataCell(Text(_currFormat.format(w.hedef),
                          style: const TextStyle(
                              color: Colors.white70, fontSize: 11.5))),
                      DataCell(Text(_currFormat.format(w.gerceklesen),
                          style: const TextStyle(
                              color: Color(0xFF10B981),
                              fontSize: 11.5,
                              fontWeight: FontWeight.bold))),
                      DataCell(
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 6, vertical: 2),
                          decoration: BoxDecoration(
                              color: w.renk.withOpacity(0.18),
                              borderRadius: BorderRadius.circular(4)),
                          child: Text('%${w.yuzde.toStringAsFixed(0)}',
                              style: TextStyle(
                                  color: w.renk,
                                  fontSize: 10,
                                  fontWeight: FontWeight.bold)),
                        ),
                      ),
                    ],
                  );
                }).toList(),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildLegendItem(String text, Color color) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 8,
          height: 8,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        const SizedBox(width: 5),
        Text(text,
            style: const TextStyle(color: Colors.white70, fontSize: 11)),
      ],
    );
  }
}
