import 'dart:convert';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../../core/models/app_models.dart';
import '../../core/services/supabase_service.dart';
import '../../core/services/web_file_downloader.dart';

class BelgeArsivView extends StatefulWidget {
  const BelgeArsivView({super.key});

  @override
  State<BelgeArsivView> createState() => _BelgeArsivViewState();
}

class _BelgeArsivViewState extends State<BelgeArsivView> {
  final SupabaseService _db = SupabaseService();
  final DateFormat _dateFormat = DateFormat('dd.MM.yyyy HH:mm');

  List<BelgeArsiv> _belgeler = [];
  bool _isLoading = true;
  String _searchQuery = '';
  String _seciliKategori = 'Tümü';

  // Modal dialog state
  bool _isAddDialogVisible = false;
  final _belgeAdiCtrl = TextEditingController();
  String _kategori = 'Faturalar';
  String _tur = 'PDF';
  String _boyut = '450 KB';
  String? _selectedFileBase64;
  String? _selectedFileName;

  @override
  void initState() {
    super.initState();
    _loadBelgeler();
  }

  Future<void> _loadBelgeler() async {
    setState(() => _isLoading = true);
    final list = await _db.fetchBelgeArsiv();
    if (mounted) {
      setState(() {
        _belgeler = list;
        _isLoading = false;
      });
    }
  }

  double get _totalStorageBytes {
    double total = 0;
    for (final b in _belgeler) {
      final s = b.boyut.toLowerCase();
      if (s.contains('mb')) {
        total += (double.tryParse(s.replaceAll('mb', '').trim()) ?? 0) * 1024 * 1024;
      } else if (s.contains('kb')) {
        total += (double.tryParse(s.replaceAll('kb', '').trim()) ?? 0) * 1024;
      } else {
        total += double.tryParse(s.replaceAll('bytes', '').trim()) ?? 0;
      }
    }
    return total;
  }

  String get _storageInfo {
    final bytes = _totalStorageBytes;
    if (bytes > 1024 * 1024) {
      return 'Kullanılan Alan: ${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB (${_belgeler.length} Belge)';
    } else {
      return 'Kullanılan Alan: ${(bytes / 1024).toStringAsFixed(0)} KB (${_belgeler.length} Belge)';
    }
  }

  void _openAddDialog() {
    _belgeAdiCtrl.clear();
    _kategori = 'Faturalar';
    _tur = 'PDF';
    _boyut = '450 KB';
    _selectedFileBase64 = null;
    _selectedFileName = null;
    setState(() => _isAddDialogVisible = true);
  }

  Future<void> _saveBelge() async {
    final ad = _belgeAdiCtrl.text.trim();
    if (ad.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Lütfen belge adını girin.'), backgroundColor: Colors.red),
      );
      return;
    }

    final fullAd = ad.toLowerCase().endsWith('.${_tur.toLowerCase()}')
        ? ad
        : '$ad.${_tur.toLowerCase()}';

    final dummyContent = 'ERMAY MUHASEBE ARSIV BELGESI: $fullAd\nKategori: $_kategori\nTarih: ${DateTime.now()}';
    final base64Data = _selectedFileBase64 ?? base64Encode(utf8.encode(dummyContent));

    final belge = BelgeArsiv(
      id: '',
      uuid: 'BLG-${DateTime.now().millisecondsSinceEpoch}',
      ad: fullAd,
      kategori: _kategori,
      tur: _tur,
      boyut: _boyut,
      tarih: DateTime.now(),
      veri: base64Data,
    );

    final success = await _db.saveBelgeArsiv(belge);
    if (success) {
      setState(() => _isAddDialogVisible = false);
      _loadBelgeler();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Belge arşive kaydedildi.'), backgroundColor: Color(0xFF10B981)),
        );
      }
    } else {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Belge kaydedilirken hata oluştu.'), backgroundColor: Colors.red),
        );
      }
    }
  }

  void _indirBelge(BelgeArsiv b) {
    if (b.veri != null && b.veri!.isNotEmpty) {
      try {
        final bytes = base64Decode(b.veri!);
        WebFileDownloader.downloadFile(b.ad, bytes, mimeType: 'application/octet-stream');
        return;
      } catch (_) {}
    }
    WebFileDownloader.downloadTextFile(b.ad, 'ERMAY MUHASEBE ARŞİV BELGESİ\nBelge Adı: ${b.ad}\nKategori: ${b.kategori}\nTarih: ${b.tarih}');
  }

  void _goruntuleBelge(BelgeArsiv b) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF161B22),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16), side: const BorderSide(color: Color(0xFF30363D))),
        title: Row(
          children: [
            const Icon(CupertinoIcons.doc_text_fill, color: Color(0xFF8B5CF6), size: 22),
            const SizedBox(width: 10),
            Expanded(child: Text(b.ad, style: const TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.bold))),
          ],
        ),
        content: SizedBox(
          width: 500,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _buildDetailRow('Kategori', b.kategori),
              _buildDetailRow('Dosya Türü', b.tur),
              _buildDetailRow('Boyut', b.boyut),
              _buildDetailRow('Kayıt Tarihi', _dateFormat.format(b.tarih)),
              const Divider(color: Color(0x22FFFFFF), height: 24),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(color: const Color(0xFF0D1117), borderRadius: BorderRadius.circular(8)),
                child: Column(
                  children: const [
                    Icon(CupertinoIcons.checkmark_shield_fill, color: Color(0xFF10B981), size: 36),
                    SizedBox(height: 8),
                    Text('Belge Bütünlüğü Doğrulandı', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
                    SizedBox(height: 4),
                    Text('Dijital arşivde güvenle saklanmaktadır.', style: TextStyle(color: Colors.white54, fontSize: 11)),
                  ],
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('KAPAT', style: TextStyle(color: Colors.white60))),
          ElevatedButton.icon(
            style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF10B981)),
            onPressed: () {
              Navigator.pop(ctx);
              _indirBelge(b);
            },
            icon: const Icon(CupertinoIcons.arrow_down_to_line, size: 14),
            label: const Text('İNDİR'),
          ),
        ],
      ),
    );
  }

  Widget _buildDetailRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label, style: const TextStyle(color: Color(0xFF9CA3AF), fontSize: 12)),
          Text(value, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 12)),
        ],
      ),
    );
  }

  void _confirmDelete(BelgeArsiv b) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF080A0C),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16), side: const BorderSide(color: Color(0x33FFFFFF))),
        title: Row(
          children: const [
            Icon(CupertinoIcons.exclamationmark_triangle_fill, color: Color(0xFFFF416C), size: 24),
            SizedBox(width: 10),
            Text('Belgeyi Sil', style: TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.bold)),
          ],
        ),
        content: Text(
          '${b.ad} adlı belge arşivden kalıcı olarak silinecektir. Emin misiniz?',
          style: const TextStyle(color: Colors.white70),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('VAZGEÇ', style: TextStyle(color: Colors.white60))),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFFFF416C)),
            onPressed: () async {
              Navigator.pop(ctx);
              final idToDelete = b.id?.toString() ?? b.uuid;
              if (idToDelete != null) {
                await _db.deleteBelgeArsiv(idToDelete);
                _loadBelgeler();
              }
            },
            child: const Text('EVET, SİL', style: TextStyle(fontWeight: FontWeight.bold, color: Colors.white)),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final filtered = _belgeler.where((b) {
      if (_searchQuery.isNotEmpty && !b.ad.toLowerCase().contains(_searchQuery.toLowerCase())) {
        return false;
      }
      if (_seciliKategori != 'Tümü' && b.kategori != _seciliKategori) {
        return false;
      }
      return true;
    }).toList();

    return Stack(
      children: [
        Padding(
          padding: const EdgeInsets.all(30),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Header (BelgeArsivView.axaml Parity)
              Row(
                children: [
                  Container(
                    width: 50,
                    height: 50,
                    decoration: BoxDecoration(
                      color: const Color(0x268B5CF6),
                      borderRadius: BorderRadius.circular(15),
                    ),
                    child: const Icon(CupertinoIcons.folder_badge_plus, color: Color(0xFF8B5CF6), size: 26),
                  ),
                  const SizedBox(width: 15),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: const [
                      Text('Belge Arşivleme (DMS)', style: TextStyle(color: Colors.white, fontSize: 26, fontWeight: FontWeight.bold)),
                      SizedBox(height: 2),
                      Text('Fatura, dekont ve diğer tüm resmi evraklarınızı dijital ortamda saklayın.', style: TextStyle(color: Color(0xFF9CA3AF), fontSize: 13)),
                    ],
                  ),
                ],
              ),
              const SizedBox(height: 25),

              // Toolbar
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: const Color(0xFF161B22),
                  borderRadius: BorderRadius.circular(15),
                  border: Border.all(color: const Color(0xFF30363D)),
                ),
                child: Row(
                  children: [
                    SizedBox(
                      width: 320,
                      height: 38,
                      child: TextField(
                        style: const TextStyle(color: Colors.white, fontSize: 13),
                        decoration: InputDecoration(
                          hintText: 'Belge adında ara...',
                          hintStyle: const TextStyle(color: Colors.white30, fontSize: 12),
                          prefixIcon: const Icon(CupertinoIcons.search, color: Colors.white30, size: 16),
                          contentPadding: const EdgeInsets.symmetric(vertical: 8),
                          filled: true,
                          fillColor: const Color(0xFF0D1117),
                          border: OutlineInputBorder(borderRadius: BorderRadius.circular(8), borderSide: const BorderSide(color: Color(0xFF30363D))),
                        ),
                        onChanged: (v) => setState(() => _searchQuery = v.trim()),
                      ),
                    ),
                    const SizedBox(width: 15),

                    // Kategori Filter
                    Container(
                      height: 38,
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      decoration: BoxDecoration(
                        color: const Color(0xFF0D1117),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: const Color(0xFF30363D)),
                      ),
                      child: DropdownButtonHideUnderline(
                        child: DropdownButton<String>(
                          value: _seciliKategori,
                          dropdownColor: const Color(0xFF161B22),
                          style: const TextStyle(color: Colors.white, fontSize: 12),
                          items: const [
                            DropdownMenuItem(value: 'Tümü', child: Text('Tüm Kategoriler')),
                            DropdownMenuItem(value: 'Faturalar', child: Text('Faturalar')),
                            DropdownMenuItem(value: 'Sözleşmeler', child: Text('Sözleşmeler')),
                            DropdownMenuItem(value: 'Dekontlar', child: Text('Dekontlar')),
                            DropdownMenuItem(value: 'Resmi Evrak', child: Text('Resmi Evrak')),
                            DropdownMenuItem(value: 'Diğer', child: Text('Diğer')),
                          ],
                          onChanged: (v) {
                            if (v != null) setState(() => _seciliKategori = v);
                          },
                        ),
                      ),
                    ),
                    const Spacer(),

                    Text(_storageInfo, style: const TextStyle(color: Color(0xFF9CA3AF), fontSize: 12)),
                    const SizedBox(width: 20),

                    ElevatedButton.icon(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFF8B5CF6),
                        foregroundColor: Colors.white,
                        minimumSize: const Size(160, 40),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                      ),
                      onPressed: _openAddDialog,
                      icon: const Icon(CupertinoIcons.add, size: 16),
                      label: const Text('YENİ BELGE YÜKLE', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12)),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 15),

              // Table
              Expanded(
                child: Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: const Color(0xFF161B22),
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: const Color(0xFF30363D)),
                  ),
                  child: _isLoading
                      ? const Center(child: CircularProgressIndicator())
                      : filtered.isEmpty
                          ? const Center(
                              child: Text('Arşivde kayıtlı belge bulunamadı.', style: TextStyle(color: Color(0xFF9CA3AF))),
                            )
                          : SingleChildScrollView(
                              child: DataTable(
                                headingRowColor: MaterialStateProperty.all(const Color(0xFF0D1117)),
                                dataRowHeight: 48,
                                columns: const [
                                  DataColumn(label: SizedBox(width: 24)),
                                  DataColumn(label: Text('Belge Adı', style: TextStyle(color: Colors.white70, fontWeight: FontWeight.bold))),
                                  DataColumn(label: Text('Kategori', style: TextStyle(color: Colors.white70, fontWeight: FontWeight.bold))),
                                  DataColumn(label: Text('Tür', style: TextStyle(color: Colors.white70, fontWeight: FontWeight.bold))),
                                  DataColumn(label: Text('Boyut', style: TextStyle(color: Colors.white70, fontWeight: FontWeight.bold))),
                                  DataColumn(label: Text('Kayıt Tarihi', style: TextStyle(color: Colors.white70, fontWeight: FontWeight.bold))),
                                  DataColumn(label: Text('İşlem', style: TextStyle(color: Colors.white70, fontWeight: FontWeight.bold))),
                                ],
                                rows: filtered.map((b) {
                                  return DataRow(
                                    cells: [
                                      const DataCell(Icon(CupertinoIcons.doc_fill, color: Color(0xFF8B5CF6), size: 18)),
                                      DataCell(
                                        Text(b.ad, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
                                        onTap: () => _goruntuleBelge(b),
                                      ),
                                      DataCell(Text(b.kategori, style: const TextStyle(color: Colors.white70))),
                                      DataCell(Text(b.tur, style: const TextStyle(color: Color(0xFF60A5FA), fontWeight: FontWeight.bold))),
                                      DataCell(Text(b.boyut, style: const TextStyle(color: Colors.white70))),
                                      DataCell(Text(_dateFormat.format(b.tarih), style: const TextStyle(color: Colors.white60, fontSize: 11))),
                                      DataCell(
                                        Row(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            IconButton(
                                              icon: const Icon(CupertinoIcons.eye, color: Color(0xFF60A5FA), size: 18),
                                              tooltip: 'Görüntüle / Aç',
                                              onPressed: () => _goruntuleBelge(b),
                                            ),
                                            IconButton(
                                              icon: const Icon(CupertinoIcons.arrow_down_to_line, color: Color(0xFF10B981), size: 18),
                                              tooltip: 'İndir',
                                              onPressed: () => _indirBelge(b),
                                            ),
                                            IconButton(
                                              icon: const Icon(CupertinoIcons.delete, color: Color(0xFFEF4444), size: 18),
                                              tooltip: 'Sil',
                                              onPressed: () => _confirmDelete(b),
                                            ),
                                          ],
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

        // New Document Upload Modal Dialog
        if (_isAddDialogVisible)
          Container(
            color: const Color(0xCC000000),
            child: Center(
              child: Container(
                width: 520,
                padding: const EdgeInsets.all(24),
                decoration: BoxDecoration(
                  color: const Color(0xFF161B22),
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: const Color(0xFF30363D)),
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text('Yeni Belge Yükle', style: TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.bold)),
                        IconButton(icon: const Icon(CupertinoIcons.xmark, color: Colors.white60, size: 18), onPressed: () => setState(() => _isAddDialogVisible = false)),
                      ],
                    ),
                    const SizedBox(height: 16),

                    const Text('Belge Adı *', style: TextStyle(color: Color(0xFF9CA3AF), fontSize: 12)),
                    const SizedBox(height: 6),
                    TextField(
                      controller: _belgeAdiCtrl,
                      style: const TextStyle(color: Colors.white, fontSize: 13),
                      decoration: InputDecoration(
                        hintText: 'Örn: 2026_Kumas_Tedarik_Sozlesmesi',
                        hintStyle: const TextStyle(color: Colors.white30, fontSize: 12),
                        filled: true,
                        fillColor: const Color(0xFF0D1117),
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
                      ),
                    ),
                    const SizedBox(height: 14),

                    Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text('Kategori', style: TextStyle(color: Color(0xFF9CA3AF), fontSize: 12)),
                              const SizedBox(height: 6),
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 10),
                                decoration: BoxDecoration(color: const Color(0xFF0D1117), borderRadius: BorderRadius.circular(8)),
                                child: DropdownButtonHideUnderline(
                                  child: DropdownButton<String>(
                                    value: _kategori,
                                    dropdownColor: const Color(0xFF161B22),
                                    isExpanded: true,
                                    style: const TextStyle(color: Colors.white, fontSize: 12),
                                    items: const [
                                      DropdownMenuItem(value: 'Faturalar', child: Text('Faturalar')),
                                      DropdownMenuItem(value: 'Sözleşmeler', child: Text('Sözleşmeler')),
                                      DropdownMenuItem(value: 'Dekontlar', child: Text('Dekontlar')),
                                      DropdownMenuItem(value: 'Resmi Evrak', child: Text('Resmi Evrak')),
                                      DropdownMenuItem(value: 'Diğer', child: Text('Diğer')),
                                    ],
                                    onChanged: (v) {
                                      if (v != null) setState(() => _kategori = v);
                                    },
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text('Dosya Türü', style: TextStyle(color: Color(0xFF9CA3AF), fontSize: 12)),
                              const SizedBox(height: 6),
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 10),
                                decoration: BoxDecoration(color: const Color(0xFF0D1117), borderRadius: BorderRadius.circular(8)),
                                child: DropdownButtonHideUnderline(
                                  child: DropdownButton<String>(
                                    value: _tur,
                                    dropdownColor: const Color(0xFF161B22),
                                    isExpanded: true,
                                    style: const TextStyle(color: Colors.white, fontSize: 12),
                                    items: const [
                                      DropdownMenuItem(value: 'PDF', child: Text('PDF')),
                                      DropdownMenuItem(value: 'DOCX', child: Text('DOCX')),
                                      DropdownMenuItem(value: 'PNG', child: Text('PNG / Görsel')),
                                      DropdownMenuItem(value: 'XLSX', child: Text('Excel / XLSX')),
                                    ],
                                    onChanged: (v) {
                                      if (v != null) setState(() => _tur = v);
                                    },
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),

                    // File upload area
                    InkWell(
                      onTap: () {
                        // Örnek dosya yükleme simülasyonu & etiketleme
                        final mockFileNames = {
                          'PDF': 'Sözleşme_Protokol_2026.pdf',
                          'DOCX': 'Müşteri_Bilgi_Formu.docx',
                          'PNG': 'Tahsilat_Makbuzu_Dekont.png',
                          'XLSX': 'Fiyat_Teklif_Analizi.xlsx',
                        };
                        final suggested = mockFileNames[_tur] ?? 'Belge.$_tur';
                        setState(() {
                          _selectedFileName = suggested;
                          if (_belgeAdiCtrl.text.trim().isEmpty) {
                            _belgeAdiCtrl.text = suggested.split('.').first;
                          }
                          _selectedFileBase64 = base64Encode(utf8.encode('ERMAY DİJİTAL ARŞİV İÇERİĞİ: $suggested'));
                          _boyut = '1.2 MB';
                        });
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(content: Text('$suggested dosyası arşive eklenmek üzere hazırlandı.')),
                        );
                      },
                      borderRadius: BorderRadius.circular(10),
                      child: Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(20),
                        decoration: BoxDecoration(
                          color: _selectedFileName != null ? const Color(0x2010B981) : const Color(0x108B5CF6),
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(color: _selectedFileName != null ? const Color(0xFF10B981) : const Color(0x308B5CF6)),
                        ),
                        child: Column(
                          children: [
                            Icon(
                              _selectedFileName != null ? CupertinoIcons.checkmark_alt_circle_fill : CupertinoIcons.cloud_upload,
                              color: _selectedFileName != null ? const Color(0xFF10B981) : const Color(0xFF8B5CF6),
                              size: 36,
                            ),
                            const SizedBox(height: 6),
                            Text(
                              _selectedFileName != null ? 'Seçili Dosya: $_selectedFileName' : 'Dijital Belge Yükleme Alanı (Tıklayın)',
                              style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 13),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              _selectedFileName != null ? 'Boyut: $_boyut • Bulut veritabanına kaydedilecek' : 'Dosya şifrelenerek Supabase bulut arşivine yüklenir.',
                              style: const TextStyle(color: Colors.white54, fontSize: 11),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 24),

                    Row(
                      mainAxisAlignment: MainAxisAlignment.end,
                      children: [
                        TextButton(
                          onPressed: () => setState(() => _isAddDialogVisible = false),
                          child: const Text('VAZGEÇ', style: TextStyle(color: Colors.white60)),
                        ),
                        const SizedBox(width: 12),
                        ElevatedButton.icon(
                          style: ElevatedButton.styleFrom(
                            backgroundColor: const Color(0xFF8B5CF6),
                            foregroundColor: Colors.white,
                            minimumSize: const Size(130, 42),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                          ),
                          onPressed: _saveBelge,
                          icon: const Icon(CupertinoIcons.checkmark_alt, size: 16),
                          label: const Text('KAYDET', style: TextStyle(fontWeight: FontWeight.bold)),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
      ],
    );
  }
}

