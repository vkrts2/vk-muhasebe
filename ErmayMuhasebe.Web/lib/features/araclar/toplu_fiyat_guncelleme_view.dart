import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../../core/models/app_models.dart';
import '../../core/services/supabase_service.dart';

class TopluFiyatItem {
  final StokKart stok;
  bool isSelected;

  TopluFiyatItem({required this.stok, this.isSelected = true});

  double get eskiFiyat => stok.satisFiyati;

  double getYeniFiyat({
    required bool isZam,
    required bool isPercentage,
    required double oran,
  }) {
    double f = eskiFiyat;
    if (isPercentage) {
      final change = f * (oran / 100);
      f = isZam ? (f + change) : (f - change);
    } else {
      f = isZam ? (f + oran) : (f - oran);
    }
    return f > 0 ? f : 0;
  }
}

class TopluFiyatGuncellemeView extends StatefulWidget {
  final List<StokKart>? stoklar;
  final VoidCallback? onUpdated;

  const TopluFiyatGuncellemeView({
    super.key,
    this.stoklar,
    this.onUpdated,
  });

  @override
  State<TopluFiyatGuncellemeView> createState() => _TopluFiyatGuncellemeViewState();
}

class _TopluFiyatGuncellemeViewState extends State<TopluFiyatGuncellemeView> {
  final SupabaseService _db = SupabaseService();
  final NumberFormat _currFormat = NumberFormat.currency(locale: 'tr_TR', symbol: '₺');

  List<TopluFiyatItem> _items = [];
  bool _isLoading = true;
  bool _isProcessing = false;

  String _seciliKategori = 'Tümü';
  bool _isZam = true; // true: Zam, false: İndirim
  bool _isPercentage = true; // true: %, false: Sabit Tutar
  double _oran = 10.0;
  final TextEditingController _oranCtrl = TextEditingController(text: '10');

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  Future<void> _loadData() async {
    setState(() => _isLoading = true);
    try {
      List<StokKart> list = widget.stoklar ?? [];
      if (list.isEmpty) {
        list = await _db.fetchStoklar();
      }

      _items = list.map((s) => TopluFiyatItem(stok: s, isSelected: true)).toList();
    } catch (e) {
      debugPrint('[TopluFiyatView] Load error: $e');
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  List<String> get _kategoriler {
    final set = {'Tümü'};
    for (final i in _items) {
      if (i.stok.kategori.isNotEmpty) set.add(i.stok.kategori);
    }
    return set.toList();
  }

  List<TopluFiyatItem> get _filteredItems {
    if (_seciliKategori == 'Tümü') return _items;
    return _items.where((i) => i.stok.kategori == _seciliKategori).toList();
  }

  bool get _isAllSelected {
    final list = _filteredItems;
    return list.isNotEmpty && list.every((i) => i.isSelected);
  }

  void _toggleSelectAll(bool? val) {
    setState(() {
      for (final i in _filteredItems) {
        i.isSelected = val ?? false;
      }
    });
  }

  int get _selectedCount => _filteredItems.where((i) => i.isSelected).length;

  Future<void> _uygula() async {
    final selected = _filteredItems.where((i) => i.isSelected).toList();
    if (selected.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Lütfen güncellenecek en az bir ürün seçin.'), backgroundColor: Colors.red),
      );
      return;
    }

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF080A0C),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16), side: const BorderSide(color: Color(0x33FFFFFF))),
        title: const Text('Fiyat Revizyonunu Onaylayın', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
        content: Text(
          'Seçili ${selected.length} adet ürünün satış fiyatı ${_isZam ? "zam" : "indirim"} ile (${_oran}${_isPercentage ? "%" : " ₺"}) revize edilecektir. Devam edilsin mi?',
          style: const TextStyle(color: Colors.white70),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('VAZGEÇ', style: TextStyle(color: Colors.white60))),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF10B981)),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('EVET, GÜNCELLE', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
          ),
        ],
      ),
    );

    if (confirmed == true) {
      setState(() => _isProcessing = true);
      try {
        final Map<String, double> priceUpdates = {};
        for (final item in selected) {
          final newPrice = item.getYeniFiyat(isZam: _isZam, isPercentage: _isPercentage, oran: _oran);
          final id = item.stok.id;
          if (id.isNotEmpty) {
            priceUpdates[id] = newPrice;
          }
        }

        final success = await _db.updateBulkStokPrices(priceUpdates);
        if (mounted) {
          if (success) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(content: Text('${selected.length} ürünün fiyatı başarıyla güncellendi.'), backgroundColor: const Color(0xFF10B981)),
            );
            _loadData();
            widget.onUpdated?.call();
          } else {
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(content: Text('Güncelleme sırasında hata oluştu.'), backgroundColor: Colors.red),
            );
          }
        }
      } catch (e) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Hata: $e'), backgroundColor: Colors.red));
        }
      } finally {
        if (mounted) setState(() => _isProcessing = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final list = _filteredItems;

    return Padding(
      padding: const EdgeInsets.all(25),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header (TopluFiyatView.axaml Parity)
          Row(
            children: [
              Container(
                width: 45,
                height: 45,
                decoration: BoxDecoration(
                  color: const Color(0x2610B981),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Icon(CupertinoIcons.tag_fill, color: Color(0xFF10B981), size: 22),
              ),
              const SizedBox(width: 12),
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: const [
                  Text('Toplu Fiyat Güncelleme', style: TextStyle(color: Colors.white, fontSize: 24, fontWeight: FontWeight.bold)),
                  SizedBox(height: 2),
                  Text('Ürün fiyatlarını filtreleyerek toplu halde güncelleyin.', style: TextStyle(color: Color(0xFF9CA3AF), fontSize: 13)),
                ],
              ),
            ],
          ),
          const SizedBox(height: 20),

          // 2-Column Content (Left: 300px Controls Panel, Right: Preview List)
          Expanded(
            child: _isLoading
                ? const Center(child: CircularProgressIndicator())
                : Row(
                    children: [
                      // Left Controls Panel
                      Container(
                        width: 300,
                        padding: const EdgeInsets.all(20),
                        decoration: BoxDecoration(
                          color: const Color(0xFF161B22),
                          borderRadius: BorderRadius.circular(15),
                          border: Border.all(color: const Color(0xFF30363D)),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text('Filtreleme ve Değişim', style: TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.bold)),
                            const SizedBox(height: 18),

                            // Kategori Dropdown
                            const Text('Stok Grubu / Kategori', style: TextStyle(color: Color(0xFF9CA3AF), fontSize: 12, fontWeight: FontWeight.w500)),
                            const SizedBox(height: 6),
                            Container(
                              height: 38,
                              padding: const EdgeInsets.symmetric(horizontal: 10),
                              decoration: BoxDecoration(color: const Color(0xFF0D1117), borderRadius: BorderRadius.circular(8)),
                              child: DropdownButtonHideUnderline(
                                child: DropdownButton<String>(
                                  value: _seciliKategori,
                                  dropdownColor: const Color(0xFF161B22),
                                  isExpanded: true,
                                  style: const TextStyle(color: Colors.white, fontSize: 12),
                                  items: _kategoriler.map((k) => DropdownMenuItem(value: k, child: Text(k))).toList(),
                                  onChanged: (v) {
                                    if (v != null) setState(() => _seciliKategori = v);
                                  },
                                ),
                              ),
                            ),
                            const Divider(color: Color(0x15FFFFFF), height: 30),

                            // İşlem Türü (Zam vs İndirim)
                            const Text('İşlem Türü', style: TextStyle(color: Color(0xFF9CA3AF), fontSize: 12, fontWeight: FontWeight.w500)),
                            const SizedBox(height: 8),
                            Row(
                              children: [
                                Radio<bool>(
                                  value: true,
                                  groupValue: _isZam,
                                  activeColor: const Color(0xFF10B981),
                                  onChanged: (v) => setState(() => _isZam = v!),
                                ),
                                const Text('Zam', style: TextStyle(color: Colors.white, fontSize: 12)),
                                const SizedBox(width: 20),
                                Radio<bool>(
                                  value: false,
                                  groupValue: _isZam,
                                  activeColor: const Color(0xFFEF4444),
                                  onChanged: (v) => setState(() => _isZam = v!),
                                ),
                                const Text('İndirim', style: TextStyle(color: Colors.white, fontSize: 12)),
                              ],
                            ),
                            const SizedBox(height: 14),

                            // Değişim Tipi (Yüzde vs Sabit Tutar)
                            const Text('Değişim Tipi', style: TextStyle(color: Color(0xFF9CA3AF), fontSize: 12, fontWeight: FontWeight.w500)),
                            const SizedBox(height: 8),
                            Row(
                              children: [
                                Radio<bool>(
                                  value: true,
                                  groupValue: _isPercentage,
                                  activeColor: const Color(0xFF10B981),
                                  onChanged: (v) => setState(() => _isPercentage = v!),
                                ),
                                const Text('Yüzde (%)', style: TextStyle(color: Colors.white, fontSize: 12)),
                                const SizedBox(width: 14),
                                Radio<bool>(
                                  value: false,
                                  groupValue: _isPercentage,
                                  activeColor: const Color(0xFF10B981),
                                  onChanged: (v) => setState(() => _isPercentage = v!),
                                ),
                                const Text('Sabit Tutar', style: TextStyle(color: Colors.white, fontSize: 12)),
                              ],
                            ),
                            const SizedBox(height: 14),

                            // Değişim Miktarı
                            const Text('Değişim Miktarı', style: TextStyle(color: Color(0xFF9CA3AF), fontSize: 12, fontWeight: FontWeight.w500)),
                            const SizedBox(height: 6),
                            SizedBox(
                              height: 38,
                              child: TextField(
                                controller: _oranCtrl,
                                keyboardType: TextInputType.number,
                                style: const TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.bold),
                                decoration: InputDecoration(
                                  suffixText: _isPercentage ? '%' : '₺',
                                  suffixStyle: const TextStyle(color: Colors.white70),
                                  contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                                  filled: true,
                                  fillColor: const Color(0xFF0D1117),
                                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
                                ),
                                onChanged: (v) {
                                  final d = double.tryParse(v.replaceAll(',', '.'));
                                  if (d != null) setState(() => _oran = d);
                                },
                              ),
                            ),
                            const SizedBox(height: 16),

                            // Info Container
                            Container(
                              padding: const EdgeInsets.all(12),
                              decoration: BoxDecoration(
                                color: const Color(0x1010B981),
                                borderRadius: BorderRadius.circular(10),
                                border: Border.all(color: const Color(0x2010B981)),
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: const [
                                  Text('BİLGİ', style: TextStyle(color: Color(0xFF10B981), fontSize: 11, fontWeight: FontWeight.bold)),
                                  SizedBox(height: 4),
                                  Text(
                                    'Değişiklikler anlık olarak önizlenebilir. Uygula butonuna basana kadar kaydedilmez.',
                                    style: TextStyle(color: Color(0xFF9CA3AF), fontSize: 11, height: 1.4),
                                  ),
                                ],
                              ),
                            ),
                            const Spacer(),

                            // Status Badge & Apply Button
                            Container(
                              width: double.infinity,
                              padding: const EdgeInsets.symmetric(vertical: 8),
                              decoration: BoxDecoration(
                                color: const Color(0x1510B981),
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: Center(
                                child: Text(
                                  '$_selectedCount ürün seçildi',
                                  style: const TextStyle(color: Color(0xFF10B981), fontSize: 12, fontWeight: FontWeight.bold),
                                ),
                              ),
                            ),
                            const SizedBox(height: 10),

                            ElevatedButton(
                              style: ElevatedButton.styleFrom(
                                backgroundColor: const Color(0xFF10B981),
                                foregroundColor: Colors.white,
                                minimumSize: const Size(double.infinity, 42),
                                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                              ),
                              onPressed: _isProcessing ? null : _uygula,
                              child: _isProcessing
                                  ? const CircularProgressIndicator(color: Colors.white, strokeWidth: 2)
                                  : const Text('DEĞİŞİKLİKLERİ UYGULA', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12)),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 15),

                      // Right Preview DataGrid
                      Expanded(
                        child: Container(
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                            color: const Color(0xFF161B22),
                            borderRadius: BorderRadius.circular(15),
                            border: Border.all(color: const Color(0xFF30363D)),
                          ),
                          child: SingleChildScrollView(
                            child: DataTable(
                              headingRowColor: MaterialStateProperty.all(const Color(0xFF0D1117)),
                              columns: [
                                DataColumn(
                                  label: Checkbox(
                                    value: _isAllSelected,
                                    activeColor: const Color(0xFF10B981),
                                    onChanged: _toggleSelectAll,
                                  ),
                                ),
                                const DataColumn(label: Text('Stok Kodu', style: TextStyle(color: Colors.white70, fontWeight: FontWeight.bold))),
                                const DataColumn(label: Text('Stok Adı', style: TextStyle(color: Colors.white70, fontWeight: FontWeight.bold))),
                                const DataColumn(label: Text('Kategori', style: TextStyle(color: Colors.white70, fontWeight: FontWeight.bold))),
                                const DataColumn(label: Text('Eski Fiyat', style: TextStyle(color: Colors.white70, fontWeight: FontWeight.bold))),
                                const DataColumn(label: Text('Yeni Fiyat', style: TextStyle(color: Colors.white70, fontWeight: FontWeight.bold))),
                              ],
                              rows: list.map((item) {
                                final yeniFiyat = item.getYeniFiyat(isZam: _isZam, isPercentage: _isPercentage, oran: _oran);

                                return DataRow(
                                  selected: item.isSelected,
                                  cells: [
                                    DataCell(
                                      Checkbox(
                                        value: item.isSelected,
                                        activeColor: const Color(0xFF10B981),
                                        onChanged: (v) => setState(() => item.isSelected = v ?? false),
                                      ),
                                    ),
                                    DataCell(Text(item.stok.kod, style: const TextStyle(color: Color(0xFF60A5FA), fontSize: 12))),
                                    DataCell(Text(item.stok.ad, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 12))),
                                    DataCell(Text(item.stok.kategori, style: const TextStyle(color: Colors.white70, fontSize: 12))),
                                    DataCell(
                                      Text(
                                        _currFormat.format(item.eskiFiyat),
                                        style: const TextStyle(color: Colors.white38, fontSize: 12),
                                      ),
                                    ),
                                    DataCell(
                                      Container(
                                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                        decoration: BoxDecoration(
                                          color: const Color(0x1510B981),
                                          borderRadius: BorderRadius.circular(6),
                                        ),
                                        child: Text(
                                          _currFormat.format(yeniFiyat),
                                          style: const TextStyle(color: Color(0xFF10B981), fontWeight: FontWeight.bold, fontSize: 12),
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
        ],
      ),
    );
  }
}
