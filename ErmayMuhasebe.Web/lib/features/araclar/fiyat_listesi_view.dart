import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../core/models/app_models.dart';
import '../../core/services/supabase_service.dart';
import '../../core/services/web_file_downloader.dart';

/// Masaüstü FiyatListesiView.axaml ile 1-e-1 Uyumlu Fiyat Listesi Yönetim Paneli
class FiyatListesiView extends StatefulWidget {
  const FiyatListesiView({super.key});

  @override
  State<FiyatListesiView> createState() => _FiyatListesiViewState();
}

class _FiyatListesiViewState extends State<FiyatListesiView> {
  final _service = SupabaseService();
  final _currencyFormat = NumberFormat.currency(locale: 'tr_TR', symbol: '₺', decimalDigits: 2);

  final List<String> _listeAdlari = ['Toptan', 'Perakende', 'Bayi 1', 'Bayi 2', 'İhracat'];
  String _selectedListe = 'Toptan';

  List<StokKart> _stoklar = [];
  List<FiyatListesiItem> _fiyatlar = [];
  bool _isLoading = true;
  final _searchCtrl = TextEditingController();

  // Fiyat Düzenleme Modalı
  final _fiyatCtrl = TextEditingController();
  String _paraBirimi = 'TRY';

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    _fiyatCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadData() async {
    setState(() => _isLoading = true);
    try {
      final stokList = await _service.fetchStoklar();
      final fiyatList = await _service.fetchFiyatListeleri(listeAdi: _selectedListe);
      if (mounted) {
        setState(() {
          _stoklar = stokList;
          _fiyatlar = fiyatList;
          _isLoading = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  void _showEditPriceDialog(StokKart stok) {
    final existing = _fiyatlar.where((f) => f.stokUuid == stok.uuid || f.stokKodu == stok.kod).firstOrNull;
    _fiyatCtrl.text = existing != null ? existing.fiyat.toStringAsFixed(2) : stok.satisFiyati.toStringAsFixed(2);
    _paraBirimi = existing?.paraBirimi ?? 'TRY';

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setDlgState) => AlertDialog(
          backgroundColor: const Color(0xFF161B22),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          title: Row(
            children: [
              const Icon(CupertinoIcons.tag_fill, color: Color(0xFF10B981), size: 22),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Fiyat Tanımla: ${stok.ad}', style: const TextStyle(color: Colors.white, fontSize: 15, fontWeight: FontWeight.bold)),
                    Text('Liste: $_selectedListe  •  Kod: ${stok.kod}', style: const TextStyle(color: Color(0xFF94A3B8), fontSize: 11.5)),
                  ],
                ),
              ),
            ],
          ),
          content: SizedBox(
            width: 360,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: _fiyatCtrl,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  style: const TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.bold),
                  decoration: InputDecoration(
                    labelText: 'Liste Fiyatı',
                    filled: true,
                    fillColor: const Color(0xFF0D1117),
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
                  ),
                ),
                const SizedBox(height: 14),
                DropdownButtonFormField<String>(
                  value: _paraBirimi,
                  dropdownColor: const Color(0xFF161B22),
                  style: const TextStyle(color: Colors.white, fontSize: 13),
                  decoration: InputDecoration(
                    labelText: 'Para Birimi',
                    filled: true,
                    fillColor: const Color(0xFF0D1117),
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
                  ),
                  items: const [
                    DropdownMenuItem(value: 'TRY', child: Text('Türk Lirası (₺)')),
                    DropdownMenuItem(value: 'USD', child: Text('Amerikan Doları (\$)')),
                    DropdownMenuItem(value: 'EUR', child: Text('Euro (€)')),
                  ],
                  onChanged: (v) => setDlgState(() => _paraBirimi = v ?? 'TRY'),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Vazgeç', style: TextStyle(color: Colors.white60))),
            ElevatedButton(
              style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF10B981)),
              onPressed: () async {
                final f = double.tryParse(_fiyatCtrl.text.replaceAll(',', '.')) ?? 0;
                final item = FiyatListesiItem(
                  id: existing?.id ?? '',
                  uuid: existing?.uuid ?? 'FL-${DateTime.now().millisecondsSinceEpoch}',
                  listeAdi: _selectedListe,
                  stokUuid: stok.uuid,
                  stokKodu: stok.kod,
                  stokAdi: stok.ad,
                  fiyat: f,
                  paraBirimi: _paraBirimi,
                  kdvOrani: stok.kdvOrani,
                );
                Navigator.pop(ctx);
                await _service.saveFiyatListesi(item);
                _loadData();
              },
              child: const Text('Kaydet', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _exportCsv() async {
    final buf = StringBuffer();
    buf.writeln('Liste Adı: $_selectedListe; Tarih: ${DateTime.now()}');
    buf.writeln('Stok Kodu;Stok Adı;Birim;Varsayılan Fiyat;$_selectedListe Fiyatı;Para Birimi');

    for (final s in _filteredStoklar) {
      final f = _fiyatlar.where((p) => p.stokUuid == s.uuid || p.stokKodu == s.kod).firstOrNull;
      final customFiyat = f != null ? f.fiyat : s.satisFiyati;
      final pb = f?.paraBirimi ?? 'TRY';
      buf.writeln('"${s.kod}";"${s.ad}";"${s.birim}";${s.satisFiyati};$customFiyat;"$pb"');
    }

    await WebFileDownloader.downloadCsv('FiyatListesi_${_selectedListe}_${DateTime.now().year}.csv', buf.toString());
  }

  List<StokKart> get _filteredStoklar {
    final q = _searchCtrl.text.trim().toLowerCase();
    if (q.isEmpty) return _stoklar;
    return _stoklar.where((s) => s.ad.toLowerCase().contains(q) || s.kod.toLowerCase().contains(q)).toList();
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      color: const Color(0xFF0D1117),
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Header
          Row(
            children: [
              Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(
                  color: const Color(0x2610B981),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Icon(CupertinoIcons.tag_fill, color: Color(0xFF10B981), size: 26),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: const [
                    Text('Fiyat Listeleri Yönetimi', style: TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.bold)),
                    SizedBox(height: 2),
                    Text('Toptan, perakende ve bayi kategorileri için özel fiyat listeleri oluşturun.', style: TextStyle(color: Color(0xFF94A3B8), fontSize: 13)),
                  ],
                ),
              ),
              ElevatedButton.icon(
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF10B981),
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                ),
                icon: const Icon(CupertinoIcons.arrow_down_doc_fill, size: 16),
                label: const Text('Excel / CSV İndir', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
                onPressed: _filteredStoklar.isEmpty ? null : _exportCsv,
              ),
            ],
          ),
          const SizedBox(height: 20),

          // Liste Seçim Şeridi & Arama
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
            decoration: BoxDecoration(
              color: const Color(0xFF161B22),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: const Color(0xFF30363D)),
            ),
            child: Row(
              children: [
                const Text('Fiyat Listesi:', style: TextStyle(color: Colors.white70, fontSize: 13, fontWeight: FontWeight.bold)),
                const SizedBox(width: 12),
                for (final l in _listeAdlari)
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: ChoiceChip(
                      label: Text(l, style: TextStyle(fontSize: 12, color: _selectedListe == l ? Colors.white : Colors.white70)),
                      selected: _selectedListe == l,
                      selectedColor: const Color(0xFF10B981),
                      backgroundColor: const Color(0xFF21262D),
                      onSelected: (_) {
                        setState(() => _selectedListe = l);
                        _loadData();
                      },
                    ),
                  ),
                const Spacer(),
                SizedBox(
                  width: 260,
                  height: 36,
                  child: TextField(
                    controller: _searchCtrl,
                    style: const TextStyle(color: Colors.white, fontSize: 12.5),
                    decoration: InputDecoration(
                      hintText: 'Ürün ara...',
                      hintStyle: const TextStyle(color: Colors.white30, fontSize: 12),
                      prefixIcon: const Icon(CupertinoIcons.search, size: 16, color: Colors.white60),
                      filled: true,
                      fillColor: const Color(0xFF0D1117),
                      isDense: true,
                      contentPadding: const EdgeInsets.symmetric(vertical: 8),
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(8), borderSide: const BorderSide(color: Color(0xFF30363D))),
                      enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(8), borderSide: const BorderSide(color: Color(0xFF30363D))),
                    ),
                    onChanged: (_) => setState(() {}),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),

          // Tablo
          Expanded(
            child: Container(
              decoration: BoxDecoration(
                color: const Color(0xFF161B22),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: const Color(0xFF30363D)),
              ),
              child: _isLoading
                  ? const Center(child: CupertinoActivityIndicator(radius: 14, color: Color(0xFF10B981)))
                  : ClipRRect(
                      borderRadius: BorderRadius.circular(16),
                      child: SingleChildScrollView(
                        child: DataTable(
                          columnSpacing: 24,
                          horizontalMargin: 24,
                          headingRowHeight: 44,
                          dataRowMinHeight: 44,
                          dataRowMaxHeight: 48,
                          headingRowColor: WidgetStateProperty.all(const Color(0xFF1F242C)),
                          columns: [
                            const DataColumn(label: Text('STOK KODU', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 11.5, color: Color(0xFF94A3B8)))),
                            const DataColumn(label: Text('ÜRÜN ADI', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 11.5, color: Color(0xFF94A3B8)))),
                            const DataColumn(label: Text('KATEGORİ', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 11.5, color: Color(0xFF94A3B8)))),
                            const DataColumn(label: Text('BİRİM', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 11.5, color: Color(0xFF94A3B8)))),
                            const DataColumn(numeric: true, label: Text('STANDART SATIŞ (₺)', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 11.5, color: Color(0xFF94A3B8)))),
                            DataColumn(numeric: true, label: Text('$_selectedListe FİYATI', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 11.5, color: Color(0xFF10B981)))),
                            const DataColumn(label: Text('İŞLEM', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 11.5, color: Color(0xFF94A3B8)))),
                          ],
                          rows: _filteredStoklar.map((s) {
                            final f = _fiyatlar.where((p) => p.stokUuid == s.uuid || p.stokKodu == s.kod).firstOrNull;
                            final hasCustomPrice = f != null;
                            final customPrice = hasCustomPrice ? f.fiyat : s.satisFiyati;
                            final pb = f?.paraBirimi ?? 'TRY';
                            final symbol = pb == 'USD' ? '\$' : (pb == 'EUR' ? '€' : '₺');

                            return DataRow(
                              cells: [
                                DataCell(Text(s.kod, style: const TextStyle(color: Colors.white70, fontSize: 12, fontWeight: FontWeight.bold))),
                                DataCell(Text(s.ad, style: const TextStyle(color: Colors.white, fontSize: 12.5, fontWeight: FontWeight.w600))),
                                DataCell(Text(s.kategori, style: const TextStyle(color: Colors.white60, fontSize: 12))),
                                DataCell(Text(s.birim, style: const TextStyle(color: Colors.white60, fontSize: 12))),
                                DataCell(Text(_currencyFormat.format(s.satisFiyati), style: const TextStyle(color: Colors.white70, fontSize: 12))),
                                DataCell(
                                  Text(
                                    '$symbol ${customPrice.toStringAsFixed(2)}',
                                    style: TextStyle(
                                      color: hasCustomPrice ? const Color(0xFF10B981) : Colors.white60,
                                      fontSize: 13,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                ),
                                DataCell(
                                  IconButton(
                                    icon: const Icon(CupertinoIcons.pencil_circle_fill, color: Color(0xFF60A5FA), size: 22),
                                    tooltip: 'Fiyatı Güncelle',
                                    onPressed: () => _showEditPriceDialog(s),
                                  ),
                                ),
                              ],
                            );
                          }).toList(),
                        ),
                      ),
                    ),
            ),
          ),
        ],
      ),
    );
  }
}

