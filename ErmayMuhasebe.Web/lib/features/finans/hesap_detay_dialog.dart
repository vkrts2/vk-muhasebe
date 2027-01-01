import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../core/models/app_models.dart';
import '../../core/services/supabase_service.dart';
import '../../core/services/web_file_downloader.dart';

/// Masaüstü BankaDetayView.axaml ve KasaDetayView.axaml ile 1-e-1 Uyumlu Hesap Detay ve Ekstre Penceresi
class HesapDetayDialog {
  static void show(
    BuildContext context, {
    required KasaBankaHesap hesap,
    VoidCallback? onRefreshNeeded,
  }) {
    showDialog(
      context: context,
      barrierDismissible: true,
      builder: (ctx) => _HesapDetayContent(
        hesap: hesap,
        onRefreshNeeded: onRefreshNeeded,
      ),
    );
  }
}

class _HesapDetayContent extends StatefulWidget {
  final KasaBankaHesap hesap;
  final VoidCallback? onRefreshNeeded;

  const _HesapDetayContent({
    required this.hesap,
    this.onRefreshNeeded,
  });

  @override
  State<_HesapDetayContent> createState() => _HesapDetayContentState();
}

class _HesapDetayContentState extends State<_HesapDetayContent> {
  final _service = SupabaseService();
  final _currencyFormat = NumberFormat.currency(locale: 'tr_TR', symbol: '₺', decimalDigits: 2);
  final _dateFormat = DateFormat('dd.MM.yyyy');

  List<CariHareket> _hareketler = [];
  bool _isLoading = true;

  late DateTime _startDate;
  late DateTime _endDate;
  String _selectedQuickFilter = 'Bu Yıl';

  double _toplamGiris = 0.0;
  double _toplamCikis = 0.0;

  @override
  void initState() {
    super.initState();
    final now = DateTime.now();
    _startDate = DateTime(now.year, 1, 1);
    _endDate = DateTime(now.year, 12, 31, 23, 59, 59);
    _loadHareketler();
  }

  Future<void> _loadHareketler() async {
    setState(() => _isLoading = true);
    try {
      final cariler = await _service.fetchCariler();
      final allHareketler = <CariHareket>[];

      for (final c in cariler) {
        final list = await _service.fetchCariHareketler(c.uuid);
        for (final h in list) {
          final isMatch = h.aciklama.contains(widget.hesap.hesapAdi) ||
              h.aciklama.contains(widget.hesap.hesapKodu) ||
              h.islemTuru.toLowerCase().contains(widget.hesap.hesapTuru.toLowerCase());
          if (isMatch) {
            allHareketler.add(h);
          }
        }
      }

      allHareketler.sort((a, b) => b.tarih.compareTo(a.tarih));

      double giris = 0;
      double cikis = 0;
      for (final h in allHareketler) {
        giris += h.alacak; // Kasa/Banka için cari alacağı = hesaba para girişi (tahsilat)
        cikis += h.borc;   // Kasa/Banka için cari borcu = hesaptan para çıkışı (ödeme)
      }

      if (mounted) {
        setState(() {
          _hareketler = allHareketler;
          _toplamGiris = giris;
          _toplamCikis = cikis;
          _isLoading = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  List<CariHareket> get _filteredHareketler {
    return _hareketler.where((h) {
      return h.tarih.isAfter(_startDate.subtract(const Duration(seconds: 1))) &&
          h.tarih.isBefore(_endDate.add(const Duration(seconds: 1)));
    }).toList();
  }

  Future<void> _exportCsv() async {
    final buf = StringBuffer();
    buf.writeln('Hesap Ekstresi: ${widget.hesap.hesapAdi} (${widget.hesap.hesapKodu}); Tarih: ${DateTime.now()}');
    buf.writeln('Tarih;İşlem Türü;Evrak No;Cari / Açıklama;Giriş Tutarı;Çıkış Tutarı');

    for (final h in _filteredHareketler) {
      buf.writeln('"${_dateFormat.format(h.tarih)}";"${h.islemTuru}";"${h.evrakNo}";"${h.cariUnvan} - ${h.aciklama}";${h.alacak};${h.borc}');
    }

    await WebFileDownloader.downloadCsv('Ekstre_${widget.hesap.hesapKodu}_${DateTime.now().year}.csv', buf.toString());
  }

  @override
  Widget build(BuildContext context) {
    final h = widget.hesap;
    final isBanka = h.hesapTuru.toLowerCase().contains('banka');
    final bakiye = h.bakiye;

    return Dialog(
      backgroundColor: const Color(0xFF161B22),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: const BorderSide(color: Color(0xFF30363D)),
      ),
      insetPadding: const EdgeInsets.symmetric(horizontal: 40, vertical: 24),
      child: SizedBox(
        width: 1000,
        height: 700,
        child: Column(
          children: [
            // Header & Kart
            Container(
              padding: const EdgeInsets.all(22),
              decoration: const BoxDecoration(
                color: Color(0xFF11151C),
                border: Border(bottom: BorderSide(color: Color(0xFF30363D))),
                borderRadius: BorderRadius.only(topLeft: Radius.circular(20), topRight: Radius.circular(20)),
              ),
              child: Row(
                children: [
                  Container(
                    width: 52,
                    height: 52,
                    decoration: BoxDecoration(
                      color: isBanka ? const Color(0x263B82F6) : const Color(0x2610B981),
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Icon(
                      isBanka ? CupertinoIcons.building_2_fill : CupertinoIcons.archivebox_fill,
                      color: isBanka ? const Color(0xFF3B82F6) : const Color(0xFF10B981),
                      size: 28,
                    ),
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          h.hesapAdi,
                          style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 18, color: Colors.white),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          'Tür: ${h.hesapTuru}  •  Kod: ${h.hesapKodu}  •  Para Birimi: ${h.paraBirimi}',
                          style: const TextStyle(fontSize: 12, color: Color(0xFF94A3B8)),
                        ),
                      ],
                    ),
                  ),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      const Text('Güncel Net Bakiye', style: TextStyle(fontSize: 11, color: Colors.white60)),
                      const SizedBox(height: 2),
                      Text(
                        _currencyFormat.format(bakiye),
                        style: TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.bold,
                          color: bakiye >= 0 ? const Color(0xFF10B981) : const Color(0xFFEF4444),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(width: 16),
                  IconButton(
                    icon: const Icon(CupertinoIcons.xmark_circle_fill, color: Colors.white60, size: 24),
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                ],
              ),
            ),

            // Filtre Barı
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
              color: const Color(0xFF0D1117),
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
                        onSelected: (_) {
                          final now = DateTime.now();
                          setState(() {
                            _selectedQuickFilter = f;
                            if (f == 'Bu Ay') {
                              _startDate = DateTime(now.year, now.month, 1);
                              _endDate = DateTime(now.year, now.month + 1, 0, 23, 59, 59);
                            } else if (f == 'Son 3 Ay') {
                              _startDate = DateTime(now.year, now.month - 2, 1);
                              _endDate = DateTime(now.year, now.month + 1, 0, 23, 59, 59);
                            } else if (f == 'Bu Yıl') {
                              _startDate = DateTime(now.year, 1, 1);
                              _endDate = DateTime(now.year, 12, 31, 23, 59, 59);
                            } else {
                              _startDate = DateTime(2000, 1, 1);
                              _endDate = DateTime(2099, 12, 31);
                            }
                          });
                        },
                      ),
                    ),
                  const Spacer(),
                  ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFF21262D),
                      foregroundColor: Colors.white,
                      side: const BorderSide(color: Color(0xFF30363D)),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                    ),
                    icon: const Icon(CupertinoIcons.arrow_down_doc_fill, size: 14, color: Color(0xFF10B981)),
                    label: const Text('Ekstre İndir (CSV)', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold)),
                    onPressed: _filteredHareketler.isEmpty ? null : _exportCsv,
                  ),
                ],
              ),
            ),

            // Hareket Listesi Tablosu
            Expanded(
              child: _isLoading
                  ? const Center(child: CupertinoActivityIndicator(radius: 14, color: Color(0xFF3B82F6)))
                  : _filteredHareketler.isEmpty
                      ? Center(
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: const [
                              Icon(CupertinoIcons.tray, size: 36, color: Colors.white24),
                              SizedBox(height: 8),
                              Text('Bu hesaba ait seçili dönemde finansal hareket kaydı bulunamadı.', style: TextStyle(color: Colors.white38)),
                            ],
                          ),
                        )
                      : Scrollbar(
                          thumbVisibility: true,
                          child: SingleChildScrollView(
                            child: DataTable(
                              columnSpacing: 20,
                              horizontalMargin: 24,
                              headingRowHeight: 40,
                              dataRowMinHeight: 42,
                              dataRowMaxHeight: 46,
                              headingRowColor: WidgetStateProperty.all(const Color(0xFF1F242C)),
                              columns: const [
                                DataColumn(label: Text('TARİH', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 11.5, color: Color(0xFF94A3B8)))),
                                DataColumn(label: Text('İŞLEM TÜRÜ', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 11.5, color: Color(0xFF94A3B8)))),
                                DataColumn(label: Text('EVRAK NO', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 11.5, color: Color(0xFF94A3B8)))),
                                DataColumn(label: Text('CARİ / AÇIKLAMA', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 11.5, color: Color(0xFF94A3B8)))),
                                DataColumn(numeric: true, label: Text('GİRİŞ (TAHSİLAT)', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 11.5, color: Color(0xFF10B981)))),
                                DataColumn(numeric: true, label: Text('ÇIKIŞ (ÖDEME)', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 11.5, color: Color(0xFFEF4444)))),
                              ],
                              rows: _filteredHareketler.map((m) {
                                return DataRow(
                                  cells: [
                                    DataCell(Text(_dateFormat.format(m.tarih), style: const TextStyle(fontSize: 12, color: Colors.white))),
                                    DataCell(
                                      Container(
                                        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                                        decoration: BoxDecoration(
                                          color: m.alacak > 0 ? const Color(0x2610B981) : const Color(0x26EF4444),
                                          borderRadius: BorderRadius.circular(5),
                                        ),
                                        child: Text(
                                          m.islemTuru,
                                          style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: m.alacak > 0 ? const Color(0xFF10B981) : const Color(0xFFEF4444)),
                                        ),
                                      ),
                                    ),
                                    DataCell(Text(m.evrakNo, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: Colors.white70))),
                                    DataCell(Text('${m.cariUnvan} • ${m.aciklama}', style: const TextStyle(fontSize: 12, color: Colors.white70))),
                                    DataCell(Text(m.alacak > 0 ? _currencyFormat.format(m.alacak) : '-', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: Color(0xFF10B981)))),
                                    DataCell(Text(m.borc > 0 ? _currencyFormat.format(m.borc) : '-', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: Color(0xFFEF4444)))),
                                  ],
                                );
                              }).toList(),
                            ),
                          ),
                        ),
            ),

            // Alt Toplam Şeridi
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 14),
              decoration: const BoxDecoration(
                color: Color(0xFF11151C),
                border: Border(top: BorderSide(color: Color(0xFF30363D))),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text('Toplam ${_filteredHareketler.length} işlem kaydı listelendi.', style: const TextStyle(color: Colors.white60, fontSize: 12.5)),
                  Row(
                    children: [
                      Text('Toplam Para Girişi: ', style: const TextStyle(fontSize: 12, color: Colors.white60)),
                      Text(_currencyFormat.format(_toplamGiris), style: const TextStyle(fontSize: 14, fontWeight: FontWeight.bold, color: Color(0xFF10B981))),
                      const SizedBox(width: 24),
                      Text('Toplam Para Çıkışı: ', style: const TextStyle(fontSize: 12, color: Colors.white60)),
                      Text(_currencyFormat.format(_toplamCikis), style: const TextStyle(fontSize: 14, fontWeight: FontWeight.bold, color: Color(0xFFEF4444))),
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
}

