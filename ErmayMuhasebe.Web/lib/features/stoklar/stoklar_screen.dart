import 'dart:convert';
import 'dart:typed_data';

import 'package:excel/excel.dart' as excel_pkg;
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:printing/printing.dart';

import '../../core/models/app_models.dart';
import '../../core/services/pdf_report_generator.dart';
import '../../core/services/supabase_service.dart';
import '../../core/services/web_file_downloader.dart';
import 'stok_grup_duzenle_dialog.dart';

class StoklarScreen extends StatefulWidget {
  const StoklarScreen({super.key});

  @override
  State<StoklarScreen> createState() => _StoklarScreenState();
}

class _StoklarScreenState extends State<StoklarScreen> {
  final _currencyFormat = NumberFormat.currency(locale: 'tr_TR', symbol: '₺', decimalDigits: 2);
  final _dateFormat = DateFormat('dd.MM.yyyy');

  final _searchController = TextEditingController();
  List<StokKart> _allStoklar = [];
  List<StokKart> _filteredStoklar = [];
  StokKart? _selectedStok;

  List<StokHareket> _stokHareketler = [];
  StokHareket? _selectedHareket;
  bool _isLoadingStoklar = true;
  bool _isLoadingHareketler = false;

  // Filtreler & Sayfalama
  bool _onlyWithBalance = false;
  int _currentPage = 1;
  final int _pageSize = 25;

  // Form State (Sağ Panel)
  bool _isEditMode = false;
  final _kodCtrl = TextEditingController();
  final _adCtrl = TextEditingController();
  String _selectedGrup = 'Genel';
  String _selectedBirim = 'Adet';
  final _ortAlisCtrl = TextEditingController(text: '0,00');
  final _alisCtrl = TextEditingController(text: '0,00');
  final _ortSatisCtrl = TextEditingController(text: '0,00');
  final _satisCtrl = TextEditingController(text: '0,00');
  final _kdvCtrl = TextEditingController(text: '20');
  final _acilisCtrl = TextEditingController(text: '0');

  List<String> _gruplar = ['Genel', 'Hammadde', 'Mamül', 'Ticari Mal', 'Hizmet'];
  final List<String> _birimler = ['Kg', 'Adet', 'Mt', 'Top'];

  String? _statusMessage;
  String? _errorMessage;
  String? _successMessage;

  @override
  void initState() {
    super.initState();
    _resetFormToNew();
    _loadGroups();
    _loadStoklar();
  }

  Future<void> _loadGroups() async {
    final list = await SupabaseService().fetchStokGruplari();
    if (mounted && list.isNotEmpty) {
      setState(() {
        final groupNames = list.map((g) => g.grupAdi).toSet().toList();
        if (!groupNames.contains('Genel')) groupNames.insert(0, 'Genel');
        _gruplar = groupNames;
        if (!_gruplar.contains(_selectedGrup)) _selectedGrup = _gruplar.first;
      });
    }
  }

  @override
  void dispose() {
    _searchController.dispose();
    _kodCtrl.dispose();
    _adCtrl.dispose();
    _ortAlisCtrl.dispose();
    _alisCtrl.dispose();
    _ortSatisCtrl.dispose();
    _satisCtrl.dispose();
    _kdvCtrl.dispose();
    _acilisCtrl.dispose();
    super.dispose();
  }

  void _resetFormToNew() {
    setState(() {
      _isEditMode = false;
      _kodCtrl.text = 'STK-${DateTime.now().millisecondsSinceEpoch.toString().substring(7)}';
      _adCtrl.clear();
      _selectedGrup = 'Genel';
      _selectedBirim = 'Adet';
      _ortAlisCtrl.text = '0,00';
      _alisCtrl.text = '0,00';
      _ortSatisCtrl.text = '0,00';
      _satisCtrl.text = '0,00';
      _kdvCtrl.text = '20';
      _acilisCtrl.text = '0';
      _errorMessage = null;
      _successMessage = null;
      _statusMessage = null;
    });
  }

  void _fillFormWithSelected(StokKart stok) {
    setState(() {
      _isEditMode = true;
      _kodCtrl.text = stok.kod;
      _adCtrl.text = stok.ad;
      _selectedGrup = _gruplar.contains(stok.kategori) ? stok.kategori : 'Genel';
      _selectedBirim = _birimler.contains(stok.birim) ? stok.birim : 'Adet';
      _ortAlisCtrl.text = stok.ortalamaAlisFiyati.toStringAsFixed(2);
      _alisCtrl.text = stok.alisFiyati.toStringAsFixed(2);
      _ortSatisCtrl.text = stok.ortalamaSatisFiyati.toStringAsFixed(2);
      _satisCtrl.text = stok.satisFiyati.toStringAsFixed(2);
      _kdvCtrl.text = stok.kdvOrani.toString();
      _acilisCtrl.text = stok.acilisBakiye.toStringAsFixed(0);
      _errorMessage = null;
      _successMessage = null;
    });
  }

  Future<void> _loadStoklar() async {
    setState(() => _isLoadingStoklar = true);
    try {
      final list = await SupabaseService().fetchStoklar();
      if (!mounted) return;
      setState(() {
        _allStoklar = list;
        _applyFilter();
        _isLoadingStoklar = false;
        if (_filteredStoklar.isNotEmpty) {
          if (_selectedStok == null || !_filteredStoklar.any((s) => s.id == _selectedStok!.id)) {
            _selectStok(_filteredStoklar.first);
          }
        } else {
          _selectedStok = null;
          _stokHareketler = [];
        }
      });
    } catch (_) {
      if (mounted) setState(() => _isLoadingStoklar = false);
    }
  }

  void _applyFilter() {
    final query = _searchController.text.trim().toLowerCase();
    _filteredStoklar = _allStoklar.where((s) {
      if (_onlyWithBalance && s.miktar.abs() < 0.001) return false;
      if (query.isNotEmpty) {
        final matchAd = s.ad.toLowerCase().contains(query);
        final matchKod = s.kod.toLowerCase().contains(query);
        final matchGrup = s.kategori.toLowerCase().contains(query);
        final matchBarkod = s.barkod.contains(query);
        if (!matchAd && !matchKod && !matchGrup && !matchBarkod) return false;
      }
      return true;
    }).toList();

    _currentPage = 1;
  }

  Future<void> _selectStok(StokKart stok) async {
    setState(() {
      _selectedStok = stok;
      _fillFormWithSelected(stok);
      _isLoadingHareketler = true;
    });

    try {
      final hareketler = await SupabaseService().fetchStokHareketler(stok.id);
      if (!mounted) return;
      setState(() {
        _stokHareketler = hareketler;
        _isLoadingHareketler = false;
      });
    } catch (_) {
      if (mounted) setState(() => _isLoadingHareketler = false);
    }
  }

  List<StokKart> get _pagedStoklar {
    final start = (_currentPage - 1) * _pageSize;
    if (start >= _filteredStoklar.length) return [];
    final end = (start + _pageSize > _filteredStoklar.length) ? _filteredStoklar.length : start + _pageSize;
    return _filteredStoklar.sublist(start, end);
  }

  int get _totalPages => (_filteredStoklar.isEmpty) ? 1 : (_filteredStoklar.length / _pageSize).ceil();

  // Stok Kartı Kaydet (Yeni veya Güncelleme)
  Future<void> _saveStok() async {
    final ad = _adCtrl.text.trim();
    if (ad.isEmpty) {
      setState(() => _errorMessage = 'Stok Adı boş bırakılamaz.');
      return;
    }

    final alis = double.tryParse(_alisCtrl.text.replaceAll(',', '.')) ?? 0.0;
    final ortAlis = double.tryParse(_ortAlisCtrl.text.replaceAll(',', '.')) ?? alis;
    final satis = double.tryParse(_satisCtrl.text.replaceAll(',', '.')) ?? 0.0;
    final ortSatis = double.tryParse(_ortSatisCtrl.text.replaceAll(',', '.')) ?? satis;
    final kdv = int.tryParse(_kdvCtrl.text.trim()) ?? 20;
    final acilis = double.tryParse(_acilisCtrl.text.replaceAll(',', '.')) ?? 0.0;

    final newStok = StokKart(
      id: _isEditMode && _selectedStok != null ? _selectedStok!.id : '0',
      uuid: _isEditMode && _selectedStok != null
          ? _selectedStok!.uuid
          : 'stok_${DateTime.now().millisecondsSinceEpoch}',
      kod: _kodCtrl.text.trim(),
      ad: ad,
      kategori: _selectedGrup,
      birim: _selectedBirim,
      ortalamaAlisFiyati: ortAlis,
      ortalamaSatisFiyati: ortSatis,
      alisFiyati: alis,
      satisFiyati: satis,
      kdvOrani: kdv,
      miktar: _isEditMode && _selectedStok != null ? _selectedStok!.miktar : acilis,
      acilisBakiye: acilis,
    );

    setState(() {
      _errorMessage = null;
      _statusMessage = 'Kaydediliyor...';
    });

    final ok = await SupabaseService().saveStok(newStok);
    if (!mounted) return;

    if (ok) {
      setState(() {
        _statusMessage = null;
        _successMessage = 'Stok kartı başarıyla kaydedildi.';
      });
      _loadStoklar();
    } else {
      setState(() {
        _statusMessage = null;
        _errorMessage = 'Kayıt sırasında bir hata oluştu.';
      });
    }
  }

  // Stok Girişi / Çıkışı İşlemi Modalı
  void _showManualIslemDialog(String tur) {
    if (_selectedStok == null) return;
    final miktarCtrl = TextEditingController(text: '1');
    final fiyatCtrl = TextEditingController(
      text: (tur == 'GİRİŞ' ? _selectedStok!.alisFiyati : _selectedStok!.satisFiyati).toStringAsFixed(2),
    );
    final evrakCtrl = TextEditingController(
      text: (tur == 'GİRİŞ' ? 'STK-GIR-' : 'STK-CIK-') +
          DateTime.now().millisecondsSinceEpoch.toString().substring(7),
    );
    final aciklamaCtrl = TextEditingController(text: 'Manuel Stok $tur');
    bool isSaving = false;

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setDlgState) => AlertDialog(
          backgroundColor: const Color(0xFF161B22),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
            side: const BorderSide(color: Colors.white24),
          ),
          title: Row(
            children: [
              Icon(
                tur == 'GİRİŞ' ? CupertinoIcons.plus_square_fill : CupertinoIcons.minus_square_fill,
                color: tur == 'GİRİŞ' ? const Color(0xFF10B981) : const Color(0xFFF59E0B),
              ),
              const SizedBox(width: 10),
              Text(
                'Stok $tur İşlemi',
                style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 16),
              ),
            ],
          ),
          content: SizedBox(
            width: 400,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Ürün: ${_selectedStok!.ad} (${_selectedStok!.kod})',
                  style: const TextStyle(color: Color(0xFF60A5FA), fontWeight: FontWeight.w600, fontSize: 13),
                ),
                const SizedBox(height: 14),
                TextField(
                  controller: miktarCtrl,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  style: const TextStyle(color: Colors.white),
                  decoration: InputDecoration(
                    labelText: 'İşlem Miktarı (${_selectedStok!.birim}) *',
                    labelStyle: const TextStyle(color: Colors.white70),
                    prefixIcon: const Icon(CupertinoIcons.number, color: Colors.white70),
                    enabledBorder: const OutlineInputBorder(borderSide: BorderSide(color: Colors.white24)),
                    focusedBorder: const OutlineInputBorder(borderSide: BorderSide(color: Color(0xFF60A5FA))),
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: fiyatCtrl,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  style: const TextStyle(color: Colors.white),
                  decoration: const InputDecoration(
                    labelText: 'Birim Fiyat (₺)',
                    labelStyle: TextStyle(color: Colors.white70),
                    prefixIcon: Icon(CupertinoIcons.money_dollar, color: Colors.white70),
                    enabledBorder: OutlineInputBorder(borderSide: BorderSide(color: Colors.white24)),
                    focusedBorder: OutlineInputBorder(borderSide: BorderSide(color: Color(0xFF60A5FA))),
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: evrakCtrl,
                  style: const TextStyle(color: Colors.white),
                  decoration: const InputDecoration(
                    labelText: 'Evrak / Belge No',
                    labelStyle: TextStyle(color: Colors.white70),
                    prefixIcon: Icon(CupertinoIcons.doc, color: Colors.white70),
                    enabledBorder: OutlineInputBorder(borderSide: BorderSide(color: Colors.white24)),
                    focusedBorder: OutlineInputBorder(borderSide: BorderSide(color: Color(0xFF60A5FA))),
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: aciklamaCtrl,
                  style: const TextStyle(color: Colors.white),
                  decoration: const InputDecoration(
                    labelText: 'Açıklama',
                    labelStyle: TextStyle(color: Colors.white70),
                    prefixIcon: Icon(CupertinoIcons.text_quote, color: Colors.white70),
                    enabledBorder: OutlineInputBorder(borderSide: BorderSide(color: Colors.white24)),
                    focusedBorder: OutlineInputBorder(borderSide: BorderSide(color: Color(0xFF60A5FA))),
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: const Text('VAZGEÇ', style: TextStyle(color: Colors.white54)),
            ),
            ElevatedButton(
              onPressed: isSaving
                  ? null
                  : () async {
                      final miktar = double.tryParse(miktarCtrl.text.replaceAll(',', '.')) ?? 0.0;
                      if (miktar <= 0) return;
                      final fiyat = double.tryParse(fiyatCtrl.text.replaceAll(',', '.')) ?? 0.0;

                      setDlgState(() => isSaving = true);
                      final h = StokHareket(
                        id: '0',
                        uuid: 'hareket_${DateTime.now().millisecondsSinceEpoch}',
                        stokId: _selectedStok!.id,
                        stokKodu: _selectedStok!.kod,
                        stokAdi: _selectedStok!.ad,
                        tarih: DateTime.now(),
                        evrakNo: evrakCtrl.text.trim(),
                        hareketTuru: tur,
                        miktar: miktar,
                        birim: _selectedStok!.birim,
                        birimFiyat: fiyat,
                        toplamTutar: miktar * fiyat,
                        aciklama: aciklamaCtrl.text.trim(),
                      );

                      await SupabaseService().saveStokHareket(h);
                      if (mounted) {
                        Navigator.of(ctx).pop();
                        _loadStoklar();
                      }
                    },
              style: ElevatedButton.styleFrom(
                backgroundColor: tur == 'GİRİŞ' ? const Color(0xFF10B981) : const Color(0xFFF59E0B),
              ),
              child: const Text('KAYDET', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
            ),
          ],
        ),
      ),
    );
  }

  // Stok Kartı Silme Onayı
  void _confirmDeleteStok() {
    if (_selectedStok == null) return;
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF080A0C),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: const BorderSide(color: Color(0x66FF416C)),
        ),
        title: Row(
          children: const [
            Icon(CupertinoIcons.exclamationmark_triangle_fill, color: Color(0xFFFF416C)),
            SizedBox(width: 8),
            Text('Onay Gerekiyor', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
          ],
        ),
        content: Text(
          '${_selectedStok!.ad} stok kartını ve geçmiş hareketlerini silmek istediğinize emin misiniz?\nBu işlem geri alınamaz.',
          style: const TextStyle(color: Colors.white70, fontSize: 13),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('VAZGEÇ', style: TextStyle(color: Colors.white54)),
          ),
          ElevatedButton(
            onPressed: () async {
              Navigator.of(ctx).pop();
              await SupabaseService().deleteStok(_selectedStok!.id);
              _resetFormToNew();
              _loadStoklar();
            },
            style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFFEF4444)),
            child: const Text('EVET, SİL', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
          ),
        ],
      ),
    );
  }

  // Stok Hareketini Silme (Masaüstü Birebir)
  void _deleteHareket(StokHareket h) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF161B22),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Row(
          children: [
            Icon(CupertinoIcons.exclamationmark_triangle_fill, color: Colors.redAccent),
            SizedBox(width: 8),
            Text('Stok Hareketi Silme', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
          ],
        ),
        content: Text(
          '${_dateFormat.format(h.tarih)} tarihli ${h.evrakNo} nolu ${h.hareketTuru} (${h.miktar} ${h.birim}) hareketini silmek istediğinize emin misiniz?\nStok kartındaki mevcut miktar otomatik geri düzeltilecektir.',
          style: const TextStyle(color: Colors.white70, fontSize: 13),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('VAZGEÇ'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: Colors.redAccent, foregroundColor: Colors.white),
            onPressed: () async {
              Navigator.of(ctx).pop();
              final ok = await SupabaseService().deleteStokHareket(h);
              if (ok) {
                _loadStoklar();
                if (_selectedStok != null) _selectStok(_selectedStok!);
                if (mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('Stok hareketi silindi ve miktar geri güncellendi.')),
                  );
                }
              }
            },
            child: const Text('SİL'),
          ),
        ],
      ),
    );
  }

  void _deleteSelectedHareket() {
    if (_selectedHareket != null) {
      _deleteHareket(_selectedHareket!);
    } else if (_stokHareketler.isNotEmpty) {
      _deleteHareket(_stokHareketler.first);
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Lütfen silmek istediğiniz hareket satırını seçiniz.')),
      );
    }
  }

  // Stok Raporları (Envanter Değeri ve Durum Raporu)
  // MASAÜSTÜ BİREBİR: Seçili Stok Hareketleri Raporu
  void _generateStokHareketleriRaporu() async {
    if (_selectedStok == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Lütfen hareket raporu almak istediğiniz stok kartını seçin.'),
          backgroundColor: Color(0xFFF59E0B),
        ),
      );
      return;
    }

    try {
      final pdfBytes = await PdfReportGenerator.generateStokHareketleriPdf(
        stok: _selectedStok!,
        hareketler: _stokHareketler,
      );
      await Printing.layoutPdf(
        name: 'StokHareket_${_selectedStok!.kod}.pdf',
        onLayout: (format) async => pdfBytes,
      );
    } catch (e) {
      debugPrint('[StoklarScreen] Stok hareketleri rapor hatası: $e');
      final pdfBytes = await PdfReportGenerator.generateStokHareketleriPdf(
        stok: _selectedStok!,
        hareketler: _stokHareketler,
      );
      await WebFileDownloader.downloadFile('StokHareket_${_selectedStok!.kod}.pdf', pdfBytes);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Rapor PDF olarak indirildi (StokHareket_${_selectedStok!.kod}.pdf)')),
        );
      }
    }
  }

  // MASAÜSTÜ BİREBİR: Toplu Stok Raporu
  void _generateTopluStokRaporu() async {
    if (_allStoklar.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Yazdırılacak stok kaydı bulunamadı.')),
      );
      return;
    }

    try {
      final pdfBytes = await PdfReportGenerator.generateStokListesiPdf(stoklar: _allStoklar);
      await Printing.layoutPdf(
        name: 'Toplu_Stok_Raporu_${DateTime.now().year}.pdf',
        onLayout: (format) async => pdfBytes,
      );
    } catch (e) {
      debugPrint('[StoklarScreen] Toplu stok rapor hatası: $e');
      final pdfBytes = await PdfReportGenerator.generateStokListesiPdf(stoklar: _allStoklar);
      await WebFileDownloader.downloadFile('Toplu_Stok_Raporu_${DateTime.now().year}.pdf', pdfBytes);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Toplu stok raporu PDF olarak indirildi.')),
        );
      }
    }
  }

  // MASAÜSTÜ BİREBİR: Yazdır Butonu (PrintStokListCommand)
  void _printStokListesi() async {
    if (_allStoklar.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Yazdırılacak stok kaydı bulunamadı.')),
      );
      return;
    }

    try {
      if (_selectedStok != null && _stokHareketler.isNotEmpty) {
        final pdfBytes = await PdfReportGenerator.generateStokHareketleriPdf(
          stok: _selectedStok!,
          hareketler: _stokHareketler,
        );
        await Printing.layoutPdf(
          name: 'StokHareket_${_selectedStok!.kod}.pdf',
          onLayout: (format) async => pdfBytes,
        );
      } else {
        final pdfBytes = await PdfReportGenerator.generateStokListesiPdf(stoklar: _allStoklar);
        await Printing.layoutPdf(
          name: 'Stok_Listesi_${DateTime.now().year}.pdf',
          onLayout: (format) async => pdfBytes,
        );
      }
    } catch (e) {
      debugPrint('[StoklarScreen] Yazdır hatası: $e');
      final pdfBytes = await PdfReportGenerator.generateStokListesiPdf(stoklar: _allStoklar);
      await WebFileDownloader.downloadFile('Stok_Listesi_${DateTime.now().year}.pdf', pdfBytes);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Stok listesi PDF olarak indirildi.')),
        );
      }
    }
  }

  // MASAÜSTÜ BİREBİR: Stokları Excel (.xlsx) Olarak Dışa Aktar (ExportToExcelCommand)
  void _exportStoklarToExcel() async {
    if (_allStoklar.isEmpty) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Dışa aktarılacak stok kaydı bulunamadı. Lütfen önce stok kartı ekleyiniz.'),
            backgroundColor: Color(0xFFF59E0B),
          ),
        );
      }
      return;
    }

    try {
      final excelDoc = excel_pkg.Excel.createExcel();
      final sheetName = excelDoc.getDefaultSheet() ?? 'Stoklar';
      final sheet = excelDoc[sheetName];

      // Başlık Satırı
      final headers = [
        'Stok Kodu',
        'Stok Adı',
        'Barkod',
        'Kategori',
        'Birim',
        'Alış Fiyatı',
        'Satış Fiyatı',
        'KDV (%)',
        'Miktar',
        'Min Seviye',
        'Açıklama',
      ];

      for (int c = 0; c < headers.length; c++) {
        final cell = sheet.cell(excel_pkg.CellIndex.indexByColumnRow(columnIndex: c, rowIndex: 0));
        cell.value = excel_pkg.TextCellValue(headers[c]);
      }

      // Veri Satırları
      for (int r = 0; r < _allStoklar.length; r++) {
        final s = _allStoklar[r];
        final rowIdx = r + 1;
        sheet.cell(excel_pkg.CellIndex.indexByColumnRow(columnIndex: 0, rowIndex: rowIdx)).value =
            excel_pkg.TextCellValue(s.kod);
        sheet.cell(excel_pkg.CellIndex.indexByColumnRow(columnIndex: 1, rowIndex: rowIdx)).value =
            excel_pkg.TextCellValue(s.ad);
        sheet.cell(excel_pkg.CellIndex.indexByColumnRow(columnIndex: 2, rowIndex: rowIdx)).value =
            excel_pkg.TextCellValue(s.barkod);
        sheet.cell(excel_pkg.CellIndex.indexByColumnRow(columnIndex: 3, rowIndex: rowIdx)).value =
            excel_pkg.TextCellValue(s.kategori);
        sheet.cell(excel_pkg.CellIndex.indexByColumnRow(columnIndex: 4, rowIndex: rowIdx)).value =
            excel_pkg.TextCellValue(s.birim);
        sheet.cell(excel_pkg.CellIndex.indexByColumnRow(columnIndex: 5, rowIndex: rowIdx)).value =
            excel_pkg.DoubleCellValue(s.alisFiyati);
        sheet.cell(excel_pkg.CellIndex.indexByColumnRow(columnIndex: 6, rowIndex: rowIdx)).value =
            excel_pkg.DoubleCellValue(s.satisFiyati);
        sheet.cell(excel_pkg.CellIndex.indexByColumnRow(columnIndex: 7, rowIndex: rowIdx)).value =
            excel_pkg.IntCellValue(s.kdvOrani);
        sheet.cell(excel_pkg.CellIndex.indexByColumnRow(columnIndex: 8, rowIndex: rowIdx)).value =
            excel_pkg.DoubleCellValue(s.miktar);
        sheet.cell(excel_pkg.CellIndex.indexByColumnRow(columnIndex: 9, rowIndex: rowIdx)).value =
            excel_pkg.DoubleCellValue(s.kritikSeviye);
        sheet.cell(excel_pkg.CellIndex.indexByColumnRow(columnIndex: 10, rowIndex: rowIdx)).value =
            excel_pkg.TextCellValue(s.aciklama);
      }

      final fileBytes = excelDoc.save();
      if (fileBytes != null) {
        await WebFileDownloader.downloadExcelFile(
          'Stok_Listesi_${DateTime.now().year}.xlsx',
          Uint8List.fromList(fileBytes),
        );
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('${_allStoklar.length} adet stok Excel (.xlsx) olarak indirildi.'),
              backgroundColor: const Color(0xFF10B981),
            ),
          );
        }
      }
    } catch (e) {
      debugPrint('[StoklarScreen] Excel export error: $e');
      // Fallback CSV
      final buf = StringBuffer();
      buf.writeln('StokKodu;StokAdi;Barkod;Kategori;Birim;AlisFiyati;SatisFiyati;KDV;Miktar;MinSeviye;Aciklama');
      for (final s in _allStoklar) {
        buf.writeln('"${s.kod}";"${s.ad}";"${s.barkod}";"${s.kategori}";"${s.birim}";${s.alisFiyati};${s.satisFiyati};${s.kdvOrani};${s.miktar};${s.kritikSeviye};"${s.aciklama}"');
      }
      await WebFileDownloader.downloadCsv('Stok_Listesi_${DateTime.now().year}.csv', buf.toString());
    }
  }

  // MASAÜSTÜ BİREBİR: Boş Şablon İndir (DownloadTemplateCommand - Excel .xlsx Formatında)
  void _downloadTemplate() async {
    try {
      final excelDoc = excel_pkg.Excel.createExcel();
      final sheetName = excelDoc.getDefaultSheet() ?? 'Sayfa1';
      final sheet = excelDoc[sheetName];

      final headers = [
        'StokKodu',
        'StokAdi',
        'Barkod',
        'Kategori',
        'Birim',
        'AlisFiyati',
        'SatisFiyati',
        'KDV',
        'Miktar',
        'MinSeviye',
        'Aciklama',
      ];

      for (int c = 0; c < headers.length; c++) {
        sheet.cell(excel_pkg.CellIndex.indexByColumnRow(columnIndex: c, rowIndex: 0)).value =
            excel_pkg.TextCellValue(headers[c]);
      }

      // 2 Örnek Satır
      final sample1 = ['STK-001', 'Örnek Ürün Adı 1', '8690000000001', 'Genel', 'Adet', '50.00', '100.00', '20', '10', '5', 'Örnek stok açıklaması'];
      final sample2 = ['STK-002', 'Örnek Hammadde 2', '8690000000002', 'Hammadde', 'Kg', '25.50', '45.00', '10', '100', '10', 'Hammadde depo stoğu'];

      for (int c = 0; c < sample1.length; c++) {
        sheet.cell(excel_pkg.CellIndex.indexByColumnRow(columnIndex: c, rowIndex: 1)).value =
            excel_pkg.TextCellValue(sample1[c]);
        sheet.cell(excel_pkg.CellIndex.indexByColumnRow(columnIndex: c, rowIndex: 2)).value =
            excel_pkg.TextCellValue(sample2[c]);
      }

      final fileBytes = excelDoc.save();
      if (fileBytes != null) {
        await WebFileDownloader.downloadExcelFile(
          'Stok_Yukleme_Sablonu.xlsx',
          Uint8List.fromList(fileBytes),
        );
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Boş stok yükleme şablonu Excel (.xlsx) olarak indirildi.'),
              backgroundColor: Color(0xFF10B981),
            ),
          );
        }
      }
    } catch (e) {
      debugPrint('[StoklarScreen] downloadTemplate error: $e');
      const templateContent = 'StokKodu;StokAdi;Barkod;Kategori;Birim;AlisFiyati;SatisFiyati;KDV;Miktar;MinSeviye;Aciklama\n'
          'STK-001;Örnek Ürün Adı 1;8690000000001;Genel;Adet;50.00;100.00;20;10;5;Örnek stok açıklaması\n'
          'STK-002;Örnek Hammadde 2;8690000000002;Hammadde;Kg;25.50;45.00;10;100;10;Hammadde depo stoğu\n';
      await WebFileDownloader.downloadCsv('Stok_Yukleme_Sablonu.csv', templateContent);
    }
  }

  // Bozuk / binary aktarılan çöp stok kayıtlarını temizleme
  Future<void> _cleanCorruptedStocks() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF161B22),
        title: const Text('Bozuk Kayıtları Temizle', style: TextStyle(color: Colors.white)),
        content: const Text(
          'Hatalı veya binary bozulması nedeniyle eklenen çöp stok kartları temizlenecek. Devam etmek istiyor musunuz?',
          style: TextStyle(color: Colors.white70),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('İPTAL')),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFFEF4444)),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('TEMİZLE', style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );

    if (ok == true) {
      final count = await SupabaseService().cleanCorruptedStoklar();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('$count adet bozuk stok kaydı temizlendi.'),
            backgroundColor: const Color(0xFF10B981),
          ),
        );
        _loadStoklar();
      }
    }
  }

  // MASAÜSTÜ BİREBİR: Stok Sağ Tık Menüsü (Giriş, Çıkış, Rapor, Şablon, Düzenle, Sil)
  void _showStokContextMenu(BuildContext context, TapDownDetails details, StokKart stok) {
    _selectStok(stok);
    final overlay = Overlay.of(context).context.findRenderObject() as RenderBox?;
    if (overlay == null) return;

    final position = RelativeRect.fromRect(
      details.globalPosition & const Size(40, 40),
      Offset.zero & overlay.size,
    );

    showMenu<String>(
      context: context,
      position: position,
      color: const Color(0xFF161B22),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(10),
        side: const BorderSide(color: Color(0xFF30363D)),
      ),
      items: [
        PopupMenuItem(
          value: 'giris',
          child: Row(
            children: const [
              Icon(CupertinoIcons.plus_square, size: 16, color: Color(0xFF10B981)),
              SizedBox(width: 10),
              Text('Stok Girişi (F1)', style: TextStyle(color: Colors.white, fontSize: 13)),
            ],
          ),
        ),
        PopupMenuItem(
          value: 'cikis',
          child: Row(
            children: const [
              Icon(CupertinoIcons.minus_square, size: 16, color: Color(0xFFF59E0B)),
              SizedBox(width: 10),
              Text('Stok Çıkışı (F2)', style: TextStyle(color: Colors.white, fontSize: 13)),
            ],
          ),
        ),
        const PopupMenuDivider(height: 1),
        PopupMenuItem(
          value: 'rapor',
          child: Row(
            children: const [
              Icon(CupertinoIcons.doc_text, size: 16, color: Color(0xFF6366F1)),
              SizedBox(width: 10),
              Text('Stok Hareketleri Raporu', style: TextStyle(color: Colors.white, fontSize: 13)),
            ],
          ),
        ),
        PopupMenuItem(
          value: 'toplu_rapor',
          child: Row(
            children: const [
              Icon(CupertinoIcons.printer, size: 16, color: Color(0xFF22D3EE)),
              SizedBox(width: 10),
              Text('Toplu Stok Listesi Yazdır', style: TextStyle(color: Colors.white, fontSize: 13)),
            ],
          ),
        ),
        const PopupMenuDivider(height: 1),
        PopupMenuItem(
          value: 'sablon',
          child: Row(
            children: const [
              Icon(CupertinoIcons.arrow_down_doc, size: 16, color: Color(0xFF10B981)),
              SizedBox(width: 10),
              Text('Boş Şablon İndir (Excel/CSV)', style: TextStyle(color: Colors.white, fontSize: 13)),
            ],
          ),
        ),
        PopupMenuItem(
          value: 'duzenle',
          child: Row(
            children: const [
              Icon(CupertinoIcons.pencil, size: 16, color: Color(0xFF06B6D4)),
              SizedBox(width: 10),
              Text('Kartı Düzenle (F3)', style: TextStyle(color: Colors.white, fontSize: 13)),
            ],
          ),
        ),
        PopupMenuItem(
          value: 'sil',
          child: Row(
            children: const [
              Icon(CupertinoIcons.trash, size: 16, color: Color(0xFFFF416C)),
              SizedBox(width: 10),
              Text('Kartı Sil', style: TextStyle(color: Color(0xFFFF416C), fontSize: 13, fontWeight: FontWeight.bold)),
            ],
          ),
        ),
        PopupMenuItem(
          value: 'temizle',
          child: Row(
            children: const [
              Icon(CupertinoIcons.clear_circled, size: 16, color: Color(0xFFF59E0B)),
              SizedBox(width: 10),
              Text('Bozuk Verileri Temizle', style: TextStyle(color: Color(0xFFF59E0B), fontSize: 13)),
            ],
          ),
        ),
      ],
    ).then((val) {
      if (val == null) return;
      switch (val) {
        case 'giris':
          _showManualIslemDialog('GİRİŞ');
          break;
        case 'cikis':
          _showManualIslemDialog('ÇIKIŞ');
          break;
        case 'rapor':
          _generateStokHareketleriRaporu();
          break;
        case 'toplu_rapor':
          _generateTopluStokRaporu();
          break;
        case 'sablon':
          _downloadTemplate();
          break;
        case 'duzenle':
          _fillFormWithSelected(stok);
          break;
        case 'sil':
          _confirmDeleteStok();
          break;
        case 'temizle':
          _cleanCorruptedStocks();
          break;
      }
    });
  }

  // --- MASAÜSTÜ BİREBİR: EXCEL / CSV PARSER (ExcelService.cs Eşdeğeri) ---
  static String _normalizeKey(String text) {
    if (text.isEmpty) return '';
    return text.trim().toLowerCase()
        .replaceAll('ı', 'i')
        .replaceAll('ğ', 'g')
        .replaceAll('ü', 'u')
        .replaceAll('ş', 's')
        .replaceAll('ö', 'o')
        .replaceAll('ç', 'c')
        .replaceAll(' ', '')
        .replaceAll('_', '')
        .replaceAll('-', '')
        .replaceAll('.', '')
        .replaceAll(':', '')
        .replaceAll('%', '');
  }

  static String _cellToString(dynamic cell) {
    if (cell == null) return '';
    if (cell is excel_pkg.Data) {
      final v = cell.value;
      if (v == null) return '';
      return v.toString().trim();
    }
    return cell.toString().trim();
  }

  static double _parseDouble(dynamic val, [double def = 0.0]) {
    final s = _cellToString(val).replaceAll('"', '').replaceAll(' ', '').replaceAll('₺', '');
    if (s.isEmpty) return def;
    // 1.234,56 veya 1234.56 formatı
    if (s.contains(',') && s.contains('.')) {
      final clean = s.replaceAll('.', '').replaceAll(',', '.');
      return double.tryParse(clean) ?? def;
    }
    return double.tryParse(s.replaceAll(',', '.')) ?? def;
  }

  static int _parseInt(dynamic val, [int def = 0]) {
    final s = _cellToString(val).replaceAll('"', '').replaceAll(' ', '').replaceAll('%', '');
    if (s.isEmpty) return def;
    final d = _parseDouble(s, def.toDouble());
    return d.toInt();
  }

  static String _normalizeBirim(String raw) {
    final clean = raw.trim().toLowerCase();
    if (clean.contains('kg') || clean.contains('kilo')) return 'Kg';
    if (clean.contains('mt') || clean.contains('metre')) return 'Mt';
    if (clean.contains('top')) return 'Top';
    return 'Adet';
  }

  List<StokKart> _parseStoklarFromExcelBytes(Uint8List bytes) {
    final list = <StokKart>[];
    try {
      final excelDoc = excel_pkg.Excel.decodeBytes(bytes);
      if (excelDoc.tables.isEmpty) return list;

      // İlk dolu tabloyu seç
      excel_pkg.Sheet? targetSheet;
      for (final table in excelDoc.tables.values) {
        if (table.rows.isNotEmpty) {
          targetSheet = table;
          break;
        }
      }
      if (targetSheet == null || targetSheet.rows.isEmpty) return list;

      final rows = targetSheet.rows;
      if (rows.length <= 1) return list;

      // Başlık eşleme (Masaüstü ExcelService.cs FindPropertyByAlias mantığı)
      final headerRow = rows[0];
      int colKod = -1;
      int colAd = -1;
      int colBarkod = -1;
      int colKategori = -1;
      int colBirim = -1;
      int colAlis = -1;
      int colSatis = -1;
      int colKdv = -1;
      int colMiktar = -1;
      int colMin = -1;
      int colAciklama = -1;

      for (int c = 0; c < headerRow.length; c++) {
        final norm = _normalizeKey(_cellToString(headerRow[c]));
        if (norm.isEmpty) continue;

        if (colKod == -1 && ['stokkodu', 'stokkod', 'kod', 'urunkodu', 'urunno', 'skodu', 'malzemekodu'].contains(norm)) {
          colKod = c;
        } else if (colAd == -1 && ['stokadi', 'stokad', 'urunadi', 'urunad', 'ad', 'adi', 'malzemeadi', 'urun'].contains(norm)) {
          colAd = c;
        } else if (colBirim == -1 && ['birim', 'birimi', 'unit'].contains(norm)) {
          colBirim = c;
        } else if (colKategori == -1 && ['kategori', 'grup', 'grubu', 'stokgrubu', 'category', 'stokkategori'].contains(norm)) {
          colKategori = c;
        } else if (colAlis == -1 && ['alisfiyati', 'alisfiyat', 'alis', 'alisfiy', 'fiyat1'].contains(norm)) {
          colAlis = c;
        } else if (colSatis == -1 && ['satisfiyati', 'satisfiyat', 'satis', 'satisfiy', 'fiyat', 'fiyat2'].contains(norm)) {
          colSatis = c;
        } else if (colKdv == -1 && ['kdv', 'kdvorani', 'vergi', 'tax', 'vat'].contains(norm)) {
          colKdv = c;
        } else if (colMiktar == -1 && ['miktar', 'acilisbakiyesi', 'acilisbakiye', 'adet', 'stokmiktari', 'bakiye', 'stok'].contains(norm)) {
          colMiktar = c;
        } else if (colMin == -1 && ['minseviye', 'kritikseviye', 'minimumseviye', 'minmiktar', 'kritikstok'].contains(norm)) {
          colMin = c;
        } else if (colBarkod == -1 && ['barkod', 'barcode', 'barkodno'].contains(norm)) {
          colBarkod = c;
        } else if (colAciklama == -1 && ['aciklama', 'not', 'aciklamalar', 'description'].contains(norm)) {
          colAciklama = c;
        }
      }

      // Eğer başlık bulunamadıysa varsayılan sıra: Kod, Ad, Barkod, Kategori, Birim, Alış, Satış, KDV, Miktar...
      if (colKod == -1 && colAd == -1) {
        colKod = 0;
        if (headerRow.length > 1) colAd = 1;
        if (headerRow.length > 2) colBarkod = 2;
        if (headerRow.length > 3) colKategori = 3;
        if (headerRow.length > 4) colBirim = 4;
        if (headerRow.length > 5) colAlis = 5;
        if (headerRow.length > 6) colSatis = 6;
        if (headerRow.length > 7) colKdv = 7;
        if (headerRow.length > 8) colMiktar = 8;
        if (headerRow.length > 9) colMin = 9;
        if (headerRow.length > 10) colAciklama = 10;
      }

      for (int r = 1; r < rows.length; r++) {
        final row = rows[r];
        if (row.isEmpty) continue;

        String kod = colKod >= 0 && colKod < row.length ? _cellToString(row[colKod]) : '';
        String ad = colAd >= 0 && colAd < row.length ? _cellToString(row[colAd]) : '';

        // Boş satırları atla
        if (kod.isEmpty && ad.isEmpty) continue;
        if (kod.isEmpty) {
          kod = 'STK-${(r + 1000).toString().padLeft(6, '0')}';
        }
        if (ad.isEmpty) {
          ad = kod;
        }

        final barkod = colBarkod >= 0 && colBarkod < row.length ? _cellToString(row[colBarkod]) : '';
        final kategori = colKategori >= 0 && colKategori < row.length && _cellToString(row[colKategori]).isNotEmpty
            ? _cellToString(row[colKategori])
            : 'Genel';
        final birimRaw = colBirim >= 0 && colBirim < row.length ? _cellToString(row[colBirim]) : 'Adet';
        final birim = _normalizeBirim(birimRaw);

        final alis = colAlis >= 0 && colAlis < row.length ? _parseDouble(row[colAlis]) : 0.0;
        final satis = colSatis >= 0 && colSatis < row.length ? _parseDouble(row[colSatis]) : 0.0;
        final kdv = colKdv >= 0 && colKdv < row.length ? _parseInt(row[colKdv], 20) : 20;
        final miktar = colMiktar >= 0 && colMiktar < row.length ? _parseDouble(row[colMiktar]) : 0.0;
        final minSeviye = colMin >= 0 && colMin < row.length ? _parseDouble(row[colMin], 5.0) : 5.0;
        final aciklama = colAciklama >= 0 && colAciklama < row.length ? _cellToString(row[colAciklama]) : '';

        list.add(StokKart(
          id: '0',
          uuid: 'stk_imp_${kod.hashCode.abs()}_$r',
          kod: kod,
          ad: ad,
          barkod: barkod,
          kategori: kategori,
          birim: birim,
          alisFiyati: alis,
          satisFiyati: satis,
          ortalamaAlisFiyati: alis,
          ortalamaSatisFiyati: satis,
          kdvOrani: (kdv == 0 || kdv == 10 || kdv == 20) ? kdv : 20,
          miktar: miktar,
          kritikSeviye: minSeviye,
          aciklama: aciklama,
        ));
      }
    } catch (e) {
      debugPrint('[StoklarScreen] _parseStoklarFromExcelBytes error: $e');
    }
    return list;
  }

  List<StokKart> _parseStoklarFromCsvText(String text) {
    final list = <StokKart>[];
    if (text.trim().isEmpty) return list;

    final lines = text.split(RegExp(r'\r?\n'));
    if (lines.isEmpty) return list;

    // Ayraç tespit: ; veya , veya \t
    final firstLine = lines[0];
    final sep = firstLine.contains(';') ? ';' : (firstLine.contains('\t') ? '\t' : ',');
    final headerParts = firstLine.split(sep).map((p) => _normalizeKey(p.replaceAll('"', ''))).toList();

    int colKod = -1;
    int colAd = -1;
    int colBarkod = -1;
    int colKategori = -1;
    int colBirim = -1;
    int colAlis = -1;
    int colSatis = -1;
    int colKdv = -1;
    int colMiktar = -1;
    int colMin = -1;
    int colAciklama = -1;

    for (int c = 0; c < headerParts.length; c++) {
      final norm = headerParts[c];
      if (norm.isEmpty) continue;

      if (colKod == -1 && ['stokkodu', 'stokkod', 'kod', 'urunkodu', 'urunno', 'skodu', 'malzemekodu'].contains(norm)) {
        colKod = c;
      } else if (colAd == -1 && ['stokadi', 'stokad', 'urunadi', 'urunad', 'ad', 'adi', 'malzemeadi', 'urun'].contains(norm)) {
        colAd = c;
      } else if (colBirim == -1 && ['birim', 'birimi', 'unit'].contains(norm)) {
        colBirim = c;
      } else if (colKategori == -1 && ['kategori', 'grup', 'grubu', 'stokgrubu', 'category', 'stokkategori'].contains(norm)) {
        colKategori = c;
      } else if (colAlis == -1 && ['alisfiyati', 'alisfiyat', 'alis', 'alisfiy', 'fiyat1'].contains(norm)) {
        colAlis = c;
      } else if (colSatis == -1 && ['satisfiyati', 'satisfiyat', 'satis', 'satisfiy', 'fiyat', 'fiyat2'].contains(norm)) {
        colSatis = c;
      } else if (colKdv == -1 && ['kdv', 'kdvorani', 'vergi', 'tax', 'vat'].contains(norm)) {
        colKdv = c;
      } else if (colMiktar == -1 && ['miktar', 'acilisbakiyesi', 'acilisbakiye', 'adet', 'stokmiktari', 'bakiye', 'stok'].contains(norm)) {
        colMiktar = c;
      } else if (colMin == -1 && ['minseviye', 'kritikseviye', 'minimumseviye', 'minmiktar', 'kritikstok'].contains(norm)) {
        colMin = c;
      } else if (colBarkod == -1 && ['barkod', 'barcode', 'barkodno'].contains(norm)) {
        colBarkod = c;
      } else if (colAciklama == -1 && ['aciklama', 'not', 'aciklamalar', 'description'].contains(norm)) {
        colAciklama = c;
      }
    }

    if (colKod == -1 && colAd == -1) {
      colKod = 0;
      if (headerParts.length > 1) colAd = 1;
      if (headerParts.length > 2) colBarkod = 2;
      if (headerParts.length > 3) colKategori = 3;
      if (headerParts.length > 4) colBirim = 4;
      if (headerParts.length > 5) colAlis = 5;
      if (headerParts.length > 6) colSatis = 6;
      if (headerParts.length > 7) colKdv = 7;
      if (headerParts.length > 8) colMiktar = 8;
      if (headerParts.length > 9) colMin = 9;
      if (headerParts.length > 10) colAciklama = 10;
    }

    for (int r = 1; r < lines.length; r++) {
      final line = lines[r].trim();
      if (line.isEmpty) continue;

      final parts = line.split(sep).map((p) => p.replaceAll('"', '').trim()).toList();
      String kod = colKod >= 0 && colKod < parts.length ? parts[colKod] : '';
      String ad = colAd >= 0 && colAd < parts.length ? parts[colAd] : '';

      if (kod.isEmpty && ad.isEmpty) continue;
      if (kod.isEmpty) kod = 'STK-${(r + 1000).toString().padLeft(6, '0')}';
      if (ad.isEmpty) ad = kod;

      final barkod = colBarkod >= 0 && colBarkod < parts.length ? parts[colBarkod] : '';
      final kategori = colKategori >= 0 && colKategori < parts.length && parts[colKategori].isNotEmpty
          ? parts[colKategori]
          : 'Genel';
      final birim = colBirim >= 0 && colBirim < parts.length ? _normalizeBirim(parts[colBirim]) : 'Adet';
      final alis = colAlis >= 0 && colAlis < parts.length ? _parseDouble(parts[colAlis]) : 0.0;
      final satis = colSatis >= 0 && colSatis < parts.length ? _parseDouble(parts[colSatis]) : 0.0;
      final kdv = colKdv >= 0 && colKdv < parts.length ? _parseInt(parts[colKdv], 20) : 20;
      final miktar = colMiktar >= 0 && colMiktar < parts.length ? _parseDouble(parts[colMiktar]) : 0.0;
      final minSeviye = colMin >= 0 && colMin < parts.length ? _parseDouble(parts[colMin], 5.0) : 5.0;
      final aciklama = colAciklama >= 0 && colAciklama < parts.length ? parts[colAciklama] : '';

      list.add(StokKart(
        id: '0',
        uuid: 'stk_imp_${kod.hashCode.abs()}_$r',
        kod: kod,
        ad: ad,
        barkod: barkod,
        kategori: kategori,
        birim: birim,
        alisFiyati: alis,
        satisFiyati: satis,
        ortalamaAlisFiyati: alis,
        ortalamaSatisFiyati: satis,
        kdvOrani: (kdv == 0 || kdv == 10 || kdv == 20) ? kdv : 20,
        miktar: miktar,
        kritikSeviye: minSeviye,
        aciklama: aciklama,
      ));
    }

    return list;
  }

  // MASAÜSTÜ BİREBİR: Dıştan Stok İçe Aktarma Sihirbazı (ImportExcelCommand)
  void _showImportExcelDialog() {
    List<StokKart> parsedItems = [];
    String? loadedFileName;
    bool isImporting = false;
    double importProgress = 0.0;
    String statusMessage = '';

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setDlgState) => AlertDialog(
          backgroundColor: const Color(0xFF161B22),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
          title: Row(
            children: [
              const Icon(CupertinoIcons.arrow_up_doc_fill, color: Color(0xFF10B981), size: 24),
              const SizedBox(width: 8),
              const Text('Excel / CSV ile Toplu Stok Yükleme', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
              const Spacer(),
              ElevatedButton.icon(
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF007AFF),
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                ),
                onPressed: isImporting
                    ? null
                    : () async {
                        final picked = await WebFileDownloader.pickBinaryFile(
                          extensions: ['.xlsx', '.xls', '.csv', '.txt'],
                        );
                        if (picked != null && picked.bytes.isNotEmpty) {
                          List<StokKart> items = [];
                          final bytes = picked.bytes;

                          // Dosya tipi kontrolü: Binary PK (zip/xlsx) veya .xlsx/.xls uzantısı
                          final isZip = bytes.length > 2 && bytes[0] == 0x50 && bytes[1] == 0x4B;
                          if (picked.isExcel || isZip) {
                            items = _parseStoklarFromExcelBytes(bytes);
                          } else {
                            final text = utf8.decode(bytes, allowMalformed: true);
                            items = _parseStoklarFromCsvText(text);
                          }

                          setDlgState(() {
                            loadedFileName = picked.name;
                            parsedItems = items;
                            statusMessage = '${items.length} adet stok kartı başarıyla okundu.';
                          });
                        }
                      },
                icon: const Icon(CupertinoIcons.folder_badge_plus, size: 16),
                label: const Text('Excel Dosyası Seç (.xlsx / .csv)', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold)),
              ),
              const SizedBox(width: 8),
              TextButton.icon(
                onPressed: _downloadTemplate,
                icon: const Icon(CupertinoIcons.arrow_down_doc, size: 14, color: Color(0xFF60A5FA)),
                label: const Text('Şablonu İndir (.xlsx)', style: TextStyle(color: Color(0xFF60A5FA), fontSize: 12)),
              ),
            ],
          ),
          content: SizedBox(
            width: 760,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: const Color(0xFF0D1117),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: Colors.white12),
                  ),
                  child: Row(
                    children: [
                      const Icon(CupertinoIcons.info_circle_fill, color: Color(0xFF60A5FA), size: 20),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: const [
                            Text(
                              'Desteklenen Format: Microsoft Excel (.xlsx, .xls) ve CSV / Metin Dosyaları',
                              style: TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.bold),
                            ),
                            SizedBox(height: 3),
                            Text(
                              'Sütunlar otomatik algılanır: Stok Kodu, Stok Adı, Barkod, Kategori/Grup, Birim (Kg/Adet/Mt/Top), Alış Fiyatı, Satış Fiyatı, KDV, Miktar, Kritik Seviye, Açıklama.',
                              style: TextStyle(color: Colors.white60, fontSize: 11),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 14),

                if (loadedFileName != null)
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                    decoration: BoxDecoration(
                      color: const Color(0xFF10B981).withValues(alpha: 0.15),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: const Color(0xFF10B981).withValues(alpha: 0.4)),
                    ),
                    child: Row(
                      children: [
                        const Icon(CupertinoIcons.checkmark_seal_fill, color: Color(0xFF10B981), size: 20),
                        const SizedBox(width: 8),
                        Text(
                          'Dosya: $loadedFileName',
                          style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.bold),
                        ),
                        const Spacer(),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                          decoration: BoxDecoration(
                            color: const Color(0xFF10B981),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Text(
                            '${parsedItems.length} Stok Kartı Hazır',
                            style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.bold),
                          ),
                        ),
                      ],
                    ),
                  ),

                const SizedBox(height: 12),

                // Önizleme Tablosu
                if (parsedItems.isNotEmpty) ...[
                  const Text('İçe Aktarılacak Kayıtlardan Önizleme (İlk 5 Satır):',
                      style: TextStyle(color: Colors.white70, fontSize: 12, fontWeight: FontWeight.bold)),
                  const SizedBox(height: 6),
                  Container(
                    height: 160,
                    decoration: BoxDecoration(
                      color: const Color(0xFF0D1117),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: Colors.white12),
                    ),
                    child: ListView.separated(
                      itemCount: parsedItems.length > 5 ? 5 : parsedItems.length,
                      separatorBuilder: (_, __) => const Divider(height: 1, color: Colors.white10),
                      itemBuilder: (ctx, i) {
                        final s = parsedItems[i];
                        return Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                          child: Row(
                            children: [
                              SizedBox(
                                width: 110,
                                child: Text(s.kod,
                                    style: const TextStyle(color: Color(0xFF60A5FA), fontSize: 12, fontFamily: 'monospace', fontWeight: FontWeight.bold)),
                              ),
                              Expanded(
                                flex: 3,
                                child: Text(s.ad,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(color: Colors.white, fontSize: 12)),
                              ),
                              SizedBox(
                                width: 70,
                                child: Text(s.birim, style: const TextStyle(color: Colors.white60, fontSize: 11)),
                              ),
                              SizedBox(
                                width: 90,
                                child: Text('Alış: ${s.alisFiyati.toStringAsFixed(2)} ₺',
                                    style: const TextStyle(color: Colors.white70, fontSize: 11)),
                              ),
                              SizedBox(
                                width: 90,
                                child: Text('Satış: ${s.satisFiyati.toStringAsFixed(2)} ₺',
                                    style: const TextStyle(color: Color(0xFF10B981), fontSize: 11, fontWeight: FontWeight.bold)),
                              ),
                              SizedBox(
                                width: 70,
                                child: Text('Miktar: ${s.miktar.toStringAsFixed(0)}',
                                    style: const TextStyle(color: Colors.white70, fontSize: 11)),
                              ),
                            ],
                          ),
                        );
                      },
                    ),
                  ),
                ] else ...[
                  Container(
                    height: 140,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: const Color(0xFF0D1117),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: Colors.white12),
                    ),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: const [
                        Icon(CupertinoIcons.doc_text_search, size: 36, color: Colors.white30),
                        SizedBox(height: 8),
                        Text('Henüz bir dosya seçilmedi.', style: TextStyle(color: Colors.white60, fontSize: 13)),
                        SizedBox(height: 4),
                        Text('Lütfen yukarıdaki "Excel Dosyası Seç" butonuna tıklayarak dosyanızı seçin.',
                            style: TextStyle(color: Colors.white30, fontSize: 11)),
                      ],
                    ),
                  ),
                ],

                if (isImporting) ...[
                  const SizedBox(height: 14),
                  LinearProgressIndicator(value: importProgress > 0 ? importProgress : null, color: const Color(0xFF10B981)),
                  const SizedBox(height: 6),
                  Text(statusMessage, style: const TextStyle(color: Color(0xFF10B981), fontSize: 12)),
                ],
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: isImporting ? null : () => Navigator.of(ctx).pop(),
              child: const Text('VAZGEÇ', style: TextStyle(color: Colors.white60)),
            ),
            ElevatedButton.icon(
              style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF10B981), foregroundColor: Colors.white),
              icon: isImporting
                  ? const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2))
                  : const Icon(CupertinoIcons.check_mark, size: 16),
              label: Text(isImporting
                  ? 'Yükleniyor...'
                  : (parsedItems.isEmpty
                      ? 'İÇE AKTAR'
                      : '${parsedItems.length} STOK KARTINI İÇE AKTAR')),
              onPressed: (isImporting || parsedItems.isEmpty)
                  ? null
                  : () async {
                      setDlgState(() {
                        isImporting = true;
                        importProgress = 0.05;
                        statusMessage = '${parsedItems.length} stok kartı veritabanına aktarılıyor...';
                      });

                      final total = parsedItems.length;
                      final savedCount = await SupabaseService().saveStoklarBatch(
                        parsedItems,
                        onProgress: (cur, tot) {
                          setDlgState(() {
                            importProgress = tot > 0 ? cur / tot : 0.5;
                            statusMessage = '$cur / $tot stok kartı kaydedildi...';
                          });
                        },
                      );

                      if (context.mounted) {
                        Navigator.of(ctx).pop();
                        _loadStoklar();
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text('$savedCount / $total stok kartı başarıyla yüklendi ve güncellendi!'),
                            backgroundColor: const Color(0xFF10B981),
                          ),
                        );
                      }
                    },
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      color: const Color(0xFF0D1117),
      padding: const EdgeInsets.all(8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // SOL SÜTUN: 2.2* (Stok Listesi Üstte, Stok Hareketleri Altta)
          Expanded(
            flex: 22,
            child: Column(
              children: [
                // 1. STOK LİSTESİ PANELİ (Üst Kısım)
                Expanded(
                  flex: 14,
                  child: Container(
                    decoration: BoxDecoration(
                      color: const Color(0xFF161B22),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: Colors.white.withValues(alpha: 0.15)),
                    ),
                    clipBehavior: Clip.antiAlias,
                    child: Column(
                      children: [
                        // Header Bar (Arama, Bakiye Göster, Sayfalama, Toplam)
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                          color: Colors.white.withValues(alpha: 0.04),
                          child: SingleChildScrollView(
                            scrollDirection: Axis.horizontal,
                            child: Row(
                              children: [
                                const Icon(CupertinoIcons.archivebox_fill, color: Color(0xFF60A5FA), size: 18),
                                const SizedBox(width: 8),
                                const Text(
                                  'Stok Listesi',
                                  style: TextStyle(
                                    color: Color(0xFF60A5FA),
                                    fontWeight: FontWeight.bold,
                                    fontSize: 14,
                                  ),
                                ),
                                const SizedBox(width: 20),

                                // Arama Kutusu
                                Container(
                                  width: 240,
                                  height: 34,
                                  decoration: BoxDecoration(
                                    color: const Color(0xFF0D1117),
                                    borderRadius: BorderRadius.circular(17),
                                    border: Border.all(color: Colors.white24),
                                  ),
                                  child: TextField(
                                    controller: _searchController,
                                    onChanged: (_) => setState(_applyFilter),
                                    style: const TextStyle(color: Colors.white, fontSize: 12),
                                    decoration: const InputDecoration(
                                      hintText: 'Stok Kodu / Adı / Barkodu...',
                                      hintStyle: TextStyle(color: Colors.white38, fontSize: 12),
                                      prefixIcon: Icon(CupertinoIcons.search, size: 16, color: Colors.white54),
                                      isDense: true,
                                      border: InputBorder.none,
                                      enabledBorder: InputBorder.none,
                                      focusedBorder: InputBorder.none,
                                      filled: false,
                                      contentPadding: EdgeInsets.symmetric(vertical: 8),
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 8),

                                // Bakiye Göster Checkbox'ı
                                Row(
                                  children: [
                                    Checkbox(
                                      value: _onlyWithBalance,
                                      activeColor: const Color(0xFF60A5FA),
                                      checkColor: Colors.black,
                                      onChanged: (val) {
                                        setState(() {
                                          _onlyWithBalance = val ?? false;
                                          _applyFilter();
                                        });
                                      },
                                    ),
                                    const Text('Bakiye Göster', style: TextStyle(color: Colors.white70, fontSize: 12)),
                                  ],
                                ),
                                const SizedBox(width: 8),

                                // Sayfalama (Önceki - Pager - Sonraki)
                                Container(
                                  height: 34,
                                  padding: const EdgeInsets.symmetric(horizontal: 6),
                                  decoration: BoxDecoration(
                                    color: Colors.white.withValues(alpha: 0.08),
                                    borderRadius: BorderRadius.circular(17),
                                  ),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      IconButton(
                                        icon: const Icon(CupertinoIcons.chevron_left, size: 14),
                                        color: _currentPage > 1 ? Colors.white : Colors.white24,
                                        padding: EdgeInsets.zero,
                                        constraints: const BoxConstraints(minWidth: 26, minHeight: 26),
                                        onPressed: _currentPage > 1
                                            ? () => setState(() => _currentPage--)
                                            : null,
                                      ),
                                      Text(
                                        '$_currentPage / $_totalPages',
                                        style: const TextStyle(color: Colors.white70, fontSize: 11),
                                      ),
                                      IconButton(
                                        icon: const Icon(CupertinoIcons.chevron_right, size: 14),
                                        color: _currentPage < _totalPages ? Colors.white : Colors.white24,
                                        padding: EdgeInsets.zero,
                                        constraints: const BoxConstraints(minWidth: 26, minHeight: 26),
                                        onPressed: _currentPage < _totalPages
                                            ? () => setState(() => _currentPage++)
                                            : null,
                                      ),
                                    ],
                                  ),
                                ),
                                const SizedBox(width: 12),

                                // Toplam Kayıt Sayısı
                                Text(
                                  'Toplam: ${_filteredStoklar.length}',
                                  style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 12),
                                ),
                              ],
                            ),
                          ),
                        ),

                        // Sütun Başlıkları
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                          color: Colors.white.withValues(alpha: 0.02),
                          child: Row(
                            children: const [
                              SizedBox(width: 90, child: Text('Kod', style: TextStyle(color: Colors.grey, fontSize: 11, fontWeight: FontWeight.bold))),
                              SizedBox(width: 110, child: Text('Grup', style: TextStyle(color: Colors.grey, fontSize: 11, fontWeight: FontWeight.bold))),
                              Expanded(flex: 3, child: Text('Stok Adı', style: TextStyle(color: Colors.grey, fontSize: 11, fontWeight: FontWeight.bold))),
                              SizedBox(width: 95, child: Text('Ort. Alış F.', textAlign: TextAlign.right, style: TextStyle(color: Colors.grey, fontSize: 11, fontWeight: FontWeight.bold))),
                              SizedBox(width: 95, child: Text('Ort. Satış F.', textAlign: TextAlign.right, style: TextStyle(color: Colors.grey, fontSize: 11, fontWeight: FontWeight.bold))),
                              SizedBox(width: 95, child: Text('Satış F.', textAlign: TextAlign.right, style: TextStyle(color: Colors.grey, fontSize: 11, fontWeight: FontWeight.bold))),
                              SizedBox(width: 90, child: Text('Miktar', textAlign: TextAlign.right, style: TextStyle(color: Colors.grey, fontSize: 11, fontWeight: FontWeight.bold))),
                            ],
                          ),
                        ),

                        // Stok Tablosu
                        Expanded(
                          child: _isLoadingStoklar
                              ? const Center(child: CircularProgressIndicator(color: Color(0xFF60A5FA)))
                              : _pagedStoklar.isEmpty
                                  ? const Center(
                                      child: Text(
                                        'Kayıtlı stok kartı bulunamadı.',
                                        style: TextStyle(color: Colors.white54, fontSize: 13),
                                      ),
                                    )
                                  : ListView.separated(
                                      itemCount: _pagedStoklar.length,
                                      separatorBuilder: (_, __) => Divider(
                                        height: 1,
                                        color: Colors.white.withValues(alpha: 0.08),
                                      ),
                                      itemBuilder: (context, idx) {
                                        final s = _pagedStoklar[idx];
                                        final isSelected = _selectedStok?.id == s.id;

                                        return GestureDetector(
                                          onSecondaryTapDown: (details) => _showStokContextMenu(context, details, s),
                                          child: InkWell(
                                            onTap: () => _selectStok(s),
                                            child: Container(
                                              color: isSelected
                                                  ? const Color(0xFF1E293B)
                                                  : Colors.transparent,
                                            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                                            child: Row(
                                              children: [
                                                // Kod
                                                SizedBox(
                                                  width: 90,
                                                  child: Text(
                                                    s.kod,
                                                    style: const TextStyle(color: Color(0xFF60A5FA), fontSize: 12, fontWeight: FontWeight.w600),
                                                  ),
                                                ),

                                                // Grup
                                                SizedBox(
                                                  width: 110,
                                                  child: Text(
                                                    s.kategori,
                                                    style: const TextStyle(color: Colors.white70, fontSize: 12),
                                                  ),
                                                ),

                                                // Stok Adı
                                                Expanded(
                                                  flex: 3,
                                                  child: Text(
                                                    s.ad,
                                                    style: TextStyle(
                                                      color: Colors.white,
                                                      fontWeight: isSelected ? FontWeight.bold : FontWeight.w500,
                                                      fontSize: 13,
                                                    ),
                                                  ),
                                                ),

                                                // Ort. Alış F.
                                                SizedBox(
                                                  width: 95,
                                                  child: Text(
                                                    _currencyFormat.format(s.ortalamaAlisFiyati),
                                                    textAlign: TextAlign.right,
                                                    style: const TextStyle(color: Colors.white70, fontSize: 12),
                                                  ),
                                                ),

                                                // Ort. Satış F.
                                                SizedBox(
                                                  width: 95,
                                                  child: Text(
                                                    _currencyFormat.format(s.ortalamaSatisFiyati),
                                                    textAlign: TextAlign.right,
                                                    style: const TextStyle(color: Colors.white70, fontSize: 12),
                                                  ),
                                                ),

                                                // Satış F.
                                                SizedBox(
                                                  width: 95,
                                                  child: Text(
                                                    _currencyFormat.format(s.satisFiyati),
                                                    textAlign: TextAlign.right,
                                                    style: const TextStyle(color: Color(0xFF10B981), fontWeight: FontWeight.w600, fontSize: 12),
                                                  ),
                                                ),

                                                // Miktar
                                                SizedBox(
                                                  width: 90,
                                                  child: Text(
                                                    '${s.miktar.toStringAsFixed(s.miktar.truncateToDouble() == s.miktar ? 0 : 2)} ${s.birim}',
                                                    textAlign: TextAlign.right,
                                                    style: TextStyle(
                                                      color: s.miktar <= s.kritikSeviye ? const Color(0xFFFF6B6B) : Colors.white,
                                                      fontWeight: FontWeight.bold,
                                                      fontSize: 12,
                                                    ),
                                                  ),
                                                ),
                                              ],
                                            ),
                                          ),
                                        ),
                                      );
                                      },
                                    ),
                        ),
                      ],
                    ),
                  ),
                ),

                const SizedBox(height: 10),

                // 2. STOK HAREKETLERİ PANELİ (Alt Kısım)
                Expanded(
                  flex: 10,
                  child: Container(
                    decoration: BoxDecoration(
                      color: const Color(0xFF161B22),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: Colors.white.withValues(alpha: 0.15)),
                    ),
                    clipBehavior: Clip.antiAlias,
                    child: Column(
                      children: [
                        // Header Bar
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                          color: Colors.white.withValues(alpha: 0.04),
                          child: Row(
                            children: [
                              const Icon(CupertinoIcons.calendar, color: Color(0xFF60A5FA), size: 16),
                              const SizedBox(width: 8),
                              Text(
                                _selectedStok != null
                                    ? 'Stok Hareket İşlemleri - ${_selectedStok!.ad}'
                                    : 'Stok Hareket İşlemleri',
                                style: const TextStyle(
                                  color: Color(0xFF60A5FA),
                                  fontWeight: FontWeight.bold,
                                  fontSize: 13,
                                ),
                              ),
                              const Spacer(),
                              if (_selectedStok != null)
                                Text(
                                  'Toplam ${_stokHareketler.length} Hareket',
                                  style: const TextStyle(color: Colors.white54, fontSize: 11),
                                ),
                            ],
                          ),
                        ),

                        // Hareket Tablosu
                        Expanded(
                          child: _isLoadingHareketler
                              ? const Center(child: CircularProgressIndicator(color: Color(0xFF60A5FA)))
                              : _stokHareketler.isEmpty
                                  ? Center(
                                      child: Text(
                                        _selectedStok == null
                                            ? 'Hareketleri görmek için lütfen bir stok kartı seçiniz.'
                                            : 'Bu stok kartına ait henüz işlem hareketi bulunmuyor.',
                                        style: const TextStyle(color: Colors.white54, fontSize: 13),
                                      ),
                                    )
                                  : ListView.separated(
                                      itemCount: _stokHareketler.length,
                                      separatorBuilder: (_, __) => Divider(
                                        height: 1,
                                        color: Colors.white.withValues(alpha: 0.08),
                                      ),
                                      itemBuilder: (context, idx) {
                                        final h = _stokHareketler[idx];
                                        final isGiris = h.hareketTuru == 'GİRİŞ';

                                        final isSelected = _selectedHareket?.id == h.id || _selectedHareket?.uuid == h.uuid;

                                        return InkWell(
                                          onTap: () => setState(() => _selectedHareket = h),
                                          child: Container(
                                            color: isSelected ? Colors.blue.withValues(alpha: 0.15) : Colors.transparent,
                                            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
                                            child: Row(
                                              children: [
                                                // Tarih
                                                SizedBox(
                                                  width: 85,
                                                  child: Text(
                                                    _dateFormat.format(h.tarih),
                                                    style: const TextStyle(color: Colors.white70, fontSize: 12),
                                                  ),
                                                ),

                                                // İşlem Türü
                                                SizedBox(
                                                  width: 100,
                                                  child: Text(
                                                    h.hareketTuru,
                                                    style: TextStyle(
                                                      color: isGiris ? const Color(0xFF10B981) : const Color(0xFFF59E0B),
                                                      fontWeight: FontWeight.bold,
                                                      fontSize: 12,
                                                    ),
                                                  ),
                                                ),

                                                // Evrak No
                                                SizedBox(
                                                  width: 110,
                                                  child: Text(
                                                    h.evrakNo,
                                                    style: const TextStyle(color: Colors.white70, fontSize: 12),
                                                  ),
                                                ),

                                                // Açıklama
                                                Expanded(
                                                  child: Text(
                                                    h.aciklama,
                                                    style: const TextStyle(color: Colors.white70, fontSize: 12),
                                                  ),
                                                ),

                                                // Miktar
                                                SizedBox(
                                                  width: 100,
                                                  child: Text(
                                                    '${isGiris ? '+' : '-'}${h.miktar} ${h.birim}',
                                                    textAlign: TextAlign.right,
                                                    style: TextStyle(
                                                      color: isGiris ? const Color(0xFF10B981) : const Color(0xFFF59E0B),
                                                      fontWeight: FontWeight.bold,
                                                      fontSize: 12,
                                                    ),
                                                  ),
                                                ),

                                                // Birim Fiyat
                                                SizedBox(
                                                  width: 100,
                                                  child: Text(
                                                    _currencyFormat.format(h.birimFiyat),
                                                    textAlign: TextAlign.right,
                                                    style: const TextStyle(color: Colors.white70, fontSize: 12),
                                                  ),
                                                ),

                                                // Toplam Tutar
                                                SizedBox(
                                                  width: 100,
                                                  child: Text(
                                                    _currencyFormat.format(h.toplamTutar),
                                                    textAlign: TextAlign.right,
                                                    style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 12),
                                                  ),
                                                ),

                                                // Hareketi Sil Butonu
                                                SizedBox(
                                                  width: 32,
                                                  child: IconButton(
                                                    padding: EdgeInsets.zero,
                                                    icon: const Icon(CupertinoIcons.trash, size: 13, color: Colors.white30),
                                                    tooltip: 'Bu Hareketi Sil',
                                                    hoverColor: Colors.red.withValues(alpha: 0.2),
                                                    onPressed: () => _deleteHareket(h),
                                                  ),
                                                ),
                                              ],
                                            ),
                                          ),
                                        );
                                      },
                                    ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),

          const SizedBox(width: 10),

          // SAĞ SÜTUN: 1.0* (FORM + TÜM İŞLEMLER BUTONLARI)
          Container(
            width: 320,
            decoration: BoxDecoration(
              color: const Color(0xFF161B22),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: Colors.white.withValues(alpha: 0.15)),
            ),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            child: SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // Hata & Başarı Bildirimi
                  if (_errorMessage != null)
                    Container(
                      margin: const EdgeInsets.only(bottom: 8),
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: const Color(0x33FF416C),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: const Color(0x66FF416C)),
                      ),
                      child: Text(_errorMessage!, style: const TextStyle(color: Color(0xFFFF6B6B), fontSize: 11)),
                    ),
                  if (_successMessage != null)
                    Container(
                      margin: const EdgeInsets.only(bottom: 8),
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: const Color(0x3310B981),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: const Color(0x6610B981)),
                      ),
                      child: Text(_successMessage!, style: const TextStyle(color: Color(0xFF10B981), fontSize: 11)),
                    ),

                  // Form Başlığı & Bilgi Şeridi
                  Text(
                    _isEditMode ? 'Stok Kartı Düzenle' : 'Yeni Stok Kartı Oluştur',
                    style: TextStyle(
                      color: _isEditMode ? const Color(0xFFF59E0B) : const Color(0xFF60A5FA),
                      fontWeight: FontWeight.bold,
                      fontSize: 13,
                    ),
                  ),
                  if (_isEditMode) ...[
                    const SizedBox(height: 4),
                    Container(
                      padding: const EdgeInsets.all(6),
                      decoration: BoxDecoration(
                        color: const Color(0x22F59E0B),
                        borderRadius: BorderRadius.circular(6),
                        border: Border.all(color: const Color(0x55F59E0B)),
                      ),
                      child: const Text(
                        'Seçili stok kartını düzenliyorsunuz. Yeni stok için "Yeni" butonuna tıklayın.',
                        style: TextStyle(color: Color(0xFFF59E0B), fontSize: 10),
                      ),
                    ),
                  ],
                  const SizedBox(height: 10),

                  // Input Alanları (Masaüstü StokListView.axaml ile 1-e-1)
                  _buildFormRow(label: 'Kodu', controller: _kodCtrl),
                  const SizedBox(height: 6),
                  _buildFormRow(label: 'Stok Adı', controller: _adCtrl),
                  const SizedBox(height: 6),

                  // Grup & Birim (Masaüstü StokListView.axaml ile 1-e-1 Yan Yana)
                  Row(
                    children: [
                      // Sol: Grup (Grup Etiketi + Mavi Ekle Butonu + Dropdown)
                      Expanded(
                        child: Row(
                          children: [
                            SizedBox(
                              width: 60,
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  const Text('Grup', style: TextStyle(color: Colors.white, fontSize: 11.5, fontWeight: FontWeight.w600)),
                                  const SizedBox(width: 4),
                                  InkWell(
                                    onTap: () => StokGrupDuzenleDialog.show(context, onGroupsChanged: _loadGroups),
                                    borderRadius: BorderRadius.circular(10),
                                    child: const Padding(
                                      padding: EdgeInsets.all(2.0),
                                      child: Icon(CupertinoIcons.add, size: 14, color: Color(0xFF60A5FA)),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            Expanded(
                              child: Container(
                                height: 30,
                                padding: const EdgeInsets.symmetric(horizontal: 8),
                                decoration: BoxDecoration(
                                  color: const Color(0xFF2A2A2A),
                                  borderRadius: BorderRadius.circular(6),
                                  border: Border.all(color: Colors.white24),
                                ),
                                child: DropdownButtonHideUnderline(
                                  child: DropdownButton<String>(
                                    value: _gruplar.contains(_selectedGrup)
                                        ? _selectedGrup
                                        : (_gruplar.isNotEmpty ? _gruplar.first : 'Genel'),
                                    isExpanded: true,
                                    dropdownColor: const Color(0xFF161B22),
                                    style: const TextStyle(color: Colors.white, fontSize: 11),
                                    items: _gruplar.map((g) => DropdownMenuItem(value: g, child: Text(g))).toList(),
                                    onChanged: (v) => setState(() => _selectedGrup = v ?? 'Genel'),
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),

                      // Sağ: Birim (Birim Etiketi + Sadece Kg, Adet, Mt, Top Dropdown)
                      Expanded(
                        child: Row(
                          children: [
                            const SizedBox(
                              width: 45,
                              child: Text('Birim', style: TextStyle(color: Colors.white, fontSize: 11.5, fontWeight: FontWeight.w600)),
                            ),
                            Expanded(
                              child: Container(
                                height: 30,
                                padding: const EdgeInsets.symmetric(horizontal: 8),
                                decoration: BoxDecoration(
                                  color: const Color(0xFF2A2A2A),
                                  borderRadius: BorderRadius.circular(6),
                                  border: Border.all(color: Colors.white24),
                                ),
                                child: DropdownButtonHideUnderline(
                                  child: DropdownButton<String>(
                                    value: _birimler.contains(_selectedBirim) ? _selectedBirim : 'Adet',
                                    isExpanded: true,
                                    dropdownColor: const Color(0xFF161B22),
                                    style: const TextStyle(color: Colors.white, fontSize: 11),
                                    items: _birimler.map((b) => DropdownMenuItem(value: b, child: Text(b))).toList(),
                                    onChanged: (v) => setState(() => _selectedBirim = v ?? 'Adet'),
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),

                  // Ort. Alış & Alış F.
                  Row(
                    children: [
                      Expanded(child: _buildFormRow(label: 'Ort. Alış', controller: _ortAlisCtrl, labelWidth: 60)),
                      const SizedBox(width: 8),
                      Expanded(child: _buildFormRow(label: 'Alış F.', controller: _alisCtrl, labelWidth: 45)),
                    ],
                  ),
                  const SizedBox(height: 6),

                  // Ort. Satış & Satış F.
                  Row(
                    children: [
                      Expanded(child: _buildFormRow(label: 'Ort. Satış', controller: _ortSatisCtrl, labelWidth: 60)),
                      const SizedBox(width: 8),
                      Expanded(child: _buildFormRow(label: 'Satış F.', controller: _satisCtrl, labelWidth: 45)),
                    ],
                  ),
                  const SizedBox(height: 6),

                  // KDV & Açılış Miktarı
                  Row(
                    children: [
                      Expanded(child: _buildFormRow(label: 'KDV (%)', controller: _kdvCtrl, labelWidth: 60)),
                      const SizedBox(width: 8),
                      Expanded(child: _buildFormRow(label: 'Açılış', controller: _acilisCtrl, labelWidth: 45)),
                    ],
                  ),

                  const SizedBox(height: 16),

                  // BUTONLAR GRUBU (6 SATIR, 12 AKSİYON)
                  // 1. Satır: Yeni & Kaydet
                  Row(
                    children: [
                      Expanded(
                        child: _buildActionButton(
                          label: 'Yeni',
                          icon: CupertinoIcons.plus,
                          color: const Color(0xFF00C2FF),
                          onPressed: _resetFormToNew,
                        ),
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: _buildActionButton(
                          label: 'Kaydet',
                          icon: CupertinoIcons.floppy_disk,
                          color: const Color(0xFF10B981),
                          onPressed: _saveStok,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),

                  // 2. Satır: Stok Girişi (F1) & Stok Çıkışı (F2)
                  Row(
                    children: [
                      Expanded(
                        child: _buildActionButton(
                          label: 'Stok Girişi (F1)',
                          icon: CupertinoIcons.plus_square,
                          color: const Color(0xFF10B981),
                          onPressed: _selectedStok == null ? null : () => _showManualIslemDialog('GİRİŞ'),
                        ),
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: _buildActionButton(
                          label: 'Stok Çıkışı (F2)',
                          icon: CupertinoIcons.minus_square,
                          color: const Color(0xFFF59E0B),
                          onPressed: _selectedStok == null ? null : () => _showManualIslemDialog('ÇIKIŞ'),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),

                  // 3. Satır: Düzenle (F3) & İşlemi Sil
                  Row(
                    children: [
                      Expanded(
                        child: _buildActionButton(
                          label: 'Düzenle (F3)',
                          icon: CupertinoIcons.pencil,
                          color: const Color(0xFF06B6D4),
                          onPressed: _selectedStok == null ? null : () => _fillFormWithSelected(_selectedStok!),
                        ),
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: _buildActionButton(
                          label: 'İşlemi Sil',
                          icon: CupertinoIcons.trash,
                          color: const Color(0xFFEF4444),
                          onPressed: _deleteSelectedHareket,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),

                  // 4. Satır: Raporlar & Yazdır (Masaüstü ile birebir)
                  Row(
                    children: [
                      Expanded(
                        child: _buildMenuButton(
                          label: 'Raporlar',
                          icon: CupertinoIcons.doc_text,
                          color: const Color(0xFF6366F1),
                          items: [
                            const PopupMenuItem(
                              value: 'hareketler',
                              child: Row(
                                children: [
                                  Icon(CupertinoIcons.doc_text_fill, size: 15, color: Color(0xFF6366F1)),
                                  SizedBox(width: 8),
                                  Text('Stok Hareketleri', style: TextStyle(color: Colors.white, fontSize: 12)),
                                ],
                              ),
                            ),
                            const PopupMenuItem(
                              value: 'toplu',
                              child: Row(
                                children: [
                                  Icon(CupertinoIcons.chart_bar_square, size: 15, color: Color(0xFF22D3EE)),
                                  SizedBox(width: 8),
                                  Text('Toplu Stok Raporu', style: TextStyle(color: Colors.white, fontSize: 12)),
                                ],
                              ),
                            ),
                          ],
                          onSelected: (val) {
                            if (val == 'hareketler') {
                              _generateStokHareketleriRaporu();
                            } else if (val == 'toplu') {
                              _generateTopluStokRaporu();
                            }
                          },
                        ),
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: _buildActionButton(
                          label: 'Yazdır',
                          icon: CupertinoIcons.printer,
                          color: const Color(0xFF22D3EE),
                          onPressed: _printStokListesi,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),

                  // 5. Satır: Dıştan Aktar & Excel (Masaüstü ile birebir: 2 buton, Excel dropdown menülü)
                  Row(
                    children: [
                      Expanded(
                        child: _buildActionButton(
                          label: 'Dıştan Aktar',
                          icon: CupertinoIcons.arrow_up_doc,
                          color: const Color(0xFF10B981),
                          onPressed: _showImportExcelDialog,
                        ),
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: _buildMenuButton(
                          label: 'Excel',
                          icon: CupertinoIcons.table,
                          color: const Color(0xFF3B82F6),
                          items: [
                            const PopupMenuItem(
                              value: 'sablon',
                              child: Row(
                                children: [
                                  Icon(CupertinoIcons.arrow_down_doc, size: 15, color: Color(0xFF10B981)),
                                  SizedBox(width: 8),
                                  Text('Boş Şablon İndir', style: TextStyle(color: Colors.white, fontSize: 12)),
                                ],
                              ),
                            ),
                            const PopupMenuItem(
                              value: 'export',
                              child: Row(
                                children: [
                                  Icon(CupertinoIcons.table, size: 15, color: Color(0xFF3B82F6)),
                                  SizedBox(width: 8),
                                  Text('Mevcut Stokları İndir (Excel)', style: TextStyle(color: Colors.white, fontSize: 12)),
                                ],
                              ),
                            ),
                            const PopupMenuItem(
                              value: 'clean',
                              child: Row(
                                children: [
                                  Icon(CupertinoIcons.clear_circled, size: 15, color: Color(0xFFF59E0B)),
                                  SizedBox(width: 8),
                                  Text('Bozuk Kayıtları Temizle', style: TextStyle(color: Color(0xFFF59E0B), fontSize: 12)),
                                ],
                              ),
                            ),
                          ],
                          onSelected: (val) {
                            if (val == 'sablon') {
                              _downloadTemplate();
                            } else if (val == 'export') {
                              _exportStoklarToExcel();
                            } else if (val == 'clean') {
                              _cleanCorruptedStocks();
                            }
                          },
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),

                  // 6. Satır: Kartı Sil & VAZGEÇ
                  Row(
                    children: [
                      Expanded(
                        child: _buildActionButton(
                          label: 'Kartı Sil',
                          icon: CupertinoIcons.trash,
                          color: const Color(0xFFEF4444),
                          onPressed: _selectedStok == null ? null : _confirmDeleteStok,
                        ),
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: _buildActionButton(
                          label: 'VAZGEÇ',
                          icon: CupertinoIcons.xmark,
                          color: const Color(0xFFEF4444),
                          onPressed: _resetFormToNew,
                        ),
                      ),
                    ],
                  ),

                  if (_statusMessage != null) ...[
                    const SizedBox(height: 8),
                    Text(
                      _statusMessage!,
                      textAlign: TextAlign.center,
                      style: const TextStyle(color: Color(0xFF60A5FA), fontSize: 11),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildFormRow({
    required String label,
    required TextEditingController controller,
    double labelWidth = 70,
  }) {
    return Row(
      children: [
        SizedBox(
          width: labelWidth,
          child: Text(
            label,
            style: const TextStyle(color: Colors.white, fontSize: 11.5, fontWeight: FontWeight.w600),
          ),
        ),
        Expanded(
          child: SizedBox(
            height: 30,
            child: TextField(
              controller: controller,
              style: const TextStyle(color: Colors.white, fontSize: 11.5),
              decoration: InputDecoration(
                isDense: true,
                filled: true,
                fillColor: const Color(0xFF2A2A2A),
                contentPadding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(6),
                  borderSide: const BorderSide(color: Colors.white24),
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(6),
                  borderSide: const BorderSide(color: Colors.white24),
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(6),
                  borderSide: const BorderSide(color: Color(0xFF60A5FA), width: 1.4),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildActionButton({
    required String label,
    required IconData icon,
    required Color color,
    required VoidCallback? onPressed,
  }) {
    final isEnabled = onPressed != null;
    return SizedBox(
      height: 34,
      child: OutlinedButton(
        onPressed: onPressed,
        style: OutlinedButton.styleFrom(
          padding: const EdgeInsets.symmetric(horizontal: 4),
          side: BorderSide(
            color: isEnabled ? color : Colors.white12,
            width: 1.5,
          ),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(17)),
          backgroundColor: Colors.transparent,
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, size: 13, color: isEnabled ? color : Colors.white24),
            const SizedBox(width: 4),
            Flexible(
              child: Text(
                label,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: isEnabled ? Colors.white : Colors.white24,
                  fontSize: 10.5,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildMenuButton({
    required String label,
    required IconData icon,
    required Color color,
    required List<PopupMenuEntry<String>> items,
    required ValueChanged<String> onSelected,
  }) {
    return SizedBox(
      height: 34,
      child: Theme(
        data: Theme.of(context).copyWith(
          popupMenuTheme: PopupMenuThemeData(
            color: const Color(0xFF161B22),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(10),
              side: const BorderSide(color: Color(0xFF30363D)),
            ),
          ),
        ),
        child: PopupMenuButton<String>(
          tooltip: label,
          onSelected: onSelected,
          itemBuilder: (ctx) => items,
          offset: const Offset(0, 38),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 4),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(17),
              border: Border.all(color: color, width: 1.5),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(icon, size: 13, color: color),
                const SizedBox(width: 4),
                Flexible(
                  child: Text(
                    label,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 10.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                const SizedBox(width: 2),
                Icon(CupertinoIcons.chevron_down, size: 10, color: color),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
