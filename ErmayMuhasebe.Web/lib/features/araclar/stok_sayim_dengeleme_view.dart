import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../core/models/app_models.dart';
import '../../core/services/supabase_service.dart';
import '../../core/services/web_file_downloader.dart';

// MASAÜSTÜ BİREBİR: StokSayimView.axaml & StokSayimViewModel.cs
class StokSayimFisiMock {
  final String id;
  final String fisNo;
  final DateTime tarih;
  final String aciklama;
  final String durum;

  const StokSayimFisiMock({
    required this.id,
    required this.fisNo,
    required this.tarih,
    required this.aciklama,
    this.durum = 'Tamamlandı',
  });
}

class StokSayimDetayItem {
  final String stokId;
  final String stokKodu;
  final String stokAdi;
  final double mevcutMiktar;
  double sayilanMiktar;
  final String birim;

  StokSayimDetayItem({
    required this.stokId,
    required this.stokKodu,
    required this.stokAdi,
    required this.mevcutMiktar,
    required this.sayilanMiktar,
    required this.birim,
  });

  double get fark => sayilanMiktar - mevcutMiktar;
}

class StokSayimDengelemeView extends StatefulWidget {
  final List<StokKart>? stoklar;
  final VoidCallback? onCountSaved;

  const StokSayimDengelemeView({
    super.key,
    this.stoklar,
    this.onCountSaved,
  });

  @override
  State<StokSayimDengelemeView> createState() => _StokSayimDengelemeViewState();
}

class _StokSayimDengelemeViewState extends State<StokSayimDengelemeView> {
  final dateFormat = DateFormat('dd.MM.yyyy');

  bool _isLoading = true;
  bool _isSaving = false;

  List<StokSayimFisiMock> _fisler = [];
  StokSayimFisiMock? _selectedFis;
  List<StokSayimDetayItem> _selectedFisDetaylar = [];

  List<StokKart> _allStoklar = [];

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  Future<void> _loadData() async {
    setState(() => _isLoading = true);
    try {
      final service = SupabaseService();
      final list = await service.fetchStoklar();
      _allStoklar = list;

      final now = DateTime.now();
      _fisler = [
        StokSayimFisiMock(
          id: '1',
          fisNo: 'SYM-2026-001',
          tarih: now.subtract(const Duration(days: 2)),
          aciklama: 'Merkez Depo Ay Başı Sayımı',
        ),
        StokSayimFisiMock(
          id: '2',
          fisNo: 'SYM-2026-002',
          tarih: now.subtract(const Duration(days: 14)),
          aciklama: 'Kumaş ve Aksesuar Ara Kontrolü',
        ),
        StokSayimFisiMock(
          id: '3',
          fisNo: 'SYM-2026-003',
          tarih: now.subtract(const Duration(days: 30)),
          aciklama: 'Genel Yıl Sonu Envanter Sayımı',
        ),
      ];

      _selectedFis = _fisler.first;
      _populateDetaylar();

      if (mounted) setState(() => _isLoading = false);
    } catch (_) {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  void _populateDetaylar() {
    _selectedFisDetaylar = _allStoklar.map((s) {
      return StokSayimDetayItem(
        stokId: s.id,
        stokKodu: s.kod,
        stokAdi: s.ad,
        mevcutMiktar: s.miktar,
        sayilanMiktar: s.miktar, // Başlangıçta eşit
        birim: s.birim,
      );
    }).toList();
  }

  void _yeniFisBaslat() {
    final now = DateTime.now();
    final newFis = StokSayimFisiMock(
      id: '${DateTime.now().millisecondsSinceEpoch}',
      fisNo: 'SYM-${now.year}-${(_fisler.length + 1).toString().padLeft(3, '0')}',
      tarih: now,
      aciklama: 'Yeni Fiziksel Depo Sayımı',
    );

    setState(() {
      _fisler.insert(0, newFis);
      _selectedFis = newFis;
      _populateDetaylar();
    });
  }

  Future<void> _sayimiDengeleVeKaydet() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF161B22),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: const BorderSide(color: Color(0xFF30363D)),
        ),
        title: const Text('Sayım Dengeleme Onayı', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
        content: Text(
          '${_selectedFis?.fisNo} nolu fişteki fiziksel sayım miktarları mevcut stoklarla eşitlenecek ve envanter düzeltme fişi oluşturulacaktır. Onaylıyor musunuz?',
          style: const TextStyle(color: Colors.white70, fontSize: 13),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('İPTAL'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF10B981), foregroundColor: Colors.white),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('ONAYLA VE DENGELE'),
          ),
        ],
      ),
    );

    if (confirmed != true) return;

    setState(() => _isSaving = true);
    try {
      final service = SupabaseService();
      final fis = _selectedFis;
      final fisNo = fis?.fisNo ?? 'SYM-${DateTime.now().year}-${DateTime.now().millisecondsSinceEpoch}';

      final stokSayim = StokSayim(
        id: fis?.id ?? '0',
        uuid: 'sayim_${DateTime.now().millisecondsSinceEpoch}',
        sayimNo: fisNo,
        tarih: fis?.tarih ?? DateTime.now(),
        depo: 'Ana Depo',
        durum: 'Tamamlandı',
        aciklama: fis?.aciklama ?? 'Fiziksel Depo Sayım Dengeleme',
      );

      final detaylar = _selectedFisDetaylar.map((d) {
        return StokSayimDetay(
          id: '0',
          stokId: d.stokId,
          stokKodu: d.stokKodu,
          stokAdi: d.stokAdi,
          sistemMiktar: d.mevcutMiktar,
          sayilanMiktar: d.sayilanMiktar,
          fark: d.fark,
          birim: d.birim,
        );
      }).toList();

      final ok = await service.saveStokSayim(stokSayim, detaylar);
      if (ok) {
        // Yeniden stokları çek ve mevcut miktarları güncelle
        await _loadData();
        if (mounted) {
          setState(() => _isSaving = false);
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              backgroundColor: Color(0xFF10B981),
              content: Text('Stok sayım fişi başarıyla kaydedildi, fark hareketleri işlendi ve tüm envanter dengelendi.'),
            ),
          );
        }
      } else {
        if (mounted) {
          setState(() => _isSaving = false);
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              backgroundColor: Color(0xFFEF4444),
              content: Text('Sayım dengeleme işlemi sırasında veritabanı hatası oluştu.'),
            ),
          );
        }
      }
    } catch (e) {
      if (mounted) {
        setState(() => _isSaving = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            backgroundColor: const Color(0xFFEF4444),
            content: Text('Sayım dengeleme hatası: $e'),
          ),
        );
      }
    }
  }

  void _exportExcel() {
    final buf = StringBuffer('Stok Kodu;Stok Adi;Sistem;Sayilan;Fark;Birim\n');
    for (final d in _selectedFisDetaylar) {
      buf.writeln('${d.stokKodu};${d.stokAdi};${d.mevcutMiktar};${d.sayilanMiktar};${d.fark};${d.birim}');
    }
    WebFileDownloader.downloadCsv('Sayim_${_selectedFis?.fisNo ?? "Fisi"}.csv', buf.toString());
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      color: const Color(0xFF0D1117), // Background
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Header (StokSayimView.axaml Row 0)
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text(
                'Stok Sayım Yönetimi',
                style: TextStyle(color: Colors.white, fontSize: 24, fontWeight: FontWeight.bold),
              ),
              Row(
                children: [
                  OutlinedButton.icon(
                    onPressed: _exportExcel,
                    style: OutlinedButton.styleFrom(
                      foregroundColor: const Color(0xFF10B981),
                      side: const BorderSide(color: Color(0xFF10B981)),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                    ),
                    icon: const Icon(CupertinoIcons.arrow_down_doc_fill, size: 14),
                    label: const Text('EXCEL ÇIKTISI AL'),
                  ),
                  const SizedBox(width: 10),
                  ElevatedButton.icon(
                    onPressed: _isSaving ? null : _sayimiDengeleVeKaydet,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFF10B981),
                      foregroundColor: Colors.white,
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                    ),
                    icon: const Icon(CupertinoIcons.check_mark_circled_solid, size: 16),
                    label: const Text('SAYIMI KAYDET & DENGELE', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12)),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 20),

          // Main Layout (Grid Row 1: 300, 20, *)
          Expanded(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // SOL: Fiş Listesi (300px)
                Container(
                  width: 320,
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: const Color(0xFF161B22), // PanelBrush (#242424)
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: const Color(0xFF30363D)),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          const Text(
                            'Sayım Fişleri',
                            style: TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.bold),
                          ),
                          IconButton(
                            icon: const Icon(CupertinoIcons.plus_circle_fill, color: Color(0xFF007AFF), size: 22),
                            tooltip: 'Yeni Sayım Fişi Başlat',
                            onPressed: _yeniFisBaslat,
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      Expanded(
                        child: ListView.separated(
                          itemCount: _fisler.length,
                          separatorBuilder: (_, __) => const Divider(color: Color(0x15FFFFFF), height: 1),
                          itemBuilder: (context, idx) {
                            final f = _fisler[idx];
                            final isSel = _selectedFis?.id == f.id;
                            return ListTile(
                              selected: isSel,
                              selectedTileColor: const Color(0x20007AFF),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                              contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                              title: Row(
                                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                children: [
                                  Text(
                                    f.fisNo,
                                    style: TextStyle(
                                      color: isSel ? const Color(0xFF60A5FA) : Colors.white,
                                      fontWeight: FontWeight.bold,
                                      fontSize: 13,
                                    ),
                                  ),
                                  Text(
                                    dateFormat.format(f.tarih),
                                    style: const TextStyle(color: Color(0xFF9CA3AF), fontSize: 11),
                                  ),
                                ],
                              ),
                              subtitle: Padding(
                                padding: const EdgeInsets.only(top: 4),
                                child: Text(
                                  f.aciklama,
                                  style: const TextStyle(color: Colors.white70, fontSize: 11),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                              onTap: () {
                                setState(() {
                                  _selectedFis = f;
                                  _populateDetaylar();
                                });
                              },
                            );
                          },
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 20),

                // SAĞ: Detaylar Panel
                Expanded(
                  child: Container(
                    padding: const EdgeInsets.all(20),
                    decoration: BoxDecoration(
                      color: const Color(0xFF161B22),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: const Color(0xFF30363D)),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        // Başlık & Seçili Fiş No
                        Row(
                          children: [
                            const Text(
                              'Fiş Detayları',
                              style: TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.bold),
                            ),
                            const SizedBox(width: 12),
                            Text(
                              _selectedFis?.fisNo ?? '',
                              style: const TextStyle(color: Color(0xFF60A5FA), fontSize: 16, fontWeight: FontWeight.bold),
                            ),
                            const SizedBox(width: 10),
                            Text(
                              '(${_selectedFis?.aciklama ?? ""})',
                              style: const TextStyle(color: Colors.grey, fontSize: 12),
                            ),
                          ],
                        ),
                        const SizedBox(height: 16),

                        // Tablo: Stok Kodu, Stok Adı, Sistem, Sayılan, Fark
                        Expanded(
                          child: _selectedFis == null
                              ? const Center(
                                  child: Text('Lütfen soldan bir fiş seçiniz.', style: TextStyle(color: Colors.grey, fontSize: 14)),
                                )
                              : ClipRRect(
                                  borderRadius: BorderRadius.circular(8),
                                  child: SingleChildScrollView(
                                    child: DataTable(
                                      headingRowHeight: 44,
                                      dataRowMaxHeight: 52,
                                      dataRowMinHeight: 52,
                                      headingRowColor: MaterialStateProperty.all(const Color(0xFF0D1117)),
                                      columns: const [
                                        DataColumn(label: Text('Stok Kodu', style: TextStyle(color: Color(0xFF9CA3AF), fontWeight: FontWeight.bold))),
                                        DataColumn(label: Text('Stok Adı', style: TextStyle(color: Color(0xFF9CA3AF), fontWeight: FontWeight.bold))),
                                        DataColumn(label: Text('Sistem', style: TextStyle(color: Color(0xFF9CA3AF), fontWeight: FontWeight.bold))),
                                        DataColumn(label: Text('Sayılan', style: TextStyle(color: Color(0xFF9CA3AF), fontWeight: FontWeight.bold))),
                                        DataColumn(label: Text('Fark', style: TextStyle(color: Color(0xFF9CA3AF), fontWeight: FontWeight.bold))),
                                      ],
                                      rows: _selectedFisDetaylar.map((item) {
                                        final fark = item.fark;
                                        final isFark = fark != 0;
                                        return DataRow(
                                          cells: [
                                            DataCell(Text(item.stokKodu, style: const TextStyle(color: Colors.white70, fontSize: 12))),
                                            DataCell(Text(item.stokAdi, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 13))),
                                            DataCell(Text('${item.mevcutMiktar.toStringAsFixed(1)} ${item.birim}', style: const TextStyle(color: Colors.white70, fontSize: 12.5))),
                                            // Sayılan (Inline Stepper & Text)
                                            DataCell(
                                              Row(
                                                mainAxisSize: MainAxisSize.min,
                                                children: [
                                                  IconButton(
                                                    padding: EdgeInsets.zero,
                                                    constraints: const BoxConstraints(minWidth: 26, minHeight: 26),
                                                    icon: const Icon(CupertinoIcons.minus_circle, size: 16, color: Colors.white54),
                                                    onPressed: () {
                                                      if (item.sayilanMiktar > 0) {
                                                        setState(() => item.sayilanMiktar--);
                                                      }
                                                    },
                                                  ),
                                                  SizedBox(
                                                    width: 50,
                                                    child: Text(
                                                      item.sayilanMiktar.toStringAsFixed(1),
                                                      textAlign: TextAlign.center,
                                                      style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 13),
                                                    ),
                                                  ),
                                                  IconButton(
                                                    padding: EdgeInsets.zero,
                                                    constraints: const BoxConstraints(minWidth: 26, minHeight: 26),
                                                    icon: const Icon(CupertinoIcons.plus_circle, size: 16, color: Colors.white54),
                                                    onPressed: () {
                                                      setState(() => item.sayilanMiktar++);
                                                    },
                                                  ),
                                                ],
                                              ),
                                            ),
                                            // Fark
                                            DataCell(
                                              Container(
                                                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                                decoration: BoxDecoration(
                                                  color: isFark ? (fark > 0 ? const Color(0x2610B981) : const Color(0x26EF4444)) : Colors.transparent,
                                                  borderRadius: BorderRadius.circular(6),
                                                ),
                                                child: Text(
                                                  '${fark > 0 ? "+" : ""}${fark.toStringAsFixed(1)}',
                                                  style: TextStyle(
                                                    color: isFark ? (fark > 0 ? const Color(0xFF10B981) : const Color(0xFFEF4444)) : Colors.grey,
                                                    fontWeight: isFark ? FontWeight.bold : FontWeight.normal,
                                                    fontSize: 12.5,
                                                  ),
                                                ),
                                              ),
                                            ),
                                          ],
                                        );
                                      }).toList(),
                                    ),
                                  ),
                                ),
                        ),
                      ],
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
}
