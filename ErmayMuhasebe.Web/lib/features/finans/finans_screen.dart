import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../core/models/app_models.dart';
import '../../core/services/supabase_service.dart';
import '../../core/services/tcmb_currency_service.dart';
import '../../core/theme/apple_theme.dart';
import 'hesap_detay_dialog.dart';

class FinansScreen extends StatefulWidget {
  const FinansScreen({super.key});

  @override
  State<FinansScreen> createState() => _FinansScreenState();
}

class _FinansScreenState extends State<FinansScreen>
    with SingleTickerProviderStateMixin {
  final currencyFormat = NumberFormat.currency(
    locale: 'tr_TR',
    symbol: '₺',
    decimalDigits: 2,
  );
  final dateFormat = DateFormat('dd.MM.yyyy');

  late TabController _tabController;
  List<KasaBankaHesap> _hesaplar = [];
  List<CekSenet> _cekler = [];
  List<KrediKartiIslem> _posIslemler = [];
  List<EftIslem> _eftIslemler = [];
  List<CariKart> _cariler = [];
  List<DovizKur> _kurlar = [];
  bool _isLoading = true;

  // Çek filtre
  String _cekDurumFilter = 'Tümü';

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 5, vsync: this);
    _tabController.addListener(() {
      if (_tabController.indexIsChanging) setState(() {});
    });
    _loadAllData();
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  Future<void> _loadAllData() async {
    setState(() => _isLoading = true);
    final service = SupabaseService();
    try {
      final h = await service.fetchKasaBanka();
      final c = await service.fetchCekler();
      final pos = await service.fetchKrediKartiIslemleri();
      final eft = await service.fetchEftIslemleri();
      final cariler = await service.fetchCariler();
      final kurlar = await TcmbCurrencyService().fetchLiveRates();

      if (mounted) {
        setState(() {
          _hesaplar = h;
          _cekler = c;
          _posIslemler = pos;
          _eftIslemler = eft;
          _cariler = cariler;
          _kurlar = kurlar;
          _isLoading = false;
        });
      }
    } catch (e) {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  // ====================== DÖVİZ ÇEVİRİCİ DIALOG ======================
  void _showCurrencyConverterDialog() {
    double miktar = 1000;
    String from = 'USD';
    String to = 'TRY';
    final miktarCtrl = TextEditingController(text: '1000');

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setDlgState) {
          final tcmb = TcmbCurrencyService();
          final converted = tcmb.convert(
            amount: miktar,
            fromCurrency: from,
            toCurrency: to,
          );

          return AlertDialog(
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(20),
            ),
            title: const Row(
              children: [
                Icon(
                  CupertinoIcons.money_dollar_circle_fill,
                  color: AppleTheme.appleGreen,
                  size: 24,
                ),
                SizedBox(width: 8),
                Text(
                  'TCMB Canlı Döviz Çevirici',
                  style: TextStyle(fontWeight: FontWeight.w700, fontSize: 17),
                ),
              ],
            ),
            content: SizedBox(
              width: 420,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextField(
                    controller: miktarCtrl,
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    decoration: const InputDecoration(
                      labelText: 'Dönüştürülecek Tutar',
                      prefixIcon: Icon(CupertinoIcons.money_dollar, size: 16),
                    ),
                    onChanged: (val) {
                      setDlgState(() {
                        miktar = double.tryParse(val.replaceAll(',', '.')) ?? 0;
                      });
                    },
                  ),
                  const SizedBox(height: 16),
                  Row(
                    children: [
                      Expanded(
                        child: DropdownButtonFormField<String>(
                          value: from,
                          decoration: const InputDecoration(
                            labelText: 'Kaynak Döviz',
                          ),
                          items: const [
                            DropdownMenuItem(
                              value: 'TRY',
                              child: Text('TRY (Türk Lirası)'),
                            ),
                            DropdownMenuItem(
                              value: 'USD',
                              child: Text('USD (Amerikan Doları)'),
                            ),
                            DropdownMenuItem(
                              value: 'EUR',
                              child: Text('EUR (Euro)'),
                            ),
                            DropdownMenuItem(
                              value: 'GBP',
                              child: Text('GBP (İngiliz Sterlini)'),
                            ),
                            DropdownMenuItem(
                              value: 'CHF',
                              child: Text('CHF (İsviçre Frangı)'),
                            ),
                          ],
                          onChanged: (val) {
                            if (val != null) setDlgState(() => from = val);
                          },
                        ),
                      ),
                      const Padding(
                        padding: EdgeInsets.symmetric(horizontal: 10),
                        child: Icon(
                          CupertinoIcons.arrow_right,
                          color: Colors.grey,
                          size: 16,
                        ),
                      ),
                      Expanded(
                        child: DropdownButtonFormField<String>(
                          value: to,
                          decoration: const InputDecoration(
                            labelText: 'Hedef Döviz',
                          ),
                          items: const [
                            DropdownMenuItem(
                              value: 'TRY',
                              child: Text('TRY (Türk Lirası)'),
                            ),
                            DropdownMenuItem(
                              value: 'USD',
                              child: Text('USD (Amerikan Doları)'),
                            ),
                            DropdownMenuItem(
                              value: 'EUR',
                              child: Text('EUR (Euro)'),
                            ),
                            DropdownMenuItem(
                              value: 'GBP',
                              child: Text('GBP (İngiliz Sterlini)'),
                            ),
                            DropdownMenuItem(
                              value: 'CHF',
                              child: Text('CHF (İsviçre Frangı)'),
                            ),
                          ],
                          onChanged: (val) {
                            if (val != null) setDlgState(() => to = val);
                          },
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 20),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: AppleTheme.appleGreen.withOpacity(0.12),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: AppleTheme.appleGreen.withOpacity(0.3),
                      ),
                    ),
                    child: Column(
                      children: [
                        const Text(
                          'Hesaplanan Değer',
                          style: TextStyle(fontSize: 11, color: Colors.grey),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          '${converted.toStringAsFixed(2)} $to',
                          style: const TextStyle(
                            fontSize: 22,
                            fontWeight: FontWeight.w800,
                            color: AppleTheme.appleGreen,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(ctx).pop(),
                child: const Text('Kapat'),
              ),
            ],
          );
        },
      ),
    );
  }

  // ====================== KASA & BANKA İŞLEMLERİ ======================
  void _showAddAccountDialog() {
    String tur = 'Kasa';
    final adCtrl = TextEditingController();
    final noCtrl = TextEditingController();
    final bakiyeCtrl = TextEditingController(text: '0.00');

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setDlgState) => AlertDialog(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
          ),
          title: const Text(
            'Yeni Finans Hesabı Tanımla',
            style: TextStyle(fontWeight: FontWeight.w700, fontSize: 18),
          ),
          content: SizedBox(
            width: 440,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                CupertinoSegmentedControl<String>(
                  children: const {
                    'Kasa': Padding(
                      padding: EdgeInsets.symmetric(vertical: 8),
                      child: Text('Nakit Kasa'),
                    ),
                    'Banka': Padding(
                      padding: EdgeInsets.symmetric(vertical: 8),
                      child: Text('Banka Hesabı'),
                    ),
                  },
                  groupValue: tur,
                  selectedColor: tur == 'Kasa'
                      ? AppleTheme.appleGreen
                      : AppleTheme.appleBlue,
                  onValueChanged: (val) => setDlgState(() => tur = val),
                ),
                const SizedBox(height: 16),
                TextField(
                  controller: adCtrl,
                  decoration: InputDecoration(
                    labelText: tur == 'Kasa'
                        ? 'Kasa Adı (örn: Merkez Kasa) *'
                        : 'Banka & Hesap Adı *',
                    prefixIcon: Icon(
                      tur == 'Kasa'
                          ? CupertinoIcons.money_dollar_circle
                          : CupertinoIcons.building_2_fill,
                      size: 16,
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: noCtrl,
                  decoration: InputDecoration(
                    labelText: tur == 'Kasa'
                        ? 'Kasa Kodu'
                        : 'IBAN / Hesap Numarası',
                    prefixIcon: const Icon(CupertinoIcons.number, size: 16),
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: bakiyeCtrl,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  decoration: const InputDecoration(
                    labelText: 'Açılış Bakiyesi (₺)',
                    prefixIcon: Icon(CupertinoIcons.creditcard, size: 16),
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: const Text('İptal'),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: AppleTheme.appleBlue,
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
              onPressed: () async {
                if (adCtrl.text.trim().isEmpty) return;
                final newHesap = KasaBankaHesap(
                  id: '0',
                  hesapAdi: adCtrl.text.trim(),
                  hesapTuru: tur,
                  hesapNo: noCtrl.text.trim(),
                  bakiye:
                      double.tryParse(bakiyeCtrl.text.replaceAll(',', '.')) ??
                      0.0,
                );
                Navigator.of(ctx).pop();
                final ok = await SupabaseService().saveKasaBankaHesap(newHesap);
                if (ok) {
                  _loadAllData();
                }
              },
              child: const Text('Kaydet'),
            ),
          ],
        ),
      ),
    );
  }

  void _showAddTransactionDialog() {
    if (_hesaplar.isEmpty) return;

    KasaBankaHesap selectedHesap = _hesaplar.first;
    bool isGiris = true;
    final tutarCtrl = TextEditingController();
    final cariUnvanCtrl = TextEditingController();
    final evrakCtrl = TextEditingController(
      text:
          'FN-${DateTime.now().millisecondsSinceEpoch.toString().substring(7)}',
    );
    final aciklamaCtrl = TextEditingController();

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setDlgState) => AlertDialog(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
          ),
          title: Text(
            isGiris
                ? 'Para Girişi (Gelir / Tahsilat)'
                : 'Para Çıkışı (Gider / Ödeme)',
            style: TextStyle(
              fontWeight: FontWeight.w700,
              fontSize: 18,
              color: isGiris ? AppleTheme.appleGreen : AppleTheme.appleOrange,
            ),
          ),
          content: SizedBox(
            width: 440,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                CupertinoSegmentedControl<bool>(
                  children: const {
                    true: Padding(
                      padding: EdgeInsets.symmetric(vertical: 8),
                      child: Text('Para Girişi (+)'),
                    ),
                    false: Padding(
                      padding: EdgeInsets.symmetric(vertical: 8),
                      child: Text('Para Çıkışı (-)'),
                    ),
                  },
                  groupValue: isGiris,
                  selectedColor: isGiris
                      ? AppleTheme.appleGreen
                      : AppleTheme.appleOrange,
                  onValueChanged: (val) => setDlgState(() => isGiris = val),
                ),
                const SizedBox(height: 16),
                DropdownButtonFormField<KasaBankaHesap>(
                  value: selectedHesap,
                  decoration: const InputDecoration(
                    labelText: 'İşlem Görecek Hesap *',
                  ),
                  items: _hesaplar
                      .map(
                        (h) => DropdownMenuItem(
                          value: h,
                          child: Text(
                            '${h.hesapAdi} (${h.hesapTuru}) - ${currencyFormat.format(h.bakiye)}',
                          ),
                        ),
                      )
                      .toList(),
                  onChanged: (val) {
                    if (val != null) setDlgState(() => selectedHesap = val);
                  },
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: tutarCtrl,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  decoration: InputDecoration(
                    labelText: 'İşlem Tutarı (₺) *',
                    prefixIcon: const Icon(
                      CupertinoIcons.money_dollar,
                      size: 16,
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: cariUnvanCtrl,
                  decoration: const InputDecoration(
                    labelText: 'İlgili Cari / Kişi (İsteğe bağlı)',
                    prefixIcon: Icon(CupertinoIcons.person, size: 16),
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: evrakCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Evrak / Dekont No',
                    prefixIcon: const Icon(CupertinoIcons.number, size: 16),
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: aciklamaCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Açıklama',
                    prefixIcon: Icon(CupertinoIcons.text_quote, size: 16),
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: const Text('İptal'),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: isGiris
                    ? AppleTheme.appleGreen
                    : AppleTheme.appleOrange,
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
              onPressed: () async {
                final tutar =
                    double.tryParse(tutarCtrl.text.replaceAll(',', '.')) ?? 0.0;
                if (tutar <= 0) return;

                final hareket = KasaBankaHareket(
                  id: '0',
                  uuid: 'fnh_${DateTime.now().millisecondsSinceEpoch}',
                  hesapId: selectedHesap.id,
                  hesapTuru: selectedHesap.hesapTuru,
                  evrakNo: evrakCtrl.text.trim(),
                  islemTuru: isGiris ? 'Para Girişi' : 'Para Çıkışı',
                  cariUnvan: cariUnvanCtrl.text.trim(),
                  tutar: tutar,
                  giren: isGiris ? tutar : 0.0,
                  cikan: !isGiris ? tutar : 0.0,
                  aciklama: aciklamaCtrl.text.trim(),
                  tarih: DateTime.now(),
                );

                Navigator.of(ctx).pop();
                final ok = await SupabaseService().saveFinansHareket(hareket);
                if (ok) {
                  _loadAllData();
                }
              },
              child: const Text('Kaydet'),
            ),
          ],
        ),
      ),
    );
  }

  // ====================== ÇEK & SENET İŞLEMLERİ ======================
  void _showAddCekDialog() {
    String tur = 'MusteriCeki';
    final portfoyCtrl = TextEditingController(
      text:
          'CEK-${DateTime.now().millisecondsSinceEpoch.toString().substring(7)}',
    );
    final cekNoCtrl = TextEditingController();
    final kesideciCtrl = TextEditingController();
    final bankaCtrl = TextEditingController();
    final subeCtrl = TextEditingController();
    final hesapNoCtrl = TextEditingController();
    final tutarCtrl = TextEditingController();
    DateTime vade = DateTime.now().add(const Duration(days: 30));
    CariKart? selCari = _cariler.firstOrNull;

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setDlgState) => AlertDialog(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
          ),
          title: const Text(
            'Yeni Çek / Senet Girişi',
            style: TextStyle(fontWeight: FontWeight.w700, fontSize: 18),
          ),
          content: SizedBox(
            width: 480,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  CupertinoSegmentedControl<String>(
                    children: const {
                      'MusteriCeki': Padding(
                        padding: EdgeInsets.symmetric(vertical: 8),
                        child: Text('Müşteri Çeki (Alınan)'),
                      ),
                      'BorcCeki': Padding(
                        padding: EdgeInsets.symmetric(vertical: 8),
                        child: Text('Borç Çekimiz (Verilen)'),
                      ),
                      'Senet': Padding(
                        padding: EdgeInsets.symmetric(vertical: 8),
                        child: Text('Senet'),
                      ),
                    },
                    groupValue: tur,
                    selectedColor: AppleTheme.appleBlue,
                    onValueChanged: (val) => setDlgState(() => tur = val),
                  ),
                  const SizedBox(height: 16),
                  DropdownButtonFormField<CariKart>(
                    value: selCari,
                    decoration: const InputDecoration(
                      labelText: 'İlgili Cari / Müşteri *',
                    ),
                    items: _cariler
                        .map(
                          (c) => DropdownMenuItem(
                            value: c,
                            child: Text(
                              c.unvan,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        )
                        .toList(),
                    onChanged: (val) => setDlgState(() => selCari = val),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: portfoyCtrl,
                          decoration: const InputDecoration(
                            labelText: 'Portföy No',
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: TextField(
                          controller: cekNoCtrl,
                          decoration: const InputDecoration(
                            labelText: 'Çek / Senet No *',
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: tutarCtrl,
                          keyboardType: const TextInputType.numberWithOptions(
                            decimal: true,
                          ),
                          decoration: const InputDecoration(
                            labelText: 'Tutar (₺) *',
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: ListTile(
                          contentPadding: EdgeInsets.zero,
                          title: const Text(
                            'Vade Tarihi',
                            style: TextStyle(fontSize: 11, color: Colors.grey),
                          ),
                          subtitle: Text(
                            dateFormat.format(vade),
                            style: const TextStyle(fontWeight: FontWeight.w700),
                          ),
                          trailing: const Icon(
                            CupertinoIcons.calendar,
                            size: 18,
                          ),
                          onTap: () async {
                            final d = await showDatePicker(
                              context: context,
                              initialDate: vade,
                              firstDate: DateTime(2020),
                              lastDate: DateTime(2035),
                            );
                            if (d != null) setDlgState(() => vade = d);
                          },
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: kesideciCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Keşideci (Borçlu Şahıs / Firma)',
                    ),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: bankaCtrl,
                          decoration: const InputDecoration(
                            labelText: 'Banka Adı',
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: TextField(
                          controller: subeCtrl,
                          decoration: const InputDecoration(labelText: 'Şube'),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: const Text('İptal'),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: AppleTheme.appleBlue,
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
              onPressed: () async {
                final tutar =
                    double.tryParse(tutarCtrl.text.replaceAll(',', '.')) ?? 0;
                if (tutar <= 0 || cekNoCtrl.text.trim().isEmpty) return;

                final newCek = CekSenet(
                  id: '0',
                  uuid: 'cek_${DateTime.now().millisecondsSinceEpoch}',
                  portfoyNo: portfoyCtrl.text.trim(),
                  evrakTuru: tur,
                  cekNo: cekNoCtrl.text.trim(),
                  cariId: selCari?.id ?? '0',
                  cariUnvan: selCari?.unvan ?? kesideciCtrl.text.trim(),
                  kesideci: kesideciCtrl.text.trim().isEmpty
                      ? (selCari?.unvan ?? '')
                      : kesideciCtrl.text.trim(),
                  bankaAdi: bankaCtrl.text.trim(),
                  subeAdi: subeCtrl.text.trim(),
                  hesapNo: hesapNoCtrl.text.trim(),
                  tutar: tutar,
                  vadeTarihi: vade,
                  girisTarihi: DateTime.now(),
                  durum: 'Portfoyde',
                );

                Navigator.of(ctx).pop();
                final ok = await SupabaseService().saveCek(newCek);
                if (ok) _loadAllData();
              },
              child: const Text('Kaydet'),
            ),
          ],
        ),
      ),
    );
  }

  void _showCekTahsilDialog(CekSenet cek) {
    KasaBankaHesap? selHesap = _hesaplar.firstOrNull;

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setDlgState) => AlertDialog(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(18),
          ),
          title: Text('${cek.cekNo} Nolu Çeki Tahsil Et'),
          content: SizedBox(
            width: 400,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  '${currencyFormat.format(cek.tutar)} tutarındaki evrak tahsil edilecek ve seçilen hesaba para girişi sağlanacaktır.',
                  style: const TextStyle(fontSize: 13, color: Colors.grey),
                ),
                const SizedBox(height: 16),
                DropdownButtonFormField<KasaBankaHesap>(
                  value: selHesap,
                  decoration: const InputDecoration(
                    labelText: 'Tahsilatın Giriş Yapacağı Hesap *',
                  ),
                  items: _hesaplar
                      .map(
                        (h) => DropdownMenuItem(
                          value: h,
                          child: Text('${h.hesapAdi} (${h.hesapTuru})'),
                        ),
                      )
                      .toList(),
                  onChanged: (val) => setDlgState(() => selHesap = val),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: const Text('İptal'),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: AppleTheme.appleGreen,
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
              onPressed: () async {
                Navigator.of(ctx).pop();
                await SupabaseService().updateCekDurum(
                  cek.uuid,
                  'Tahsil Edildi',
                  tahsilHesapId: selHesap?.id,
                );
                // Also create a financial movement
                if (selHesap != null) {
                  final hareket = KasaBankaHareket(
                    id: '0',
                    uuid: 'fnh_${DateTime.now().millisecondsSinceEpoch}',
                    hesapId: selHesap!.id,
                    hesapTuru: selHesap!.hesapTuru,
                    evrakNo: cek.cekNo,
                    islemTuru: 'Çek Tahsilatı',
                    cariUnvan: cek.cariUnvan,
                    tutar: cek.tutar,
                    giren: cek.tutar,
                    cikan: 0,
                    aciklama: '${cek.portfoyNo} no çek tahsilatı',
                    tarih: DateTime.now(),
                  );
                  await SupabaseService().saveFinansHareket(hareket);
                }
                _loadAllData();
              },
              child: const Text('Tahsilatı Onayla'),
            ),
          ],
        ),
      ),
    );
  }

  void _showCekCiroDialog(CekSenet cek) async {
    final cariler = await SupabaseService().fetchCariler();
    final tedarikciler = cariler
        .where((c) =>
            c.grup.toLowerCase().contains('ted') ||
            c.grup.toLowerCase().contains('sat'))
        .toList();
    CariKart? selCari = tedarikciler.firstOrNull ?? cariler.firstOrNull;

    if (!mounted) return;

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setDlgState) => AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
          title: Text('${cek.cekNo} Nolu Çeki Cirola'),
          content: SizedBox(
            width: 420,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${currencyFormat.format(cek.tutar)} tutarındaki müşteri çeki seçilen tedarikçiye devredilecek (cirolanacak) ve tedarikçinin alacağına işlenecektir.',
                  style: const TextStyle(fontSize: 13, color: Colors.grey),
                ),
                const SizedBox(height: 16),
                DropdownButtonFormField<CariKart>(
                  value: selCari,
                  decoration: const InputDecoration(labelText: 'Çekin Cirolanacağı Tedarikçi / Cari *'),
                  items: cariler
                      .map((c) => DropdownMenuItem(value: c, child: Text('${c.unvan} (${c.grup})')))
                      .toList(),
                  onChanged: (val) => setDlgState(() => selCari = val),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.of(ctx).pop(), child: const Text('İptal')),
            ElevatedButton(
              style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFFF59E0B), foregroundColor: Colors.white),
              onPressed: () async {
                if (selCari == null) return;
                Navigator.of(ctx).pop();

                await SupabaseService().updateCekDurum(
                  cek.uuid,
                  'Ciro Edildi',
                  ciroCariId: selCari!.id,
                  ciroCariUnvan: selCari!.unvan,
                );

                // Tedarikçiye Cari Hareket Ekle (Ödeme hareketi)
                final ch = CariHareket(
                  id: '0',
                  uuid: 'ch_ciro_${DateTime.now().millisecondsSinceEpoch}',
                  cariId: selCari!.id,
                  cariUuid: selCari!.uuid,
                  cariUnvan: selCari!.unvan,
                  tarih: DateTime.now(),
                  islemTuru: 'Çek Cirosu (Ödeme)',
                  evrakNo: cek.cekNo,
                  borc: 0,
                  alacak: cek.tutar,
                  bakiye: selCari!.bakiye - cek.tutar,
                  aciklama: '${cek.portfoyNo} no ${cek.kesideci} çeki cirolandı.',
                );
                await SupabaseService().saveCariHareket(ch);

                _loadAllData();
                if (mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(content: Text('${cek.cekNo} çeki ${selCari!.unvan} carisine başarıyla cirolandı.')),
                  );
                }
              },
              child: const Text('Ciro Et'),
            ),
          ],
        ),
      ),
    );
  }

  // ====================== VIRMAN TRANSFER DIALOG ======================
  void _showVirmanDialog() {
    if (_hesaplar.length < 2) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Virman yapabilmek için en az 2 hesap gereklidir.'),
        ),
      );
      return;
    }

    KasaBankaHesap fromHesap = _hesaplar[0];
    KasaBankaHesap toHesap = _hesaplar[1];
    final tutarCtrl = TextEditingController();
    final aciklamaCtrl = TextEditingController(text: 'Hesaplar arası virman');

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setDlgState) => AlertDialog(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
          ),
          title: const Row(
            children: [
              Icon(
                CupertinoIcons.arrow_right_arrow_left_circle_fill,
                color: AppleTheme.appleIndigo,
                size: 24,
              ),
              SizedBox(width: 8),
              Text(
                'Hesaplar Arası Virman Transferi',
                style: TextStyle(fontWeight: FontWeight.w700, fontSize: 17),
              ),
            ],
          ),
          content: SizedBox(
            width: 440,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                DropdownButtonFormField<KasaBankaHesap>(
                  value: fromHesap,
                  decoration: const InputDecoration(
                    labelText: 'Kaynak Hesap (Para Çıkacak) *',
                  ),
                  items: _hesaplar
                      .map(
                        (h) => DropdownMenuItem(
                          value: h,
                          child: Text(
                            '${h.hesapAdi} (${currencyFormat.format(h.bakiye)})',
                          ),
                        ),
                      )
                      .toList(),
                  onChanged: (val) {
                    if (val != null) setDlgState(() => fromHesap = val);
                  },
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<KasaBankaHesap>(
                  value: toHesap,
                  decoration: const InputDecoration(
                    labelText: 'Hedef Hesap (Para Girecek) *',
                  ),
                  items: _hesaplar
                      .map(
                        (h) => DropdownMenuItem(
                          value: h,
                          child: Text(
                            '${h.hesapAdi} (${currencyFormat.format(h.bakiye)})',
                          ),
                        ),
                      )
                      .toList(),
                  onChanged: (val) {
                    if (val != null) setDlgState(() => toHesap = val);
                  },
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: tutarCtrl,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  decoration: const InputDecoration(
                    labelText: 'Transfer Tutarı (₺) *',
                    prefixIcon: Icon(CupertinoIcons.money_dollar, size: 16),
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: aciklamaCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Açıklama / Dekont Notu',
                    prefixIcon: Icon(CupertinoIcons.text_quote, size: 16),
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: const Text('İptal'),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: AppleTheme.appleIndigo,
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
              onPressed: () async {
                if (fromHesap.id == toHesap.id) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text('Kaynak ve hedef hesap aynı olamaz.'),
                    ),
                  );
                  return;
                }
                final tutar =
                    double.tryParse(tutarCtrl.text.replaceAll(',', '.')) ?? 0;
                if (tutar <= 0) return;

                Navigator.of(ctx).pop();
                final virman = VirmanTransfer(
                  id: '0',
                  uuid: 'vir_${DateTime.now().microsecondsSinceEpoch}',
                  evrakNo:
                      'VRM-${DateTime.now().millisecondsSinceEpoch.toString().substring(7)}',
                  kaynakTuru: fromHesap.hesapTuru,
                  kaynakId: fromHesap.id,
                  kaynakAdi: fromHesap.hesapAdi,
                  hedefTuru: toHesap.hesapTuru,
                  hedefId: toHesap.id,
                  hedefAdi: toHesap.hesapAdi,
                  tutar: tutar,
                  tarih: DateTime.now(),
                  aciklama: aciklamaCtrl.text.trim(),
                );
                final ok = await SupabaseService().executeVirmanTransfer(virman);
                if (ok) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text(
                        '${currencyFormat.format(tutar)} tutarında virman başarıyla tamamlandı.',
                      ),
                    ),
                  );
                  _loadAllData();
                }
              },
              child: const Text('Transferi Gerçekleştir'),
            ),
          ],
        ),
      ),
    );
  }

  // ====================== KREDİ KARTI / POS DIALOG ======================
  void _showAddPosDialog() {
    KasaBankaHesap? selBanka =
        _hesaplar.where((h) => h.hesapTuru == 'Banka').firstOrNull ??
        _hesaplar.firstOrNull;
    final tutarCtrl = TextEditingController();
    final slipCtrl = TextEditingController(
      text:
          'SLP-${DateTime.now().millisecondsSinceEpoch.toString().substring(7)}',
    );
    final kartNoCtrl = TextEditingController(text: '**** **** **** ****');
    int taksit = 1;
    final komisyonCtrl = TextEditingController(text: '0.00');

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setDlgState) => AlertDialog(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
          ),
          title: const Text('Yeni POS / Kredi Kartı Slip Kaydı'),
          content: SizedBox(
            width: 440,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                DropdownButtonFormField<KasaBankaHesap>(
                  value: selBanka,
                  decoration: const InputDecoration(labelText: 'POS Bankası *'),
                  items: _hesaplar
                      .where((h) => h.hesapTuru == 'Banka')
                      .map(
                        (h) => DropdownMenuItem(
                          value: h,
                          child: Text('${h.hesapAdi} (${h.hesapNo})'),
                        ),
                      )
                      .toList(),
                  onChanged: (val) => setDlgState(() => selBanka = val),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: tutarCtrl,
                        keyboardType: const TextInputType.numberWithOptions(
                          decimal: true,
                        ),
                        decoration: const InputDecoration(
                          labelText: 'Brüt Tutar (₺) *',
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: DropdownButtonFormField<int>(
                        value: taksit,
                        decoration: const InputDecoration(labelText: 'Taksit'),
                        items: [1, 2, 3, 6, 9, 12]
                            .map(
                              (i) => DropdownMenuItem(
                                value: i,
                                child: Text(i == 1 ? 'Tek Çekim' : '$i Taksit'),
                              ),
                            )
                            .toList(),
                        onChanged: (val) =>
                            setDlgState(() => taksit = val ?? 1),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: slipCtrl,
                        decoration: const InputDecoration(
                          labelText: 'Slip / Provizyon No',
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: TextField(
                        controller: komisyonCtrl,
                        keyboardType: const TextInputType.numberWithOptions(
                          decimal: true,
                        ),
                        decoration: const InputDecoration(
                          labelText: 'Komisyon Tutarı (₺)',
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: kartNoCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Kart Bilgisi (Maskeli)',
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: const Text('İptal'),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: AppleTheme.applePurple,
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
              onPressed: () async {
                final tutar =
                    double.tryParse(tutarCtrl.text.replaceAll(',', '.')) ?? 0;
                final komisyon =
                    double.tryParse(komisyonCtrl.text.replaceAll(',', '.')) ??
                    0;
                if (tutar <= 0 || selBanka == null) return;

                final islem = KrediKartiIslem(
                  id: '0',
                  uuid: 'pos_${DateTime.now().millisecondsSinceEpoch}',
                  bankaId: selBanka!.id,
                  bankaAdi: selBanka!.hesapAdi,
                  kartSahibi: 'Müşteri',
                  kartNumarasi: kartNoCtrl.text.trim(),
                  tutar: tutar,
                  komisyonOrani: tutar > 0 ? (komisyon / tutar * 100) : 0,
                  komisyonTutari: komisyon,
                  netTutar: tutar - komisyon,
                  taksitSayisi: taksit,
                  provizyonKodu: slipCtrl.text.trim(),
                  tarih: DateTime.now(),
                );

                Navigator.of(ctx).pop();
                final ok = await SupabaseService().saveKrediKartiIslem(islem);
                if (ok) _loadAllData();
              },
              child: const Text('Slip Kaydet'),
            ),
          ],
        ),
      ),
    );
  }

  // ====================== EFT / HAVALE DIALOG ======================
  void _showAddEftDialog() {
    KasaBankaHesap? selBanka =
        _hesaplar.where((h) => h.hesapTuru == 'Banka').firstOrNull ??
        _hesaplar.firstOrNull;
    String yon = 'Gelen';
    final tutarCtrl = TextEditingController();
    final karsiTarafCtrl = TextEditingController();
    final ibanCtrl = TextEditingController();
    final dekontCtrl = TextEditingController(
      text:
          'EFT-${DateTime.now().millisecondsSinceEpoch.toString().substring(7)}',
    );
    final aciklamaCtrl = TextEditingController();

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setDlgState) => AlertDialog(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
          ),
          title: Text(
            yon == 'Gelen' ? 'Gelen Havale / EFT' : 'Giden Havale / EFT',
          ),
          content: SizedBox(
            width: 440,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                CupertinoSegmentedControl<String>(
                  children: const {
                    'Gelen': Padding(
                      padding: EdgeInsets.symmetric(vertical: 8),
                      child: Text('Gelen Havale (+)'),
                    ),
                    'Giden': Padding(
                      padding: EdgeInsets.symmetric(vertical: 8),
                      child: Text('Giden Havale (-)'),
                    ),
                  },
                  groupValue: yon,
                  selectedColor: yon == 'Gelen'
                      ? AppleTheme.appleGreen
                      : AppleTheme.appleOrange,
                  onValueChanged: (val) => setDlgState(() => yon = val),
                ),
                const SizedBox(height: 16),
                DropdownButtonFormField<KasaBankaHesap>(
                  value: selBanka,
                  decoration: const InputDecoration(
                    labelText: 'Banka Hesabı *',
                  ),
                  items: _hesaplar
                      .where((h) => h.hesapTuru == 'Banka')
                      .map(
                        (h) => DropdownMenuItem(
                          value: h,
                          child: Text('${h.hesapAdi} (${h.hesapNo})'),
                        ),
                      )
                      .toList(),
                  onChanged: (val) => setDlgState(() => selBanka = val),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: tutarCtrl,
                        keyboardType: const TextInputType.numberWithOptions(
                          decimal: true,
                        ),
                        decoration: const InputDecoration(
                          labelText: 'Tutar (₺) *',
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: TextField(
                        controller: dekontCtrl,
                        decoration: const InputDecoration(
                          labelText: 'Dekont / Fiş No',
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: karsiTarafCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Karşı Taraf (Gönderen / Alıcı)',
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: ibanCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Karşı IBAN Numarası',
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: aciklamaCtrl,
                  decoration: const InputDecoration(labelText: 'Açıklama'),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: const Text('İptal'),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: yon == 'Gelen'
                    ? AppleTheme.appleGreen
                    : AppleTheme.appleOrange,
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
              onPressed: () async {
                final tutar =
                    double.tryParse(tutarCtrl.text.replaceAll(',', '.')) ?? 0;
                if (tutar <= 0 || selBanka == null) return;

                final eft = EftIslem(
                  id: '0',
                  uuid: 'eft_${DateTime.now().millisecondsSinceEpoch}',
                  bankaId: selBanka!.id,
                  bankaAdi: selBanka!.hesapAdi,
                  islemYonu: yon,
                  karsiTaraf: karsiTarafCtrl.text.trim(),
                  iban: ibanCtrl.text.trim(),
                  tutar: tutar,
                  aciklama: aciklamaCtrl.text.trim(),
                  dekontNo: dekontCtrl.text.trim(),
                  tarih: DateTime.now(),
                );

                Navigator.of(ctx).pop();
                final ok = await SupabaseService().saveEftIslem(eft);
                if (ok) _loadAllData();
              },
              child: const Text('Kaydet'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSubNavTab(String title, IconData icon, int index) {
    final isSelected = _tabController.index == index;
    return InkWell(
      onTap: () => setState(() => _tabController.index = index),
      borderRadius: BorderRadius.circular(8),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        decoration: BoxDecoration(
          color: isSelected ? const Color(0xFF007AFF) : Colors.transparent,
          borderRadius: BorderRadius.circular(8),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 15, color: isSelected ? Colors.white : Colors.white60),
            const SizedBox(width: 6),
            Text(
              title,
              style: TextStyle(
                color: isSelected ? Colors.white : Colors.white70,
                fontSize: 12,
                fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      color: const Color(0xFF0D1117),
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // 1. MASAÜSTÜ SUB-NAVIGATION TAB ÇUBUĞU (FinansView.axaml ile Birebir)
          Container(
            padding: const EdgeInsets.all(4),
            decoration: BoxDecoration(
              color: const Color(0xFF161B22),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: const Color(0xFF30363D)),
            ),
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  _buildSubNavTab('Dashboard', CupertinoIcons.square_grid_2x2_fill, 0),
                  const SizedBox(width: 4),
                  _buildSubNavTab('Nakit', CupertinoIcons.money_dollar_circle_fill, 1),
                  const SizedBox(width: 4),
                  _buildSubNavTab('Çek', CupertinoIcons.doc_plaintext, 2),
                  const SizedBox(width: 4),
                  _buildSubNavTab('Kredi Kartı', CupertinoIcons.creditcard_fill, 3),
                  const SizedBox(width: 4),
                  _buildSubNavTab('Havale / EFT', CupertinoIcons.building_2_fill, 4),
                  const SizedBox(width: 20),

                // Döviz Çevirici & Yenile
                OutlinedButton.icon(
                  onPressed: _showCurrencyConverterDialog,
                  icon: const Icon(CupertinoIcons.arrow_2_circlepath_circle, size: 14, color: Color(0xFF10B981)),
                  label: const Text('Döviz Çevirici', style: TextStyle(color: Color(0xFF10B981), fontSize: 11, fontWeight: FontWeight.bold)),
                  style: OutlinedButton.styleFrom(
                    side: const BorderSide(color: Color(0xFF10B981)),
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                  ),
                ),
                const SizedBox(width: 8),
                IconButton(
                  onPressed: _loadAllData,
                  icon: const Icon(CupertinoIcons.arrow_2_circlepath, size: 15, color: Colors.white70),
                  tooltip: 'Yenile',
                  style: IconButton.styleFrom(
                    backgroundColor: Colors.white.withValues(alpha: 0.05),
                    minimumSize: const Size(32, 32),
                  ),
                ),
                const SizedBox(width: 4),
              ],
            ),
          ),
          ),
          const SizedBox(height: 12),

          // TCMB Live Rates Bar
          _buildTcmbRatesBanner(isDark),
          const SizedBox(height: 14),

          // 5-Tab Bar
          TabBar(
            controller: _tabController,
            labelColor: AppleTheme.appleBlue,
            unselectedLabelColor: Colors.grey,
            indicatorColor: AppleTheme.appleBlue,
            isScrollable: true,
            tabs: [
              Tab(
                text: 'Kasa & Bankalar (${_hesaplar.length})',
                icon: const Icon(CupertinoIcons.money_dollar_circle, size: 16),
              ),
              Tab(
                text: 'Çek & Senet (${_cekler.length})',
                icon: const Icon(CupertinoIcons.doc_checkmark, size: 16),
              ),
              Tab(
                text: 'Kredi Kartı / POS (${_posIslemler.length})',
                icon: const Icon(CupertinoIcons.creditcard, size: 16),
              ),
              Tab(
                text: 'EFT / Havale (${_eftIslemler.length})',
                icon: const Icon(CupertinoIcons.arrow_up_down, size: 16),
              ),
              const Tab(
                text: 'Virman Transfer',
                icon: Icon(CupertinoIcons.arrow_right_arrow_left, size: 16),
              ),
            ],
          ),
          const SizedBox(height: 14),

          // Tab Views
          Expanded(
            child: _isLoading
                ? const Center(
                    child: CircularProgressIndicator(
                      color: AppleTheme.appleBlue,
                    ),
                  )
                : TabBarView(
                    controller: _tabController,
                    children: [
                      _buildKasaBankaTab(isDark),
                      _buildCekSenetTab(isDark),
                      _buildPosTab(isDark),
                      _buildEftTab(isDark),
                      _buildVirmanTab(isDark),
                    ],
                  ),
          ),
        ],
      ),
    );
  }

  // ====================== TAB 1: KASA & BANKA ======================
  Widget _buildKasaBankaTab(bool isDark) {
    double totalBakiye = 0;
    for (final h in _hesaplar) {
      totalBakiye += h.bakiye;
    }

    return Column(
      children: [
        Row(
          children: [
            Expanded(
              child: Container(
                padding: const EdgeInsets.all(18),
                decoration: BoxDecoration(
                  color: isDark ? AppleTheme.darkCard : AppleTheme.lightCard,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(
                    color: AppleTheme.appleBlue.withOpacity(0.3),
                  ),
                ),
                child: Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: AppleTheme.appleBlue.withOpacity(0.12),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: const Icon(
                        CupertinoIcons.money_dollar_circle_fill,
                        size: 24,
                        color: AppleTheme.appleBlue,
                      ),
                    ),
                    const SizedBox(width: 14),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Toplam Nakit & Likidite',
                          style: TextStyle(fontSize: 11, color: Colors.grey),
                        ),
                        Text(
                          currencyFormat.format(totalBakiye),
                          style: const TextStyle(
                            fontSize: 20,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(width: 12),
            ElevatedButton.icon(
              onPressed: _showAddTransactionDialog,
              icon: const Icon(CupertinoIcons.money_dollar, size: 16),
              label: const Text('Para Giriş / Çıkış'),
              style: ElevatedButton.styleFrom(
                backgroundColor: AppleTheme.appleGreen,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 16,
                ),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
            ),
            const SizedBox(width: 10),
            ElevatedButton.icon(
              onPressed: _showAddAccountDialog,
              icon: const Icon(CupertinoIcons.plus, size: 16),
              label: const Text('Yeni Hesap Aç'),
              style: ElevatedButton.styleFrom(
                backgroundColor: AppleTheme.appleBlue,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 16,
                ),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 16),
        Expanded(
          child: Container(
            decoration: BoxDecoration(
              color: isDark ? AppleTheme.darkCard : AppleTheme.lightCard,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                color: isDark ? AppleTheme.darkBorder : AppleTheme.lightBorder,
              ),
            ),
            child: _hesaplar.isEmpty
                ? const Center(
                    child: Text(
                      'Kayıtlı kasa veya banka hesabı yok.',
                      style: TextStyle(color: Colors.grey),
                    ),
                  )
                : ListView.separated(
                    itemCount: _hesaplar.length,
                    separatorBuilder: (_, __) => const Divider(height: 1),
                    itemBuilder: (context, i) {
                      final h = _hesaplar[i];
                      final isKasa = h.hesapTuru.toLowerCase().contains('kasa');

                      return ListTile(
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 20,
                          vertical: 8,
                        ),
                        leading: CircleAvatar(
                          backgroundColor:
                              (isKasa
                                      ? AppleTheme.appleGreen
                                      : AppleTheme.appleBlue)
                                  .withOpacity(0.12),
                          child: Icon(
                            isKasa
                                ? CupertinoIcons.money_dollar_circle
                                : CupertinoIcons.building_2_fill,
                            size: 18,
                            color: isKasa
                                ? AppleTheme.appleGreen
                                : AppleTheme.appleBlue,
                          ),
                        ),
                        title: Row(
                          children: [
                            Text(
                              h.hesapAdi,
                              style: const TextStyle(
                                fontWeight: FontWeight.w700,
                                fontSize: 14,
                              ),
                            ),
                            const SizedBox(width: 8),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 6,
                                vertical: 2,
                              ),
                              decoration: BoxDecoration(
                                color:
                                    (isKasa
                                            ? AppleTheme.appleGreen
                                            : AppleTheme.appleBlue)
                                        .withOpacity(0.15),
                                borderRadius: BorderRadius.circular(4),
                              ),
                              child: Text(
                                h.hesapTuru.toUpperCase(),
                                style: TextStyle(
                                  fontSize: 10,
                                  fontWeight: FontWeight.w700,
                                  color: isKasa
                                      ? AppleTheme.appleGreen
                                      : AppleTheme.appleBlue,
                                ),
                              ),
                            ),
                          ],
                        ),
                        subtitle: Text(
                          h.hesapNo.isEmpty
                              ? 'Hesap No Belirtilmemiş'
                              : 'No/IBAN: ${h.hesapNo}',
                          style: const TextStyle(
                            fontSize: 12,
                            color: Colors.grey,
                          ),
                        ),
                        trailing: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              currencyFormat.format(h.bakiye),
                              style: TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.w700,
                                color: h.bakiye >= 0
                                    ? AppleTheme.appleGreen
                                    : AppleTheme.appleRed,
                              ),
                            ),
                            const SizedBox(width: 10),
                            IconButton(
                              icon: const Icon(CupertinoIcons.doc_text_search, size: 18, color: Color(0xFF60A5FA)),
                              tooltip: 'Hesap Ekstresi / Detay',
                              onPressed: () => HesapDetayDialog.show(context, hesap: h, onRefreshNeeded: _loadAllData),
                            ),
                          ],
                        ),
                        onTap: () => HesapDetayDialog.show(context, hesap: h, onRefreshNeeded: _loadAllData),
                      );
                    },
                  ),
          ),
        ),
      ],
    );
  }

  // ====================== TAB 2: ÇEK & SENET ======================
  Widget _buildCekSenetTab(bool isDark) {
    final filtered = _cekler.where((c) {
      if (_cekDurumFilter == 'Tümü') return true;
      return c.durum == _cekDurumFilter;
    }).toList();

    double portfoyToplam = 0;
    double tahsilToplam = 0;
    for (final c in _cekler) {
      if (c.durum == 'Portfoyde') portfoyToplam += c.tutar;
      if (c.durum == 'Tahsil Edildi') tahsilToplam += c.tutar;
    }

    return Column(
      children: [
        // Summary & Actions Bar
        Row(
          children: [
            Expanded(
              child: _buildMiniStat(
                'Portföydeki Çekler',
                currencyFormat.format(portfoyToplam),
                AppleTheme.appleBlue,
                isDark,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _buildMiniStat(
                'Tahsil Edilenler',
                currencyFormat.format(tahsilToplam),
                AppleTheme.appleGreen,
                isDark,
              ),
            ),
            const SizedBox(width: 12),
            ElevatedButton.icon(
              onPressed: _showAddCekDialog,
              icon: const Icon(CupertinoIcons.plus, size: 16),
              label: const Text('Yeni Çek / Senet Ekle'),
              style: ElevatedButton.styleFrom(
                backgroundColor: AppleTheme.appleBlue,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 16,
                ),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),

        // Status Filter Chips
        Row(
          children: [
            _buildStatusChip('Tümü', isDark),
            const SizedBox(width: 8),
            _buildStatusChip('Portfoyde', isDark),
            const SizedBox(width: 8),
            _buildStatusChip('Tahsil Edildi', isDark),
            const SizedBox(width: 8),
            _buildStatusChip('Ciro Edildi', isDark),
            const SizedBox(width: 8),
            _buildStatusChip('Iade', isDark),
            const SizedBox(width: 8),
            _buildStatusChip('Karsiliksiz', isDark),
          ],
        ),
        const SizedBox(height: 12),

        // List
        Expanded(
          child: Container(
            decoration: BoxDecoration(
              color: isDark ? AppleTheme.darkCard : AppleTheme.lightCard,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                color: isDark ? AppleTheme.darkBorder : AppleTheme.lightBorder,
              ),
            ),
            child: filtered.isEmpty
                ? const Center(
                    child: Text(
                      'Bu filtreye uygun çek / senet kaydı bulunamadı.',
                      style: TextStyle(color: Colors.grey),
                    ),
                  )
                : ListView.separated(
                    itemCount: filtered.length,
                    separatorBuilder: (_, __) => const Divider(height: 1),
                    itemBuilder: (context, i) {
                      final c = filtered[i];
                      final isPortfoy = c.durum == 'Portfoyde';

                      return ListTile(
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 20,
                          vertical: 6,
                        ),
                        leading: CircleAvatar(
                          backgroundColor:
                              (isPortfoy
                                      ? AppleTheme.appleBlue
                                      : AppleTheme.appleGreen)
                                  .withOpacity(0.12),
                          child: Icon(
                            CupertinoIcons.doc_plaintext,
                            size: 18,
                            color: isPortfoy
                                ? AppleTheme.appleBlue
                                : AppleTheme.appleGreen,
                          ),
                        ),
                        title: Row(
                          children: [
                            Text(
                              '${c.cekNo}  •  ${c.cariUnvan}',
                              style: const TextStyle(
                                fontWeight: FontWeight.w700,
                                fontSize: 13,
                              ),
                            ),
                            const SizedBox(width: 8),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 6,
                                vertical: 2,
                              ),
                              decoration: BoxDecoration(
                                color:
                                    (isPortfoy
                                            ? AppleTheme.appleBlue
                                            : AppleTheme.appleGreen)
                                        .withOpacity(0.15),
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: Text(
                                c.durum,
                                style: TextStyle(
                                  fontSize: 10,
                                  fontWeight: FontWeight.w700,
                                  color: isPortfoy
                                      ? AppleTheme.appleBlue
                                      : AppleTheme.appleGreen,
                                ),
                              ),
                            ),
                          ],
                        ),
                        subtitle: Text(
                          'Banka: ${c.bankaAdi} ${c.subeAdi}  •  Vade: ${dateFormat.format(c.vadeTarihi)}',
                          style: const TextStyle(
                            fontSize: 11,
                            color: Colors.grey,
                          ),
                        ),
                        trailing: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              currencyFormat.format(c.tutar),
                              style: const TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            const SizedBox(width: 12),
                            if (isPortfoy)
                              ElevatedButton(
                                onPressed: () => _showCekTahsilDialog(c),
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: AppleTheme.appleGreen
                                      .withOpacity(0.15),
                                  foregroundColor: AppleTheme.appleGreen,
                                  elevation: 0,
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 10,
                                    vertical: 6,
                                  ),
                                  textStyle: const TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                child: const Text('Tahsil Et'),
                              ),
                            PopupMenuButton<String>(
                              onSelected: (act) async {
                                if (act == 'ciro') {
                                  _showCekCiroDialog(c);
                                } else if (act == 'iade') {
                                  await SupabaseService().updateCekDurum(
                                    c.uuid,
                                    'Iade',
                                  );
                                  _loadAllData();
                                } else if (act == 'karsiliksiz') {
                                  await SupabaseService().updateCekDurum(
                                    c.uuid,
                                    'Karsiliksiz',
                                  );
                                  _loadAllData();
                                } else if (act == 'sil') {
                                  await SupabaseService().deleteCek(c.uuid);
                                  _loadAllData();
                                }
                              },
                              itemBuilder: (ctx) => [
                                const PopupMenuItem(
                                  value: 'ciro',
                                  child: Text('Ciro Edildi Olarak İşaretle'),
                                ),
                                const PopupMenuItem(
                                  value: 'iade',
                                  child: Text('İade Edildi Olarak İşaretle'),
                                ),
                                const PopupMenuItem(
                                  value: 'karsiliksiz',
                                  child: Text('Karşılıksız Olarak İşaretle'),
                                ),
                                const PopupMenuItem(
                                  value: 'sil',
                                  child: Text(
                                    'Evrakı Sil',
                                    style: TextStyle(
                                      color: AppleTheme.appleRed,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      );
                    },
                  ),
          ),
        ),
      ],
    );
  }

  // ====================== TAB 3: KREDİ KARTI / POS ======================
  Widget _buildPosTab(bool isDark) {
    double totalPos = 0;
    double totalKomisyon = 0;
    for (final p in _posIslemler) {
      totalPos += p.tutar;
      totalKomisyon += p.komisyonTutari;
    }

    return Column(
      children: [
        Row(
          children: [
            Expanded(
              child: _buildMiniStat(
                'Toplam POS Hacmi',
                currencyFormat.format(totalPos),
                AppleTheme.applePurple,
                isDark,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _buildMiniStat(
                'Toplam Kesilen Komisyon',
                currencyFormat.format(totalKomisyon),
                AppleTheme.appleOrange,
                isDark,
              ),
            ),
            const SizedBox(width: 12),
            ElevatedButton.icon(
              onPressed: _showAddPosDialog,
              icon: const Icon(CupertinoIcons.plus, size: 16),
              label: const Text('Yeni POS Slip Kaydı'),
              style: ElevatedButton.styleFrom(
                backgroundColor: AppleTheme.applePurple,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 16,
                ),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 16),
        Expanded(
          child: Container(
            decoration: BoxDecoration(
              color: isDark ? AppleTheme.darkCard : AppleTheme.lightCard,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                color: isDark ? AppleTheme.darkBorder : AppleTheme.lightBorder,
              ),
            ),
            child: _posIslemler.isEmpty
                ? const Center(
                    child: Text(
                      'Kayıtlı POS slip işlemi bulunamadı.',
                      style: TextStyle(color: Colors.grey),
                    ),
                  )
                : ListView.separated(
                    itemCount: _posIslemler.length,
                    separatorBuilder: (_, __) => const Divider(height: 1),
                    itemBuilder: (context, i) {
                      final p = _posIslemler[i];
                      return ListTile(
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 20,
                          vertical: 8,
                        ),
                        leading: CircleAvatar(
                          backgroundColor: AppleTheme.applePurple.withOpacity(
                            0.12,
                          ),
                          child: const Icon(
                            CupertinoIcons.creditcard_fill,
                            size: 18,
                            color: AppleTheme.applePurple,
                          ),
                        ),
                        title: Text(
                          '${p.bankaAdi}  •  ${p.provizyonKodu.isEmpty ? "Slip" : p.provizyonKodu}',
                          style: const TextStyle(
                            fontWeight: FontWeight.w700,
                            fontSize: 13,
                          ),
                        ),
                        subtitle: Text(
                          'Taksit: ${p.taksitSayisi == 1 ? "Tek Çekim" : "${p.taksitSayisi} Taksit"}  •  Komisyon: ${currencyFormat.format(p.komisyonTutari)}  •  Tarih: ${dateFormat.format(p.tarih)}',
                          style: const TextStyle(
                            fontSize: 11,
                            color: Colors.grey,
                          ),
                        ),
                        trailing: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            Text(
                              currencyFormat.format(p.tutar),
                              style: const TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            Text(
                              'Net: ${currencyFormat.format(p.netTutar)}',
                              style: const TextStyle(
                                fontSize: 11,
                                color: AppleTheme.appleGreen,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ],
                        ),
                      );
                    },
                  ),
          ),
        ),
      ],
    );
  }

  // ====================== TAB 4: EFT / HAVALE ======================
  Widget _buildEftTab(bool isDark) {
    double totalGelen = 0;
    double totalGiden = 0;
    for (final e in _eftIslemler) {
      if (e.islemYonu == 'Gelen') totalGelen += e.tutar;
      if (e.islemYonu == 'Giden') totalGiden += e.tutar;
    }

    return Column(
      children: [
        Row(
          children: [
            Expanded(
              child: _buildMiniStat(
                'Toplam Gelen Havale',
                currencyFormat.format(totalGelen),
                AppleTheme.appleGreen,
                isDark,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _buildMiniStat(
                'Toplam Giden Havale',
                currencyFormat.format(totalGiden),
                AppleTheme.appleOrange,
                isDark,
              ),
            ),
            const SizedBox(width: 12),
            ElevatedButton.icon(
              onPressed: _showAddEftDialog,
              icon: const Icon(CupertinoIcons.plus, size: 16),
              label: const Text('Yeni Havale / EFT'),
              style: ElevatedButton.styleFrom(
                backgroundColor: AppleTheme.appleBlue,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 16,
                ),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 16),
        Expanded(
          child: Container(
            decoration: BoxDecoration(
              color: isDark ? AppleTheme.darkCard : AppleTheme.lightCard,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                color: isDark ? AppleTheme.darkBorder : AppleTheme.lightBorder,
              ),
            ),
            child: _eftIslemler.isEmpty
                ? const Center(
                    child: Text(
                      'Kayıtlı EFT / Havale işlemi bulunamadı.',
                      style: TextStyle(color: Colors.grey),
                    ),
                  )
                : ListView.separated(
                    itemCount: _eftIslemler.length,
                    separatorBuilder: (_, __) => const Divider(height: 1),
                    itemBuilder: (context, i) {
                      final e = _eftIslemler[i];
                      final isGelen = e.islemYonu == 'Gelen';

                      return ListTile(
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 20,
                          vertical: 8,
                        ),
                        leading: CircleAvatar(
                          backgroundColor:
                              (isGelen
                                      ? AppleTheme.appleGreen
                                      : AppleTheme.appleOrange)
                                  .withOpacity(0.12),
                          child: Icon(
                            isGelen
                                ? CupertinoIcons.arrow_down_left
                                : CupertinoIcons.arrow_up_right,
                            size: 18,
                            color: isGelen
                                ? AppleTheme.appleGreen
                                : AppleTheme.appleOrange,
                          ),
                        ),
                        title: Text(
                          '${e.bankaAdi}  •  ${e.karsiTaraf.isEmpty ? "Karşı Taraf Belirtilmedi" : e.karsiTaraf}',
                          style: const TextStyle(
                            fontWeight: FontWeight.w700,
                            fontSize: 13,
                          ),
                        ),
                        subtitle: Text(
                          'Dekont: ${e.dekontNo}  •  ${e.aciklama}  •  ${dateFormat.format(e.tarih)}',
                          style: const TextStyle(
                            fontSize: 11,
                            color: Colors.grey,
                          ),
                        ),
                        trailing: Text(
                          currencyFormat.format(e.tutar),
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w700,
                            color: isGelen
                                ? AppleTheme.appleGreen
                                : AppleTheme.appleOrange,
                          ),
                        ),
                      );
                    },
                  ),
          ),
        ),
      ],
    );
  }

  // ====================== TAB 5: VIRMAN ======================
  Widget _buildVirmanTab(bool isDark) {
    return Center(
      child: Container(
        width: 600,
        padding: const EdgeInsets.all(28),
        decoration: BoxDecoration(
          color: isDark ? AppleTheme.darkCard : AppleTheme.lightCard,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: isDark ? AppleTheme.darkBorder : AppleTheme.lightBorder,
          ),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Row(
              children: [
                Icon(
                  CupertinoIcons.arrow_right_arrow_left_circle_fill,
                  size: 28,
                  color: AppleTheme.appleIndigo,
                ),
                SizedBox(width: 12),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Hesaplar Arası Virman',
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    Text(
                      'Kasa ile banka veya iki banka hesabı arasında bakiye transferi yapın.',
                      style: TextStyle(fontSize: 12, color: Colors.grey),
                    ),
                  ],
                ),
              ],
            ),
            const Divider(height: 32),
            ElevatedButton.icon(
              onPressed: _showVirmanDialog,
              icon: const Icon(CupertinoIcons.paperplane_fill, size: 16),
              label: const Text('Virman Transfer Formunu Aç'),
              style: ElevatedButton.styleFrom(
                backgroundColor: AppleTheme.appleIndigo,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(vertical: 16),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
                textStyle: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ====================== HELPERS ======================
  Widget _buildTcmbRatesBanner(bool isDark) {
    if (_kurlar.isEmpty) {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        decoration: BoxDecoration(
          color: isDark ? AppleTheme.darkCard : AppleTheme.lightCard,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: isDark ? AppleTheme.darkBorder : AppleTheme.lightBorder,
          ),
        ),
        child: const Row(
          children: [
            Icon(
              CupertinoIcons.money_dollar,
              size: 14,
              color: AppleTheme.appleGreen,
            ),
            SizedBox(width: 8),
            Text(
              'TCMB Canlı Döviz Kurları Yükleniyor...',
              style: TextStyle(fontSize: 11, color: Colors.grey),
            ),
          ],
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      decoration: BoxDecoration(
        color: (isDark ? AppleTheme.darkCard : AppleTheme.lightCard),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: AppleTheme.appleGreen.withOpacity(0.3)),
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
            decoration: BoxDecoration(
              color: AppleTheme.appleGreen.withOpacity(0.15),
              borderRadius: BorderRadius.circular(6),
            ),
            child: const Text(
              'TCMB',
              style: TextStyle(
                fontSize: 10,
                fontWeight: FontWeight.w800,
                color: AppleTheme.appleGreen,
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: _kurlar.map((k) {
                  return Padding(
                    padding: const EdgeInsets.only(right: 18),
                    child: Row(
                      children: [
                        Text(
                          '${k.kod}: ',
                          style: const TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        Text(
                          '${k.alis.toStringAsFixed(2)}₺ / ${k.satis.toStringAsFixed(2)}₺',
                          style: TextStyle(
                            fontSize: 11,
                            color: isDark ? Colors.white70 : Colors.black87,
                          ),
                        ),
                      ],
                    ),
                  );
                }).toList(),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildMiniStat(String title, String value, Color color, bool isDark) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        color: isDark ? AppleTheme.darkCard : AppleTheme.lightCard,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: color.withOpacity(0.2)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: const TextStyle(fontSize: 10, color: Colors.grey)),
          const SizedBox(height: 2),
          Text(
            value,
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w800,
              color: color,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildStatusChip(String label, bool isDark) {
    final isSel = _cekDurumFilter == label;
    return InkWell(
      onTap: () => setState(() => _cekDurumFilter = label),
      borderRadius: BorderRadius.circular(8),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        decoration: BoxDecoration(
          color: isSel
              ? AppleTheme.appleBlue
              : (isDark ? AppleTheme.darkCard : AppleTheme.lightCard),
          borderRadius: BorderRadius.circular(8),
          border: Border.all(
            color: isSel
                ? AppleTheme.appleBlue
                : (isDark ? AppleTheme.darkBorder : AppleTheme.lightBorder),
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 11,
            fontWeight: isSel ? FontWeight.w700 : FontWeight.w500,
            color: isSel ? Colors.white : Colors.grey,
          ),
        ),
      ),
    );
  }
}
