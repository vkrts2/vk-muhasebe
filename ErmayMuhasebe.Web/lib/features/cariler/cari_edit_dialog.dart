import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

import '../../core/models/app_models.dart';
import '../../core/services/supabase_service.dart';
import '../../core/theme/apple_theme.dart';

class CariEditDialog extends StatefulWidget {
  final CariKart? cariToEdit;
  final VoidCallback onSaved;

  const CariEditDialog({
    super.key,
    this.cariToEdit,
    required this.onSaved,
  });

  @override
  State<CariEditDialog> createState() => _CariEditDialogState();
}

class _CariEditDialogState extends State<CariEditDialog> with SingleTickerProviderStateMixin {
  late TabController _tabController;
  bool _isSaving = false;
  String? _errorMessage;
  String? _successMessage;

  // Temel Bilgiler
  late String _grup;
  late TextEditingController _yetkiliCtrl;
  late TextEditingController _unvanCtrl;
  late TextEditingController _vadeGunuCtrl;
  late String _odemePlani;
  late TextEditingController _riskLimitiCtrl;
  late TextEditingController _aciklamaCtrl;
  late TextEditingController _acilisBakiyeCtrl;

  // İletişim & Adres
  late TextEditingController _telefonCtrl;
  late TextEditingController _cepTelefonCtrl;
  late TextEditingController _emailCtrl;
  late TextEditingController _ibanCtrl;
  late TextEditingController _vergiNoCtrl;
  late TextEditingController _tcNoCtrl;
  late TextEditingController _vergiDairesiCtrl;
  late TextEditingController _ulkeCtrl;
  late TextEditingController _ilCtrl;
  late TextEditingController _ilceCtrl;
  late TextEditingController _cariKodCtrl;
  late TextEditingController _adresCtrl;
  late TextEditingController _sevkAdresiCtrl;

  // Risk & Limit
  bool _riskTakibi = true;
  bool _vadeEngeli = false;
  bool _faturaRiskKontrolu = true;
  late TextEditingController _latCtrl;
  late TextEditingController _lngCtrl;

  bool get isEdit => widget.cariToEdit != null;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
    final c = widget.cariToEdit;

    _grup = c?.grup.isNotEmpty == true ? c!.grup : 'Müşteri';
    _yetkiliCtrl = TextEditingController(text: c?.yetkili ?? '');
    _unvanCtrl = TextEditingController(text: c?.unvan ?? '');
    _vadeGunuCtrl = TextEditingController(text: (c?.vadeGunu ?? 0).toString());
    _odemePlani = c?.odemePlani.isNotEmpty == true ? c!.odemePlani : 'Peşin';
    _riskLimitiCtrl = TextEditingController(text: (c?.riskLimiti ?? 0.0).toStringAsFixed(2));
    _aciklamaCtrl = TextEditingController(text: c?.aciklama ?? '');
    _acilisBakiyeCtrl = TextEditingController(text: (c?.acilisBakiye ?? 0.0).toStringAsFixed(2));

    _telefonCtrl = TextEditingController(text: c?.telefon ?? '');
    _cepTelefonCtrl = TextEditingController(text: c?.cepTelefon ?? '');
    _emailCtrl = TextEditingController(text: c?.eposta ?? '');
    _ibanCtrl = TextEditingController(text: c?.iban ?? '');
    _vergiNoCtrl = TextEditingController(text: c?.vergiNo ?? '');
    _tcNoCtrl = TextEditingController(text: c?.tcNo ?? '');
    _vergiDairesiCtrl = TextEditingController(text: c?.vergiDairesi ?? '');
    _ulkeCtrl = TextEditingController(text: c?.ulke.isNotEmpty == true ? c!.ulke : 'Türkiye');
    _ilCtrl = TextEditingController(text: c?.sehir ?? '');
    _ilceCtrl = TextEditingController(text: c?.ilce ?? '');
    _cariKodCtrl = TextEditingController(
      text: c?.kod.isNotEmpty == true
          ? c!.kod
          : 'C-${DateTime.now().millisecondsSinceEpoch.toString().substring(7)}',
    );
    _adresCtrl = TextEditingController(text: c?.adres ?? '');
    _sevkAdresiCtrl = TextEditingController(text: c?.sevkAdresi ?? '');

    _latCtrl = TextEditingController(text: '0.0000');
    _lngCtrl = TextEditingController(text: '0.0000');
  }

  @override
  void dispose() {
    _tabController.dispose();
    _yetkiliCtrl.dispose();
    _unvanCtrl.dispose();
    _vadeGunuCtrl.dispose();
    _riskLimitiCtrl.dispose();
    _aciklamaCtrl.dispose();
    _acilisBakiyeCtrl.dispose();
    _telefonCtrl.dispose();
    _cepTelefonCtrl.dispose();
    _emailCtrl.dispose();
    _ibanCtrl.dispose();
    _vergiNoCtrl.dispose();
    _tcNoCtrl.dispose();
    _vergiDairesiCtrl.dispose();
    _ulkeCtrl.dispose();
    _ilCtrl.dispose();
    _ilceCtrl.dispose();
    _cariKodCtrl.dispose();
    _adresCtrl.dispose();
    _sevkAdresiCtrl.dispose();
    _latCtrl.dispose();
    _lngCtrl.dispose();
    super.dispose();
  }

  Future<void> _handleSave() async {
    final unvan = _unvanCtrl.text.trim();
    if (unvan.isEmpty) {
      setState(() {
        _errorMessage = 'Firma / Hesap Ünvanı zorunludur.';
      });
      return;
    }

    setState(() {
      _isSaving = true;
      _errorMessage = null;
    });

    final acilisBakiye = double.tryParse(_acilisBakiyeCtrl.text.trim()) ?? 0.0;

    final newCari = CariKart(
      id: isEdit ? widget.cariToEdit!.id : '0',
      uuid: isEdit ? widget.cariToEdit!.uuid : 'cari_${DateTime.now().millisecondsSinceEpoch}',
      kod: _cariKodCtrl.text.trim(),
      unvan: unvan,
      grup: _grup,
      yetkili: _yetkiliCtrl.text.trim(),
      telefon: _telefonCtrl.text.trim(),
      cepTelefon: _cepTelefonCtrl.text.trim(),
      eposta: _emailCtrl.text.trim(),
      ulke: _ulkeCtrl.text.trim(),
      sehir: _ilCtrl.text.trim(),
      ilce: _ilceCtrl.text.trim(),
      vergiNo: _vergiNoCtrl.text.trim(),
      tcNo: _tcNoCtrl.text.trim(),
      vergiDairesi: _vergiDairesiCtrl.text.trim(),
      adres: _adresCtrl.text.trim(),
      sevkAdresi: _sevkAdresiCtrl.text.trim(),
      iban: _ibanCtrl.text.trim(),
      vadeGunu: int.tryParse(_vadeGunuCtrl.text.trim()) ?? 0,
      odemePlani: _odemePlani,
      riskLimiti: double.tryParse(_riskLimitiCtrl.text.trim()) ?? 0.0,
      acilisBakiye: acilisBakiye,
      aciklama: _aciklamaCtrl.text.trim(),
      bakiye: isEdit ? widget.cariToEdit!.bakiye : acilisBakiye,
      borc: isEdit ? widget.cariToEdit!.borc : (acilisBakiye > 0 ? acilisBakiye : 0.0),
      alacak: isEdit ? widget.cariToEdit!.alacak : (acilisBakiye < 0 ? acilisBakiye.abs() : 0.0),
    );

    final ok = await SupabaseService().saveCari(newCari);
    if (!mounted) return;

    if (ok) {
      setState(() {
        _isSaving = false;
        _successMessage = 'Cari kart başarıyla kaydedildi.';
      });
      widget.onSaved();
      await Future.delayed(const Duration(milliseconds: 600));
      if (mounted) Navigator.of(context).pop();
    } else {
      setState(() {
        _isSaving = false;
        _errorMessage = 'Kayıt sırasında bir hata oluştu. Lütfen tekrar deneyiniz.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Dialog(
      backgroundColor: Colors.transparent,
      insetPadding: const EdgeInsets.symmetric(horizontal: 40, vertical: 24),
      child: Container(
        width: 1100,
        height: 720,
        decoration: BoxDecoration(
          color: const Color(0xFF080A0C),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: Colors.white.withValues(alpha: 0.2)),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.8),
              blurRadius: 40,
              offset: const Offset(0, 20),
            ),
          ],
        ),
        clipBehavior: Clip.antiAlias,
        child: Column(
          children: [
            // Header (Masaüstü ile birebir: #24292e arka plan, mavi ikon, X butonu)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 25, vertical: 14),
              decoration: BoxDecoration(
                color: const Color(0xFF1C2128),
                border: Border(
                  bottom: BorderSide(color: Colors.white.withValues(alpha: 0.1)),
                ),
              ),
              child: Row(
                children: [
                  Container(
                    width: 38,
                    height: 38,
                    decoration: BoxDecoration(
                      gradient: const LinearGradient(
                        colors: [Color(0xFF007AFF), Color(0xFF0051B3)],
                      ),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: const Icon(
                      CupertinoIcons.person_crop_circle_badge_plus,
                      color: Colors.white,
                      size: 20,
                    ),
                  ),
                  const SizedBox(width: 14),
                  Text(
                    isEdit ? 'Cari Kartı Düzenle' : 'Yeni Cari Kart Oluştur',
                    style: const TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                      color: Colors.white,
                    ),
                  ),
                  const Spacer(),
                  IconButton(
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const Icon(CupertinoIcons.xmark, color: Colors.white70, size: 20),
                    style: IconButton.styleFrom(
                      backgroundColor: Colors.white.withValues(alpha: 0.08),
                    ),
                  ),
                ],
              ),
            ),

            // Hata & Başarı Mesajı
            if (_errorMessage != null)
              Container(
                margin: const EdgeInsets.fromLTRB(25, 10, 25, 0),
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                decoration: BoxDecoration(
                  color: const Color(0x33FF416C),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: const Color(0x66FF416C)),
                ),
                child: Row(
                  children: [
                    const Icon(CupertinoIcons.exclamationmark_circle_fill, color: Color(0xFFFF6B6B), size: 18),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        _errorMessage!,
                        style: const TextStyle(color: Color(0xFFFF6B6B), fontSize: 13, fontWeight: FontWeight.w600),
                      ),
                    ),
                  ],
                ),
              ),
            if (_successMessage != null)
              Container(
                margin: const EdgeInsets.fromLTRB(25, 10, 25, 0),
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                decoration: BoxDecoration(
                  color: const Color(0x3310B981),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: const Color(0x6610B981)),
                ),
                child: Row(
                  children: [
                    const Icon(CupertinoIcons.checkmark_circle_fill, color: Color(0xFF10B981), size: 18),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        _successMessage!,
                        style: const TextStyle(color: Color(0xFF10B981), fontSize: 13, fontWeight: FontWeight.w600),
                      ),
                    ),
                  ],
                ),
              ),

            // Gövde: Sol Temel Bilgiler (400px), Sağ Sekmeler (Kalan alan)
            Expanded(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // SOL PANEL: TEMEL BİLGİLER
                  Container(
                    width: 380,
                    color: const Color(0xFF161B22),
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.all(20),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(vertical: 8),
                            decoration: BoxDecoration(
                              color: const Color(0x1A60A5FA),
                              border: Border.all(color: const Color(0x3360A5FA)),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: const Text(
                              'TEMEL BİLGİLER',
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w900,
                                color: Color(0xFF60A5FA),
                                letterSpacing: 1.2,
                              ),
                            ),
                          ),
                          const SizedBox(height: 14),

                          // Cari Tipi & Yetkili Kişi
                          Row(
                            children: [
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    const Text('Cari Tipi', style: TextStyle(color: Color(0xFF60A5FA), fontSize: 11, fontWeight: FontWeight.w600)),
                                    const SizedBox(height: 4),
                                    Container(
                                      height: 38,
                                      padding: const EdgeInsets.symmetric(horizontal: 10),
                                      decoration: BoxDecoration(
                                        color: const Color(0xFF0D1117),
                                        borderRadius: BorderRadius.circular(6),
                                        border: Border.all(color: Colors.white24),
                                      ),
                                      child: DropdownButtonHideUnderline(
                                        child: DropdownButton<String>(
                                          value: _grup,
                                          isExpanded: true,
                                          dropdownColor: const Color(0xFF161B22),
                                          style: const TextStyle(color: Colors.white, fontSize: 12),
                                          items: const [
                                            DropdownMenuItem(value: 'Müşteri', child: Text('Müşteri')),
                                            DropdownMenuItem(value: 'Tedarikçi', child: Text('Tedarikçi')),
                                          ],
                                          onChanged: (val) {
                                            if (val != null) setState(() => _grup = val);
                                          },
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: _buildTextField(
                                  label: 'Yetkili Kişi',
                                  controller: _yetkiliCtrl,
                                  hint: 'Ad Soyad',
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 12),

                          // Firma Adı
                          _buildTextField(
                            label: 'Hesap / Firma Adı *',
                            controller: _unvanCtrl,
                            hint: 'Firma Ünvanı',
                            maxLines: 2,
                            height: 60,
                            labelColor: const Color(0xFF60A5FA),
                          ),
                          const SizedBox(height: 12),

                          // Vade Günü & Ödeme Planı
                          Row(
                            children: [
                              Expanded(
                                child: _buildTextField(
                                  label: 'Vade Günü',
                                  controller: _vadeGunuCtrl,
                                  hint: '0',
                                  keyboardType: TextInputType.number,
                                ),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    const Text('Ödeme Planı', style: TextStyle(color: Color(0xFF60A5FA), fontSize: 11, fontWeight: FontWeight.w600)),
                                    const SizedBox(height: 4),
                                    Container(
                                      height: 38,
                                      padding: const EdgeInsets.symmetric(horizontal: 10),
                                      decoration: BoxDecoration(
                                        color: const Color(0xFF0D1117),
                                        borderRadius: BorderRadius.circular(6),
                                        border: Border.all(color: Colors.white24),
                                      ),
                                      child: DropdownButtonHideUnderline(
                                        child: DropdownButton<String>(
                                          value: _odemePlani,
                                          isExpanded: true,
                                          dropdownColor: const Color(0xFF161B22),
                                          style: const TextStyle(color: Colors.white, fontSize: 12),
                                          items: const [
                                            DropdownMenuItem(value: 'Peşin', child: Text('Peşin')),
                                            DropdownMenuItem(value: '7 Gün', child: Text('7 Gün')),
                                            DropdownMenuItem(value: '15 Gün', child: Text('15 Gün')),
                                            DropdownMenuItem(value: '30 Gün', child: Text('30 Gün')),
                                            DropdownMenuItem(value: '45 Gün', child: Text('45 Gün')),
                                            DropdownMenuItem(value: '60 Gün', child: Text('60 Gün')),
                                            DropdownMenuItem(value: '90 Gün', child: Text('90 Gün')),
                                            DropdownMenuItem(value: 'Haftalık', child: Text('Haftalık')),
                                            DropdownMenuItem(value: 'Aylık', child: Text('Aylık')),
                                          ],
                                          onChanged: (val) {
                                            if (val != null) setState(() => _odemePlani = val);
                                          },
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 12),

                          // Risk Limiti
                          _buildTextField(
                            label: 'Risk Limiti (₺)',
                            controller: _riskLimitiCtrl,
                            hint: '0.00',
                            keyboardType: const TextInputType.numberWithOptions(decimal: true),
                          ),
                          const SizedBox(height: 12),

                          // Cari Kart Açıklaması
                          _buildTextField(
                            label: 'Cari Kart Açıklaması',
                            controller: _aciklamaCtrl,
                            hint: 'Genel notlar...',
                            maxLines: 4,
                            height: 90,
                          ),
                        ],
                      ),
                    ),
                  ),

                  // Dikey Çizgi Ayracı
                  Container(width: 1, color: Colors.white.withValues(alpha: 0.15)),

                  // SAĞ PANEL: TABLAR (İletişim & Adres, Risk & Limit)
                  Expanded(
                    child: Container(
                      color: const Color(0xFF0D1117),
                      child: Column(
                        children: [
                          // Tab Bar
                          Container(
                            color: const Color(0xFF161B22),
                            child: TabBar(
                              controller: _tabController,
                              indicatorColor: const Color(0xFF60A5FA),
                              indicatorWeight: 3,
                              labelColor: const Color(0xFF60A5FA),
                              unselectedLabelColor: Colors.white70,
                              labelStyle: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
                              tabs: const [
                                Tab(text: 'İletişim & Adres'),
                                Tab(text: 'Risk & Limit'),
                              ],
                            ),
                          ),

                          // Tab İçerikleri
                          Expanded(
                            child: TabBarView(
                              controller: _tabController,
                              children: [
                                // TAB 1: İLETİŞİM & ADRES
                                SingleChildScrollView(
                                  padding: const EdgeInsets.all(24),
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.stretch,
                                    children: [
                                      // Telefon & Cep Telefonu
                                      Row(
                                        children: [
                                          Expanded(
                                            child: _buildTextField(
                                              label: 'Telefon (Sabit Hat)',
                                              controller: _telefonCtrl,
                                              hint: '0212 ...',
                                            ),
                                          ),
                                          const SizedBox(width: 16),
                                          Expanded(
                                            child: _buildTextField(
                                              label: 'Cep Telefonu',
                                              controller: _cepTelefonCtrl,
                                              hint: '0532 ...',
                                            ),
                                          ),
                                        ],
                                      ),
                                      const SizedBox(height: 12),

                                      // E-Mail & IBAN
                                      Row(
                                        children: [
                                          Expanded(
                                            child: _buildTextField(
                                              label: 'E-Mail',
                                              controller: _emailCtrl,
                                              hint: 'iletisim@firma.com',
                                            ),
                                          ),
                                          const SizedBox(width: 16),
                                          Expanded(
                                            child: _buildTextField(
                                              label: 'IBAN',
                                              controller: _ibanCtrl,
                                              hint: 'TR00 ...',
                                            ),
                                          ),
                                        ],
                                      ),
                                      const SizedBox(height: 12),

                                      // Vergi No & TC Kimlik No
                                      Row(
                                        children: [
                                          Expanded(
                                            child: _buildTextField(
                                              label: 'Vergi No / VKN',
                                              controller: _vergiNoCtrl,
                                              hint: 'Vergi Numarası',
                                              labelColor: const Color(0xFF60A5FA),
                                            ),
                                          ),
                                          const SizedBox(width: 16),
                                          Expanded(
                                            child: _buildTextField(
                                              label: 'T.C. Kimlik No',
                                              controller: _tcNoCtrl,
                                              hint: '11 Haneli TCKN',
                                              labelColor: const Color(0xFF60A5FA),
                                            ),
                                          ),
                                        ],
                                      ),
                                      const SizedBox(height: 12),

                                      // Vergi Dairesi
                                      _buildTextField(
                                        label: 'Vergi Dairesi',
                                        controller: _vergiDairesiCtrl,
                                        hint: 'Daire Adı',
                                      ),
                                      const SizedBox(height: 12),

                                      // Ülke & İl & İlçe
                                      Row(
                                        children: [
                                          Expanded(
                                            child: _buildTextField(
                                              label: 'Ülke',
                                              controller: _ulkeCtrl,
                                              hint: 'Türkiye',
                                            ),
                                          ),
                                          const SizedBox(width: 12),
                                          Expanded(
                                            child: _buildTextField(
                                              label: 'İl / Şehir',
                                              controller: _ilCtrl,
                                              hint: 'İstanbul',
                                            ),
                                          ),
                                          const SizedBox(width: 12),
                                          Expanded(
                                            child: _buildTextField(
                                              label: 'İlçe',
                                              controller: _ilceCtrl,
                                              hint: 'Kadıköy',
                                            ),
                                          ),
                                        ],
                                      ),
                                      const SizedBox(height: 12),

                                      // Cari Hesap Kodu
                                      _buildTextField(
                                        label: 'Cari Hesap Kodu',
                                        controller: _cariKodCtrl,
                                        hint: 'C-0001',
                                        labelColor: const Color(0xFF60A5FA),
                                      ),
                                      const SizedBox(height: 12),

                                      // Ana Adres & Sevk Adresi
                                      Row(
                                        children: [
                                          Expanded(
                                            child: _buildTextField(
                                              label: 'Ana Adres',
                                              controller: _adresCtrl,
                                              hint: 'Fatura Adresi',
                                              maxLines: 3,
                                              height: 70,
                                            ),
                                          ),
                                          const SizedBox(width: 16),
                                          Expanded(
                                            child: _buildTextField(
                                              label: 'Sevk Adresi',
                                              controller: _sevkAdresiCtrl,
                                              hint: 'Sevkiyat / Depo Adresi',
                                              maxLines: 3,
                                              height: 70,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ],
                                  ),
                                ),

                                // TAB 2: RİSK & LİMİT
                                SingleChildScrollView(
                                  padding: const EdgeInsets.all(24),
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.stretch,
                                    children: [
                                      Container(
                                        padding: const EdgeInsets.all(20),
                                        decoration: BoxDecoration(
                                          color: const Color(0x1560A5FA),
                                          border: Border.all(color: const Color(0x3360A5FA)),
                                          borderRadius: BorderRadius.circular(12),
                                        ),
                                        child: Column(
                                          crossAxisAlignment: CrossAxisAlignment.start,
                                          children: [
                                            const Text(
                                              'FİNANSAL RİSK PARAMETRELERİ',
                                              style: TextStyle(
                                                color: Color(0xFF60A5FA),
                                                fontWeight: FontWeight.bold,
                                                fontSize: 12,
                                                letterSpacing: 1.1,
                                              ),
                                            ),
                                            const SizedBox(height: 14),
                                            _buildCheckbox(
                                              title: 'Risk Takibi Yapılsın (Limiti Aşınca Uyar)',
                                              value: _riskTakibi,
                                              onChanged: (v) => setState(() => _riskTakibi = v ?? false),
                                            ),
                                            _buildCheckbox(
                                              title: 'Vadesi Geçmiş Borçlarda İşlem Engelle',
                                              value: _vadeEngeli,
                                              onChanged: (v) => setState(() => _vadeEngeli = v ?? false),
                                            ),
                                            _buildCheckbox(
                                              title: 'Fatura Keserken Risk Kontrolü Yap',
                                              value: _faturaRiskKontrolu,
                                              onChanged: (v) => setState(() => _faturaRiskKontrolu = v ?? false),
                                            ),
                                            const Divider(color: Colors.white24, height: 30),
                                            const Text(
                                              'COĞRAFİ KOORDİNATLAR (Harita İçin)',
                                              style: TextStyle(
                                                color: Color(0xFF60A5FA),
                                                fontWeight: FontWeight.bold,
                                                fontSize: 12,
                                                letterSpacing: 1.1,
                                              ),
                                            ),
                                            const SizedBox(height: 14),
                                            Row(
                                              children: [
                                                Expanded(
                                                  child: _buildTextField(
                                                    label: 'Enlem (Latitude)',
                                                    controller: _latCtrl,
                                                    hint: '0.0000',
                                                  ),
                                                ),
                                                const SizedBox(width: 16),
                                                Expanded(
                                                  child: _buildTextField(
                                                    label: 'Boylam (Longitude)',
                                                    controller: _lngCtrl,
                                                    hint: '0.0000',
                                                  ),
                                                ),
                                              ],
                                            ),
                                          ],
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),

            // FOOTER (Masaüstü ile birebir: Sol VAZGEÇ, Sağ Açılış Bakiyesi + KAYDET Yeşil)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 25, vertical: 14),
              decoration: BoxDecoration(
                color: const Color(0xFF1C2128),
                border: Border(
                  top: BorderSide(color: Colors.white.withValues(alpha: 0.1)),
                ),
              ),
              child: Row(
                children: [
                  OutlinedButton.icon(
                    onPressed: _isSaving ? null : () => Navigator.of(context).pop(),
                    icon: const Icon(CupertinoIcons.arrow_left, size: 16, color: Colors.white70),
                    label: const Text(
                      'VAZGEÇ',
                      style: TextStyle(color: Colors.white70, fontWeight: FontWeight.bold, fontSize: 12),
                    ),
                    style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
                      side: const BorderSide(color: Colors.white24),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                    ),
                  ),
                  const Spacer(),

                  // Açılış Bakiyesi Kutusu
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.08),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: Colors.white12),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            const Text('Açılış Bakiyesi', style: TextStyle(fontSize: 10, color: Colors.grey)),
                            SizedBox(
                              width: 100,
                              height: 24,
                              child: TextField(
                                controller: _acilisBakiyeCtrl,
                                textAlign: TextAlign.right,
                                style: const TextStyle(fontSize: 14, fontWeight: FontWeight.bold, color: Color(0xFF10B981)),
                                decoration: const InputDecoration(
                                  isDense: true,
                                  contentPadding: EdgeInsets.zero,
                                  border: InputBorder.none,
                                  enabledBorder: InputBorder.none,
                                  focusedBorder: InputBorder.none,
                                  filled: false,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(width: 4),
                        const Text('₺', style: TextStyle(color: Color(0xFF10B981), fontWeight: FontWeight.bold)),
                      ],
                    ),
                  ),
                  const SizedBox(width: 16),

                  // KAYDET Butonu (Yeşil #10B981)
                  ElevatedButton.icon(
                    onPressed: _isSaving ? null : _handleSave,
                    icon: _isSaving
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2),
                          )
                        : const Icon(CupertinoIcons.floppy_disk, size: 18, color: Colors.white),
                    label: Text(
                      _isSaving ? 'KAYDEDİLİYOR...' : 'KAYDET',
                      style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 13, color: Colors.white),
                    ),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFF10B981),
                      padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 16),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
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

  Widget _buildTextField({
    required String label,
    required TextEditingController controller,
    required String hint,
    Color labelColor = Colors.white70,
    int maxLines = 1,
    double height = 38,
    TextInputType keyboardType = TextInputType.text,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: TextStyle(color: labelColor, fontSize: 11, fontWeight: FontWeight.w600)),
        const SizedBox(height: 4),
        TextField(
          controller: controller,
          maxLines: maxLines,
          keyboardType: keyboardType,
          style: const TextStyle(color: Colors.white, fontSize: 12),
          decoration: InputDecoration(
            isDense: true,
            hintText: hint,
            hintStyle: const TextStyle(color: Colors.white24, fontSize: 12),
            filled: true,
            fillColor: const Color(0xFF0D1117),
            contentPadding: EdgeInsets.symmetric(
              horizontal: 10,
              vertical: maxLines > 1 ? 10 : 9,
            ),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(6),
              borderSide: const BorderSide(color: Colors.white24, width: 1),
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(6),
              borderSide: const BorderSide(color: Colors.white24, width: 1),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(6),
              borderSide: const BorderSide(color: Color(0xFF007AFF), width: 1.2),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildCheckbox({
    required String title,
    required bool value,
    required ValueChanged<bool?> onChanged,
  }) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          SizedBox(
            width: 24,
            height: 24,
            child: Checkbox(
              value: value,
              onChanged: onChanged,
              activeColor: const Color(0xFF60A5FA),
              checkColor: Colors.black,
            ),
          ),
          const SizedBox(width: 8),
          Text(title, style: const TextStyle(color: Colors.white, fontSize: 12)),
        ],
      ),
    );
  }
}

