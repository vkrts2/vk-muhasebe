import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/models/app_models.dart';
import '../../core/services/supabase_service.dart';
import '../../core/services/web_file_downloader.dart';
import '../araclar/borc_hatirlatici_view.dart';

class _VadeItem {
  final String type; // 'Fatura', 'Çek', 'Senet'
  final String id;
  final String evrakNo;
  final String cariId;
  final String cariUnvan;
  final String tur;
  final DateTime vadeTarihi;
  final double tutar;
  final bool isIncoming; // true: Alacak, false: Borç

  _VadeItem({
    required this.type,
    required this.id,
    required this.evrakNo,
    required this.cariId,
    required this.cariUnvan,
    required this.tur,
    required this.vadeTarihi,
    required this.tutar,
    required this.isIncoming,
  });
}

class VadeTakipScreen extends StatefulWidget {
  const VadeTakipScreen({super.key});

  @override
  State<VadeTakipScreen> createState() => _VadeTakipScreenState();
}

class _VadeTakipScreenState extends State<VadeTakipScreen> {
  final currencyFormat = NumberFormat.currency(locale: 'tr_TR', symbol: '₺', decimalDigits: 2);
  final dateFormat = DateFormat('dd.MM.yyyy');

  List<_VadeItem> _allVadeler = [];
  List<CariKart> _allCariler = [];
  bool _isLoading = true;
  String _activeFilter = 'Tümü'; // 'Tümü', 'Bugün', 'Bu Hafta', 'Bu Ay', 'Gecikmiş'
  final _searchController = TextEditingController();

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _loadData() async {
    setState(() => _isLoading = true);
    try {
      final service = SupabaseService();
      final faturalarFuture = service.fetchFaturalar();
      final ceklerFuture = service.fetchCekler();
      final carilerFuture = service.fetchCariler();

      final results = await Future.wait([faturalarFuture, ceklerFuture, carilerFuture]);
      final faturalar = results[0] as List<Fatura>;
      final cekler = results[1] as List<CekSenet>;
      _allCariler = results[2] as List<CariKart>;

      final items = <_VadeItem>[];

      // 1. Faturalar (Borç / Alacak Kalanı olanlar)
      for (final f in faturalar) {
        if (f.vadeTarihi != null && f.durum != 'İptal') {
          final isSatis = f.tur.toLowerCase().contains('sat');
          final tutar = f.kalan > 0 ? f.kalan : f.genelToplam;
          items.add(
            _VadeItem(
              type: 'Fatura',
              id: f.id,
              evrakNo: f.faturaNo.isNotEmpty ? f.faturaNo : 'FTR-${f.id}',
              cariId: f.cariId,
              cariUnvan: f.cariUnvan.isNotEmpty ? f.cariUnvan : 'Bilinmeyen Cari',
              tur: isSatis ? 'Alacak (Fatura)' : 'Borç (Fatura)',
              vadeTarihi: f.vadeTarihi!,
              tutar: tutar,
              isIncoming: isSatis,
            ),
          );
        }
      }

      // 2. Çekler & Senetler
      for (final c in cekler) {
        if (c.durum != 'Ödendi' && c.durum != 'Tahsil Edildi' && c.durum != 'İptal') {
          final isVerilen = c.yon.toLowerCase().contains('çıkış') || c.yon.toLowerCase().contains('verilen');
          final isSenet = c.evrakTuru.toLowerCase().contains('senet');
          final evrakNo = c.portfoyNo.isNotEmpty
              ? c.portfoyNo
              : (c.cekNo.isNotEmpty ? c.cekNo : 'EVR-${c.id}');

          items.add(
            _VadeItem(
              type: isSenet ? 'Senet' : 'Çek',
              id: c.id,
              evrakNo: evrakNo,
              cariId: c.cariId,
              cariUnvan: c.cariUnvan.isNotEmpty ? c.cariUnvan : (c.borclu.isNotEmpty ? c.borclu : 'Bilinmeyen'),
              tur: isVerilen
                  ? (isSenet ? 'Borç (Senet)' : 'Borç (Çek)')
                  : (isSenet ? 'Alacak (Senet)' : 'Alacak (Çek)'),
              vadeTarihi: c.vadeTarihi,
              tutar: c.tutar,
              isIncoming: !isVerilen,
            ),
          );
        }
      }

      // Sıralama: Vade tarihine göre artan
      items.sort((a, b) => a.vadeTarihi.compareTo(b.vadeTarihi));

      if (mounted) {
        setState(() {
          _allVadeler = items;
          _isLoading = false;
        });
      }
    } catch (e) {
      debugPrint('[VadeTakip] Load error: $e');
      if (mounted) setState(() => _isLoading = false);
    }
  }

  int _calculateDaysRemaining(DateTime vade) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final vDay = DateTime(vade.year, vade.month, vade.day);
    return vDay.difference(today).inDays;
  }

  List<_VadeItem> get _filteredList {
    final query = _searchController.text.trim().toLowerCase();
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);

    return _allVadeler.where((item) {
      if (query.isNotEmpty) {
        final matches = item.evrakNo.toLowerCase().contains(query) ||
            item.cariUnvan.toLowerCase().contains(query) ||
            item.tur.toLowerCase().contains(query);
        if (!matches) return false;
      }

      final itemDay = DateTime(item.vadeTarihi.year, item.vadeTarihi.month, item.vadeTarihi.day);

      switch (_activeFilter) {
        case 'Bugün':
          return itemDay.isAtSameMomentAs(today);
        case 'Bu Hafta':
          final diff = (today.weekday == 7 ? 0 : today.weekday) - 1;
          final startOfWeek = today.subtract(Duration(days: diff < 0 ? 0 : diff));
          final endOfWeek = startOfWeek.add(const Duration(days: 7));
          return !itemDay.isBefore(startOfWeek) && itemDay.isBefore(endOfWeek);
        case 'Bu Ay':
          return itemDay.year == today.year && itemDay.month == today.month;
        case 'Gecikmiş':
          return itemDay.isBefore(today);
        case 'Tümü':
        default:
          return true;
      }
    }).toList();
  }

  void _exportVadeToExcel() async {
    final list = _filteredList;
    if (list.isEmpty) return;

    final buf = StringBuffer();
    buf.writeln('Tür;Evrak No;Cari Ünvan;Vade Tarihi;Kalan Gün;Tutar;İşlem Yönü');
    for (final item in list) {
      final days = _calculateDaysRemaining(item.vadeTarihi);
      final yonText = item.isIncoming ? 'Tahsilat (Alacak)' : 'Ödeme (Borç)';
      buf.writeln(
        '"${item.tur}";"${item.evrakNo}";"${item.cariUnvan}";"${dateFormat.format(item.vadeTarihi)}";$days;${item.tutar};"$yonText"',
      );
    }
    await WebFileDownloader.downloadCsv('Vade_Takip_${DateTime.now().year}.csv', buf.toString());
  }

  Future<void> _printVadePdf() async {
    final list = _filteredList;
    if (list.isEmpty) return;

    final robotoRegular = await PdfGoogleFonts.robotoRegular();
    final robotoBold = await PdfGoogleFonts.robotoBold();

    final doc = pw.Document();

    doc.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4.landscape,
        margin: const pw.EdgeInsets.all(24),
        build: (context) {
          return [
            pw.Row(
              mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
              children: [
                pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.start,
                  children: [
                    pw.Text(
                      'ERMAY TİCARET - VADE TAKİP RAPORU',
                      style: pw.TextStyle(font: robotoBold, fontSize: 16, color: PdfColors.blue900),
                    ),
                    pw.Text(
                      'Filtre: $_activeFilter | Rapor Tarihi: ${dateFormat.format(DateTime.now())}',
                      style: pw.TextStyle(font: robotoRegular, fontSize: 10, color: PdfColors.grey700),
                    ),
                  ],
                ),
                pw.Text(
                  'Kayıt Sayısı: ${list.length}',
                  style: pw.TextStyle(font: robotoBold, fontSize: 11, color: PdfColors.blueGrey800),
                ),
              ],
            ),
            pw.SizedBox(height: 12),
            pw.TableHelper.fromTextArray(
              headers: ['Tür', 'Evrak No', 'Cari Hesap', 'Vade Tarihi', 'Kalan Gün', 'Tutar (₺)', 'Yön'],
              data: list.map((item) {
                final days = _calculateDaysRemaining(item.vadeTarihi);
                final daysStr = days < 0 ? '${days.abs()} gün gecikti' : (days == 0 ? 'Bugün' : '$days gün kaldı');
                return [
                  item.tur,
                  item.evrakNo,
                  item.cariUnvan,
                  dateFormat.format(item.vadeTarihi),
                  daysStr,
                  currencyFormat.format(item.tutar),
                  item.isIncoming ? 'Alacak' : 'Borç',
                ];
              }).toList(),
              headerStyle: pw.TextStyle(font: robotoBold, fontSize: 9, color: PdfColors.white),
              headerDecoration: const pw.BoxDecoration(color: PdfColors.blue900),
              cellStyle: pw.TextStyle(font: robotoRegular, fontSize: 8),
              cellAlignment: pw.Alignment.centerLeft,
              cellAlignments: {
                4: pw.Alignment.center,
                5: pw.Alignment.centerRight,
                6: pw.Alignment.center,
              },
            ),
          ];
        },
      ),
    );

    final bytes = await doc.save();
    await Printing.layoutPdf(
      onLayout: (format) async => bytes,
      name: 'Vade_Takip_Raporu.pdf',
    );
  }

  void _openBorcHatirlatici(CariKart? cari) {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => BorcHatirlaticiView(
          cariler: _allCariler,
          initialCari: cari,
        ),
      ),
    );
  }

  Future<void> _quickSendWhatsApp(_VadeItem item) async {
    final cari = _allCariler.where((c) => c.id == item.cariId || c.unvan == item.cariUnvan).firstOrNull;
    final phone = cari != null
        ? (cari.cepTelefon.isNotEmpty ? cari.cepTelefon : cari.telefon)
        : '';
    final digits = phone.replaceAll(RegExp(r'\D'), '');
    String fullPhone = digits;
    if (digits.length == 10 && digits.startsWith('5')) {
      fullPhone = '90$digits';
    } else if (digits.length == 11 && digits.startsWith('0')) {
      fullPhone = '9${digits.substring(1)}';
    }

    final tutarStr = currencyFormat.format(item.tutar);
    final text = 'Sayın ${item.cariUnvan} yetkilisi, firmanız nezdinde $tutarStr tutarında açık hesap bakiyeniz bulunmaktadır. Ödemenizi rica eder, iyi çalışmalar dileriz. - Ermay Ticaret';
    final encodedText = Uri.encodeComponent(text);

    final waUrl = fullPhone.isNotEmpty
        ? 'https://wa.me/$fullPhone?text=$encodedText'
        : 'https://web.whatsapp.com/send?text=$encodedText';

    try {
      await launchUrl(Uri.parse(waUrl), mode: LaunchMode.externalApplication);
    } catch (_) {
      await Clipboard.setData(ClipboardData(text: waUrl));
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('WhatsApp bağlantısı açılamadı, link panoya kopyalandı.')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    double beklenenTahsilat = 0;
    double gelecekOdemeler = 0;
    int gecikmisAdet = 0;

    for (final item in _allVadeler) {
      final days = _calculateDaysRemaining(item.vadeTarihi);
      if (days < 0) gecikmisAdet++;
      if (item.isIncoming) {
        beklenenTahsilat += item.tutar;
      } else {
        gelecekOdemeler += item.tutar;
      }
    }

    final filtered = _filteredList;

    return Container(
      color: const Color(0xFF0D1117),
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // 1. HEADER (Masaüstü VadeTakipView.axaml ile Birebir)
          Row(
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: const Color(0xFF2660A5FA),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Icon(CupertinoIcons.calendar_today, color: Color(0xFF60A5FA), size: 22),
              ),
              const SizedBox(width: 14),
              const Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Vade Takip ve Finansal Planlama',
                    style: TextStyle(color: Colors.white, fontSize: 17, fontWeight: FontWeight.bold),
                  ),
                  Text(
                    'Gelecek ödemeler, beklenen tahsilatlar, çek & senet vadelerinin merkezi takibi',
                    style: TextStyle(color: Colors.white60, fontSize: 11),
                  ),
                ],
              ),
              const Spacer(),
              // Otomatik Borç Hatırlatıcı Aç
              OutlinedButton.icon(
                onPressed: () => _openBorcHatirlatici(null),
                icon: const Icon(CupertinoIcons.chat_bubble_2_fill, size: 14, color: Color(0xFF25D366)),
                label: const Text(
                  'Borç Hatırlatıcı',
                  style: TextStyle(color: Color(0xFF25D366), fontSize: 12, fontWeight: FontWeight.bold),
                ),
                style: OutlinedButton.styleFrom(
                  side: const BorderSide(color: Color(0xFF25D366)),
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                ),
              ),
              const SizedBox(width: 10),
              ElevatedButton.icon(
                onPressed: _loadData,
                icon: const Icon(CupertinoIcons.arrow_2_circlepath, size: 14),
                label: const Text('Yenile', style: TextStyle(fontSize: 12)),
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF007AFF),
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),

          // 2. MASAÜSTÜ 3 KPI KARTI
          Row(
            children: [
              Expanded(
                child: _buildKpiCard(
                  title: 'BEKLENEN TAHSİLAT',
                  value: currencyFormat.format(beklenenTahsilat),
                  color: const Color(0xFF10B981),
                  bgColor: const Color(0x1A10B981),
                  borderColor: const Color(0x3310B981),
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: _buildKpiCard(
                  title: 'GELECEK ÖDEMELER',
                  value: currencyFormat.format(gelecekOdemeler),
                  color: const Color(0xFFFB7185),
                  bgColor: const Color(0x1AFB7185),
                  borderColor: const Color(0x33FB7185),
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: _buildKpiCard(
                  title: 'GECİKMİŞ VADELER',
                  value: '$gecikmisAdet Adet',
                  color: const Color(0xFFF59E0B),
                  bgColor: const Color(0x1AF59E0B),
                  borderColor: const Color(0x33F59E0B),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),

          // 3. ACTION BAR (Arama + Filtre Dropdown + Excel + PDF)
          Row(
            children: [
              Expanded(
                child: Container(
                  height: 38,
                  decoration: BoxDecoration(
                    color: const Color(0xFF161B22),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: const Color(0xFF30363D)),
                  ),
                  child: TextField(
                    controller: _searchController,
                    onChanged: (_) => setState(() {}),
                    style: const TextStyle(color: Colors.white, fontSize: 12),
                    decoration: const InputDecoration(
                      hintText: 'Cari, Evrak No veya Tür Ara...',
                      hintStyle: TextStyle(color: Colors.white38, fontSize: 12),
                      prefixIcon: Icon(CupertinoIcons.search, size: 16, color: Colors.white54),
                      border: InputBorder.none,
                      enabledBorder: InputBorder.none,
                      focusedBorder: InputBorder.none,
                      filled: false,
                      isDense: true,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 10),

              // Masaüstü Birebir Filtre Dropdown: Tümü, Bugün, Bu Hafta, Bu Ay, Gecikmiş
              Container(
                height: 38,
                padding: const EdgeInsets.symmetric(horizontal: 12),
                decoration: BoxDecoration(
                  color: const Color(0xFF161B22),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: const Color(0xFF30363D)),
                ),
                child: DropdownButtonHideUnderline(
                  child: DropdownButton<String>(
                    value: _activeFilter,
                    dropdownColor: const Color(0xFF161B22),
                    style: const TextStyle(color: Colors.white, fontSize: 12),
                    icon: const Icon(CupertinoIcons.chevron_down, size: 12, color: Colors.white54),
                    items: const [
                      DropdownMenuItem(value: 'Tümü', child: Text('Tümü')),
                      DropdownMenuItem(value: 'Bugün', child: Text('Bugün')),
                      DropdownMenuItem(value: 'Bu Hafta', child: Text('Bu Hafta')),
                      DropdownMenuItem(value: 'Bu Ay', child: Text('Bu Ay')),
                      DropdownMenuItem(value: 'Gecikmiş', child: Text('Gecikmiş')),
                    ],
                    onChanged: (val) {
                      if (val != null) setState(() => _activeFilter = val);
                    },
                  ),
                ),
              ),
              const SizedBox(width: 10),

              // Excel Butonu
              ElevatedButton.icon(
                onPressed: _exportVadeToExcel,
                icon: const Icon(CupertinoIcons.table, size: 14, color: Color(0xFF10B981)),
                label: const Text('Excel', style: TextStyle(color: Color(0xFF10B981), fontSize: 12, fontWeight: FontWeight.bold)),
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF161B22),
                  side: const BorderSide(color: Color(0xFF10B981)),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                ),
              ),
              const SizedBox(width: 10),

              // PDF Yazdır Butonu
              ElevatedButton.icon(
                onPressed: _printVadePdf,
                icon: const Icon(CupertinoIcons.printer_fill, size: 14, color: Color(0xFF60A5FA)),
                label: const Text('PDF Yazdır', style: TextStyle(color: Color(0xFF60A5FA), fontSize: 12, fontWeight: FontWeight.bold)),
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF161B22),
                  side: const BorderSide(color: Color(0xFF60A5FA)),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),

          // 4. MASAÜSTÜ DATAGRID TABLOSU
          Expanded(
            child: Container(
              decoration: BoxDecoration(
                color: const Color(0xFF161B22),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: const Color(0xFF30363D)),
              ),
              clipBehavior: Clip.antiAlias,
              child: Column(
                children: [
                  Container(
                    height: 36,
                    color: Colors.white.withValues(alpha: 0.04),
                    padding: const EdgeInsets.symmetric(horizontal: 14),
                    child: const Row(
                      children: [
                        SizedBox(width: 110, child: Text('TÜR', style: TextStyle(color: Colors.white70, fontSize: 11, fontWeight: FontWeight.bold))),
                        SizedBox(width: 120, child: Text('EVRAK NO', style: TextStyle(color: Colors.white70, fontSize: 11, fontWeight: FontWeight.bold))),
                        Expanded(flex: 3, child: Text('CARİ HESAP', style: TextStyle(color: Colors.white70, fontSize: 11, fontWeight: FontWeight.bold))),
                        SizedBox(width: 110, child: Text('VADE TARİHİ', style: TextStyle(color: Colors.white70, fontSize: 11, fontWeight: FontWeight.bold))),
                        SizedBox(width: 120, child: Text('KALAN GÜN', textAlign: TextAlign.center, style: TextStyle(color: Colors.white70, fontSize: 11, fontWeight: FontWeight.bold))),
                        Expanded(flex: 2, child: Text('TUTAR (₺)', textAlign: TextAlign.right, style: TextStyle(color: Color(0xFF60A5FA), fontSize: 11, fontWeight: FontWeight.bold))),
                        SizedBox(width: 80, child: Text('İŞLEM', textAlign: TextAlign.center, style: TextStyle(color: Colors.white70, fontSize: 11, fontWeight: FontWeight.bold))),
                      ],
                    ),
                  ),
                  Expanded(
                    child: _isLoading
                        ? const Center(child: CircularProgressIndicator(color: Color(0xFF007AFF)))
                        : filtered.isEmpty
                            ? const Center(
                                child: Text('Seçilen kritere uygun vade kaydı bulunamadı.', style: TextStyle(color: Colors.white38, fontSize: 13)),
                              )
                            : ListView.separated(
                                itemCount: filtered.length,
                                separatorBuilder: (_, __) => const Divider(height: 1, color: Color(0xFF222834)),
                                itemBuilder: (context, idx) {
                                  final item = filtered[idx];
                                  final days = _calculateDaysRemaining(item.vadeTarihi);
                                  final isGecikmis = days < 0;
                                  final isBugun = days == 0;

                                  return Container(
                                    height: 38,
                                    padding: const EdgeInsets.symmetric(horizontal: 14),
                                    child: Row(
                                      children: [
                                        SizedBox(
                                          width: 110,
                                          child: Text(
                                            item.tur,
                                            style: TextStyle(
                                              color: item.isIncoming ? const Color(0xFF10B981) : const Color(0xFFFB7185),
                                              fontWeight: FontWeight.bold,
                                              fontSize: 12,
                                            ),
                                          ),
                                        ),
                                        SizedBox(
                                          width: 120,
                                          child: Text(
                                            item.evrakNo,
                                            style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 12),
                                          ),
                                        ),
                                        Expanded(
                                          flex: 3,
                                          child: Text(
                                            item.cariUnvan,
                                            overflow: TextOverflow.ellipsis,
                                            style: const TextStyle(color: Colors.white, fontSize: 12),
                                          ),
                                        ),
                                        SizedBox(
                                          width: 110,
                                          child: Text(
                                            dateFormat.format(item.vadeTarihi),
                                            style: const TextStyle(color: Colors.white70, fontSize: 12),
                                          ),
                                        ),
                                        SizedBox(
                                          width: 120,
                                          child: Center(
                                            child: Container(
                                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                                              decoration: BoxDecoration(
                                                color: isGecikmis
                                                    ? const Color(0x33EF4444)
                                                    : (isBugun ? const Color(0x33F59E0B) : const Color(0x3310B981)),
                                                borderRadius: BorderRadius.circular(6),
                                              ),
                                              child: Text(
                                                isGecikmis
                                                    ? '${days.abs()} gün gecikti'
                                                    : (isBugun ? 'Bugün' : '$days gün kaldı'),
                                                style: TextStyle(
                                                  color: isGecikmis
                                                      ? const Color(0xFFEF4444)
                                                      : (isBugun ? const Color(0xFFF59E0B) : const Color(0xFF10B981)),
                                                  fontSize: 11,
                                                  fontWeight: FontWeight.bold,
                                                ),
                                              ),
                                            ),
                                          ),
                                        ),
                                        Expanded(
                                          flex: 2,
                                          child: Text(
                                            currencyFormat.format(item.tutar),
                                            textAlign: TextAlign.right,
                                            style: const TextStyle(
                                              color: Color(0xFF60A5FA),
                                              fontWeight: FontWeight.bold,
                                              fontSize: 13,
                                            ),
                                          ),
                                        ),
                                        SizedBox(
                                          width: 80,
                                          child: Row(
                                            mainAxisAlignment: MainAxisAlignment.center,
                                            children: [
                                              if (item.isIncoming) ...[
                                                IconButton(
                                                  icon: const Icon(CupertinoIcons.chat_bubble_fill, size: 15, color: Color(0xFF25D366)),
                                                  tooltip: 'Hızlı WhatsApp Hatırlatması',
                                                  splashRadius: 16,
                                                  padding: EdgeInsets.zero,
                                                  constraints: const BoxConstraints(),
                                                  onPressed: () => _quickSendWhatsApp(item),
                                                ),
                                                const SizedBox(width: 8),
                                              ],
                                              IconButton(
                                                icon: const Icon(CupertinoIcons.square_pencil, size: 15, color: Colors.white60),
                                                tooltip: 'Detaylı Hatırlatıcı Aç',
                                                splashRadius: 16,
                                                padding: EdgeInsets.zero,
                                                constraints: const BoxConstraints(),
                                                onPressed: () {
                                                  final cari = _allCariler.where((c) => c.id == item.cariId || c.unvan == item.cariUnvan).firstOrNull;
                                                  _openBorcHatirlatici(cari);
                                                },
                                              ),
                                            ],
                                          ),
                                        ),
                                      ],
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
    );
  }

  Widget _buildKpiCard({
    required String title,
    required String value,
    required Color color,
    required Color bgColor,
    required Color borderColor,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: borderColor),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: TextStyle(color: color, fontSize: 10, fontWeight: FontWeight.bold, letterSpacing: 0.5),
          ),
          const SizedBox(height: 6),
          Text(
            value,
            style: const TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.w900),
          ),
        ],
      ),
    );
  }
}
