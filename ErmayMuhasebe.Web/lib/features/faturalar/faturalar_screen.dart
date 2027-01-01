import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:printing/printing.dart';

import '../../core/models/app_models.dart';
import '../../core/services/pdf_report_generator.dart';
import '../../core/services/supabase_service.dart';
import '../../core/services/web_file_downloader.dart';
import '../ortak/fatura_siparis_detay_view.dart';

class FaturalarScreen extends StatefulWidget {
  const FaturalarScreen({super.key});

  @override
  State<FaturalarScreen> createState() => _FaturalarScreenState();
}

class _FaturalarScreenState extends State<FaturalarScreen> {
  final currencyFormat = NumberFormat.currency(locale: 'tr_TR', symbol: '₺', decimalDigits: 2);
  final dateFormat = DateFormat('dd.MM.yyyy');

  List<Fatura> _faturalar = [];
  bool _isLoading = true;
  final _searchController = TextEditingController();
  DateTime? _startDate;
  DateTime? _endDate;
  Fatura? _selectedFatura;
  String? _activeDetayMode;
  Fatura? _editingFatura;

  @override
  void initState() {
    super.initState();
    SupabaseService().fiscalYearNotifier.addListener(_onFiscalYearChanged);
    _loadData();
  }

  void _onFiscalYearChanged() {
    if (mounted) _loadData();
  }

  @override
  void dispose() {
    SupabaseService().fiscalYearNotifier.removeListener(_onFiscalYearChanged);
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _loadData() async {
    setState(() => _isLoading = true);
    try {
      final list = await SupabaseService().fetchFaturalar();
      if (mounted) {
        setState(() {
          _faturalar = list;
          _isLoading = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  List<Fatura> get _filteredFaturalar {
    final query = _searchController.text.trim().toLowerCase();
    return _faturalar.where((f) {
      if (query.isNotEmpty) {
        final matches = f.faturaNo.toLowerCase().contains(query) ||
            f.cariUnvan.toLowerCase().contains(query) ||
            f.aciklama.toLowerCase().contains(query);
        if (!matches) return false;
      }
      if (_startDate != null && f.tarih.isBefore(_startDate!)) return false;
      if (_endDate != null && f.tarih.isAfter(_endDate!.add(const Duration(days: 1)))) return false;
      return true;
    }).toList();
  }

  void _exportFaturalarToExcel() async {
    if (_faturalar.isEmpty) return;
    final buf = StringBuffer();
    buf.writeln('Fatura No;Tarih;Türü;Cari Ünvan;Ödeme Şekli;Genel Toplam;Durum');
    for (final f in _faturalar) {
      buf.writeln('"${f.faturaNo}";"${dateFormat.format(f.tarih)}";"${f.tur}";"${f.cariUnvan}";"${f.odemeSekli}";${f.genelToplam};"${f.durum}"');
    }
    await WebFileDownloader.downloadCsv('Faturalar_${DateTime.now().year}.csv', buf.toString());
  }

  void _openInvoiceDialog(String tur, [Fatura? fatura]) {
    setState(() {
      _activeDetayMode = tur;
      _editingFatura = fatura;
    });
  }

  void _closeInvoiceDetay() {
    setState(() {
      _activeDetayMode = null;
      _editingFatura = null;
    });
    _loadData();
  }

  void _deleteFatura(Fatura f) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF161B22),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Text('Fatura Silme Onayı', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
        content: Text(
          '${f.faturaNo} numaralı faturayı silmek istediğinize emin misiniz?\nİlgili stok ve cari hareketleri geri alınacaktır.',
          style: const TextStyle(color: Colors.white70, fontSize: 13),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.of(ctx).pop(), child: const Text('VAZGEÇ')),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFFEF4444)),
            onPressed: () async {
              Navigator.of(ctx).pop();
              await SupabaseService().deleteFatura(
                f.uuid.isNotEmpty ? f.uuid : f.id,
              );
              _loadData();
            },
            child: const Text('EVET, SİL', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_activeDetayMode != null) {
      return FaturaSiparisDetayView(
        mode: _activeDetayMode!,
        existingFatura: _editingFatura,
        onClose: _closeInvoiceDetay,
        onSaved: _closeInvoiceDetay,
      );
    }

    return LayoutBuilder(
      builder: (context, screenConstraints) {
        final isNarrow = screenConstraints.maxWidth < 980;

        Widget buildFilters() => Container(
          height: 38,
          decoration: BoxDecoration(
            color: const Color(0xFF161B22),
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: Colors.white24),
          ),
          padding: const EdgeInsets.symmetric(horizontal: 10),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(CupertinoIcons.search, size: 15, color: Color(0xFF60A5FA)),
              const SizedBox(width: 8),
              SizedBox(
                width: isNarrow ? 130 : 170,
                child: TextField(
                  controller: _searchController,
                  onChanged: (_) => setState(() {}),
                  style: const TextStyle(color: Colors.white, fontSize: 12),
                  decoration: const InputDecoration(
                    hintText: 'Fatura / Cari Ara...',
                    hintStyle: TextStyle(color: Colors.white38, fontSize: 12),
                    border: InputBorder.none,
                    enabledBorder: InputBorder.none,
                    focusedBorder: InputBorder.none,
                    filled: false,
                    isDense: true,
                  ),
                ),
              ),
              Container(width: 1, height: 18, color: Colors.white24, margin: const EdgeInsets.symmetric(horizontal: 8)),

              // Başlangıç Tarihi
              InkWell(
                onTap: () async {
                  final d = await showDatePicker(
                    context: context,
                    initialDate: _startDate ?? DateTime.now(),
                    firstDate: DateTime(2020),
                    lastDate: DateTime(2035),
                  );
                  if (d != null) setState(() => _startDate = d);
                },
                child: Row(
                  children: [
                    const Icon(CupertinoIcons.calendar, size: 14, color: Color(0xFF60A5FA)),
                    const SizedBox(width: 6),
                    Text(
                      _startDate != null ? dateFormat.format(_startDate!) : 'Başlangıç',
                      style: const TextStyle(color: Colors.white70, fontSize: 11),
                    ),
                  ],
                ),
              ),
              const Padding(
                padding: EdgeInsets.symmetric(horizontal: 8),
                child: Text('—', style: TextStyle(color: Colors.white38, fontSize: 10)),
              ),

              // Bitiş Tarihi
              InkWell(
                onTap: () async {
                  final d = await showDatePicker(
                    context: context,
                    initialDate: _endDate ?? DateTime.now(),
                    firstDate: DateTime(2020),
                    lastDate: DateTime(2035),
                  );
                  if (d != null) setState(() => _endDate = d);
                },
                child: Row(
                  children: [
                    const Icon(CupertinoIcons.calendar, size: 14, color: Color(0xFF60A5FA)),
                    const SizedBox(width: 6),
                    Text(
                      _endDate != null ? dateFormat.format(_endDate!) : 'Bitiş',
                      style: const TextStyle(color: Colors.white70, fontSize: 11),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),

              // Filtre Temizle / Yenile
              InkWell(
                onTap: () {
                  setState(() {
                    _startDate = null;
                    _endDate = null;
                    _searchController.clear();
                  });
                  _loadData();
                },
                child: const Padding(
                  padding: EdgeInsets.all(4),
                  child: Icon(CupertinoIcons.arrow_2_circlepath, size: 14, color: Color(0xFF60A5FA)),
                ),
              ),
            ],
          ),
        );

        Widget buildActions() => Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            ElevatedButton.icon(
              onPressed: () => _openInvoiceDialog('Satış'),
              icon: const Icon(CupertinoIcons.plus_circle_fill, size: 15, color: Color(0xFF00FF87)),
              label: const Text('Yeni Satış', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold)),
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF065F46),
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(18),
                  side: const BorderSide(color: Color(0xFF10B981)),
                ),
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              ),
            ),
            const SizedBox(width: 8),
            ElevatedButton.icon(
              onPressed: () => _openInvoiceDialog('Alış'),
              icon: const Icon(CupertinoIcons.plus_circle_fill, size: 15, color: Color(0xFFF97316)),
              label: const Text('Yeni Alış', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold)),
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF7C2D12),
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(18),
                  side: const BorderSide(color: Color(0xFFF97316)),
                ),
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              ),
            ),
            const SizedBox(width: 8),
            PopupMenuButton<String>(
              tooltip: 'İade Faturası Oluştur',
              color: const Color(0xFF161B22),
              onSelected: (tur) => _openInvoiceDialog(tur),
              itemBuilder: (ctx) => const [
                PopupMenuItem(
                  value: 'Satış İade',
                  child: Text('Satış İade Faturası', style: TextStyle(color: Colors.white, fontSize: 12)),
                ),
                PopupMenuItem(
                  value: 'Alış İade',
                  child: Text('Alış İade Faturası', style: TextStyle(color: Colors.white, fontSize: 12)),
                ),
              ],
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                decoration: BoxDecoration(
                  color: const Color(0xFF312E81),
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(color: const Color(0xFF818CF8)),
                ),
                child: const Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(CupertinoIcons.arrow_turn_up_left, size: 14, color: Color(0xFFC7D2FE)),
                    SizedBox(width: 6),
                    Text('İade', style: TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.bold)),
                  ],
                ),
              ),
            ),
            const SizedBox(width: 10),
            IconButton(
              onPressed: _exportFaturalarToExcel,
              icon: const Icon(CupertinoIcons.table, color: Color(0xFF00FF87), size: 18),
              tooltip: "Excel'e Aktar",
              style: IconButton.styleFrom(backgroundColor: const Color(0xFF161B22)),
            ),
            const SizedBox(width: 6),
            IconButton(
              onPressed: () {
                if (_faturalar.isNotEmpty) {
                  Printing.layoutPdf(
                    onLayout: (format) => PdfReportGenerator.generateReportPdf(
                      reportTitle: 'Faturalar Listesi',
                      category: 'Faturalar',
                      faturalar: _filteredFaturalar,
                    ),
                  );
                }
              },
              icon: const Icon(CupertinoIcons.doc_fill, color: Color(0xFFFF416C), size: 18),
              tooltip: 'Toplu PDF',
              style: IconButton.styleFrom(backgroundColor: const Color(0xFF161B22)),
            ),
          ],
        );

        return Container(
          color: const Color(0xFF0D1117),
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // 1. ÜST BAR (Responsive)
              if (!isNarrow)
                Row(
                  children: [
                    const Text(
                      'Faturalar',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 18,
                        fontWeight: FontWeight.w900,
                        letterSpacing: -0.3,
                      ),
                    ),
                    const SizedBox(width: 16),
                    buildFilters(),
                    const Spacer(),
                    buildActions(),
                  ],
                )
              else
                Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        const Text(
                          'Faturalar',
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 18,
                            fontWeight: FontWeight.w900,
                            letterSpacing: -0.3,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(child: buildFilters()),
                      ],
                    ),
                    const SizedBox(height: 10),
                    SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: buildActions(),
                    ),
                  ],
                ),
              const SizedBox(height: 12),

              // 2. MASAÜSTÜ DATAGRID TABLOSU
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
                      // Tablo Başlıkları
                      Container(
                        height: 36,
                        color: Colors.white.withValues(alpha: 0.04),
                        padding: const EdgeInsets.symmetric(horizontal: 14),
                        child: const Row(
                          children: [
                            SizedBox(width: 130, child: Text('FATURA NO', style: TextStyle(color: Colors.white70, fontSize: 11, fontWeight: FontWeight.bold))),
                            SizedBox(width: 100, child: Text('TARİH', style: TextStyle(color: Colors.white70, fontSize: 11, fontWeight: FontWeight.bold))),
                            Expanded(flex: 3, child: Text('CARİ HESAP', style: TextStyle(color: Colors.white70, fontSize: 11, fontWeight: FontWeight.bold))),
                            SizedBox(width: 100, child: Text('TÜR', textAlign: TextAlign.center, style: TextStyle(color: Colors.white70, fontSize: 11, fontWeight: FontWeight.bold))),
                            Expanded(flex: 2, child: Text('TUTAR (₺)', textAlign: TextAlign.right, style: TextStyle(color: Color(0xFF60A5FA), fontSize: 11, fontWeight: FontWeight.bold))),
                            SizedBox(width: 120, child: Text('İŞLEMLER', textAlign: TextAlign.center, style: TextStyle(color: Colors.white70, fontSize: 11, fontWeight: FontWeight.bold))),
                          ],
                        ),
                      ),

                  // Tablo Verileri
                  Expanded(
                    child: _isLoading
                        ? const Center(child: CircularProgressIndicator(color: Color(0xFF007AFF)))
                        : _filteredFaturalar.isEmpty
                            ? const Center(
                                child: Text('Kayıtlı fatura bulunamadı.', style: TextStyle(color: Colors.white38, fontSize: 13)),
                              )
                            : ListView.separated(
                                itemCount: _filteredFaturalar.length,
                                separatorBuilder: (_, __) => const Divider(height: 1, color: Color(0xFF222834)),
                                itemBuilder: (context, idx) {
                                  final f = _filteredFaturalar[idx];
                                  final isSatis = f.tur.toLowerCase().contains('sat');
                                  final isSelected = _selectedFatura?.id == f.id;

                                  return InkWell(
                                    onTap: () => setState(() => _selectedFatura = f),
                                    onDoubleTap: () => _openInvoiceDialog(f.tur, f),
                                    child: Container(
                                      height: 38,
                                      padding: const EdgeInsets.symmetric(horizontal: 14),
                                      color: isSelected ? const Color(0xFF1E2530) : Colors.transparent,
                                      child: Row(
                                        children: [
                                          SizedBox(
                                            width: 130,
                                            child: Text(
                                              f.faturaNo,
                                              style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 12),
                                            ),
                                          ),
                                          SizedBox(
                                            width: 100,
                                            child: Text(
                                              dateFormat.format(f.tarih),
                                              style: const TextStyle(color: Colors.white70, fontSize: 12),
                                            ),
                                          ),
                                          Expanded(
                                            flex: 3,
                                            child: Text(
                                              f.cariUnvan,
                                              overflow: TextOverflow.ellipsis,
                                              style: const TextStyle(color: Colors.white, fontSize: 12),
                                            ),
                                          ),
                                          SizedBox(
                                            width: 100,
                                            child: Center(
                                              child: Container(
                                                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
                                                decoration: BoxDecoration(
                                                  color: isSatis ? const Color(0xFF065F46) : const Color(0xFF7C2D12),
                                                  borderRadius: BorderRadius.circular(12),
                                                  border: Border.all(
                                                    color: isSatis ? const Color(0xFF10B981) : const Color(0xFFF97316),
                                                  ),
                                                ),
                                                child: Text(
                                                  f.tur,
                                                  style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.bold),
                                                ),
                                              ),
                                            ),
                                          ),
                                          Expanded(
                                            flex: 2,
                                            child: Text(
                                              currencyFormat.format(f.genelToplam),
                                              textAlign: TextAlign.right,
                                              style: const TextStyle(
                                                color: Color(0xFF60A5FA),
                                                fontWeight: FontWeight.bold,
                                                fontSize: 13,
                                              ),
                                            ),
                                          ),
                                          SizedBox(
                                            width: 120,
                                            child: Row(
                                              mainAxisAlignment: MainAxisAlignment.center,
                                              children: [
                                                IconButton(
                                                  padding: EdgeInsets.zero,
                                                  icon: const Icon(CupertinoIcons.pencil, size: 14, color: Colors.white70),
                                                  tooltip: 'Düzenle',
                                                  onPressed: () => _openInvoiceDialog(f.tur, f),
                                                ),
                                                IconButton(
                                                  padding: EdgeInsets.zero,
                                                  icon: const Icon(CupertinoIcons.doc, size: 14, color: Color(0xFF60A5FA)),
                                                  tooltip: 'PDF Yazdır',
                                                  onPressed: () => Printing.layoutPdf(
                                                    onLayout: (format) => PdfReportGenerator.generateReportPdf(
                                                      reportTitle: 'Fatura - ${f.faturaNo}',
                                                      category: f.tur,
                                                      faturalar: [f],
                                                    ),
                                                  ),
                                                ),
                                                IconButton(
                                                  padding: EdgeInsets.zero,
                                                  icon: const Icon(CupertinoIcons.trash, size: 14, color: Color(0xFFEF4444)),
                                                  tooltip: 'Sil',
                                                  onPressed: () => _deleteFatura(f),
                                                ),
                                              ],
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
    );
      },
    );
  }
}
