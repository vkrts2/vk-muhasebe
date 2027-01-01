import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import '../../core/models/app_models.dart';
import '../../core/services/supabase_service.dart';

class RiskItemRecord {
  final String cariUnvan;
  final double puan;
  final String durum;
  final Color renk;

  RiskItemRecord({
    required this.cariUnvan,
    required this.puan,
    required this.durum,
    required this.renk,
  });
}

class RiskPuanlayiciView extends StatefulWidget {
  final List<CariKart>? cariler;

  const RiskPuanlayiciView({super.key, this.cariler});

  @override
  State<RiskPuanlayiciView> createState() => _RiskPuanlayiciViewState();
}

class _RiskPuanlayiciViewState extends State<RiskPuanlayiciView> {
  final SupabaseService _db = SupabaseService();

  List<RiskItemRecord> _riskListesi = [];
  double _genelRiskPuani = 85.0;
  String _analizOzeti = 'Veriler analiz ediliyor...';
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  Future<void> _loadData() async {
    setState(() => _isLoading = true);

    try {
      List<CariKart> cariler = widget.cariler ?? [];
      if (cariler.isEmpty) {
        cariler = await _db.fetchCariler();
      }

      final list = <RiskItemRecord>[];
      for (final c in cariler) {
        double puan = 85.0; // Baz puan

        // Desktop logic: c.Borc > c.Alacak * 2 decreases score
        if (c.alacak > 0 && c.borc > (c.alacak * 2)) {
          puan -= 25.0;
        } else if (c.borc > 200000) {
          puan -= 15.0;
        }

        if (c.bakiye < 0) {
          puan += 10.0; // Alacaklı müşteri güvenilirdir
        }

        puan = puan.clamp(10.0, 100.0);

        final durum = puan >= 70 ? 'Güvenli' : (puan >= 45 ? 'Dikkat' : 'Riskli');
        final renk = puan >= 70
            ? const Color(0xFF10B981)
            : (puan >= 45 ? const Color(0xFFF59E0B) : const Color(0xFFEF4444));

        list.add(RiskItemRecord(
          cariUnvan: c.unvan,
          puan: puan,
          durum: durum,
          renk: renk,
        ));
      }

      list.sort((a, b) => a.puan.compareTo(b.puan));

      final avg = list.isNotEmpty ? (list.fold<double>(0, (acc, x) => acc + x.puan) / list.length) : 85.0;
      final highRiskCount = list.where((x) => x.puan < 50).length;

      if (mounted) {
        setState(() {
          _riskListesi = list;
          _genelRiskPuani = avg;
          _analizOzeti = 'Portföyünüzde $highRiskCount adet yüksek riskli cari tespit edildi. '
              'Açık hesap limitlerinde ve vadeli satışlarda teminat alınması önerilir.';
          _isLoading = false;
        });
      }
    } catch (e) {
      debugPrint('[RiskPuanlayiciView] Load error: $e');
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _downloadRapor() async {
    final pdf = pw.Document();

    pdf.addPage(
      pw.Page(
        pageFormat: PdfPageFormat.a4,
        build: (pw.Context context) {
          return pw.Padding(
            padding: const pw.EdgeInsets.all(24),
            child: pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                pw.Text('ERMAY MUHASEBE - CARI RISK ANALIZ RAPORU', style: pw.TextStyle(fontSize: 18, fontWeight: pw.FontWeight.bold)),
                pw.SizedBox(height: 8),
                pw.Text('Tarih: ${DateTime.now().toString().substring(0, 16)}', style: const pw.TextStyle(fontSize: 10, color: PdfColors.grey700)),
                pw.Divider(),
                pw.SizedBox(height: 10),
                pw.Text('Genel Portfoy Risk Puani: ${_genelRiskPuani.toStringAsFixed(1)} / 100', style: pw.TextStyle(fontSize: 14, fontWeight: pw.FontWeight.bold)),
                pw.SizedBox(height: 6),
                pw.Text('AI Ozet: $_analizOzeti', style: const pw.TextStyle(fontSize: 11)),
                pw.SizedBox(height: 16),
                pw.Table.fromTextArray(
                  headers: ['Cari Unvan', 'Risk Skoru', 'Durum'],
                  data: _riskListesi.map((r) => [r.cariUnvan, r.puan.toStringAsFixed(1), r.durum]).toList(),
                  headerStyle: pw.TextStyle(fontWeight: pw.FontWeight.bold, color: PdfColors.white),
                  headerDecoration: const pw.BoxDecoration(color: PdfColors.blueGrey800),
                  cellHeight: 24,
                ),
              ],
            ),
          );
        },
      ),
    );

    await Printing.layoutPdf(onLayout: (format) async => pdf.save());
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(30),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header (CekRiskAnalizView.axaml Parity)
          Row(
            children: [
              Container(
                width: 50,
                height: 50,
                decoration: BoxDecoration(
                  color: const Color(0x26F59E0B),
                  borderRadius: BorderRadius.circular(15),
                ),
                child: const Icon(CupertinoIcons.waveform_path_ecg, color: Color(0xFFF59E0B), size: 26),
              ),
              const SizedBox(width: 15),
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: const [
                  Text('Cari Risk Puanlama ve Analiz', style: TextStyle(color: Colors.white, fontSize: 26, fontWeight: FontWeight.bold)),
                  SizedBox(height: 2),
                  Text('Ödeme alışkanlıkları ve finansal geçmişe göre carilerinizin risk skorlarını takip edin.', style: TextStyle(color: Color(0xFF9CA3AF), fontSize: 13)),
                ],
              ),
            ],
          ),
          const SizedBox(height: 25),

          // 2-Column Content
          Expanded(
            child: _isLoading
                ? const Center(child: CircularProgressIndicator())
                : Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // Left: Risk List Table
                      Expanded(
                        child: Container(
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: const Color(0xFF161B22),
                            borderRadius: BorderRadius.circular(20),
                            border: Border.all(color: const Color(0xFF30363D)),
                          ),
                          child: SingleChildScrollView(
                            child: DataTable(
                              headingRowColor: MaterialStateProperty.all(const Color(0xFF0D1117)),
                              columns: const [
                                DataColumn(label: Text('Cari Ünvan', style: TextStyle(color: Colors.white70, fontWeight: FontWeight.bold))),
                                DataColumn(label: Text('Risk Skoru', style: TextStyle(color: Colors.white70, fontWeight: FontWeight.bold))),
                                DataColumn(label: Text('Durum', style: TextStyle(color: Colors.white70, fontWeight: FontWeight.bold))),
                              ],
                              rows: _riskListesi.map((item) {
                                return DataRow(
                                  cells: [
                                    DataCell(Text(item.cariUnvan, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold))),
                                    DataCell(
                                      Row(
                                        children: [
                                          SizedBox(
                                            width: 70,
                                            child: ClipRRect(
                                              borderRadius: BorderRadius.circular(2),
                                              child: LinearProgressIndicator(
                                                value: item.puan / 100,
                                                minHeight: 4,
                                                backgroundColor: const Color(0x20FFFFFF),
                                                valueColor: AlwaysStoppedAnimation<Color>(item.renk),
                                              ),
                                            ),
                                          ),
                                          const SizedBox(width: 10),
                                          Text(item.puan.toStringAsFixed(1), style: TextStyle(color: item.renk, fontWeight: FontWeight.bold)),
                                        ],
                                      ),
                                    ),
                                    DataCell(
                                      Container(
                                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
                                        decoration: BoxDecoration(color: item.renk, borderRadius: BorderRadius.circular(10)),
                                        child: Text(item.durum, style: const TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.bold)),
                                      ),
                                    ),
                                  ],
                                );
                              }).toList(),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 20),

                      // Right: Summary (350px width)
                      SizedBox(
                        width: 350,
                        child: Column(
                          children: [
                            // Card 1: Genel Portföy Riski
                            Container(
                              padding: const EdgeInsets.all(26),
                              decoration: BoxDecoration(
                                color: const Color(0xFF161B22),
                                borderRadius: BorderRadius.circular(20),
                                border: Border.all(color: const Color(0xFF30363D)),
                              ),
                              child: Column(
                                children: [
                                  const Text('GENEL PORTFÖY RİSKİ', style: TextStyle(color: Color(0xFF9CA3AF), fontSize: 13, fontWeight: FontWeight.bold)),
                                  const SizedBox(height: 20),
                                  Stack(
                                    alignment: Alignment.center,
                                    children: [
                                      SizedBox(
                                        width: 140,
                                        height: 140,
                                        child: CircularProgressIndicator(
                                          value: _genelRiskPuani / 100,
                                          strokeWidth: 10,
                                          backgroundColor: const Color(0x20FFFFFF),
                                          valueColor: const AlwaysStoppedAnimation<Color>(Color(0xFFF59E0B)),
                                        ),
                                      ),
                                      Column(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          Text(_genelRiskPuani.toStringAsFixed(1), style: const TextStyle(fontSize: 34, fontWeight: FontWeight.w900, color: Colors.white)),
                                          const Text('PUAN', style: TextStyle(color: Color(0xFF9CA3AF), fontSize: 11, fontWeight: FontWeight.bold)),
                                        ],
                                      ),
                                    ],
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(height: 20),

                            // Card 2: Yapay Zeka Analizi
                            Container(
                              padding: const EdgeInsets.all(24),
                              decoration: BoxDecoration(
                                color: const Color(0x10F59E0B),
                                borderRadius: BorderRadius.circular(20),
                                border: Border.all(color: const Color(0x30F59E0B)),
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: const [
                                      Icon(CupertinoIcons.lightbulb_fill, color: Color(0xFFF59E0B), size: 18),
                                      SizedBox(width: 8),
                                      Text('Yapay Zeka Analizi', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 14)),
                                    ],
                                  ),
                                  const SizedBox(height: 12),
                                  Text(_analizOzeti, style: const TextStyle(color: Color(0xFF9CA3AF), fontSize: 12, height: 1.5)),
                                  const SizedBox(height: 18),
                                  ElevatedButton(
                                    style: ElevatedButton.styleFrom(
                                      backgroundColor: const Color(0xFFF59E0B),
                                      foregroundColor: Colors.white,
                                      minimumSize: const Size(double.infinity, 42),
                                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                                    ),
                                    onPressed: _downloadRapor,
                                    child: const Text('DETAYLI RAPOR AL', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12)),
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
    );
  }
}

