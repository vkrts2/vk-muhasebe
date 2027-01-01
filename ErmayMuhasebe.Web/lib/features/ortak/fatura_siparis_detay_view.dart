import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:printing/printing.dart';

import '../../core/constants/app_constants.dart';
import '../../core/models/app_models.dart';
import '../../core/services/pdf_report_generator.dart';
import '../../core/services/supabase_service.dart';

class FaturaSiparisDetayView extends StatefulWidget {
  final String mode; // 'Alış', 'Satış', 'Sipariş', 'Teklif'
  final CariKart? initialCari;
  final Fatura? existingFatura;
  final Siparis? existingSiparis;
  final Teklif? existingTeklif;
  final VoidCallback onClose;
  final VoidCallback? onSaved;

  const FaturaSiparisDetayView({
    super.key,
    required this.mode,
    this.initialCari,
    this.existingFatura,
    this.existingSiparis,
    this.existingTeklif,
    required this.onClose,
    this.onSaved,
  });

  @override
  State<FaturaSiparisDetayView> createState() => _FaturaSiparisDetayViewState();
}

class _KalemItem {
  StokKart? stok;
  String ad;
  double miktar;
  String birim;
  double birimFiyat;
  double iskontoOrani;
  int kdvOrani;

  _KalemItem({
    this.stok,
    required this.ad,
    this.miktar = 1.0,
    this.birim = 'Adet',
    this.birimFiyat = 0.0,
    this.iskontoOrani = 0.0,
    this.kdvOrani = 20,
  });

  double get brutTutar => miktar * birimFiyat;
  double get iskontoTutari => brutTutar * (iskontoOrani / 100.0);
  double get netTutar => brutTutar - iskontoTutari;
  double get kdvTutari => netTutar * (kdvOrani / 100.0);
  double get genelToplam => netTutar + kdvTutari;
}

class _FaturaSiparisDetayViewState extends State<FaturaSiparisDetayView> {
  final currencyFormat = NumberFormat.currency(locale: 'tr_TR', symbol: '₺', decimalDigits: 2);
  final dateFormat = DateFormat('dd.MM.yyyy');

  bool _isLoading = true;
  bool _isSaving = false;

  // DB Data
  List<CariKart> _allCariler = [];
  List<StokKart> _allStoklar = [];
  List<KasaBankaHesap> _hesaplar = [];

  // Selected Cari
  CariKart? _selectedCari;
  final _unvanCtrl = TextEditingController();
  final _vergiDairesiCtrl = TextEditingController();
  final _yetkiliCtrl = TextEditingController();
  final _vergiNoCtrl = TextEditingController();
  final _adresCtrl = TextEditingController();
  final _ilCtrl = TextEditingController();
  final _ilceCtrl = TextEditingController();
  final _emailCtrl = TextEditingController();
  String _ulke = 'Türkiye';

  // Belge Bilgileri
  DateTime _tarih = DateTime.now();
  DateTime? _vadeTarihi = DateTime.now().add(const Duration(days: 30));
  final _belgeNoCtrl = TextEditingController();
  String _odemeSekli = 'Açık Hesap';
  KasaBankaHesap? _selectedHesap;
  final _aciklamaCtrl = TextEditingController();
  final _pdfNotlarCtrl = TextEditingController();

  // Settings Checkboxes
  bool _settStokFiyat = true;
  bool _settBilgiFisi = false;
  bool _settCariIsle = true;
  bool _settStokIsle = true;

  // Kalemler
  final List<_KalemItem> _items = [];
  _KalemItem? _selectedItem;

  // Modal Dialogs
  bool _isCariSecimVisible = false;
  final _cariSearchCtrl = TextEditingController();
  bool _isStokSecimVisible = false;
  final _stokSearchCtrl = TextEditingController();

  @override
  void initState() {
    super.initState();
    _initData();
  }

  @override
  void dispose() {
    _unvanCtrl.dispose();
    _vergiDairesiCtrl.dispose();
    _yetkiliCtrl.dispose();
    _vergiNoCtrl.dispose();
    _adresCtrl.dispose();
    _ilCtrl.dispose();
    _ilceCtrl.dispose();
    _emailCtrl.dispose();
    _belgeNoCtrl.dispose();
    _aciklamaCtrl.dispose();
    _pdfNotlarCtrl.dispose();
    _cariSearchCtrl.dispose();
    _stokSearchCtrl.dispose();
    super.dispose();
  }

  Future<void> _initData() async {
    setState(() => _isLoading = true);
    final service = SupabaseService();
    try {
      final cList = await service.fetchCariler();
      final sList = await service.fetchStoklar();
      final hList = await service.fetchKasaBanka();

      if (mounted) {
        setState(() {
          _allCariler = cList;
          _allStoklar = sList;
          _hesaplar = hList;
        });

        await _setupInitialValues();
        if (mounted) setState(() => _isLoading = false);
      }
    } catch (_) {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _setupInitialValues() async {
    final mode = widget.mode;
    final service = SupabaseService();

    // 1. Existing Fatura
    if (widget.existingFatura != null) {
      final f = widget.existingFatura!;
      _belgeNoCtrl.text = f.faturaNo;
      _tarih = f.tarih;
      _vadeTarihi = f.vadeTarihi ?? _tarih.add(const Duration(days: 30));
      _odemeSekli = f.odemeSekli.isNotEmpty ? f.odemeSekli : 'Açık Hesap';
      _aciklamaCtrl.text = f.aciklama;
      final cariMatch = _allCariler.where((c) => c.id == f.cariId || c.uuid == f.cariId || c.unvan.toLowerCase() == f.cariUnvan.toLowerCase()).firstOrNull;
      if (cariMatch != null) {
        _applyCari(cariMatch);
      } else {
        _unvanCtrl.text = f.cariUnvan;
      }
      if (f.kasaId.isNotEmpty || f.bankaId.isNotEmpty) {
        final targetId = f.odemeSekli == 'Nakit' ? f.kasaId : f.bankaId;
        _selectedHesap = _hesaplar.where((h) => h.id == targetId).firstOrNull;
      }

      final fDetaylar = await service.fetchFaturaDetaylar(f.uuid);
      if (fDetaylar.isNotEmpty) {
        _items.clear();
        for (final d in fDetaylar) {
          final sMatch = _allStoklar.where((s) => s.id == d.stokId || s.kod == d.stokKodu).firstOrNull;
          _items.add(_KalemItem(
            stok: sMatch,
            ad: d.stokAdi,
            miktar: d.miktar > 0 ? d.miktar : 1.0,
            birim: d.birim.isNotEmpty ? d.birim : 'Adet',
            birimFiyat: d.birimFiyat,
            iskontoOrani: d.iskontoOrani,
            kdvOrani: d.kdvOrani,
          ));
        }
      }
      return;
    }

    // 2. Existing Siparis
    if (widget.existingSiparis != null) {
      final s = widget.existingSiparis!;
      _belgeNoCtrl.text = s.siparisNo;
      _tarih = s.tarih;
      _vadeTarihi = s.teslimTarihi ?? _tarih.add(const Duration(days: 14));
      _aciklamaCtrl.text = s.aciklama;
      final cariMatch = _allCariler.where((c) => c.id == s.cariId || (s.cariUuid.isNotEmpty && c.uuid == s.cariUuid) || c.unvan.toLowerCase() == s.cariUnvan.toLowerCase()).firstOrNull;
      if (cariMatch != null) {
        _applyCari(cariMatch);
      } else {
        _unvanCtrl.text = s.cariUnvan;
      }

      final sDetaylar = await service.fetchSiparisDetaylar(s.uuid);
      if (sDetaylar.isNotEmpty) {
        _items.clear();
        for (final d in sDetaylar) {
          final sMatch = _allStoklar.where((st) => st.id == d.stokId || (d.stokUuid.isNotEmpty && st.uuid == d.stokUuid) || st.kod == d.stokKodu).firstOrNull;
          _items.add(_KalemItem(
            stok: sMatch,
            ad: d.stokAdi,
            miktar: d.miktar > 0 ? d.miktar : 1.0,
            birim: d.birim.isNotEmpty ? d.birim : 'Adet',
            birimFiyat: d.birimFiyat,
            iskontoOrani: 0,
            kdvOrani: d.kdvOrani,
          ));
        }
      }
      return;
    }

    // 3. Existing Teklif
    if (widget.existingTeklif != null) {
      final t = widget.existingTeklif!;
      _belgeNoCtrl.text = t.teklifNo;
      _tarih = t.tarih;
      _vadeTarihi = t.gecerlilikTarihi ?? _tarih.add(const Duration(days: 15));
      _aciklamaCtrl.text = t.aciklama;
      final cariMatch = _allCariler.where((c) => c.id == t.cariId || (t.cariUuid.isNotEmpty && c.uuid == t.cariUuid) || c.unvan.toLowerCase() == t.cariUnvan.toLowerCase()).firstOrNull;
      if (cariMatch != null) {
        _applyCari(cariMatch);
      } else {
        _unvanCtrl.text = t.cariUnvan;
      }

      final tDetaylar = await service.fetchTeklifDetaylar(t.uuid);
      if (tDetaylar.isNotEmpty) {
        _items.clear();
        for (final d in tDetaylar) {
          final sMatch = _allStoklar.where((st) => st.id == d.stokId || (d.stokUuid.isNotEmpty && st.uuid == d.stokUuid) || st.kod == d.stokKodu).firstOrNull;
          _items.add(_KalemItem(
            stok: sMatch,
            ad: d.stokAdi,
            miktar: d.miktar > 0 ? d.miktar : 1.0,
            birim: d.birim.isNotEmpty ? d.birim : 'Adet',
            birimFiyat: d.birimFiyat,
            iskontoOrani: 0,
            kdvOrani: d.kdvOrani,
          ));
        }
      }
      return;
    }

    // 4. New Document (WB-FTR- / WB-SIP- / WB-TKF- standardı)
    String docType = 'FTR';
    if (mode == 'Sipariş') docType = 'SIP';
    if (mode == 'Teklif') docType = 'TKF';

    _belgeNoCtrl.text = AppConstants.generateWebDocumentNo(docType, _tarih);

    if (widget.initialCari != null) {
      _applyCari(widget.initialCari!);
    } else if (_allCariler.isNotEmpty) {
      _applyCari(_allCariler.first);
    }

    _items.clear();
  }

  void _applyCari(CariKart c) {
    setState(() {
      _selectedCari = c;
      _unvanCtrl.text = c.unvan;
      _vergiDairesiCtrl.text = c.vergiDairesi;
      _yetkiliCtrl.text = c.yetkili;
      _vergiNoCtrl.text = c.vergiNo.isNotEmpty ? c.vergiNo : c.tcNo;
      _adresCtrl.text = c.adres;
      _ilCtrl.text = c.sehir;
      _ilceCtrl.text = c.ilce;
      _emailCtrl.text = c.eposta;
      _ulke = c.ulke.isNotEmpty ? c.ulke : 'Türkiye';
      if (c.vadeGunu > 0) {
        _vadeTarihi = _tarih.add(Duration(days: c.vadeGunu));
      }
    });
  }

  double get _araToplam => _items.fold(0.0, (acc, item) => acc + item.brutTutar);
  double get _iskontoToplam => _items.fold(0.0, (acc, item) => acc + item.iskontoTutari);
  double get _kdvToplam => _items.fold(0.0, (acc, item) => acc + item.kdvTutari);
  double get _genelToplam => _items.fold(0.0, (acc, item) => acc + item.genelToplam);

  Color get _headerColor {
    switch (widget.mode) {
      case 'Alış':
      case 'Alış Faturası':
        return const Color(0xFFEF4444);
      case 'Satış':
      case 'Satış Faturası':
        return const Color(0xFF10B981);
      case 'Satış İade':
      case 'Alış İade':
        return const Color(0xFF6366F1);
      case 'Sipariş':
        return const Color(0xFFF97316);
      case 'Teklif':
        return const Color(0xFF007ACC);
      default:
        return const Color(0xFF1E3A8A);
    }
  }

  String get _headerTitle {
    switch (widget.mode) {
      case 'Alış':
      case 'Alış Faturası':
        return 'ALIŞ FATURASI';
      case 'Satış':
      case 'Satış Faturası':
        return 'SATIŞ FATURASI';
      case 'Satış İade':
        return 'SATIŞ İADE FATURASI';
      case 'Alış İade':
        return 'ALIŞ İADE FATURASI';
      case 'Sipariş':
        return 'SİPARİŞ FORMU';
      case 'Teklif':
        return 'FİYAT TEKLİFİ';
      default:
        return 'BELGE DETAYI';
    }
  }

  Future<void> _saveRecord() async {
    if (_unvanCtrl.text.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Lütfen geçerli bir cari seçin veya ünvan girin.')),
      );
      return;
    }
    if (_items.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Lütfen en az bir ürün/hizmet kalemi ekleyin.')),
      );
      return;
    }

    setState(() => _isSaving = true);
    final service = SupabaseService();
    final mode = widget.mode;

    try {
      final cariId = _selectedCari?.id ?? widget.existingFatura?.cariId ?? '0';
      final cariUuid = _selectedCari?.uuid ?? widget.existingFatura?.cariUuid ?? '';
      final cariUnvan = _unvanCtrl.text.trim();
      final isInvoiceMode = mode != 'Sipariş' && mode != 'Teklif';

      if (isInvoiceMode) {
        final faturaTur = (mode == 'Satış' || mode == 'Satış Faturası')
            ? 'Satış Faturası'
            : (mode == 'Alış' || mode == 'Alış Faturası')
                  ? 'Alış Faturası'
                  : mode;
        final isBankPayment =
            _odemeSekli == 'Kredi Kartı' || _odemeSekli == 'Banka Havalesi';

        final fatura = Fatura(
          id: (widget.existingFatura != null && widget.existingFatura!.id != '0' && widget.existingFatura!.id.isNotEmpty)
              ? widget.existingFatura!.id
              : AppConstants.generateWebId().toString(),
          uuid: (widget.existingFatura != null && widget.existingFatura!.uuid.isNotEmpty)
              ? widget.existingFatura!.uuid
              : AppConstants.generateUuid(),
          faturaNo: _belgeNoCtrl.text.trim().isNotEmpty
              ? _belgeNoCtrl.text.trim()
              : AppConstants.generateWebDocumentNo('FTR', _tarih),
          tur: faturaTur,
          faturaTipi: faturaTur,
          tarih: _tarih,
          vadeTarihi: _vadeTarihi,
          cariId: cariId,
          cariUuid: cariUuid,
          cariUnvan: cariUnvan,
          araToplam: _araToplam,
          kdvToplam: _kdvToplam,
          genelToplam: _genelToplam,
          odemeSekli: _odemeSekli,
          kasaId: _odemeSekli == 'Nakit' ? (_selectedHesap?.id ?? '') : '',
          bankaId: isBankPayment ? (_selectedHesap?.id ?? '') : '',
          aciklama: _aciklamaCtrl.text.trim(),
          maliYil: SupabaseService().currentFiscalYear,
          iskontoToplam: _iskontoToplam,
          odenecekTutar: _genelToplam,
          durum: widget.existingFatura?.durum ?? 'Onaylandı',
        );

        final detaylar = _items.map((it) {
          return FaturaDetay(
            id: AppConstants.generateWebId().toString(),
            uuid: AppConstants.generateUuid(),
            stokId: it.stok?.id ?? '0',
            stokUuid: it.stok?.uuid ?? '',
            stokKodu: it.stok?.kod ?? '',
            stokAdi: it.ad,
            miktar: it.miktar,
            birim: it.birim,
            birimFiyat: it.birimFiyat,
            kdvOrani: it.kdvOrani,
            kdvTutari: it.kdvTutari,
            toplamTutar: it.genelToplam,
            iskontoOrani: it.iskontoOrani,
            iskontoTutari: it.iskontoTutari,
            tevkifatOrani: 0,
            tevkifatTutari: 0,
            tevkifatKodu: '',
          );
        }).toList();

        await service.saveFaturaWithDetails(fatura, detaylar);
      } else if (mode == 'Sipariş') {
        final sip = Siparis(
          id: (widget.existingSiparis != null && widget.existingSiparis!.id != '0' && widget.existingSiparis!.id.isNotEmpty)
              ? widget.existingSiparis!.id
              : AppConstants.generateWebId().toString(),
          uuid: (widget.existingSiparis != null && widget.existingSiparis!.uuid.isNotEmpty)
              ? widget.existingSiparis!.uuid
              : AppConstants.generateUuid(),
          siparisNo: _belgeNoCtrl.text.trim().isNotEmpty
              ? _belgeNoCtrl.text.trim()
              : AppConstants.generateWebDocumentNo('SIP', _tarih),
          tur: 'Satış',
          tarih: _tarih,
          teslimTarihi: _vadeTarihi,
          cariId: cariId,
          cariUuid: cariUuid,
          cariUnvan: cariUnvan,
          araToplam: _araToplam,
          kdvToplam: _kdvToplam,
          genelToplam: _genelToplam,
          durum: widget.existingSiparis?.durum ?? 'Beklemede',
          aciklama: _aciklamaCtrl.text.trim(),
          maliYil: SupabaseService().currentFiscalYear,
        );

        final sDetaylar = _items.map((it) {
          return SiparisDetay(
            id: AppConstants.generateWebId().toString(),
            uuid: AppConstants.generateUuid(),
            stokId: it.stok?.id ?? '0',
            stokUuid: it.stok?.uuid ?? '',
            stokKodu: it.stok?.kod ?? '',
            stokAdi: it.ad,
            birim: it.birim,
            miktar: it.miktar,
            birimFiyat: it.birimFiyat,
            kdvOrani: it.kdvOrani,
            kdvTutari: it.kdvTutari,
            toplamTutar: it.genelToplam,
          );
        }).toList();

        await service.saveSiparisWithDetails(sip, sDetaylar);
      } else {
        final tkl = Teklif(
          id: (widget.existingTeklif != null && widget.existingTeklif!.id != '0' && widget.existingTeklif!.id.isNotEmpty)
              ? widget.existingTeklif!.id
              : AppConstants.generateWebId().toString(),
          uuid: (widget.existingTeklif != null && widget.existingTeklif!.uuid.isNotEmpty)
              ? widget.existingTeklif!.uuid
              : AppConstants.generateUuid(),
          teklifNo: _belgeNoCtrl.text.trim().isNotEmpty
              ? _belgeNoCtrl.text.trim()
              : AppConstants.generateWebDocumentNo('TKF', _tarih),
          tur: 'Satış',
          tarih: _tarih,
          gecerlilikTarihi: _vadeTarihi,
          cariId: cariId,
          cariUuid: cariUuid,
          cariUnvan: cariUnvan,
          araToplam: _araToplam,
          kdvToplam: _kdvToplam,
          genelToplam: _genelToplam,
          durum: widget.existingTeklif?.durum ?? 'Gönderildi',
          aciklama: _aciklamaCtrl.text.trim(),
          maliYil: SupabaseService().currentFiscalYear,
        );

        final tDetaylar = _items.map((it) {
          return TeklifDetay(
            id: AppConstants.generateWebId().toString(),
            uuid: AppConstants.generateUuid(),
            stokId: it.stok?.id ?? '0',
            stokUuid: it.stok?.uuid ?? '',
            stokKodu: it.stok?.kod ?? '',
            stokAdi: it.ad,
            birim: it.birim,
            miktar: it.miktar,
            birimFiyat: it.birimFiyat,
            kdvOrani: it.kdvOrani,
            kdvTutari: it.kdvTutari,
            toplamTutar: it.genelToplam,
          );
        }).toList();

        await service.saveTeklifWithDetails(tkl, tDetaylar);
      }

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('$_headerTitle başarıyla kaydedildi.')),
        );
        widget.onSaved?.call();
        widget.onClose();
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Kaydedilirken hata oluştu: $e')),
        );
        setState(() => _isSaving = false);
      }
    }
  }

  Future<void> _printDocument() async {
    try {
      final service = SupabaseService();
      final firma = await service.fetchFirmaProfili();

      final faturaDetaylar = _items.map((k) {
        return FaturaDetay(
          id: '',
          stokId: k.stok?.id ?? '',
          stokKodu: k.stok?.kod ?? '',
          stokAdi: k.ad,
          miktar: k.miktar,
          birim: k.birim,
          birimFiyat: k.birimFiyat,
          kdvOrani: k.kdvOrani,
          kdvTutari: k.kdvTutari,
          toplamTutar: k.genelToplam,
          iskontoOrani: k.iskontoOrani,
        );
      }).toList();

      Uint8List pdfBytes;

      if (widget.mode == 'Sipariş') {
        final siparis = Siparis(
          id: widget.existingSiparis?.id ?? '',
          uuid: widget.existingSiparis?.uuid ?? '',
          siparisNo: _belgeNoCtrl.text,
          tur: widget.mode,
          cariId: _selectedCari?.id ?? '',
          cariUuid: _selectedCari?.uuid ?? '',
          cariUnvan: _unvanCtrl.text,
          tarih: _tarih,
          teslimTarihi: _vadeTarihi,
          araToplam: _araToplam,
          kdvToplam: _kdvToplam,
          genelToplam: _genelToplam,
          durum: 'Onaylandı',
          aciklama: _aciklamaCtrl.text,
          donusenEvrakNo: '',
          donusenEvrakTuru: '',
          maliYil: SupabaseService().currentFiscalYear,
        );

        final siparisDetaylar = _items.map((k) {
          return SiparisDetay(
            id: '',
            uuid: '',
            stokId: k.stok?.id ?? '',
            stokKodu: k.stok?.kod ?? '',
            stokAdi: k.ad,
            birim: k.birim,
            miktar: k.miktar,
            birimFiyat: k.birimFiyat,
            kdvOrani: k.kdvOrani,
            kdvTutari: k.kdvTutari,
            toplamTutar: k.genelToplam,
          );
        }).toList();

        pdfBytes = await PdfReportGenerator.generateSiparisDocumentPdf(
          siparis: siparis,
          detaylar: siparisDetaylar,
          firma: firma,
          cari: _selectedCari,
        );
      } else if (widget.mode == 'Teklif') {
        final teklif = Teklif(
          id: widget.existingTeklif?.id ?? '',
          uuid: widget.existingTeklif?.uuid ?? '',
          teklifNo: _belgeNoCtrl.text,
          tur: widget.mode,
          cariId: _selectedCari?.id ?? '',
          cariUuid: _selectedCari?.uuid ?? '',
          cariUnvan: _unvanCtrl.text,
          tarih: _tarih,
          gecerlilikTarihi: _vadeTarihi,
          araToplam: _araToplam,
          kdvToplam: _kdvToplam,
          genelToplam: _genelToplam,
          durum: 'Gönderildi',
          aciklama: _aciklamaCtrl.text,
          donusenEvrakNo: '',
          donusenEvrakTuru: '',
          maliYil: SupabaseService().currentFiscalYear,
        );

        final teklifDetaylar = _items.map((k) {
          return TeklifDetay(
            id: '',
            uuid: '',
            stokId: k.stok?.id ?? '',
            stokKodu: k.stok?.kod ?? '',
            stokAdi: k.ad,
            birim: k.birim,
            miktar: k.miktar,
            birimFiyat: k.birimFiyat,
            kdvOrani: k.kdvOrani,
            kdvTutari: k.kdvTutari,
            toplamTutar: k.genelToplam,
          );
        }).toList();

        pdfBytes = await PdfReportGenerator.generateTeklifDocumentPdf(
          teklif: teklif,
          detaylar: teklifDetaylar,
          firma: firma,
          cari: _selectedCari,
        );
      } else {
        // Satış / Alış Faturası
        final fatura = Fatura(
          id: widget.existingFatura?.id ?? '',
          uuid: widget.existingFatura?.uuid ?? '',
          faturaNo: _belgeNoCtrl.text,
          tur: widget.mode,
          tarih: _tarih,
          vadeTarihi: _vadeTarihi,
          cariId: _selectedCari?.id ?? '',
          cariUnvan: _unvanCtrl.text,
          araToplam: _araToplam,
          kdvToplam: _kdvToplam,
          genelToplam: _genelToplam,
          aciklama: _aciklamaCtrl.text,
          durum: 'Onaylandı',
          detaylar: faturaDetaylar,
          odemeSekli: _odemeSekli,
          kasaId: _selectedHesap?.id ?? '',
          bankaId: _selectedHesap?.id ?? '',
          baglantiEvrakNo: '',
          maliYil: SupabaseService().currentFiscalYear,
          iskontoToplam: _iskontoToplam,
          tevkifatToplam: 0.0,
          odenecekTutar: _genelToplam,
        );

        pdfBytes = await PdfReportGenerator.generateFaturaDocumentPdf(
          fatura: fatura,
          detaylar: faturaDetaylar,
          firma: firma,
          cari: _selectedCari,
        );
      }

      await Printing.layoutPdf(
        onLayout: (format) async => pdfBytes,
        name: '${_belgeNoCtrl.text}.pdf',
      );
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Yazdırma hatası: $e'), backgroundColor: Colors.red),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading) {
      return const Center(child: CircularProgressIndicator(color: Color(0xFF007AFF)));
    }

    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.f4): () {
          if (!_isSaving) _saveRecord();
        },
        const SingleActivator(LogicalKeyboardKey.escape): () {
          if (_isStokSecimVisible) {
            setState(() => _isStokSecimVisible = false);
          } else if (_isCariSecimVisible) {
            setState(() => _isCariSecimVisible = false);
          } else {
            widget.onClose();
          }
        },
      },
      child: Focus(
        autofocus: true,
        child: Stack(
          children: [
          Container(
          color: const Color(0xFF0D1117),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // 1. ÜST GERİ DÖN BUTONU
              Container(
                height: 40,
                padding: const EdgeInsets.symmetric(horizontal: 10),
                decoration: const BoxDecoration(
                  color: Color(0xFF161B22),
                  border: Border(bottom: BorderSide(color: Color(0xFF30363D))),
                ),
                child: Row(
                  children: [
                    InkWell(
                      onTap: widget.onClose,
                      borderRadius: BorderRadius.circular(6),
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                        child: const Row(
                          children: [
                            Icon(CupertinoIcons.arrow_left, size: 16, color: Colors.white),
                            SizedBox(width: 6),
                            Text(
                              'Geri Dön',
                              style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 13),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const Spacer(),
                    Text(
                      _headerTitle,
                      style: TextStyle(color: _headerColor, fontWeight: FontWeight.bold, fontSize: 13),
                    ),
                  ],
                ),
              ),

              // 2. ÜÇ KOLONLU ÜST BÖLÜM: Cari Bilgileri (3.5*) | Belge Bilgileri (2*) | Başlık & Ayarlar (2.5*)
              Container(
                padding: const EdgeInsets.all(8),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Kolon 1: CARI BILGILERI (3.5*)
                    Expanded(
                      flex: 35,
                      child: _buildPanel(
                        title: 'Cari Bilgileri',
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(
                              child: Column(
                                children: [
                                  _buildFieldRow('Ünvan', _unvanCtrl),
                                  _buildFieldRow('Yetkili', _yetkiliCtrl),
                                  _buildFieldRow('Adres', _adresCtrl, maxLines: 2),
                                  _buildFieldRow('E-Mail', _emailCtrl),
                                ],
                              ),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Column(
                                children: [
                                  _buildFieldRow('Vergi Dairesi', _vergiDairesiCtrl),
                                  _buildFieldRow('Vergi No', _vergiNoCtrl),
                                  Row(
                                    children: [
                                      Expanded(child: _buildFieldRow('İl', _ilCtrl)),
                                      const SizedBox(width: 6),
                                      Expanded(child: _buildFieldRow('İlçe', _ilceCtrl)),
                                    ],
                                  ),
                                  _buildDropdownRow('Ülke', _ulke, ['Türkiye', 'Diğer'], (v) => setState(() => _ulke = v!)),
                                ],
                              ),
                            ),
                            const SizedBox(width: 8),
                            // Cari Seç Butonu
                            InkWell(
                              onTap: () => setState(() => _isCariSecimVisible = true),
                              borderRadius: BorderRadius.circular(8),
                              child: Container(
                                width: 56,
                                height: 74,
                                decoration: BoxDecoration(
                                  color: const Color(0xFF1E3A8A).withValues(alpha: 0.3),
                                  borderRadius: BorderRadius.circular(8),
                                  border: Border.all(color: const Color(0xFF3B82F6)),
                                ),
                                child: const Column(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    Icon(CupertinoIcons.person_crop_circle_badge_checkmark, color: Color(0xFF60A5FA), size: 22),
                                    SizedBox(height: 4),
                                    Text('Cari Seç', style: TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.bold)),
                                  ],
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),

                    // Kolon 2: BELGE BILGILERI (2*)
                    Expanded(
                      flex: 25,
                      child: _buildPanel(
                        title: widget.mode == 'Alış' || widget.mode == 'Satış' ? 'Fatura Bilgileri' : 'Belge Bilgileri',
                        child: Column(
                          children: [
                            _buildDateRow('Tarih', _tarih, (d) => setState(() => _tarih = d)),
                            _buildDateRow(
                              widget.mode == 'Sipariş' ? 'Teslimat Tarihi' : (widget.mode == 'Teklif' ? 'Geçerlilik' : 'Vade Tarihi'),
                              _vadeTarihi ?? DateTime.now(),
                              (d) => setState(() => _vadeTarihi = d),
                            ),
                            if (widget.mode == 'Alış' || widget.mode == 'Satış')
                              _buildFieldRow(
                                'Saat',
                                TextEditingController(text: DateFormat('HH:mm').format(_tarih)),
                                enabled: false,
                              ),
                            _buildBelgeNoRow('Belge No', _belgeNoCtrl),
                            _buildDropdownRow(
                              'Ödeme Şekli',
                              _odemeSekli,
                              ['Açık Hesap', 'Nakit', 'Kredi Kartı'],
                              (v) => setState(() => _odemeSekli = v!),
                            ),
                            if (_odemeSekli == 'Nakit' && _hesaplar.isNotEmpty)
                              _buildDropdownRow(
                                'Kasa',
                                _selectedHesap?.hesapAdi ?? _hesaplar.first.hesapAdi,
                                _hesaplar.map((h) => h.hesapAdi).toList(),
                                (v) => setState(() => _selectedHesap = _hesaplar.where((h) => h.hesapAdi == v).firstOrNull),
                              ),
                            if (_odemeSekli == 'Kredi Kartı' && _hesaplar.isNotEmpty)
                              _buildDropdownRow(
                                'Banka',
                                _selectedHesap?.hesapAdi ?? _hesaplar.first.hesapAdi,
                                _hesaplar.map((h) => h.hesapAdi).toList(),
                                (v) => setState(() => _selectedHesap = _hesaplar.where((h) => h.hesapAdi == v).firstOrNull),
                              ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),

                    // Kolon 3: BAŞLIK & AYARLAR (2.5*)
                    Expanded(
                      flex: 22,
                      child: _buildPanel(
                        title: 'Aksiyon & Ayarlar',
                        child: Column(
                          children: [
                            Container(
                              height: 46,
                              decoration: BoxDecoration(
                                color: _headerColor,
                                borderRadius: BorderRadius.circular(8),
                                boxShadow: [
                                  BoxShadow(color: _headerColor.withValues(alpha: 0.4), blurRadius: 8, offset: const Offset(0, 3)),
                                ],
                              ),
                              alignment: Alignment.center,
                              child: Text(
                                _headerTitle,
                                style: const TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.w900, letterSpacing: 0.8),
                              ),
                            ),
                            const SizedBox(height: 8),
                            Row(
                              children: [
                                Expanded(child: _buildCheckBox('Alış Fiyatını Stoklara İşle', _settStokFiyat, (v) => setState(() => _settStokFiyat = v!))),
                                Expanded(child: _buildCheckBox('BİLGİ FİŞİ YAZDIR', _settBilgiFisi, (v) => setState(() => _settBilgiFisi = v!))),
                              ],
                            ),
                            Row(
                              children: [
                                Expanded(child: _buildCheckBox('Cariye İşle', _settCariIsle, (v) => setState(() => _settCariIsle = v!))),
                                Expanded(child: _buildCheckBox('Stoğa İşle', _settStokIsle, (v) => setState(() => _settStokIsle = v!))),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),

              // 3. ORTA BÖLÜM: KALEMLER TABLOSU & SAĞ ÜRÜN İŞLEMLERİ PANELİ
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      // Kalemler Tablosu (Sol *)
                      Expanded(
                        child: Container(
                          decoration: BoxDecoration(
                            color: const Color(0xFF161B22),
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(color: const Color(0xFF30363D)),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              // Table Header
                              Container(
                                height: 32,
                                decoration: const BoxDecoration(
                                  color: Color(0xFF212631),
                                  borderRadius: BorderRadius.only(topLeft: Radius.circular(9), topRight: Radius.circular(9)),
                                ),
                                padding: const EdgeInsets.symmetric(horizontal: 10),
                                child: const Row(
                                  children: [
                                    Expanded(flex: 3, child: Text('Ürün / Hizmet Adı', style: TextStyle(color: Colors.white70, fontSize: 11, fontWeight: FontWeight.bold))),
                                    SizedBox(width: 75, child: Text('Miktar', textAlign: TextAlign.right, style: TextStyle(color: Colors.white70, fontSize: 11, fontWeight: FontWeight.bold))),
                                    SizedBox(width: 80, child: Text('Birim', textAlign: TextAlign.center, style: TextStyle(color: Colors.white70, fontSize: 11, fontWeight: FontWeight.bold))),
                                    SizedBox(width: 95, child: Text('Birim Fiyatı', textAlign: TextAlign.right, style: TextStyle(color: Colors.white70, fontSize: 11, fontWeight: FontWeight.bold))),
                                    SizedBox(width: 75, child: Text('KDV', textAlign: TextAlign.center, style: TextStyle(color: Colors.white70, fontSize: 11, fontWeight: FontWeight.bold))),
                                    SizedBox(width: 95, child: Text('Toplam', textAlign: TextAlign.right, style: TextStyle(color: Colors.white70, fontSize: 11, fontWeight: FontWeight.bold))),
                                    SizedBox(width: 110, child: Text('Genel Toplam', textAlign: TextAlign.right, style: TextStyle(color: Colors.white70, fontSize: 11, fontWeight: FontWeight.bold))),
                                    SizedBox(width: 40),
                                  ],
                                ),
                              ),

                              // Table Rows
                              Expanded(
                                child: _items.isEmpty
                                    ? const Center(
                                        child: Text(
                                          'Faturaya henüz kalem eklenmedi. Sağdaki "Ürün Ekle (F2)" butonunu kullanın.',
                                          style: TextStyle(color: Colors.white38, fontSize: 12),
                                        ),
                                      )
                                    : ListView.separated(
                                        itemCount: _items.length,
                                        separatorBuilder: (_, __) => const Divider(color: Color(0xFF212631), height: 1),
                                        itemBuilder: (ctx, idx) {
                                          final item = _items[idx];
                                          final isSelected = _selectedItem == item;
                                          return InkWell(
                                            onTap: () => setState(() => _selectedItem = item),
                                            child: Container(
                                              height: 42,
                                              color: isSelected ? const Color(0xFF1E3A8A).withValues(alpha: 0.3) : Colors.transparent,
                                              padding: const EdgeInsets.symmetric(horizontal: 10),
                                              child: Row(
                                                children: [
                                                  // Ürün Adı
                                                  Expanded(
                                                    flex: 3,
                                                    child: Text(item.ad, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Colors.white, fontSize: 12)),
                                                  ),
                                                  // Miktar (Düzenlenebilir)
                                                  SizedBox(
                                                    width: 75,
                                                    height: 28,
                                                    child: TextFormField(
                                                      key: ValueKey('m_${item.hashCode}'),
                                                      initialValue: item.miktar % 1 == 0 ? item.miktar.toInt().toString() : item.miktar.toString(),
                                                      textAlign: TextAlign.right,
                                                      style: const TextStyle(color: Colors.white, fontSize: 12),
                                                      keyboardType: const TextInputType.numberWithOptions(decimal: true),
                                                      decoration: InputDecoration(
                                                        isDense: true,
                                                        contentPadding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
                                                        filled: true,
                                                        fillColor: const Color(0xFF0D1117),
                                                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(4), borderSide: const BorderSide(color: Color(0xFF30363D))),
                                                        enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(4), borderSide: const BorderSide(color: Color(0xFF30363D))),
                                                        focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(4), borderSide: const BorderSide(color: Color(0xFF007ACC))),
                                                      ),
                                                      onChanged: (v) {
                                                        final val = double.tryParse(v.replaceAll(',', '.'));
                                                        if (val != null) setState(() => item.miktar = val);
                                                      },
                                                    ),
                                                  ),
                                                  const SizedBox(width: 4),
                                                  // Birim Dropdown (Masaüstü ile uyumlu: Kg, Adet, Mt, Top)
                                                  SizedBox(
                                                    width: 76,
                                                    height: 28,
                                                    child: Container(
                                                      padding: const EdgeInsets.symmetric(horizontal: 4),
                                                      decoration: BoxDecoration(
                                                        color: const Color(0xFF0D1117),
                                                        borderRadius: BorderRadius.circular(4),
                                                        border: Border.all(color: const Color(0xFF30363D)),
                                                      ),
                                                      child: DropdownButtonHideUnderline(
                                                        child: DropdownButton<String>(
                                                          value: const ['Kg', 'Adet', 'Mt', 'Top'].contains(item.birim) ? item.birim : 'Adet',
                                                          isDense: true,
                                                          dropdownColor: const Color(0xFF161B22),
                                                          style: const TextStyle(color: Colors.white, fontSize: 11),
                                                          items: const ['Kg', 'Adet', 'Mt', 'Top'].map((u) => DropdownMenuItem(value: u, child: Text(u))).toList(),
                                                          onChanged: (v) {
                                                            if (v != null) setState(() => item.birim = v);
                                                          },
                                                        ),
                                                      ),
                                                    ),
                                                  ),
                                                  const SizedBox(width: 4),
                                                  // Birim Fiyatı (Düzenlenebilir)
                                                  SizedBox(
                                                    width: 95,
                                                    height: 28,
                                                    child: TextFormField(
                                                      key: ValueKey('p_${item.hashCode}'),
                                                      initialValue: item.birimFiyat.toStringAsFixed(2),
                                                      textAlign: TextAlign.right,
                                                      style: const TextStyle(color: Colors.white, fontSize: 12),
                                                      keyboardType: const TextInputType.numberWithOptions(decimal: true),
                                                      decoration: InputDecoration(
                                                        isDense: true,
                                                        contentPadding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
                                                        filled: true,
                                                        fillColor: const Color(0xFF0D1117),
                                                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(4), borderSide: const BorderSide(color: Color(0xFF30363D))),
                                                        enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(4), borderSide: const BorderSide(color: Color(0xFF30363D))),
                                                        focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(4), borderSide: const BorderSide(color: Color(0xFF007ACC))),
                                                      ),
                                                      onChanged: (v) {
                                                        final val = double.tryParse(v.replaceAll(',', '.'));
                                                        if (val != null) setState(() => item.birimFiyat = val);
                                                      },
                                                    ),
                                                  ),
                                                  const SizedBox(width: 4),
                                                  // KDV Dropdown (0, 10, 20)
                                                  SizedBox(
                                                    width: 71,
                                                    height: 28,
                                                    child: Container(
                                                      padding: const EdgeInsets.symmetric(horizontal: 4),
                                                      decoration: BoxDecoration(
                                                        color: const Color(0xFF0D1117),
                                                        borderRadius: BorderRadius.circular(4),
                                                        border: Border.all(color: const Color(0xFF30363D)),
                                                      ),
                                                      child: DropdownButtonHideUnderline(
                                                        child: DropdownButton<int>(
                                                          value: const [0, 10, 20].contains(item.kdvOrani) ? item.kdvOrani : 20,
                                                          isDense: true,
                                                          dropdownColor: const Color(0xFF161B22),
                                                          style: const TextStyle(color: Colors.white, fontSize: 11),
                                                          items: const [0, 10, 20].map((k) => DropdownMenuItem(value: k, child: Text('%$k'))).toList(),
                                                          onChanged: (v) {
                                                            if (v != null) setState(() => item.kdvOrani = v);
                                                          },
                                                        ),
                                                      ),
                                                    ),
                                                  ),
                                                  const SizedBox(width: 4),
                                                  // Toplam
                                                  SizedBox(
                                                    width: 95,
                                                    child: Text(currencyFormat.format(item.netTutar), textAlign: TextAlign.right, style: const TextStyle(color: Colors.white70, fontSize: 12)),
                                                  ),
                                                  const SizedBox(width: 4),
                                                  // Genel Toplam
                                                  SizedBox(
                                                    width: 110,
                                                    child: Text(
                                                      currencyFormat.format(item.genelToplam),
                                                      textAlign: TextAlign.right,
                                                      style: const TextStyle(color: Color(0xFF10B981), fontSize: 12, fontWeight: FontWeight.bold),
                                                    ),
                                                  ),
                                                  SizedBox(
                                                    width: 40,
                                                    child: IconButton(
                                                      icon: const Icon(CupertinoIcons.trash, color: Color(0xFFEF4444), size: 16),
                                                      onPressed: () {
                                                        setState(() {
                                                          _items.removeAt(idx);
                                                          if (_selectedItem == item) _selectedItem = null;
                                                        });
                                                      },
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
                      const SizedBox(width: 8),

                      // Sağ Ürün İşlemleri Paneli (210px)
                      Container(
                        width: 200,
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: const Color(0xFF161B22),
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(color: const Color(0xFF30363D)),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            const Text(
                              'ÜRÜN İŞLEMLERİ',
                              textAlign: TextAlign.center,
                              style: TextStyle(color: Colors.white60, fontSize: 11, fontWeight: FontWeight.bold, letterSpacing: 0.5),
                            ),
                            const SizedBox(height: 10),
                            _buildSideBtn(
                              title: 'Ürün Ekle (F2)',
                              icon: CupertinoIcons.search,
                              color: const Color(0xFF007ACC),
                              onTap: () => setState(() => _isStokSecimVisible = true),
                            ),
                            const SizedBox(height: 6),
                            _buildSideBtn(
                              title: 'Hızlı Kalem Ekle',
                              icon: CupertinoIcons.add,
                              color: const Color(0xFF10B981),
                              onTap: () {
                                setState(() {
                                  _items.add(_KalemItem(ad: 'Yeni Hizmet/Ürün', miktar: 1, birimFiyat: 100));
                                });
                              },
                            ),
                            const SizedBox(height: 6),
                            _buildSideBtn(
                              title: 'Ürünü Sil',
                              icon: CupertinoIcons.delete,
                              color: const Color(0xFFEF4444),
                              onTap: () {
                                if (_selectedItem != null) {
                                  setState(() {
                                    _items.remove(_selectedItem);
                                    _selectedItem = null;
                                  });
                                }
                              },
                            ),
                            const Spacer(),
                            const Divider(color: Colors.white12),
                            TextField(
                              controller: _aciklamaCtrl,
                              maxLines: 3,
                              style: const TextStyle(color: Colors.white, fontSize: 11),
                              decoration: const InputDecoration(
                                labelText: 'Fatura Notları / Açıklama',
                                labelStyle: TextStyle(color: Colors.white54, fontSize: 11),
                                isDense: true,
                                border: OutlineInputBorder(borderSide: BorderSide(color: Colors.white24)),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),

              // 4. ALT BÖLÜM: GENEL TOPLAM BÜYÜK KUTU & İŞLEM BUTONLARI
              Container(
                height: 78,
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                decoration: const BoxDecoration(
                  color: Color(0xFF161B22),
                  border: Border(top: BorderSide(color: Color(0xFF30363D))),
                ),
                child: Row(
                  children: [
                    // Büyük Genel Toplam Göstergesi
                    Container(
                      width: 260,
                      decoration: BoxDecoration(
                        color: _headerColor.withValues(alpha: 0.15),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: _headerColor, width: 1.5),
                      ),
                      padding: const EdgeInsets.symmetric(horizontal: 14),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text('GENEL TOPLAM', style: TextStyle(color: Colors.white70, fontSize: 10, fontWeight: FontWeight.bold)),
                          Text(
                            currencyFormat.format(_genelToplam),
                            style: const TextStyle(color: Colors.white, fontSize: 24, fontWeight: FontWeight.w900),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 14),

                    // Ara Toplam, İskonto, KDV Bilgi Kutuları
                    _buildSummaryMiniBox('Ara Toplam', currencyFormat.format(_araToplam)),
                    const SizedBox(width: 8),
                    _buildSummaryMiniBox('İskonto', currencyFormat.format(_iskontoToplam)),
                    const SizedBox(width: 8),
                    _buildSummaryMiniBox('KDV', currencyFormat.format(_kdvToplam)),

                    const Spacer(),

                    // İşlem Butonları (Yazdır, Kaydet, Vazgeç)
                    ElevatedButton.icon(
                      onPressed: _printDocument,
                      icon: const Icon(CupertinoIcons.printer, size: 16),
                      label: const Text('Yazdır'),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFF374151),
                        foregroundColor: Colors.white,
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                      ),
                    ),
                    const SizedBox(width: 8),

                    ElevatedButton.icon(
                      onPressed: _isSaving ? null : _saveRecord,
                      icon: _isSaving
                          ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2))
                          : const Icon(CupertinoIcons.floppy_disk, size: 16),
                      label: const Text('Kaydet (F4)'),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFF10B981),
                        foregroundColor: Colors.white,
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
                      ),
                    ),
                    const SizedBox(width: 8),

                    TextButton(
                      onPressed: widget.onClose,
                      style: TextButton.styleFrom(
                        foregroundColor: Colors.white70,
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                      ),
                      child: const Text('Vazgeç (ESC)'),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),

        // STOK SEÇİM POPUP
        if (_isStokSecimVisible) _buildStokSecimModal(),

        // CARİ SEÇİM POPUP
        if (_isCariSecimVisible) _buildCariSecimModal(),
      ],
    ),
    ),
    );
  }

  // --- YARDIMCI WIDGET'LAR ---

  Widget _buildPanel({required String title, required Widget child}) {
    return Container(
      decoration: BoxDecoration(
        color: const Color(0xFF161B22),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: const Color(0xFF30363D)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            decoration: const BoxDecoration(
              color: Color(0xFF212631),
              borderRadius: BorderRadius.only(topLeft: Radius.circular(7), topRight: Radius.circular(7)),
            ),
            child: Text(title, style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.bold)),
          ),
          Padding(
            padding: const EdgeInsets.all(8),
            child: child,
          ),
        ],
      ),
    );
  }

  Widget _buildFieldRow(String label, TextEditingController ctrl, {int maxLines = 1, bool enabled = true}) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Row(
        children: [
          SizedBox(
            width: 75,
            child: Text(label, style: const TextStyle(color: Colors.white70, fontSize: 11)),
          ),
          Expanded(
            child: SizedBox(
              height: maxLines > 1 ? 42 : 26,
              child: TextField(
                controller: ctrl,
                enabled: enabled,
                maxLines: maxLines,
                style: TextStyle(color: enabled ? Colors.white : Colors.white60, fontSize: 11),
                decoration: InputDecoration(
                  isDense: true,
                  contentPadding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
                  filled: true,
                  fillColor: const Color(0xFF0D1117),
                  enabledBorder: OutlineInputBorder(borderSide: const BorderSide(color: Color(0xFF30363D)), borderRadius: BorderRadius.circular(4)),
                  disabledBorder: OutlineInputBorder(borderSide: const BorderSide(color: Color(0xFF212631)), borderRadius: BorderRadius.circular(4)),
                  focusedBorder: OutlineInputBorder(borderSide: const BorderSide(color: Color(0xFF007ACC)), borderRadius: BorderRadius.circular(4)),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildBelgeNoRow(String label, TextEditingController ctrl) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Row(
        children: [
          SizedBox(
            width: 75,
            child: Text(label, style: const TextStyle(color: Colors.white70, fontSize: 11)),
          ),
          Expanded(
            child: SizedBox(
              height: 26,
              child: Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: ctrl,
                      style: const TextStyle(color: Colors.white, fontSize: 11),
                      decoration: InputDecoration(
                        isDense: true,
                        contentPadding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
                        filled: true,
                        fillColor: const Color(0xFF0D1117),
                        enabledBorder: OutlineInputBorder(borderSide: const BorderSide(color: Color(0xFF30363D)), borderRadius: BorderRadius.circular(4)),
                        focusedBorder: OutlineInputBorder(borderSide: const BorderSide(color: Color(0xFF007ACC)), borderRadius: BorderRadius.circular(4)),
                      ),
                    ),
                  ),
                  const SizedBox(width: 4),
                  InkWell(
                    onTap: () {
                      final mode = widget.mode;
                      String prefix = 'SF';
                      if (mode == 'Alış') prefix = 'AF';
                      if (mode == 'Sipariş') prefix = 'SIP';
                      if (mode == 'Teklif') prefix = 'TKL';
                      ctrl.text = '$prefix-${DateTime.now().year}${DateTime.now().millisecondsSinceEpoch.toString().substring(7)}';
                    },
                    child: Container(
                      width: 24,
                      height: 24,
                      decoration: BoxDecoration(
                        color: const Color(0xFF212631),
                        borderRadius: BorderRadius.circular(4),
                        border: Border.all(color: const Color(0xFF30363D)),
                      ),
                      alignment: Alignment.center,
                      child: const Text('+', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 13)),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildDropdownRow(String label, String value, List<String> items, ValueChanged<String?> onChanged) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Row(
        children: [
          SizedBox(
            width: 75,
            child: Text(label, style: const TextStyle(color: Colors.white70, fontSize: 11)),
          ),
          Expanded(
            child: Container(
              height: 26,
              padding: const EdgeInsets.symmetric(horizontal: 6),
              decoration: BoxDecoration(
                color: const Color(0xFF0D1117),
                borderRadius: BorderRadius.circular(4),
                border: Border.all(color: const Color(0xFF30363D)),
              ),
              child: DropdownButtonHideUnderline(
                child: DropdownButton<String>(
                  value: value,
                  isDense: true,
                  dropdownColor: const Color(0xFF161B22),
                  style: const TextStyle(color: Colors.white, fontSize: 11),
                  items: items.map((i) => DropdownMenuItem(value: i, child: Text(i))).toList(),
                  onChanged: onChanged,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildDateRow(String label, DateTime date, ValueChanged<DateTime> onChanged) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Row(
        children: [
          SizedBox(
            width: 90,
            child: Text(label, style: const TextStyle(color: Colors.white70, fontSize: 11)),
          ),
          Expanded(
            child: InkWell(
              onTap: () async {
                final d = await showDatePicker(
                  context: context,
                  initialDate: date,
                  firstDate: DateTime(2020),
                  lastDate: DateTime(2035),
                );
                if (d != null) onChanged(d);
              },
              child: Container(
                height: 26,
                padding: const EdgeInsets.symmetric(horizontal: 6),
                decoration: BoxDecoration(
                  color: const Color(0xFF0D1117),
                  borderRadius: BorderRadius.circular(4),
                  border: Border.all(color: const Color(0xFF30363D)),
                ),
                child: Row(
                  children: [
                    const Icon(CupertinoIcons.calendar, size: 13, color: Color(0xFF60A5FA)),
                    const SizedBox(width: 6),
                    Text(dateFormat.format(date), style: const TextStyle(color: Colors.white, fontSize: 11)),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCheckBox(String title, bool val, ValueChanged<bool?> onChanged) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 1),
      child: Row(
        children: [
          SizedBox(
            width: 20,
            height: 20,
            child: Checkbox(
              value: val,
              onChanged: onChanged,
              activeColor: const Color(0xFF007ACC),
            ),
          ),
          const SizedBox(width: 6),
          Text(title, style: const TextStyle(color: Colors.white70, fontSize: 10)),
        ],
      ),
    );
  }

  Widget _buildSideBtn({required String title, required IconData icon, required Color color, required VoidCallback onTap}) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(6),
      child: Container(
        height: 32,
        padding: const EdgeInsets.symmetric(horizontal: 10),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.15),
          borderRadius: BorderRadius.circular(6),
          border: Border.all(color: color.withValues(alpha: 0.5)),
        ),
        child: Row(
          children: [
            Icon(icon, size: 14, color: color),
            const SizedBox(width: 8),
            Text(title, style: TextStyle(color: color, fontSize: 11, fontWeight: FontWeight.bold)),
          ],
        ),
      ),
    );
  }

  Widget _buildSummaryMiniBox(String label, String value) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        color: const Color(0xFF0D1117),
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: const Color(0xFF30363D)),
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: const TextStyle(color: Colors.white54, fontSize: 9.5)),
          Text(value, style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.bold)),
        ],
      ),
    );
  }

  // MODAL: STOK SEÇİM
  Widget _buildStokSecimModal() {
    final query = _stokSearchCtrl.text.trim().toLowerCase();
    final filtered = _allStoklar.where((s) {
      if (query.isEmpty) return true;
      return s.ad.toLowerCase().contains(query) || s.stokKodu.toLowerCase().contains(query);
    }).toList();

    return Container(
      color: Colors.black87,
      alignment: Alignment.center,
      child: Container(
        width: 750,
        height: 520,
        decoration: BoxDecoration(
          color: const Color(0xFF161B22),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: const Color(0xFF30363D)),
        ),
        child: Column(
          children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              decoration: const BoxDecoration(
                color: Color(0xFF212631),
                borderRadius: BorderRadius.only(topLeft: Radius.circular(11), topRight: Radius.circular(11)),
              ),
              child: Row(
                children: [
                  const Icon(CupertinoIcons.archivebox_fill, color: Color(0xFF60A5FA), size: 18),
                  const SizedBox(width: 10),
                  const Text('Stok Seçim Listesi', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 14)),
                  const Spacer(),
                  IconButton(
                    icon: const Icon(CupertinoIcons.xmark, size: 16, color: Colors.white70),
                    onPressed: () => setState(() => _isStokSecimVisible = false),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(12),
              child: TextField(
                controller: _stokSearchCtrl,
                onChanged: (_) => setState(() {}),
                style: const TextStyle(color: Colors.white, fontSize: 12),
                decoration: const InputDecoration(
                  hintText: 'Stok Adı veya Stok Kodu ile Ara...',
                  hintStyle: TextStyle(color: Colors.white38),
                  prefixIcon: Icon(CupertinoIcons.search, size: 16, color: Colors.white54),
                  isDense: true,
                  border: OutlineInputBorder(),
                ),
              ),
            ),
            Expanded(
              child: ListView.separated(
                itemCount: filtered.length,
                separatorBuilder: (_, __) => const Divider(color: Color(0xFF212631), height: 1),
                itemBuilder: (ctx, idx) {
                  final s = filtered[idx];
                  return ListTile(
                    dense: true,
                    title: Text('${s.ad} (${s.stokKodu})', style: const TextStyle(color: Colors.white, fontSize: 12)),
                    subtitle: Text('Birim: ${s.birim} | KDV: %${s.kdvOrani}', style: const TextStyle(color: Colors.white54, fontSize: 10)),
                    trailing: Text(
                      currencyFormat.format(widget.mode == 'Alış' ? s.alisFiyati : s.satisFiyati),
                      style: const TextStyle(color: Color(0xFF10B981), fontWeight: FontWeight.bold, fontSize: 12),
                    ),
                    onTap: () {
                      setState(() {
                        _items.add(_KalemItem(
                          stok: s,
                          ad: s.ad,
                          birim: s.birim,
                          birimFiyat: widget.mode == 'Alış' ? s.alisFiyati : s.satisFiyati,
                          kdvOrani: s.kdvOrani,
                        ));
                        _isStokSecimVisible = false;
                      });
                    },
                  );
                },
              ),
            ),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              child: Align(
                alignment: Alignment.centerRight,
                child: TextButton(
                  onPressed: () => setState(() => _isStokSecimVisible = false),
                  child: const Text('Kapat'),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  // MODAL: CARİ SEÇİM
  Widget _buildCariSecimModal() {
    final query = _cariSearchCtrl.text.trim().toLowerCase();
    final filtered = _allCariler.where((c) {
      if (query.isEmpty) return true;
      return c.unvan.toLowerCase().contains(query) || c.vergiNo.contains(query) || c.kod.toLowerCase().contains(query);
    }).toList();

    return Container(
      color: Colors.black87,
      alignment: Alignment.center,
      child: Container(
        width: 700,
        height: 500,
        decoration: BoxDecoration(
          color: const Color(0xFF161B22),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: const Color(0xFF30363D)),
        ),
        child: Column(
          children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              decoration: const BoxDecoration(
                color: Color(0xFF212631),
                borderRadius: BorderRadius.only(topLeft: Radius.circular(11), topRight: Radius.circular(11)),
              ),
              child: Row(
                children: [
                  const Icon(CupertinoIcons.person_2_fill, color: Color(0xFF60A5FA), size: 18),
                  const SizedBox(width: 10),
                  const Text('Cari Hesap Seçimi', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 14)),
                  const Spacer(),
                  IconButton(
                    icon: const Icon(CupertinoIcons.xmark, size: 16, color: Colors.white70),
                    onPressed: () => setState(() => _isCariSecimVisible = false),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(12),
              child: TextField(
                controller: _cariSearchCtrl,
                onChanged: (_) => setState(() {}),
                style: const TextStyle(color: Colors.white, fontSize: 12),
                decoration: const InputDecoration(
                  hintText: 'Cari Ünvan veya Vergi No ile Ara...',
                  hintStyle: TextStyle(color: Colors.white38),
                  prefixIcon: Icon(CupertinoIcons.search, size: 16, color: Colors.white54),
                  isDense: true,
                  border: OutlineInputBorder(),
                ),
              ),
            ),
            Expanded(
              child: ListView.separated(
                itemCount: filtered.length,
                separatorBuilder: (_, __) => const Divider(color: Color(0xFF212631), height: 1),
                itemBuilder: (ctx, idx) {
                  final c = filtered[idx];
                  return ListTile(
                    dense: true,
                    title: Text(c.unvan, style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.bold)),
                    subtitle: Text('Grup: ${c.grup} | Vergi No: ${c.vergiNo} | Şehir: ${c.sehir}', style: const TextStyle(color: Colors.white54, fontSize: 10)),
                    trailing: Text(
                      currencyFormat.format(c.bakiye),
                      style: TextStyle(
                        color: c.bakiye >= 0 ? const Color(0xFF10B981) : const Color(0xFFEF4444),
                        fontWeight: FontWeight.bold,
                        fontSize: 12,
                      ),
                    ),
                    onTap: () {
                      _applyCari(c);
                      setState(() => _isCariSecimVisible = false);
                    },
                  );
                },
              ),
            ),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              child: Align(
                alignment: Alignment.centerRight,
                child: TextButton(
                  onPressed: () => setState(() => _isCariSecimVisible = false),
                  child: const Text('Kapat'),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
