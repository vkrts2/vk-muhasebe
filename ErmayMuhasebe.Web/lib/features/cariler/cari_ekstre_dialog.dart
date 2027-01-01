import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:printing/printing.dart';

import '../../core/models/app_models.dart';
import '../../core/services/pdf_report_generator.dart';
import '../../core/services/supabase_service.dart';
import '../../core/theme/apple_theme.dart';

/// Masaüstü CariEkstreDialog.axaml ile 1-e-1 Uyumlu Detaylı Hesap Ekstresi Penceresi
class CariEkstreDialog {
  static void show(
    BuildContext context, {
    required CariKart cari,
    required List<CariHareket> hareketler,
  }) {
    showDialog(
      context: context,
      barrierDismissible: true,
      builder: (ctx) => _CariEkstreDialogContent(
        cari: cari,
        initialHareketler: hareketler,
      ),
    );
  }
}

class _CariEkstreDialogContent extends StatefulWidget {
  final CariKart cari;
  final List<CariHareket> initialHareketler;

  const _CariEkstreDialogContent({
    required this.cari,
    required this.initialHareketler,
  });

  @override
  State<_CariEkstreDialogContent> createState() => _CariEkstreDialogContentState();
}

class _CariEkstreDialogContentState extends State<_CariEkstreDialogContent> {
  final _currencyFormat = NumberFormat.currency(locale: 'tr_TR', symbol: '₺', decimalDigits: 2);
  final _dateFormat = DateFormat('dd.MM.yyyy');

  late DateTime _startDate;
  late DateTime _endDate;
  String _selectedQuickFilter = 'Bu Yıl';
  bool _onlyWithBalance = false;
  bool _isDetailed = true;

  List<CariHareket> _filteredHareketler = [];
  double _toplamBorc = 0.0;
  double _toplamAlacak = 0.0;
  double _bakiye = 0.0;

  @override
  void initState() {
    super.initState();
    final now = DateTime.now();
    _startDate = DateTime(now.year, 1, 1);
    _endDate = DateTime(now.year, 12, 31, 23, 59, 59);
    _applyFilter();
  }

  void _setQuickFilter(String filter) {
    final now = DateTime.now();
    setState(() {
      _selectedQuickFilter = filter;
      switch (filter) {
        case 'Bu Ay':
          _startDate = DateTime(now.year, now.month, 1);
          _endDate = DateTime(now.year, now.month + 1, 0, 23, 59, 59);
          break;
        case 'Son 3 Ay':
          _startDate = DateTime(now.year, now.month - 2, 1);
          _endDate = DateTime(now.year, now.month + 1, 0, 23, 59, 59);
          break;
        case 'Bu Yıl':
          _startDate = DateTime(now.year, 1, 1);
          _endDate = DateTime(now.year, 12, 31, 23, 59, 59);
          break;
        case 'Tümü':
          _startDate = DateTime(2000, 1, 1);
          _endDate = DateTime(2099, 12, 31);
          break;
      }
      _applyFilter();
    });
  }

  void _applyFilter() {
    final filtered = widget.initialHareketler.where((h) {
      final inDate = h.tarih.isAfter(_startDate.subtract(const Duration(seconds: 1))) &&
          h.tarih.isBefore(_endDate.add(const Duration(seconds: 1)));
      if (!inDate) return false;
      if (_onlyWithBalance && (h.borc.abs() < 0.01 && h.alacak.abs() < 0.01)) return false;
      return true;
    }).toList();

    filtered.sort((a, b) => a.tarih.compareTo(b.tarih));

    double borc = 0;
    double alacak = 0;
    for (final h in filtered) {
      borc += h.borc;
      alacak += h.alacak;
    }

    setState(() {
      _filteredHareketler = filtered;
      _toplamBorc = borc;
      _toplamAlacak = alacak;
      _bakiye = borc - alacak;
    });
  }

  Future<void> _pickDateRange() async {
    final range = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2000),
      lastDate: DateTime(2099),
      initialDateRange: DateTimeRange(start: _startDate, end: _endDate),
      builder: (ctx, child) {
        return Theme(
          data: ThemeData.dark().copyWith(
            colorScheme: const ColorScheme.dark(
              primary: Color(0xFF3B82F6),
              surface: Color(0xFF1E232A),
            ),
          ),
          child: child!,
        );
      },
    );

    if (range != null) {
      setState(() {
        _selectedQuickFilter = 'Özel';
        _startDate = range.start;
        _endDate = DateTime(range.end.year, range.end.month, range.end.day, 23, 59, 59);
        _applyFilter();
      });
    }
  }

  Future<void> _yazdirPdf() async {
    final firma = await SupabaseService().fetchFirmaProfili();
    final pdfBytes = await PdfReportGenerator.generateCariEkstrePdf(
      cari: widget.cari,
      hareketler: _filteredHareketler,
      firma: firma,
      baslangic: _startDate,
      bitis: _endDate,
    );

    await Printing.layoutPdf(
      onLayout: (format) async => pdfBytes,
      name: 'Ekstre_${widget.cari.kod}_${_dateFormat.format(DateTime.now())}.pdf',
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bakiyeColor = _bakiye > 0
        ? const Color(0xFF10B981)
        : (_bakiye < 0 ? const Color(0xFFEF4444) : Colors.grey);

    return Dialog(
      backgroundColor: isDark ? const Color(0xFF161B22) : Colors.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: const BorderSide(color: Color(0xFF30363D)),
      ),
      insetPadding: const EdgeInsets.symmetric(horizontal: 40, vertical: 24),
      child: SizedBox(
        width: 1050,
        height: 720,
        child: Column(
          children: [
            // 1. ÜST HEADER
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
              decoration: const BoxDecoration(
                border: Border(bottom: BorderSide(color: Color(0xFF30363D))),
              ),
              child: Row(
                children: [
                  Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      color: const Color(0x263B82F6),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: const Icon(CupertinoIcons.doc_text_search, color: Color(0xFF3B82F6), size: 24),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Cari Hesap Ekstresi: ${widget.cari.unvan}',
                          style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 17, color: Colors.white),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          'Cari Kodu: ${widget.cari.kod}  •  Yetkili: ${widget.cari.yetkili.isNotEmpty ? widget.cari.yetkili : "-"}  •  Vergi No: ${widget.cari.vergiNo.isNotEmpty ? widget.cari.vergiNo : widget.cari.tcNo}',
                          style: const TextStyle(fontSize: 12, color: Color(0xFF94A3B8)),
                        ),
                      ],
                    ),
                  ),
                  ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFF3B82F6),
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                    ),
                    icon: const Icon(CupertinoIcons.printer_fill, size: 16),
                    label: const Text('Yazdır / PDF İndir', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
                    onPressed: _filteredHareketler.isEmpty ? null : _yazdirPdf,
                  ),
                  const SizedBox(width: 10),
                  IconButton(
                    icon: const Icon(CupertinoIcons.xmark_circle_fill, color: Colors.white60, size: 24),
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                ],
              ),
            ),

            // 2. FİLTRE VE PARAMETRE ŞERİDİ
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
              color: isDark ? const Color(0xFF0D1117) : const Color(0xFFF8FAFC),
              child: Row(
                children: [
                  const Text('Dönem:', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.bold, color: Colors.white70)),
                  const SizedBox(width: 8),
                  for (final f in ['Bu Ay', 'Son 3 Ay', 'Bu Yıl', 'Tümü'])
                    Padding(
                      padding: const EdgeInsets.only(right: 6),
                      child: ChoiceChip(
                        label: Text(f, style: TextStyle(fontSize: 11.5, color: _selectedQuickFilter == f ? Colors.white : Colors.white70)),
                        selected: _selectedQuickFilter == f,
                        selectedColor: const Color(0xFF3B82F6),
                        backgroundColor: const Color(0xFF21262D),
                        onSelected: (_) => _setQuickFilter(f),
                      ),
                    ),
                  const SizedBox(width: 10),
                  OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      foregroundColor: Colors.white,
                      side: const BorderSide(color: Color(0xFF30363D)),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                    ),
                    icon: const Icon(CupertinoIcons.calendar, size: 14, color: Color(0xFF60A5FA)),
                    label: Text('${_dateFormat.format(_startDate)} - ${_dateFormat.format(_endDate)}', style: const TextStyle(fontSize: 12)),
                    onPressed: _pickDateRange,
                  ),
                  const Spacer(),
                  // Detaylı Seçenek
                  Row(
                    children: [
                      Checkbox(
                        value: _isDetailed,
                        activeColor: const Color(0xFF3B82F6),
                        onChanged: (v) => setState(() => _isDetailed = v ?? true),
                      ),
                      const Text('Yürüyen Bakiye Göster', style: TextStyle(fontSize: 12, color: Colors.white70)),
                    ],
                  ),
                ],
              ),
            ),

            // 3. TABLO (HESAP HAREKETLERİ)
            Expanded(
              child: _filteredHareketler.isEmpty
                  ? Center(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: const [
                          Icon(CupertinoIcons.tray, size: 40, color: Colors.white24),
                          SizedBox(height: 10),
                          Text('Seçili tarih aralığında hareket kaydı bulunamadı.', style: TextStyle(color: Colors.white38)),
                        ],
                      ),
                    )
                  : Scrollbar(
                      thumbVisibility: true,
                      child: SingleChildScrollView(
                        child: DataTable(
                          columnSpacing: 18,
                          horizontalMargin: 24,
                          headingRowHeight: 40,
                          dataRowMinHeight: 42,
                          dataRowMaxHeight: 46,
                          headingRowColor: WidgetStateProperty.all(const Color(0xFF1F242C)),
                          columns: const [
                            DataColumn(label: Text('TARİH', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 11.5, color: Color(0xFF94A3B8)))),
                            DataColumn(label: Text('İŞLEM TÜRÜ', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 11.5, color: Color(0xFF94A3B8)))),
                            DataColumn(label: Text('EVRAK NO', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 11.5, color: Color(0xFF94A3B8)))),
                            DataColumn(label: Text('AÇIKLAMA', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 11.5, color: Color(0xFF94A3B8)))),
                            DataColumn(numeric: true, label: Text('BORÇ (₺)', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 11.5, color: Color(0xFFEF4444)))),
                            DataColumn(numeric: true, label: Text('ALACAK (₺)', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 11.5, color: Color(0xFF10B981)))),
                            DataColumn(numeric: true, label: Text('BAKİYE (₺)', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 11.5, color: Color(0xFF60A5FA)))),
                          ],
                          rows: () {
                            double runningBalance = 0.0;
                            return _filteredHareketler.map((h) {
                              runningBalance += (h.borc - h.alacak);
                              return DataRow(
                                cells: [
                                  DataCell(Text(_dateFormat.format(h.tarih), style: const TextStyle(fontSize: 12, color: Colors.white))),
                                  DataCell(
                                    Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                      decoration: BoxDecoration(
                                        color: h.borc > 0 ? const Color(0x26EF4444) : const Color(0x2610B981),
                                        borderRadius: BorderRadius.circular(6),
                                      ),
                                      child: Text(
                                        h.islemTuru,
                                        style: TextStyle(
                                          fontSize: 11,
                                          fontWeight: FontWeight.w600,
                                          color: h.borc > 0 ? const Color(0xFFEF4444) : const Color(0xFF10B981),
                                        ),
                                      ),
                                    ),
                                  ),
                                  DataCell(Text(h.evrakNo, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: Colors.white70))),
                                  DataCell(Text(h.aciklama, style: const TextStyle(fontSize: 12, color: Colors.white70))),
                                  DataCell(Text(h.borc > 0 ? _currencyFormat.format(h.borc) : '-', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: Color(0xFFEF4444)))),
                                  DataCell(Text(h.alacak > 0 ? _currencyFormat.format(h.alacak) : '-', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: Color(0xFF10B981)))),
                                  DataCell(
                                    Text(
                                      _currencyFormat.format(runningBalance),
                                      style: TextStyle(
                                        fontSize: 12,
                                        fontWeight: FontWeight.bold,
                                        color: runningBalance > 0
                                            ? const Color(0xFF10B981)
                                            : (runningBalance < 0 ? const Color(0xFFEF4444) : Colors.white70),
                                      ),
                                    ),
                                  ),
                                ],
                              );
                            }).toList();
                          }(),
                        ),
                      ),
                    ),
            ),

            // 4. ALT ÖZET ŞERİDİ (TOPLAMLAR)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 14),
              decoration: const BoxDecoration(
                color: Color(0xFF11151C),
                border: Border(top: BorderSide(color: Color(0xFF30363D))),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    'İşlem Sayısı: ${_filteredHareketler.length} adet',
                    style: const TextStyle(color: Colors.white60, fontSize: 13),
                  ),
                  Row(
                    children: [
                      _buildSummaryItem('Toplam Borç', _currencyFormat.format(_toplamBorc), const Color(0xFFEF4444)),
                      const SizedBox(width: 20),
                      _buildSummaryItem('Toplam Alacak', _currencyFormat.format(_toplamAlacak), const Color(0xFF10B981)),
                      const SizedBox(width: 20),
                      Container(width: 1, height: 30, color: const Color(0xFF30363D)),
                      const SizedBox(width: 20),
                      _buildSummaryItem(
                        'Net Bakiye Durumu',
                        _currencyFormat.format(_bakiye.abs()),
                        bakiyeColor,
                        badge: _bakiye > 0 ? 'BORÇLU (ALACAĞIMIZ)' : (_bakiye < 0 ? 'ALACAKLI (BORCUMUZ)' : 'BAKİYE 0'),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSummaryItem(String label, String value, Color valColor, {String? badge}) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(label, style: const TextStyle(fontSize: 11, color: Colors.white60)),
            if (badge != null) ...[
              const SizedBox(width: 6),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(
                  color: valColor.withValues(alpha: 0.18),
                  borderRadius: BorderRadius.circular(4),
                ),
                child: Text(badge, style: TextStyle(fontSize: 9.5, fontWeight: FontWeight.bold, color: valColor)),
              ),
            ],
          ],
        ),
        const SizedBox(height: 2),
        Text(value, style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold, color: valColor)),
      ],
    );
  }
}
