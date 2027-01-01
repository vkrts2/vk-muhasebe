import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:printing/printing.dart';

import '../../core/constants/report_templates_data.dart';
import '../../core/services/pdf_report_generator.dart';
import '../../core/services/supabase_service.dart';
import '../../core/services/web_file_downloader.dart';

class RaporlarScreen extends StatefulWidget {
  const RaporlarScreen({super.key});

  @override
  State<RaporlarScreen> createState() => _RaporlarScreenState();
}

class _RaporlarScreenState extends State<RaporlarScreen> {
  final _searchController = TextEditingController();
  String _selectedCategory = 'Tümü';
  String _dateFilter = 'Bu Ay'; // 'Bugün', 'Bu Hafta', 'Bu Ay', 'Bu Yıl'

  final List<String> _categories = [
    'Tümü',
    'Finans',
    'Cari',
    'Stok',
    'Satış',
  ];

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  List<ReportTemplateItem> get _filteredReports {
    final query = _searchController.text.trim().toLowerCase();
    return ReportTemplatesData.allReports.where((r) {
      if (_selectedCategory != 'Tümü' && !r.category.toLowerCase().contains(_selectedCategory.toLowerCase())) {
        return false;
      }
      if (query.isNotEmpty) {
        final matches = r.title.toLowerCase().contains(query) ||
            r.description.toLowerCase().contains(query);
        if (!matches) return false;
      }
      return true;
    }).toList();
  }

  void _runReport(ReportTemplateItem r, bool isPdf) async {
    try {
      final service = SupabaseService();
      final cariler = await service.fetchCariler();
      final stoklar = await service.fetchStoklar();
      final faturalar = await service.fetchFaturalar();

      if (isPdf) {
        final pdfBytes = await PdfReportGenerator.generateReportPdf(
          reportTitle: r.title,
          category: r.category,
          cariler: cariler,
          stoklar: stoklar,
          faturalar: faturalar,
        );
        await Printing.layoutPdf(
          onLayout: (format) async => pdfBytes,
          name: '${r.kod}_${DateTime.now().year}.pdf',
        );
      } else {
        // Excel CSV İndir
        final buf = StringBuffer();
        buf.writeln('Rapor: ${r.title}; Tarih: ${DateTime.now()}');
        if (r.category.toLowerCase().contains('cari')) {
          buf.writeln('Cari Kodu;Ünvan;Borç;Alacak;Bakiye');
          for (final c in cariler) {
            buf.writeln('"${c.kod}";"${c.unvan}";${c.borc};${c.alacak};${c.bakiye}');
          }
        } else if (r.category.toLowerCase().contains('stok')) {
          buf.writeln('Stok Kodu;Stok Adı;Birim;Alış Fiyatı;Satış Fiyatı;Miktar');
          for (final s in stoklar) {
            buf.writeln('"${s.kod}";"${s.ad}";"${s.birim}";${s.alisFiyati};${s.satisFiyati};${s.miktar}');
          }
        } else {
          buf.writeln('Fatura No;Tarih;Tür;Cari;Genel Toplam');
          for (final f in faturalar) {
            buf.writeln('"${f.faturaNo}";"${f.tarih}";"${f.tur}";"${f.cariUnvan}";${f.genelToplam}');
          }
        }
        await WebFileDownloader.downloadCsv('${r.kod}_${DateTime.now().year}.csv', buf.toString());
      }
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final screenWidth = constraints.maxWidth;
        final isNarrow = screenWidth < 800;
        final gridCols = screenWidth >= 1100 ? 3 : (screenWidth >= 700 ? 2 : 1);
        final cardRatio = screenWidth >= 1100 ? 1.85 : (screenWidth >= 700 ? 1.9 : 2.4);

        return Container(
          color: const Color(0xFF0D1117),
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // 1. ÜST HEADER (Masaüstü RaporListView.axaml ile Birebir)
              if (!isNarrow)
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: const [
                        Text(
                          'Raporlar Merkezi',
                          style: TextStyle(
                            color: Color(0xFF3B82F6),
                            fontSize: 18,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        SizedBox(height: 4),
                        Text(
                          'İşletme analizlerinizi tek noktadan profesyonelce yönetin.',
                          style: TextStyle(color: Colors.white70, fontSize: 13),
                        ),
                      ],
                    ),

                    // Arama Kutusu
                    Container(
                      width: 280,
                      height: 42,
                      decoration: BoxDecoration(
                        color: const Color(0xFF161B22),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: const Color(0xFF30363D)),
                      ),
                      child: TextField(
                        controller: _searchController,
                        onChanged: (_) => setState(() {}),
                        style: const TextStyle(color: Colors.white, fontSize: 13),
                        decoration: const InputDecoration(
                          hintText: 'Rapor adı ara...',
                          hintStyle: TextStyle(color: Colors.white38, fontSize: 13),
                          prefixIcon: Icon(CupertinoIcons.search, size: 16, color: Color(0xFF60A5FA)),
                          border: InputBorder.none,
                          enabledBorder: InputBorder.none,
                          focusedBorder: InputBorder.none,
                          filled: false,
                          isDense: true,
                        ),
                      ),
                    ),
                  ],
                )
              else
                Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const Text(
                      'Raporlar Merkezi',
                      style: TextStyle(
                        color: Color(0xFF3B82F6),
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 4),
                    const Text(
                      'İşletme analizlerinizi tek noktadan profesyonelce yönetin.',
                      style: TextStyle(color: Colors.white70, fontSize: 13),
                    ),
                    const SizedBox(height: 10),
                    Container(
                      height: 40,
                      decoration: BoxDecoration(
                        color: const Color(0xFF161B22),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: const Color(0xFF30363D)),
                      ),
                      child: TextField(
                        controller: _searchController,
                        onChanged: (_) => setState(() {}),
                        style: const TextStyle(color: Colors.white, fontSize: 13),
                        decoration: const InputDecoration(
                          hintText: 'Rapor adı ara...',
                          hintStyle: TextStyle(color: Colors.white38, fontSize: 13),
                          prefixIcon: Icon(CupertinoIcons.search, size: 16, color: Color(0xFF60A5FA)),
                          border: InputBorder.none,
                          enabledBorder: InputBorder.none,
                          focusedBorder: InputBorder.none,
                          filled: false,
                          isDense: true,
                        ),
                      ),
                    ),
                  ],
                ),
              const SizedBox(height: 14),

              // 2. TARİH VE KATEGORİ FİLTRE ÇUBUĞU (Masaüstü Stili, Yatay Kaydırılabilir)
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                decoration: BoxDecoration(
                  color: const Color(0xFF161B22),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: const Color(0xFF30363D)),
                ),
                child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      _buildDateBtn('Bugün'),
                      const SizedBox(width: 6),
                      _buildDateBtn('Bu Hafta'),
                      const SizedBox(width: 6),
                      _buildDateBtn('Bu Ay'),
                      const SizedBox(width: 6),
                      _buildDateBtn('Bu Yıl'),

                      const SizedBox(width: 20),

                      ..._categories.map((cat) {
                        final isSel = _selectedCategory == cat;
                        return Padding(
                          padding: const EdgeInsets.only(left: 6),
                          child: InkWell(
                            onTap: () => setState(() => _selectedCategory = cat),
                            borderRadius: BorderRadius.circular(6),
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                              decoration: BoxDecoration(
                                color: isSel ? const Color(0xFF007AFF) : Colors.transparent,
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: Text(
                                cat,
                                style: TextStyle(
                                  color: isSel ? Colors.white : Colors.white60,
                                  fontSize: 11.5,
                                  fontWeight: isSel ? FontWeight.bold : FontWeight.normal,
                                ),
                              ),
                            ),
                          ),
                        );
                      }),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 16),

              // 3. RAPOR KARTLARI IZGARASI (GRID - Responsive Sütunlar)
              Expanded(
                child: _filteredReports.isEmpty
                    ? const Center(child: Text('Kriterlere uygun rapor şablonu bulunamadı.', style: TextStyle(color: Colors.white38, fontSize: 13)))
                    : GridView.builder(
                        gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                          crossAxisCount: gridCols,
                          crossAxisSpacing: 14,
                          mainAxisSpacing: 14,
                          childAspectRatio: cardRatio,
                        ),
                    itemCount: _filteredReports.length,
                    itemBuilder: (context, idx) {
                      final r = _filteredReports[idx];
                      return Container(
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(
                          color: const Color(0xFF161B22),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: const Color(0xFF30363D)),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Container(
                                  width: 38,
                                  height: 38,
                                  decoration: BoxDecoration(
                                    color: const Color(0xFF007AFF).withValues(alpha: 0.15),
                                    borderRadius: BorderRadius.circular(10),
                                  ),
                                  child: const Icon(CupertinoIcons.doc_chart_fill, color: Color(0xFF60A5FA), size: 20),
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        r.title,
                                        style: const TextStyle(color: Colors.white, fontSize: 13.5, fontWeight: FontWeight.bold),
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                      Text(
                                        r.category,
                                        style: const TextStyle(color: Color(0xFF60A5FA), fontSize: 11),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 10),
                            Expanded(
                              child: Text(
                                r.description,
                                style: const TextStyle(color: Colors.white60, fontSize: 11.5),
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                            const Divider(color: Colors.white10, height: 14),

                            // Alt Butonlar: PDF & Excel
                            Row(
                              mainAxisAlignment: MainAxisAlignment.end,
                              children: [
                                OutlinedButton.icon(
                                  onPressed: () => _runReport(r, false),
                                  icon: const Icon(CupertinoIcons.table, size: 13, color: Color(0xFF10B981)),
                                  label: const Text('Excel', style: TextStyle(color: Color(0xFF10B981), fontSize: 11)),
                                  style: OutlinedButton.styleFrom(
                                    side: const BorderSide(color: Color(0xFF10B981)),
                                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                ElevatedButton.icon(
                                  onPressed: () => _runReport(r, true),
                                  icon: const Icon(CupertinoIcons.doc_fill, size: 13),
                                  label: const Text('PDF Rapor', style: TextStyle(fontSize: 11)),
                                  style: ElevatedButton.styleFrom(
                                    backgroundColor: const Color(0xFF007AFF),
                                    foregroundColor: Colors.white,
                                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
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
        ],
      ),
    );
      },
    );
  }

  Widget _buildDateBtn(String title) {
    final isSel = _dateFilter == title;
    return InkWell(
      onTap: () => setState(() => _dateFilter = title),
      borderRadius: BorderRadius.circular(6),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          color: isSel ? const Color(0xFF2563EB) : const Color(0xFF1A2230),
          borderRadius: BorderRadius.circular(6),
          border: Border.all(color: isSel ? const Color(0xFF3B82F6) : const Color(0xFF2A384C)),
        ),
        child: Text(
          title,
          style: TextStyle(
            color: isSel ? Colors.white : const Color(0xFFCBD5E1),
            fontSize: 11,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
    );
  }
}
