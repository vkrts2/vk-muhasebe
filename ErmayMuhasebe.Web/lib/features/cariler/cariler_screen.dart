import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:printing/printing.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/models/app_models.dart';
import '../../core/services/pdf_report_generator.dart';
import '../../core/services/supabase_service.dart';
import '../../core/services/web_file_downloader.dart';
import '../../core/theme/apple_theme.dart';
import '../faturalar/fatura_detay_dialog.dart';
import '../ortak/fatura_siparis_detay_view.dart';
import 'cari_detay_dialog.dart';
import 'cari_edit_dialog.dart';
import 'cari_ekstre_dialog.dart';
import 'cari_transaction_dialog.dart';

class CarilerScreen extends StatefulWidget {
  const CarilerScreen({super.key});

  @override
  State<CarilerScreen> createState() => _CarilerScreenState();
}

class _CarilerScreenState extends State<CarilerScreen> {
  final _currencyFormat = NumberFormat.currency(locale: 'tr_TR', symbol: '₺', decimalDigits: 2);
  final _dateFormat = DateFormat('dd.MM.yyyy');

  final _searchController = TextEditingController();
  List<CariKart> _allCariler = [];
  List<CariKart> _filteredCariler = [];
  CariKart? _selectedCari;
  String? _activeFaturaMode;

  List<CariHareket> _cariHareketler = [];
  bool _isLoadingCariler = true;
  bool _isLoadingHareketler = false;

  // Filtreler & Sayfalama
  bool _isOnlyWithBalance = false;
  String _selectedGrupFilter = 'Tümü'; // 'Tümü', 'Müşteri', 'Tedarikçi'
  int _currentPage = 1;
  final int _pageSize = 25;

  @override
  void initState() {
    super.initState();
    _loadCariler();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _loadCariler() async {
    setState(() => _isLoadingCariler = true);
    try {
      final list = await SupabaseService().fetchCariler();
      if (!mounted) return;
      setState(() {
        _allCariler = list;
        _applyFilter();
        _isLoadingCariler = false;
        if (_filteredCariler.isNotEmpty) {
          if (_selectedCari == null || !_filteredCariler.any((c) => c.id == _selectedCari!.id)) {
            _selectCari(_filteredCariler.first);
          }
        } else {
          _selectedCari = null;
          _cariHareketler = [];
        }
      });
    } catch (_) {
      if (mounted) setState(() => _isLoadingCariler = false);
    }
  }

  void _applyFilter() {
    final query = _searchController.text.trim().toLowerCase();
    _filteredCariler = _allCariler.where((c) {
      // Grup filtresi
      if (_selectedGrupFilter != 'Tümü' && c.grup != _selectedGrupFilter) {
        return false;
      }
      // Bakiye filtresi
      if (_isOnlyWithBalance && c.bakiye.abs() < 0.01) {
        return false;
      }
      // Arama metni
      if (query.isNotEmpty) {
        final matchUnvan = c.unvan.toLowerCase().contains(query);
        final matchKod = c.kod.toLowerCase().contains(query);
        final matchYetkili = c.yetkili.toLowerCase().contains(query);
        final matchTel = c.telefon.contains(query) || c.cepTelefon.contains(query);
        if (!matchUnvan && !matchKod && !matchYetkili && !matchTel) return false;
      }
      return true;
    }).toList();

    _currentPage = 1;
  }

  Future<void> _selectCari(CariKart cari) async {
    setState(() {
      _selectedCari = cari;
      _isLoadingHareketler = true;
    });

    try {
      final hareketler = await SupabaseService().fetchCariHareketler(cari.id);
      if (!mounted) return;
      setState(() {
        _cariHareketler = hareketler;
        _isLoadingHareketler = false;
      });
    } catch (_) {
      if (mounted) setState(() => _isLoadingHareketler = false);
    }
  }

  // Sayfalama hesabı
  List<CariKart> get _pagedCariler {
    final start = (_currentPage - 1) * _pageSize;
    if (start >= _filteredCariler.length) return [];
    final end = (start + _pageSize > _filteredCariler.length) ? _filteredCariler.length : start + _pageSize;
    return _filteredCariler.sublist(start, end);
  }

  int get _totalPages => (_filteredCariler.isEmpty) ? 1 : (_filteredCariler.length / _pageSize).ceil();

  // Toplamlar
  double get _musteriBakiye =>
      _allCariler.where((c) => c.grup == 'Müşteri').fold(0.0, (sum, c) => sum + c.bakiye);
  double get _tedarikciBakiye =>
      _allCariler.where((c) => c.grup == 'Tedarikçi').fold(0.0, (sum, c) => sum + c.bakiye);
  double get _toplamAlacak =>
      _allCariler.where((c) => c.bakiye > 0).fold(0.0, (sum, c) => sum + c.bakiye);
  double get _toplamBorc =>
      _allCariler.where((c) => c.bakiye < 0).fold(0.0, (sum, c) => sum + c.bakiye.abs());
  double get _netBakiye => _toplamAlacak - _toplamBorc;

  // Yeni / Düzenle Diyaloğu Aç
  void _openCariDialog([CariKart? cari]) {
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => CariEditDialog(
        cariToEdit: cari,
        onSaved: () => _loadCariler(),
      ),
    );
  }

  // Satış Faturası Başlat
  void _openSatisFaturasi([CariKart? c]) {
    final target = c ?? _selectedCari;
    if (target == null) return;
    setState(() {
      _selectedCari = target;
      _activeFaturaMode = 'Satış';
    });
  }

  // Alış Faturası Başlat
  void _openAlisFaturasi([CariKart? c]) {
    final target = c ?? _selectedCari;
    if (target == null) return;
    setState(() {
      _selectedCari = target;
      _activeFaturaMode = 'Alış';
    });
  }

  // MASAÜSTÜ BİREBİR: DataGrid.ContextMenu Sağ Tık Menüsü
  void _showCariContextMenu(BuildContext context, TapDownDetails details, CariKart cari) {
    _selectCari(cari);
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
          value: 'satis',
          child: Row(
            children: const [
              Icon(CupertinoIcons.doc_text, size: 16, color: Color(0xFF10B981)),
              SizedBox(width: 10),
              Text('Satış Faturası', style: TextStyle(color: Colors.white, fontSize: 13)),
            ],
          ),
        ),
        PopupMenuItem(
          value: 'alis',
          child: Row(
            children: const [
              Icon(CupertinoIcons.doc_append, size: 16, color: Color(0xFFF59E0B)),
              SizedBox(width: 10),
              Text('Alış Faturası', style: TextStyle(color: Colors.white, fontSize: 13)),
            ],
          ),
        ),
        const PopupMenuDivider(height: 1),
        PopupMenuItem(
          value: 'tahsilat',
          child: Row(
            children: const [
              Icon(CupertinoIcons.money_dollar, size: 16, color: Color(0xFF10B981)),
              SizedBox(width: 10),
              Text('Tahsilat', style: TextStyle(color: Colors.white, fontSize: 13)),
            ],
          ),
        ),
        PopupMenuItem(
          value: 'odeme',
          child: Row(
            children: const [
              Icon(CupertinoIcons.creditcard, size: 16, color: Color(0xFFFF6B6B)),
              SizedBox(width: 10),
              Text('Ödeme', style: TextStyle(color: Colors.white, fontSize: 13)),
            ],
          ),
        ),
        const PopupMenuDivider(height: 1),
        PopupMenuItem(
          value: 'alacaklandir',
          child: Row(
            children: const [
              Icon(CupertinoIcons.plus, size: 16, color: Color(0xFF60A5FA)),
              SizedBox(width: 10),
              Text('Alacaklandır', style: TextStyle(color: Colors.white, fontSize: 13)),
            ],
          ),
        ),
        PopupMenuItem(
          value: 'borclandir',
          child: Row(
            children: const [
              Icon(CupertinoIcons.minus, size: 16, color: Color(0xFFFFA500)),
              SizedBox(width: 10),
              Text('Borçlandır', style: TextStyle(color: Colors.white, fontSize: 13)),
            ],
          ),
        ),
        const PopupMenuDivider(height: 1),
        PopupMenuItem(
          value: 'ekstre',
          child: Row(
            children: const [
              Icon(CupertinoIcons.doc_chart, size: 16, color: Color(0xFF6366F1)),
              SizedBox(width: 10),
              Text('Hesap Ekstresi', style: TextStyle(color: Colors.white, fontSize: 13)),
            ],
          ),
        ),
        PopupMenuItem(
          value: 'detayli_ekstre',
          child: Row(
            children: const [
              Icon(CupertinoIcons.list_bullet, size: 16, color: Color(0xFF22D3EE)),
              SizedBox(width: 10),
              Text('Detaylı Ekstre (360°)', style: TextStyle(color: Colors.white, fontSize: 13)),
            ],
          ),
        ),
        PopupMenuItem(
          value: 'yaslandirma',
          child: Row(
            children: const [
              Icon(CupertinoIcons.time, size: 16, color: Color(0xFFA855F7)),
              SizedBox(width: 10),
              Text('Cari Yaşlandırma', style: TextStyle(color: Colors.white, fontSize: 13)),
            ],
          ),
        ),
        const PopupMenuDivider(height: 1),
        PopupMenuItem(
          value: 'duzenle',
          child: Row(
            children: const [
              Icon(CupertinoIcons.pencil, size: 16, color: Color(0xFF00C2FF)),
              SizedBox(width: 10),
              Text('Kartı Düzenle', style: TextStyle(color: Colors.white, fontSize: 13)),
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
      ],
    ).then((val) {
      if (val == null) return;
      switch (val) {
        case 'satis':
          _openSatisFaturasi();
          break;
        case 'alis':
          _openAlisFaturasi();
          break;
        case 'tahsilat':
          _showTransactionDialog('Tahsilat');
          break;
        case 'odeme':
          _showTransactionDialog('Ödeme');
          break;
        case 'alacaklandir':
          _showTransactionDialog('Alacak Dekontu');
          break;
        case 'borclandir':
          _showTransactionDialog('Borç Dekontu');
          break;
        case 'ekstre':
          _showEkstreOptionDialog();
          break;
        case 'detayli_ekstre':
          CariDetayDialog.show(context, cari: cari, onRefreshNeeded: _loadCariler);
          break;
        case 'yaslandirma':
          _showCariYaslandirmaDialog();
          break;
        case 'duzenle':
          _openCariDialog(cari);
          break;
        case 'sil':
          _confirmDeleteCari();
          break;
      }
    });
  }

  // Hızlı Tahsilat / Ödeme / Dekont Diyaloğu (Finans ile tam entegre)
  void _showTransactionDialog(String islemTuru) {
    if (_selectedCari == null) return;
    CariTransactionDialog.show(
      context,
      cari: _selectedCari!,
      islemTuru: islemTuru,
      onSaved: () {
        _loadCariler();
        if (_selectedCari != null) _selectCari(_selectedCari!);
      },
    );
  }

  // MASAÜSTÜ BİREBİR: CariEkstreDialog.axaml Seçenek Paneli (GÖRÜNTÜLE, İNDİR, E-POSTA, WHATSAPP)
  void _showEkstreOptionDialog() {
    if (_selectedCari == null) return;
    showDialog(
      context: context,
      builder: (ctx) => Dialog(
        backgroundColor: Colors.transparent,
        child: Container(
          width: 400,
          decoration: BoxDecoration(
            color: const Color(0xFF080A0C),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: const Color(0x33FFFFFF)),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              // HEADER (CariEkstreDialog.axaml Row 0)
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 25, vertical: 20),
                decoration: const BoxDecoration(
                  color: Color(0xFF050607),
                  borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
                ),
                child: Row(
                  children: [
                    const Icon(CupertinoIcons.doc_text_fill, color: Color(0xFFFF5252), size: 24),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        'Cari Ekstre - ${_selectedCari!.unvan}',
                        style: const TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.bold),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    const Icon(CupertinoIcons.list_bullet, color: Color(0x55FFFFFF), size: 20),
                  ],
                ),
              ),

              // OPTIONS (2x2 Grid, Height 100)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 25),
                child: Column(
                  children: [
                    Row(
                      children: [
                        // 1. GÖRÜNTÜLE (#60A5FA)
                        Expanded(
                          child: InkWell(
                            onTap: () {
                              Navigator.of(ctx).pop();
                              _showEkstreDialog(false);
                            },
                            borderRadius: BorderRadius.circular(12),
                            child: Container(
                              height: 100,
                              decoration: BoxDecoration(
                                color: const Color(0x1A60A5FA),
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(color: const Color(0x4060A5FA)),
                              ),
                              child: Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: const [
                                  Icon(CupertinoIcons.eye_fill, color: Color(0xFF60A5FA), size: 28),
                                  SizedBox(height: 10),
                                  Text('GÖRÜNTÜLE', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 12)),
                                ],
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 15),

                        // 2. İNDİR (#10B981)
                        Expanded(
                          child: InkWell(
                            onTap: () async {
                              Navigator.of(ctx).pop();
                              final bytes = await PdfReportGenerator.generateCariEkstrePdf(
                                cari: _selectedCari!,
                                hareketler: _cariHareketler,
                                baslangic: DateTime(DateTime.now().year, 1, 1),
                                bitis: DateTime.now(),
                              );
                              await WebFileDownloader.downloadFile(
                                'Ekstre_${_selectedCari!.kod}_${_dateFormat.format(DateTime.now())}.pdf',
                                bytes,
                              );
                            },
                            borderRadius: BorderRadius.circular(12),
                            child: Container(
                              height: 100,
                              decoration: BoxDecoration(
                                color: const Color(0x1A10B981),
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(color: const Color(0x4010B981)),
                              ),
                              child: Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: const [
                                  Icon(CupertinoIcons.arrow_down_to_line, color: Color(0xFF10B981), size: 28),
                                  SizedBox(height: 10),
                                  Text('İNDİR', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 12)),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 15),
                    Row(
                      children: [
                        // 3. E-POSTA (#A855F7)
                        Expanded(
                          child: InkWell(
                            onTap: () async {
                              Navigator.of(ctx).pop();
                              final email = _selectedCari!.eposta;
                              final uri = Uri.parse('mailto:$email?subject=${Uri.encodeComponent("Cari Hesap Ekstresi")}&body=${Uri.encodeComponent("Sayın ${_selectedCari!.unvan},\n\nHesap ekstreniz tarafınıza sunulmuştur.\n\nErmay Muhasebe")}');
                              try {
                                await launchUrl(uri);
                              } catch (_) {}
                            },
                            borderRadius: BorderRadius.circular(12),
                            child: Container(
                              height: 100,
                              decoration: BoxDecoration(
                                color: const Color(0x1AA855F7),
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(color: const Color(0x40A855F7)),
                              ),
                              child: Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: const [
                                  Icon(CupertinoIcons.mail_solid, color: Color(0xFFA855F7), size: 28),
                                  SizedBox(height: 10),
                                  Text('E-POSTA', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 12)),
                                ],
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 15),

                        // 4. WHATSAPP (#22C55E)
                        Expanded(
                          child: InkWell(
                            onTap: () async {
                              Navigator.of(ctx).pop();
                              final msg = 'Sayın ${_selectedCari!.unvan} yetkilisi, güncel bakiye durumunuz: ${_currencyFormat.format(_selectedCari!.bakiye)}. Detaylı ekstre ve mutabakat için bizimle iletişime geçebilirsiniz. - Ermay Muhasebe';
                              var phone = _selectedCari!.telefon.replaceAll(RegExp(r'\D'), '');
                              if (phone.length == 10 && phone.startsWith('5')) phone = '90$phone';
                              if (phone.length == 11 && phone.startsWith('0')) phone = '9${phone.substring(1)}';
                              final uri = Uri.parse('https://wa.me/$phone?text=${Uri.encodeComponent(msg)}');
                              try {
                                await launchUrl(uri, mode: LaunchMode.externalApplication);
                              } catch (_) {}
                            },
                            borderRadius: BorderRadius.circular(12),
                            child: Container(
                              height: 100,
                              decoration: BoxDecoration(
                                color: const Color(0x1A22C55E),
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(color: const Color(0x4022C55E)),
                              ),
                              child: Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: const [
                                  Icon(CupertinoIcons.chat_bubble_fill, color: Color(0xFF22C55E), size: 28),
                                  SizedBox(height: 10),
                                  Text('WHATSAPP', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 12)),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),

              // FOOTER (Pencereyi Kapat)
              Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(vertical: 14),
                decoration: const BoxDecoration(
                  color: Color(0x11FFFFFF),
                  borderRadius: BorderRadius.vertical(bottom: Radius.circular(16)),
                ),
                child: TextButton(
                  onPressed: () => Navigator.of(ctx).pop(),
                  child: const Text('Pencereyi Kapat', style: TextStyle(color: Color(0xFF888888), fontSize: 12)),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // Ekstre Dökümü (Tarih filtreli, PDF Önizleme & İndirme, Excel İndirme, WhatsApp)
  void _showEkstreDialog(bool isDetayli) {
    if (_selectedCari == null) return;
    DateTime baslangic = DateTime(DateTime.now().year, 1, 1);
    DateTime bitis = DateTime.now();

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setDlgState) {
          final isDark = Theme.of(context).brightness == Brightness.dark;
          final filtered = _cariHareketler.where((h) {
            return h.tarih.isAfter(baslangic.subtract(const Duration(days: 1))) &&
                h.tarih.isBefore(bitis.add(const Duration(days: 1)));
          }).toList();

          double topBorc = 0;
          double topAlacak = 0;
          for (final h in filtered) {
            topBorc += h.borc;
            topAlacak += h.alacak;
          }
          final netBakiye = topBorc - topAlacak;

          return AlertDialog(
            backgroundColor: isDark ? const Color(0xFF161B22) : Colors.white,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(18),
              side: const BorderSide(color: Colors.white12),
            ),
            title: Row(
              children: [
                const Icon(CupertinoIcons.doc_text_fill, color: Color(0xFF6366F1), size: 24),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        isDetayli ? 'Detaylı Hesap Ekstresi' : 'Cari Hesap Ekstresi',
                        style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                      ),
                      Text(
                        '${_selectedCari!.unvan} (${_selectedCari!.kod})',
                        style: const TextStyle(fontSize: 12, color: Color(0xFF60A5FA)),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  icon: const Icon(CupertinoIcons.xmark_circle_fill, size: 20, color: Colors.grey),
                  onPressed: () => Navigator.of(ctx).pop(),
                ),
              ],
            ),
            content: SizedBox(
              width: 820,
              height: 540,
              child: Column(
                children: [
                  // Filtre Çubuğu
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.04),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: Colors.white10),
                    ),
                    child: Row(
                      children: [
                        const Text('Dönem: ', style: TextStyle(color: Colors.white70, fontSize: 12, fontWeight: FontWeight.bold)),
                        const SizedBox(width: 8),
                        InkWell(
                          onTap: () async {
                            final d = await showDatePicker(
                              context: context,
                              initialDate: baslangic,
                              firstDate: DateTime(2020),
                              lastDate: DateTime(2030),
                            );
                            if (d != null) setDlgState(() => baslangic = d);
                          },
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                            decoration: BoxDecoration(
                              color: Colors.black26,
                              borderRadius: BorderRadius.circular(6),
                              border: Border.all(color: Colors.white24),
                            ),
                            child: Row(
                              children: [
                                const Icon(CupertinoIcons.calendar, size: 14, color: Colors.white70),
                                const SizedBox(width: 6),
                                Text(_dateFormat.format(baslangic), style: const TextStyle(color: Colors.white, fontSize: 12)),
                              ],
                            ),
                          ),
                        ),
                        const Padding(
                          padding: EdgeInsets.symmetric(horizontal: 8),
                          child: Text('-', style: TextStyle(color: Colors.white54)),
                        ),
                        InkWell(
                          onTap: () async {
                            final d = await showDatePicker(
                              context: context,
                              initialDate: bitis,
                              firstDate: DateTime(2020),
                              lastDate: DateTime(2030),
                            );
                            if (d != null) setDlgState(() => bitis = d);
                          },
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                            decoration: BoxDecoration(
                              color: Colors.black26,
                              borderRadius: BorderRadius.circular(6),
                              border: Border.all(color: Colors.white24),
                            ),
                            child: Row(
                              children: [
                                const Icon(CupertinoIcons.calendar, size: 14, color: Colors.white70),
                                const SizedBox(width: 6),
                                Text(_dateFormat.format(bitis), style: const TextStyle(color: Colors.white, fontSize: 12)),
                              ],
                            ),
                          ),
                        ),
                        const Spacer(),
                        Text(
                          '${filtered.length} Hareket',
                          style: const TextStyle(color: Color(0xFF60A5FA), fontWeight: FontWeight.bold, fontSize: 12),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 10),

                  // Hareketler Tablosu
                  Expanded(
                    child: Container(
                      decoration: BoxDecoration(
                        color: isDark ? const Color(0xFF0F1216) : const Color(0xFFF8FAFC),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: Colors.white10),
                      ),
                      child: filtered.isEmpty
                          ? const Center(
                              child: Text('Seçilen tarih aralığında hareket bulunamadı.', style: TextStyle(color: Colors.white54, fontSize: 12)),
                            )
                          : ListView.separated(
                              itemCount: filtered.length,
                              separatorBuilder: (_, __) => const Divider(height: 1, color: Colors.white10),
                              itemBuilder: (context, idx) {
                                final h = filtered[idx];
                                return Padding(
                                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                                  child: Row(
                                    children: [
                                      SizedBox(width: 80, child: Text(_dateFormat.format(h.tarih), style: const TextStyle(color: Colors.white70, fontSize: 11))),
                                      SizedBox(width: 130, child: Text(h.islemTuru, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 11))),
                                      SizedBox(width: 100, child: Text(h.evrakNo, style: const TextStyle(color: Colors.white70, fontSize: 11))),
                                      Expanded(child: Text(h.aciklama, style: const TextStyle(color: Colors.white60, fontSize: 11))),
                                      SizedBox(width: 95, child: Text(h.borc > 0 ? _currencyFormat.format(h.borc) : '-', textAlign: TextAlign.right, style: const TextStyle(color: Color(0xFFFF6B6B), fontWeight: FontWeight.bold, fontSize: 11))),
                                      SizedBox(width: 95, child: Text(h.alacak > 0 ? _currencyFormat.format(h.alacak) : '-', textAlign: TextAlign.right, style: const TextStyle(color: Color(0xFF51CF66), fontWeight: FontWeight.bold, fontSize: 11))),
                                      SizedBox(width: 105, child: Text(_currencyFormat.format(h.bakiye), textAlign: TextAlign.right, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 11))),
                                    ],
                                  ),
                                );
                              },
                            ),
                    ),
                  ),
                  const SizedBox(height: 10),

                  // Alt Toplamlar
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.05),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: Colors.white10),
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text('Toplam Borç: ${_currencyFormat.format(topBorc)}', style: const TextStyle(color: Color(0xFFFF6B6B), fontWeight: FontWeight.bold, fontSize: 12)),
                        Text('Toplam Alacak: ${_currencyFormat.format(topAlacak)}', style: const TextStyle(color: Color(0xFF51CF66), fontWeight: FontWeight.bold, fontSize: 12)),
                        Text('Net Bakiye: ${_currencyFormat.format(netBakiye)}', style: TextStyle(color: netBakiye > 0 ? const Color(0xFFFF6B6B) : const Color(0xFF51CF66), fontWeight: FontWeight.bold, fontSize: 14)),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            actions: [
              // Excel İndir
              TextButton.icon(
                icon: const Icon(CupertinoIcons.table, size: 16, color: Color(0xFF10B981)),
                label: const Text('Excel (CSV)', style: TextStyle(color: Color(0xFF10B981))),
                onPressed: () async {
                  final buf = StringBuffer();
                  buf.writeln('Tarih;İşlem Türü;Evrak No;Açıklama;Borç;Alacak;Bakiye');
                  for (final h in filtered) {
                    buf.writeln('${_dateFormat.format(h.tarih)};"${h.islemTuru}";"${h.evrakNo}";"${h.aciklama}";${h.borc};${h.alacak};${h.bakiye}');
                  }
                  await WebFileDownloader.downloadCsv('Ekstre_${_selectedCari!.kod}.csv', buf.toString());
                },
              ),
              // WhatsApp Paylaş
              TextButton.icon(
                icon: const Icon(CupertinoIcons.chat_bubble_fill, size: 16, color: Color(0xFF22C55E)),
                label: const Text('WhatsApp Paylaş', style: TextStyle(color: Color(0xFF22C55E))),
                onPressed: () {
                  final cleanTel = _selectedCari!.telefon.replaceAll(RegExp(r'[^0-9]'), '');
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(content: Text('WhatsApp hesap özeti bildirimi hazırlandı: ${_selectedCari!.unvan} ($cleanTel)')),
                  );
                },
              ),
              // PDF İndir
              TextButton.icon(
                icon: const Icon(CupertinoIcons.arrow_down_doc_fill, size: 16, color: Color(0xFF60A5FA)),
                label: const Text('PDF İndir', style: TextStyle(color: Color(0xFF60A5FA))),
                onPressed: () async {
                  final bytes = await PdfReportGenerator.generateCariEkstrePdf(
                    cari: _selectedCari!,
                    hareketler: filtered,
                    baslangic: baslangic,
                    bitis: bitis,
                  );
                  await WebFileDownloader.downloadFile(
                    'Ekstre_${_selectedCari!.unvan}_${_dateFormat.format(DateTime.now())}.pdf',
                    bytes,
                  );
                },
              ),
              // PDF Önizle & Yazdır
              ElevatedButton.icon(
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF6366F1),
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                ),
                icon: const Icon(CupertinoIcons.printer_fill, size: 16),
                label: const Text('Önizle & Yazdır', style: TextStyle(fontWeight: FontWeight.bold)),
                onPressed: () async {
                  await Printing.layoutPdf(
                    onLayout: (format) => PdfReportGenerator.generateCariEkstrePdf(
                      cari: _selectedCari!,
                      hareketler: filtered,
                      baslangic: baslangic,
                      bitis: bitis,
                    ),
                  );
                },
              ),
            ],
          );
        },
      ),
    );
  }

  // Tüm Carileri Excel Olarak Dışa Aktar
  void _exportCarilerToExcel() async {
    if (_allCariler.isEmpty) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Dışa aktarılacak cari hesap kaydı bulunamadı. Lütfen önce cari kart ekleyiniz.'),
            backgroundColor: Color(0xFFF59E0B),
          ),
        );
      }
      return;
    }
    final buf = StringBuffer();
    buf.writeln('Cari Kodu;Ünvan;Grubu;Yetkili;Telefon;Vergi No;Vergi Dairesi;Borç;Alacak;Bakiye;Risk Limiti;Vade Günü');
    for (final c in _allCariler) {
      buf.writeln('"${c.kod}";"${c.unvan}";"${c.grup}";"${c.yetkili}";"${c.telefon}";"${c.vergiNo}";"${c.vergiDairesi}";${c.borc};${c.alacak};${c.bakiye};${c.riskLimiti};${c.vadeGunu}');
    }
    await WebFileDownloader.downloadCsv('Cari_Listesi_${DateTime.now().year}.csv', buf.toString());
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Cari kart listesi Excel (CSV) olarak indirildi.'),
          backgroundColor: Color(0xFF10B981),
        ),
      );
    }
  }

  // MASAÜSTÜ BİREBİR: Cari Yaşlandırma Raporu (Modal + PDF & Excel İndirme)
  void _showCariYaslandirmaDialog() {
    if (_allCariler.isEmpty) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Yaşlandırma analizi için cari kart bulunamadı. Lütfen önce cari kart ekleyiniz.'),
            backgroundColor: Color(0xFFF59E0B),
          ),
        );
      }
      return;
    }

    String filterType = 'Borclu'; // Borclu / Alacakli

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setDlgState) {
          // Masaüstü YaslandirmaRaporu.razor ile birebir mantık
          final filteredCariler = _allCariler.where((c) {
            if (filterType == 'Borclu') return c.bakiye > 0;
            return c.bakiye < 0;
          }).toList();

          double topBakiye = 0;
          double top0_30 = 0;
          double top30_60 = 0;
          double top60_90 = 0;
          double top90Plus = 0;

          final rows = filteredCariler.map((c) {
            final absBakiye = c.bakiye.abs();
            topBakiye += absBakiye;

            // Vade gününe göre yaşlandırma dağılımı
            final vg = c.vadeGunu;
            double g0_30 = 0, g30_60 = 0, g60_90 = 0, g90p = 0;
            if (vg <= 30) {
              g0_30 = absBakiye;
            } else if (vg <= 60) {
              g30_60 = absBakiye;
            } else if (vg <= 90) {
              g60_90 = absBakiye;
            } else {
              g90p = absBakiye;
            }

            top0_30 += g0_30;
            top30_60 += g30_60;
            top60_90 += g60_90;
            top90Plus += g90p;

            return {
              'unvan': c.unvan,
              'bakiye': absBakiye,
              'g0_30': g0_30,
              'g30_60': g30_60,
              'g60_90': g60_90,
              'g90p': g90p,
            };
          }).toList();

          return AlertDialog(
            backgroundColor: const Color(0xFF161B22),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
            title: Row(
              children: [
                const Icon(CupertinoIcons.chart_pie_fill, color: Color(0xFFEC4899), size: 22),
                const SizedBox(width: 10),
                const Text('Cari Yaşlandırma Raporu', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 17, color: Colors.white)),
                const Spacer(),
                DropdownButton<String>(
                  value: filterType,
                  dropdownColor: const Color(0xFF1F2937),
                  style: const TextStyle(color: Colors.white, fontSize: 12),
                  underline: const SizedBox(),
                  items: const [
                    DropdownMenuItem(value: 'Borclu', child: Text('Borçlu Cariler (Alacaklarımız)')),
                    DropdownMenuItem(value: 'Alacakli', child: Text('Alacaklı Cariler (Borçlarımız)')),
                  ],
                  onChanged: (v) {
                    if (v != null) setDlgState(() => filterType = v);
                  },
                ),
              ],
            ),
            content: SizedBox(
              width: 820,
              height: 440,
              child: Column(
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                    decoration: BoxDecoration(
                      color: const Color(0xFF0D1117),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: Colors.white12),
                    ),
                    child: const Row(
                      children: [
                        Expanded(flex: 3, child: Text('Cari Ünvan', style: TextStyle(color: Colors.white70, fontSize: 11, fontWeight: FontWeight.bold))),
                        Expanded(flex: 2, child: Text('Toplam Bakiye', textAlign: TextAlign.right, style: TextStyle(color: Colors.white70, fontSize: 11, fontWeight: FontWeight.bold))),
                        Expanded(flex: 2, child: Text('0-30 Gün', textAlign: TextAlign.right, style: TextStyle(color: Colors.white70, fontSize: 11, fontWeight: FontWeight.bold))),
                        Expanded(flex: 2, child: Text('30-60 Gün', textAlign: TextAlign.right, style: TextStyle(color: Colors.white70, fontSize: 11, fontWeight: FontWeight.bold))),
                        Expanded(flex: 2, child: Text('60-90 Gün', textAlign: TextAlign.right, style: TextStyle(color: Colors.white70, fontSize: 11, fontWeight: FontWeight.bold))),
                        Expanded(flex: 2, child: Text('90+ Gün', textAlign: TextAlign.right, style: TextStyle(color: Colors.white70, fontSize: 11, fontWeight: FontWeight.bold))),
                      ],
                    ),
                  ),
                  const SizedBox(height: 6),
                  Expanded(
                    child: rows.isEmpty
                        ? const Center(child: Text('Seçilen kritere uygun bakiyeli cari hesap bulunamadı.', style: TextStyle(color: Colors.white54, fontSize: 13)))
                        : ListView.separated(
                            itemCount: rows.length,
                            separatorBuilder: (_, __) => const Divider(color: Colors.white10, height: 1),
                            itemBuilder: (ctx, idx) {
                              final r = rows[idx];
                              return Padding(
                                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                                child: Row(
                                  children: [
                                    Expanded(flex: 3, child: Text(r['unvan'].toString(), style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w600), overflow: TextOverflow.ellipsis)),
                                    Expanded(flex: 2, child: Text(_currencyFormat.format(r['bakiye']), textAlign: TextAlign.right, style: const TextStyle(color: Color(0xFF60A5FA), fontSize: 12, fontWeight: FontWeight.bold))),
                                    Expanded(flex: 2, child: Text(_currencyFormat.format(r['g0_30']), textAlign: TextAlign.right, style: const TextStyle(color: Colors.white70, fontSize: 11))),
                                    Expanded(flex: 2, child: Text(_currencyFormat.format(r['g30_60']), textAlign: TextAlign.right, style: const TextStyle(color: Colors.white70, fontSize: 11))),
                                    Expanded(flex: 2, child: Text(_currencyFormat.format(r['g60_90']), textAlign: TextAlign.right, style: const TextStyle(color: Colors.white70, fontSize: 11))),
                                    Expanded(flex: 2, child: Text(_currencyFormat.format(r['g90p']), textAlign: TextAlign.right, style: const TextStyle(color: Color(0xFFEF4444), fontSize: 11, fontWeight: FontWeight.bold))),
                                  ],
                                ),
                              );
                            },
                          ),
                  ),
                  const Divider(color: Colors.white24, height: 1),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                    decoration: BoxDecoration(
                      color: const Color(0xFF0D1117),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Row(
                      children: [
                        const Expanded(flex: 3, child: Text('GENEL TOPLAM', style: TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w900))),
                        Expanded(flex: 2, child: Text(_currencyFormat.format(topBakiye), textAlign: TextAlign.right, style: const TextStyle(color: Color(0xFF10B981), fontSize: 12, fontWeight: FontWeight.w900))),
                        Expanded(flex: 2, child: Text(_currencyFormat.format(top0_30), textAlign: TextAlign.right, style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.bold))),
                        Expanded(flex: 2, child: Text(_currencyFormat.format(top30_60), textAlign: TextAlign.right, style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.bold))),
                        Expanded(flex: 2, child: Text(_currencyFormat.format(top60_90), textAlign: TextAlign.right, style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.bold))),
                        Expanded(flex: 2, child: Text(_currencyFormat.format(top90Plus), textAlign: TextAlign.right, style: const TextStyle(color: Color(0xFFEF4444), fontSize: 11, fontWeight: FontWeight.w900))),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(ctx).pop(),
                child: const Text('Kapat', style: TextStyle(color: Colors.white60)),
              ),
              OutlinedButton.icon(
                style: OutlinedButton.styleFrom(foregroundColor: const Color(0xFF10B981), side: const BorderSide(color: Color(0xFF10B981))),
                icon: const Icon(CupertinoIcons.table, size: 14),
                label: const Text('Excel (CSV) İndir'),
                onPressed: () async {
                  final buf = StringBuffer();
                  buf.writeln('Cari Ünvan;Toplam Bakiye;0-30 Gün;30-60 Gün;60-90 Gün;90+ Gün');
                  for (final r in rows) {
                    buf.writeln('"${r['unvan']}";${r['bakiye']};${r['g0_30']};${r['g30_60']};${r['g60_90']};${r['g90p']}');
                  }
                  buf.writeln('"GENEL TOPLAM";$topBakiye;$top0_30;$top30_60;$top60_90;$top90Plus');
                  await WebFileDownloader.downloadCsv('Cari_Yaslandirma_${filterType}_${DateTime.now().year}.csv', buf.toString());
                },
              ),
              ElevatedButton.icon(
                style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFFEC4899), foregroundColor: Colors.white),
                icon: const Icon(CupertinoIcons.printer, size: 14),
                label: const Text('Yazdır / PDF'),
                onPressed: () async {
                  try {
                    await Printing.layoutPdf(
                      name: 'Cari_Yaslandirma_${filterType}.pdf',
                      onLayout: (format) => PdfReportGenerator.generateCariYaslandirmaPdf(cariler: filteredCariler),
                    );
                  } catch (e) {
                    final pdfBytes = await PdfReportGenerator.generateCariYaslandirmaPdf(cariler: filteredCariler);
                    await WebFileDownloader.downloadFile('Cari_Yaslandirma_${filterType}.pdf', pdfBytes);
                  }
                },
              ),
            ],
          );
        },
      ),
    );
  }

  // Vade Farkı Hesaplama Modalı
  void _showVadeFarkiDialog() {
    if (_selectedCari == null) return;
    final oranCtrl = TextEditingController(text: '3.5');
    final gunCtrl = TextEditingController(text: '30');

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setDlgState) {
          final isDark = Theme.of(context).brightness == Brightness.dark;
          final oran = double.tryParse(oranCtrl.text.replaceAll(',', '.')) ?? 0.0;
          final gun = double.tryParse(gunCtrl.text) ?? 30.0;
          final gecikenBakiye = _selectedCari!.bakiye > 0 ? _selectedCari!.bakiye : 0.0;
          final vadeFarki = (gecikenBakiye * (oran / 100.0) * (gun / 30.0));

          return AlertDialog(
            backgroundColor: isDark ? const Color(0xFF161B22) : Colors.white,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
            title: const Text('Vade Farkı Hesaplama', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
            content: SizedBox(
              width: 380,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text('Cari: ${_selectedCari!.unvan}', style: const TextStyle(color: Color(0xFF60A5FA), fontWeight: FontWeight.w600)),
                  const SizedBox(height: 12),
                  Text('Geciken Borç Tutarı: ${_currencyFormat.format(gecikenBakiye)}', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
                  const SizedBox(height: 12),
                  TextField(
                    controller: oranCtrl,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(labelText: 'Aylık Faiz / Vade Farkı Oranı (%)'),
                    onChanged: (_) => setDlgState(() {}),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: gunCtrl,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(labelText: 'Gecikme Günü'),
                    onChanged: (_) => setDlgState(() {}),
                  ),
                  const SizedBox(height: 16),
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(color: Colors.amber.withValues(alpha: 0.1), borderRadius: BorderRadius.circular(8)),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text('Hesaplanan Vade Farkı:', style: TextStyle(fontWeight: FontWeight.bold)),
                        Text(_currencyFormat.format(vadeFarki), style: const TextStyle(color: Colors.amber, fontWeight: FontWeight.bold, fontSize: 16)),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(onPressed: () => Navigator.of(ctx).pop(), child: const Text('KAPAT')),
            ],
          );
        },
      ),
    );
  }

  // Hareket Silme
  void _deleteHareket(CariHareket h) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF161B22),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Row(
          children: [
            Icon(CupertinoIcons.exclamationmark_triangle_fill, color: Colors.redAccent),
            SizedBox(width: 8),
            Text('İşlem Silme Onayı', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
          ],
        ),
        content: Text(
          '${_dateFormat.format(h.tarih)} tarihli ${h.evrakNo} nolu "${h.islemTuru}" hareketini silmek istediğinize emin misiniz?\nCari kart ve kasa/banka bakiyesi otomatik geri düzeltilecektir.',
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
              final ok = await SupabaseService().deleteCariHareket(h);
              if (ok) {
                _loadCariler();
                if (_selectedCari != null) _selectCari(_selectedCari!);
                if (mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('İşlem silindi ve cari bakiye güncellendi.')),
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

  // Hareket Detayı Görüntüleme
  void _viewHareketDetails(CariHareket h) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF161B22),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Text(h.islemTuru, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
        content: SizedBox(
          width: 380,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Evrak No: ${h.evrakNo}', style: const TextStyle(fontWeight: FontWeight.bold, color: Color(0xFF60A5FA))),
              const SizedBox(height: 6),
              Text('Tarih: ${_dateFormat.format(h.tarih)}'),
              const SizedBox(height: 6),
              Text('Açıklama: ${h.aciklama.isNotEmpty ? h.aciklama : "-"}'),
              const SizedBox(height: 10),
              const Divider(color: Colors.white12),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text('İşlem Tutarı:', style: TextStyle(fontWeight: FontWeight.bold)),
                  Text(
                    h.borc > 0 ? _currencyFormat.format(h.borc) : _currencyFormat.format(h.alacak),
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 16,
                      color: h.borc > 0 ? const Color(0xFFFF6B6B) : const Color(0xFF51CF66),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.of(ctx).pop(), child: const Text('KAPAT')),
        ],
      ),
    );
  }

  // Cari Kart Silme Onayı
  void _confirmDeleteCari() {
    if (_selectedCari == null) return;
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
          '${_selectedCari!.unvan} cari kartını ve bağlı tüm hareketleri silmek istediğinize emin misiniz?\nBu işlem geri alınamaz.',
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
              await SupabaseService().deleteCari(_selectedCari!.id);
              _loadCariler();
            },
            style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFFEF4444)),
            child: const Text('EVET, SİL', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_activeFaturaMode != null) {
      return FaturaSiparisDetayView(
        mode: _activeFaturaMode!,
        initialCari: _selectedCari,
        onClose: () => setState(() => _activeFaturaMode = null),
        onSaved: () {
          setState(() => _activeFaturaMode = null);
          _loadCariler();
          if (_selectedCari != null) _selectCari(_selectedCari!);
        },
      );
    }

    return Focus(
      autofocus: true,
      onKeyEvent: (node, event) {
        if (event is KeyDownEvent && event.logicalKey == LogicalKeyboardKey.f1) {
          if (_selectedCari != null) {
            _showEkstreOptionDialog();
            return KeyEventResult.handled;
          }
        }
        return KeyEventResult.ignored;
      },
      child: Container(
      color: const Color(0xFF0D1117),
      padding: const EdgeInsets.all(8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // SOL SÜTUN: 2.7* (Tablolar: Cari Bilgileri + Cari İşlemler)
          Expanded(
            flex: 27,
            child: Column(
              children: [
                // 1. CARİ BİLGİLERİ PANELİ (Üst Kısım)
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
                        // Header Bar (Arama, Bakiye Filtre, Grup Seçici, Sayfalama, Toplam)
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                          color: Colors.white.withValues(alpha: 0.04),
                          child: SingleChildScrollView(
                            scrollDirection: Axis.horizontal,
                            child: Row(
                              children: [
                                const Icon(CupertinoIcons.person_2_fill, color: Color(0xFF60A5FA), size: 18),
                                const SizedBox(width: 8),
                                const Text(
                                  'Cari Bilgileri',
                                  style: TextStyle(
                                    color: Color(0xFF60A5FA),
                                    fontWeight: FontWeight.bold,
                                    fontSize: 14,
                                  ),
                                ),
                                const SizedBox(width: 20),

                              // Arama Kutusu
                              Container(
                                width: 260,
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
                                    hintText: 'Cari Ünvan veya Kod ile Ara...',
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

                              // Bakiye Filtresi Toggle Butonu
                              IconButton(
                                onPressed: () {
                                  setState(() {
                                    _isOnlyWithBalance = !_isOnlyWithBalance;
                                    _applyFilter();
                                  });
                                },
                                tooltip: 'Sadece Bakiyesi Olanları Göster',
                                icon: Icon(
                                  CupertinoIcons.slider_horizontal_3,
                                  size: 16,
                                  color: _isOnlyWithBalance ? const Color(0xFF60A5FA) : Colors.white54,
                                ),
                                style: IconButton.styleFrom(
                                  backgroundColor: _isOnlyWithBalance
                                      ? const Color(0x3360A5FA)
                                      : Colors.white.withValues(alpha: 0.06),
                                ),
                              ),
                              const SizedBox(width: 8),

                              // Cari Grubu Filtresi (Dropdown)
                              Container(
                                height: 34,
                                padding: const EdgeInsets.symmetric(horizontal: 10),
                                decoration: BoxDecoration(
                                  color: Colors.white.withValues(alpha: 0.08),
                                  borderRadius: BorderRadius.circular(17),
                                ),
                                child: DropdownButtonHideUnderline(
                                  child: DropdownButton<String>(
                                    value: _selectedGrupFilter,
                                    dropdownColor: const Color(0xFF161B22),
                                    style: const TextStyle(color: Colors.white, fontSize: 12),
                                    icon: const Icon(CupertinoIcons.chevron_down, size: 12, color: Colors.white54),
                                    items: const [
                                      DropdownMenuItem(value: 'Tümü', child: Text('Tüm Gruplar')),
                                      DropdownMenuItem(value: 'Müşteri', child: Text('Sadece Müşteriler')),
                                      DropdownMenuItem(value: 'Tedarikçi', child: Text('Sadece Tedarikçiler')),
                                    ],
                                    onChanged: (val) {
                                      if (val != null) {
                                        setState(() {
                                          _selectedGrupFilter = val;
                                          _applyFilter();
                                        });
                                      }
                                    },
                                  ),
                                ),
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
                                'Toplam: ${_filteredCariler.length}',
                                style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 12),
                              ),
                            ],
                          ),
                        ),
                      ),

                        // Cari Tablosu (DataGrid)
                        Expanded(
                          child: _isLoadingCariler
                              ? const Center(child: CircularProgressIndicator(color: Color(0xFF60A5FA)))
                              : _pagedCariler.isEmpty
                                  ? const Center(
                                      child: Text(
                                        'Gösterilecek cari kart bulunamadı.',
                                        style: TextStyle(color: Colors.white54, fontSize: 13),
                                      ),
                                    )
                                  : ListView.separated(
                                      itemCount: _pagedCariler.length,
                                      separatorBuilder: (_, __) => Divider(
                                        height: 1,
                                        color: Colors.white.withValues(alpha: 0.08),
                                      ),
                                      itemBuilder: (context, idx) {
                                        final cari = _pagedCariler[idx];
                                        final isSelected = _selectedCari?.id == cari.id;

                                        return GestureDetector(
                                          onSecondaryTapDown: (details) => _showCariContextMenu(context, details, cari),
                                          child: InkWell(
                                            onTap: () => _selectCari(cari),
                                            onDoubleTap: () => _openCariDialog(cari),
                                            child: Container(
                                            color: isSelected
                                                ? const Color(0xFF1E293B)
                                                : Colors.transparent,
                                            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                                            child: Row(
                                              children: [
                                                // Grup Rozeti
                                                Container(
                                                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                                  decoration: BoxDecoration(
                                                    color: cari.grup == 'Müşteri'
                                                        ? const Color(0xFF3B82F6)
                                                        : const Color(0xFFFB923C),
                                                    borderRadius: BorderRadius.circular(4),
                                                  ),
                                                  child: Text(
                                                    cari.grup,
                                                    style: const TextStyle(
                                                      color: Colors.white,
                                                      fontSize: 10,
                                                      fontWeight: FontWeight.bold,
                                                    ),
                                                  ),
                                                ),
                                                const SizedBox(width: 10),

                                                // Kod
                                                SizedBox(
                                                  width: 80,
                                                  child: Text(
                                                    cari.kod,
                                                    style: const TextStyle(color: Colors.white70, fontSize: 12),
                                                  ),
                                                ),

                                                // Ünvan
                                                Expanded(
                                                  flex: 3,
                                                  child: Text(
                                                    cari.unvan,
                                                    style: TextStyle(
                                                      color: Colors.white,
                                                      fontWeight: isSelected ? FontWeight.bold : FontWeight.w500,
                                                      fontSize: 13,
                                                    ),
                                                  ),
                                                ),

                                                // Yetkili
                                                Expanded(
                                                  flex: 2,
                                                  child: Text(
                                                    cari.yetkili,
                                                    style: const TextStyle(color: Colors.white70, fontSize: 12),
                                                  ),
                                                ),

                                                // Telefon
                                                SizedBox(
                                                  width: 110,
                                                  child: Text(
                                                    cari.telefon.isNotEmpty ? cari.telefon : cari.cepTelefon,
                                                    style: const TextStyle(color: Colors.white70, fontSize: 12),
                                                  ),
                                                ),

                                                // Şehir
                                                SizedBox(
                                                  width: 90,
                                                  child: Text(
                                                    cari.sehir,
                                                    style: const TextStyle(color: Colors.white70, fontSize: 12),
                                                  ),
                                                ),

                                                // Bakiye (Alacak yeşil, Borç kırmızı)
                                                SizedBox(
                                                  width: 130,
                                                  child: Text(
                                                    _currencyFormat.format(cari.bakiye),
                                                    textAlign: TextAlign.right,
                                                    style: TextStyle(
                                                      color: cari.bakiye > 0
                                                          ? const Color(0xFF51CF66)
                                                          : cari.bakiye < 0
                                                              ? const Color(0xFFFF6B6B)
                                                              : Colors.white70,
                                                      fontWeight: FontWeight.bold,
                                                      fontSize: 13,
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

                // 2. CARİ İŞLEMLER (EKSTRE) PANELİ (Alt Kısım)
                Expanded(
                  flex: 11,
                  child: Container(
                    decoration: BoxDecoration(
                      color: const Color(0xFF161B22),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: Colors.white.withValues(alpha: 0.15)),
                    ),
                    clipBehavior: Clip.antiAlias,
                    child: Column(
                      children: [
                        // Ekstre Header
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                          color: Colors.white.withValues(alpha: 0.04),
                          child: Row(
                            children: [
                              const Icon(CupertinoIcons.clock_fill, color: Color(0xFF60A5FA), size: 16),
                              const SizedBox(width: 8),
                              Text(
                                _selectedCari != null
                                    ? 'Cari İşlemler (Ekstre) - ${_selectedCari!.unvan}'
                                    : 'Cari İşlemler (Ekstre)',
                                style: const TextStyle(
                                  color: Color(0xFF60A5FA),
                                  fontWeight: FontWeight.bold,
                                  fontSize: 13,
                                ),
                              ),
                              const Spacer(),
                              if (_selectedCari != null)
                                Text(
                                  'Toplam ${_cariHareketler.length} Hareket',
                                  style: const TextStyle(color: Colors.white54, fontSize: 11),
                                ),
                            ],
                          ),
                        ),

                        // Ekstre Tablo Başlıkları
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: 0.02),
                            border: Border(bottom: BorderSide(color: Colors.white.withValues(alpha: 0.08))),
                          ),
                          child: const Row(
                            children: [
                              SizedBox(width: 85, child: Text('TARİH', style: TextStyle(color: Colors.white54, fontSize: 10, fontWeight: FontWeight.bold))),
                              SizedBox(width: 120, child: Text('İŞLEM TÜRÜ', style: TextStyle(color: Colors.white54, fontSize: 10, fontWeight: FontWeight.bold))),
                              SizedBox(width: 100, child: Text('EVRAK NO', style: TextStyle(color: Colors.white54, fontSize: 10, fontWeight: FontWeight.bold))),
                              Expanded(child: Text('AÇIKLAMA', style: TextStyle(color: Colors.white54, fontSize: 10, fontWeight: FontWeight.bold))),
                              SizedBox(width: 110, child: Text('BORÇ (₺)', textAlign: TextAlign.right, style: TextStyle(color: Color(0xFFFF6B6B), fontSize: 10, fontWeight: FontWeight.bold))),
                              SizedBox(width: 110, child: Text('ALACAK (₺)', textAlign: TextAlign.right, style: TextStyle(color: Color(0xFF51CF66), fontSize: 10, fontWeight: FontWeight.bold))),
                              SizedBox(width: 110, child: Text('BAKİYE (₺)', textAlign: TextAlign.right, style: TextStyle(color: Colors.white70, fontSize: 10, fontWeight: FontWeight.bold))),
                              SizedBox(width: 32),
                            ],
                          ),
                        ),

                        // Ekstre Tablosu
                        Expanded(
                          child: _isLoadingHareketler
                              ? const Center(child: CircularProgressIndicator(color: Color(0xFF60A5FA)))
                              : _cariHareketler.isEmpty
                                  ? Center(
                                      child: Text(
                                        _selectedCari == null
                                            ? 'Hareketleri görmek için lütfen bir cari seçiniz.'
                                            : 'Bu cariye ait henüz işlem hareketi bulunmuyor.',
                                        style: const TextStyle(color: Colors.white54, fontSize: 13),
                                      ),
                                    )
                                  : ListView.separated(
                                      itemCount: _cariHareketler.length,
                                      separatorBuilder: (_, __) => Divider(
                                        height: 1,
                                        color: Colors.white.withValues(alpha: 0.08),
                                      ),
                                      itemBuilder: (context, idx) {
                                        final h = _cariHareketler[idx];
                                        return InkWell(
                                          onDoubleTap: () => _viewHareketDetails(h),
                                          child: Container(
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
                                                  width: 120,
                                                  child: Text(
                                                    h.islemTuru,
                                                    style: const TextStyle(
                                                      color: Colors.white,
                                                      fontWeight: FontWeight.w600,
                                                      fontSize: 12,
                                                    ),
                                                  ),
                                                ),

                                                // Evrak No
                                                SizedBox(
                                                  width: 100,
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

                                                // Borç (Kırmızı)
                                                SizedBox(
                                                  width: 110,
                                                  child: Text(
                                                    h.borc > 0 ? _currencyFormat.format(h.borc) : '-',
                                                    textAlign: TextAlign.right,
                                                    style: const TextStyle(
                                                      color: Color(0xFFFF6B6B),
                                                      fontWeight: FontWeight.w600,
                                                      fontSize: 12,
                                                    ),
                                                  ),
                                                ),

                                                // Alacak (Yeşil)
                                                SizedBox(
                                                  width: 110,
                                                  child: Text(
                                                    h.alacak > 0 ? _currencyFormat.format(h.alacak) : '-',
                                                    textAlign: TextAlign.right,
                                                    style: const TextStyle(
                                                      color: Color(0xFF51CF66),
                                                      fontWeight: FontWeight.w600,
                                                      fontSize: 12,
                                                    ),
                                                  ),
                                                ),

                                                // Bakiye
                                                SizedBox(
                                                  width: 110,
                                                  child: Text(
                                                    _currencyFormat.format(h.bakiye),
                                                    textAlign: TextAlign.right,
                                                    style: const TextStyle(
                                                      color: Colors.white,
                                                      fontWeight: FontWeight.bold,
                                                      fontSize: 12,
                                                    ),
                                                  ),
                                                ),

                                                // İşlem Silme İkonu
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

          // SAĞ SÜTUN: 0.6* (HIZLI İŞLEMLER + TOPLAMLAR PANOSU)
          Container(
            width: 260,
            decoration: BoxDecoration(
              color: const Color(0xFF161B22),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: Colors.white.withValues(alpha: 0.15)),
            ),
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 12),
            child: SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Text(
                    'HIZLI İŞLEMLER',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.bold,
                      color: Colors.grey,
                      letterSpacing: 1.2,
                    ),
                  ),
                  const SizedBox(height: 8),

                  // 1. Satır: Yeni & Düzenle
                  Row(
                    children: [
                      Expanded(
                        child: _buildActionButton(
                          label: 'Yeni',
                          icon: CupertinoIcons.person_badge_plus,
                          color: const Color(0xFF00C2FF),
                          onPressed: () => _openCariDialog(),
                        ),
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: _buildActionButton(
                          label: 'Düzenle',
                          icon: CupertinoIcons.pencil,
                          color: const Color(0xFF10B981),
                          onPressed: _selectedCari == null ? null : () => _openCariDialog(_selectedCari),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),

                  // 2. Satır: Satış & Alış
                  Row(
                    children: [
                      Expanded(
                        child: _buildActionButton(
                          label: 'Satış',
                          icon: CupertinoIcons.doc_text,
                          color: const Color(0xFF10B981),
                          onPressed: _selectedCari == null ? null : _openSatisFaturasi,
                        ),
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: _buildActionButton(
                          label: 'Alış',
                          icon: CupertinoIcons.doc_append,
                          color: const Color(0xFFF59E0B),
                          onPressed: _selectedCari == null ? null : _openAlisFaturasi,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),

                  // 3. Satır: Tahsilat & Ödeme
                  Row(
                    children: [
                      Expanded(
                        child: _buildActionButton(
                          label: 'Tahsilat',
                          icon: CupertinoIcons.money_dollar,
                          color: const Color(0xFF10B981),
                          onPressed: _selectedCari == null ? null : () => _showTransactionDialog('Tahsilat'),
                        ),
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: _buildActionButton(
                          label: 'Ödeme',
                          icon: CupertinoIcons.creditcard,
                          color: const Color(0xFFF59E0B),
                          onPressed: _selectedCari == null ? null : () => _showTransactionDialog('Ödeme'),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),

                  // 4. Satır: Alacaklandır (F5) & Borçlandır (F6)
                  Row(
                    children: [
                      Expanded(
                        child: _buildActionButton(
                          label: 'Alacaklandır (F5)',
                          icon: CupertinoIcons.plus,
                          color: const Color(0xFF00C2FF),
                          onPressed: _selectedCari == null ? null : () => _showTransactionDialog('Alacak Dekontu'),
                        ),
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: _buildActionButton(
                          label: 'Borçlandır (F6)',
                          icon: CupertinoIcons.minus,
                          color: const Color(0xFFF59E0B),
                          onPressed: _selectedCari == null ? null : () => _showTransactionDialog('Borç Dekontu'),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),

                  // 5. Satır: Ekstre (F1) & Detaylı Ekstre Penceresi
                  Row(
                    children: [
                      Expanded(
                        child: _buildActionButton(
                          label: 'Ekstre (F1)',
                          icon: CupertinoIcons.doc_text,
                          color: const Color(0xFF6366F1),
                          onPressed: _selectedCari == null ? null : _showEkstreOptionDialog,
                        ),
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: _buildActionButton(
                          label: 'Detaylı Ekstre',
                          icon: CupertinoIcons.list_bullet,
                          color: const Color(0xFF22D3EE),
                          onPressed: _selectedCari == null
                              ? null
                              : () => CariEkstreDialog.show(
                                    context,
                                    cari: _selectedCari!,
                                    hareketler: _cariHareketler,
                                  ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),

                  // 360 Derece Cari Detay Penceresi (Masaüstü CariDetayWindow.axaml)
                  _buildActionButton(
                    label: '360° Cari Detayı & Analiz',
                    icon: CupertinoIcons.person_crop_circle_fill,
                    color: const Color(0xFF3B82F6),
                    onPressed: _selectedCari == null
                        ? null
                        : () => CariDetayDialog.show(
                              context,
                              cari: _selectedCari!,
                              onRefreshNeeded: _loadCariler,
                            ),
                  ),
                  const SizedBox(height: 6),

                  // 6. Satır: Cari Yaşlandırma & Vade Farkı (Masaüstü Birebir)
                  Row(
                    children: [
                      Expanded(
                        child: _buildActionButton(
                          label: 'Cari Yaşlandırma',
                          icon: CupertinoIcons.time,
                          color: const Color(0xFFA855F7),
                          onPressed: _showCariYaslandirmaDialog,
                        ),
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: _buildActionButton(
                          label: 'Vade Farkı',
                          icon: CupertinoIcons.percent,
                          color: const Color(0xFFEC4899),
                          onPressed: _selectedCari == null ? null : _showVadeFarkiDialog,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),

                  // 7. Satır: Excel & Kartı Sil
                  Row(
                    children: [
                      Expanded(
                        child: _buildActionButton(
                          label: 'Excel',
                          icon: CupertinoIcons.table,
                          color: const Color(0xFF10B981),
                          onPressed: _exportCarilerToExcel,
                        ),
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: _buildActionButton(
                          label: 'Kartı Sil',
                          icon: CupertinoIcons.trash,
                          color: const Color(0xFFEF4444),
                          onPressed: _selectedCari == null ? null : _confirmDeleteCari,
                        ),
                      ),
                    ],
                  ),

                  const Divider(color: Colors.white24, height: 20),

                  // TOPLAMLAR KARTI
                  const Text(
                    'TOPLAMLAR',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.bold,
                      color: Colors.grey,
                      letterSpacing: 1.2,
                    ),
                  ),
                  const SizedBox(height: 8),

                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.05),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: Colors.white12),
                    ),
                    child: Column(
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            const Text('Müşteri', style: TextStyle(color: Color(0xFF60A5FA), fontSize: 11)),
                            Text(
                              _currencyFormat.format(_musteriBakiye),
                              style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w600, fontSize: 12),
                            ),
                          ],
                        ),
                        const SizedBox(height: 6),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            const Text('Tedarikçi', style: TextStyle(color: Color(0xFFFFA500), fontSize: 11)),
                            Text(
                              _currencyFormat.format(_tedarikciBakiye),
                              style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w600, fontSize: 12),
                            ),
                          ],
                        ),
                        const Divider(color: Colors.white24, height: 16),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            const Text('Alacak', style: TextStyle(color: Color(0xFF51CF66), fontSize: 11)),
                            Text(
                              _currencyFormat.format(_toplamAlacak),
                              style: const TextStyle(color: Color(0xFF51CF66), fontWeight: FontWeight.bold, fontSize: 12),
                            ),
                          ],
                        ),
                        const SizedBox(height: 6),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            const Text('Borç', style: TextStyle(color: Color(0xFFFF6B6B), fontSize: 11)),
                            Text(
                              _currencyFormat.format(_toplamBorc),
                              style: const TextStyle(color: Color(0xFFFF6B6B), fontWeight: FontWeight.bold, fontSize: 12),
                            ),
                          ],
                        ),
                        const Divider(color: Colors.white24, height: 16),
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.symmetric(vertical: 8),
                          decoration: BoxDecoration(
                            color: _netBakiye >= 0
                                ? const Color(0xFF10B981).withValues(alpha: 0.8)
                                : const Color(0xFFEF4444).withValues(alpha: 0.8),
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Text(
                            _currencyFormat.format(_netBakiye),
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.bold,
                              fontSize: 14,
                            ),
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
}
