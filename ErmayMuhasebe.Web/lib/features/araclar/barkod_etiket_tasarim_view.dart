import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';

import '../../core/models/app_models.dart';
import '../../core/services/supabase_service.dart';

// MASAÜSTÜ BİREBİR: BarkodTasarimView.axaml & BarkodTasarimViewModel.cs
class BarkodEtiketTasarimView extends StatefulWidget {
  final List<StokKart>? stoklar;

  const BarkodEtiketTasarimView({super.key, this.stoklar});

  @override
  State<BarkodEtiketTasarimView> createState() => _BarkodEtiketTasarimViewState();
}

class _BarkodEtiketTasarimViewState extends State<BarkodEtiketTasarimView> {
  final currencyFormat = NumberFormat.currency(locale: 'tr_TR', symbol: 'TL', decimalDigits: 2);

  List<StokKart> _stoklar = [];
  StokKart? _seciliStok;

  double _etiketGenislik = 50; // mm (Masaüstü default)
  double _etiketYukseklik = 30; // mm

  bool _showFiyat = true;
  bool _showStokAdi = true;
  bool _showBarkodNo = true;

  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    if (widget.stoklar != null && widget.stoklar!.isNotEmpty) {
      _stoklar = widget.stoklar!;
      _seciliStok = _stoklar.firstOrNull;
      _isLoading = false;
    } else {
      _loadData();
    }
  }

  Future<void> _loadData() async {
    setState(() => _isLoading = true);
    try {
      final list = await SupabaseService().fetchStoklar();
      if (mounted) {
        setState(() {
          _stoklar = list;
          _seciliStok = list.firstOrNull;
          _isLoading = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _yazdir() async {
    if (_seciliStok == null) return;

    final doc = pw.Document();
    final barcodeData = _seciliStok!.barkod.trim().isNotEmpty ? _seciliStok!.barkod.trim() : (_seciliStok!.kod.trim().isNotEmpty ? _seciliStok!.kod.trim() : '869000000000');

    doc.addPage(
      pw.Page(
        pageFormat: PdfPageFormat(_etiketGenislik * PdfPageFormat.mm, _etiketYukseklik * PdfPageFormat.mm, marginAll: 2 * PdfPageFormat.mm),
        build: (ctx) {
          return pw.Container(
            alignment: pw.Alignment.center,
            child: pw.Column(
              mainAxisAlignment: pw.MainAxisAlignment.center,
              crossAxisAlignment: pw.CrossAxisAlignment.center,
              children: [
                if (_showStokAdi)
                  pw.Text(
                    _seciliStok!.ad,
                    textAlign: pw.TextAlign.center,
                    style: pw.TextStyle(fontSize: 8, fontWeight: pw.FontWeight.bold),
                    maxLines: 2,
                  ),
                pw.SizedBox(height: 2),
                pw.Container(
                  height: 18,
                  width: (_etiketGenislik * 2.0).clamp(40.0, 150.0),
                  child: pw.BarcodeWidget(
                    barcode: pw.Barcode.code128(),
                    data: barcodeData,
                    drawText: false,
                  ),
                ),
                if (_showBarkodNo)
                  pw.Text(
                    barcodeData,
                    style: const pw.TextStyle(fontSize: 6),
                  ),
                if (_showFiyat) ...[
                  pw.SizedBox(height: 2),
                  pw.Text(
                    '${_seciliStok!.satisFiyati.toStringAsFixed(2)} TL',
                    style: pw.TextStyle(fontSize: 9, fontWeight: pw.FontWeight.bold),
                  ),
                ],
              ],
            ),
          );
        },
      ),
    );

    await Printing.layoutPdf(
      onLayout: (format) async => doc.save(),
      name: 'Barkod_${_seciliStok!.kod}.pdf',
    );
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      color: const Color(0xFF0D1117), // BackgroundBrush
      padding: const EdgeInsets.all(30),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Header (BarkodTasarimView.axaml Row 0)
          Row(
            children: [
              Container(
                width: 50,
                height: 50,
                decoration: BoxDecoration(
                  color: const Color(0x266366F1),
                  borderRadius: BorderRadius.circular(15),
                ),
                child: const Icon(CupertinoIcons.barcode_viewfinder, color: Color(0xFF6366F1), size: 26),
              ),
              const SizedBox(width: 15),
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: const [
                  Text(
                    'Barkod ve Etiket Tasarımcısı',
                    style: TextStyle(color: Colors.white, fontSize: 28, fontWeight: FontWeight.bold),
                  ),
                  SizedBox(height: 2),
                  Text(
                    'Ürünleriniz için profesyonel barkod etiketleri tasarlayın ve yazdırın.',
                    style: TextStyle(color: Color(0xFF9CA3AF), fontSize: 15),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 25),

          // Main Layout (Grid Row 1: 350, *)
          Expanded(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // Sol Kolon: Settings (350px)
                Container(
                  width: 350,
                  padding: const EdgeInsets.all(25),
                  decoration: BoxDecoration(
                    color: const Color(0xFF161B22), // PanelBrush
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: const Color(0x22FFFFFF)),
                  ),
                  child: SingleChildScrollView(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        const Text(
                          'Etiket Ayarları',
                          style: TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.bold),
                        ),
                        const SizedBox(height: 20),

                        // Ürün Seçimi
                        const Text('Ürün Seçimi', style: TextStyle(color: Color(0xFF9CA3AF), fontSize: 13)),
                        const SizedBox(height: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 12),
                          decoration: BoxDecoration(
                            color: const Color(0xFF0D1117),
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(color: const Color(0xFF30363D)),
                          ),
                          child: DropdownButtonHideUnderline(
                            child: DropdownButton<StokKart>(
                              value: _seciliStok,
                              dropdownColor: const Color(0xFF161B22),
                              isExpanded: true,
                              hint: const Text('Ürün Seçin...', style: TextStyle(color: Colors.white38, fontSize: 13)),
                              style: const TextStyle(color: Colors.white, fontSize: 13),
                              items: _stoklar.map((s) {
                                return DropdownMenuItem(
                                  value: s,
                                  child: Text('${s.ad} (${s.kod})', overflow: TextOverflow.ellipsis),
                                );
                              }).toList(),
                              onChanged: (val) => setState(() => _seciliStok = val),
                            ),
                          ),
                        ),
                        const SizedBox(height: 20),

                        Container(height: 1, color: const Color(0x15FFFFFF)),
                        const SizedBox(height: 20),

                        // Genişlik & Yükseklik (mm)
                        Row(
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  const Text('Genişlik (mm)', style: TextStyle(color: Color(0xFF9CA3AF), fontSize: 13)),
                                  const SizedBox(height: 8),
                                  Row(
                                    children: [
                                      IconButton(
                                        padding: EdgeInsets.zero,
                                        constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
                                        icon: const Icon(CupertinoIcons.minus_circle, color: Colors.white54, size: 20),
                                        onPressed: () {
                                          if (_etiketGenislik > 20) setState(() => _etiketGenislik -= 5);
                                        },
                                      ),
                                      Text('${_etiketGenislik.toInt()} mm', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 13)),
                                      IconButton(
                                        padding: EdgeInsets.zero,
                                        constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
                                        icon: const Icon(CupertinoIcons.plus_circle, color: Colors.white54, size: 20),
                                        onPressed: () {
                                          if (_etiketGenislik < 150) setState(() => _etiketGenislik += 5);
                                        },
                                      ),
                                    ],
                                  ),
                                ],
                              ),
                            ),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  const Text('Yükseklik (mm)', style: TextStyle(color: Color(0xFF9CA3AF), fontSize: 13)),
                                  const SizedBox(height: 8),
                                  Row(
                                    children: [
                                      IconButton(
                                        padding: EdgeInsets.zero,
                                        constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
                                        icon: const Icon(CupertinoIcons.minus_circle, color: Colors.white54, size: 20),
                                        onPressed: () {
                                          if (_etiketYukseklik > 15) setState(() => _etiketYukseklik -= 5);
                                        },
                                      ),
                                      Text('${_etiketYukseklik.toInt()} mm', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 13)),
                                      IconButton(
                                        padding: EdgeInsets.zero,
                                        constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
                                        icon: const Icon(CupertinoIcons.plus_circle, color: Colors.white54, size: 20),
                                        onPressed: () {
                                          if (_etiketYukseklik < 100) setState(() => _etiketYukseklik += 5);
                                        },
                                      ),
                                    ],
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 20),

                        Container(height: 1, color: const Color(0x15FFFFFF)),
                        const SizedBox(height: 15),

                        // Görünürlük Checkboxları
                        const Text('Görünürlük', style: TextStyle(color: Color(0xFF9CA3AF), fontSize: 13)),
                        const SizedBox(height: 8),
                        CheckboxListTile(
                          contentPadding: EdgeInsets.zero,
                          dense: true,
                          title: const Text('Ürün Adı Göster', style: TextStyle(color: Colors.white, fontSize: 13)),
                          value: _showStokAdi,
                          activeColor: const Color(0xFF6366F1),
                          onChanged: (val) => setState(() => _showStokAdi = val ?? true),
                        ),
                        CheckboxListTile(
                          contentPadding: EdgeInsets.zero,
                          dense: true,
                          title: const Text('Fiyat Göster', style: TextStyle(color: Colors.white, fontSize: 13)),
                          value: _showFiyat,
                          activeColor: const Color(0xFF6366F1),
                          onChanged: (val) => setState(() => _showFiyat = val ?? true),
                        ),
                        CheckboxListTile(
                          contentPadding: EdgeInsets.zero,
                          dense: true,
                          title: const Text('Barkod No Göster', style: TextStyle(color: Colors.white, fontSize: 13)),
                          value: _showBarkodNo,
                          activeColor: const Color(0xFF6366F1),
                          onChanged: (val) => setState(() => _showBarkodNo = val ?? true),
                        ),
                        const SizedBox(height: 25),

                        // YAZDIR Butonu
                        SizedBox(
                          height: 50,
                          child: ElevatedButton.icon(
                            onPressed: _seciliStok == null ? null : _yazdir,
                            style: ElevatedButton.styleFrom(
                              backgroundColor: const Color(0xFF6366F1),
                              foregroundColor: Colors.white,
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                              elevation: 0,
                            ),
                            icon: const Icon(CupertinoIcons.printer_fill, size: 18),
                            label: const Text('YAZDIR', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14, letterSpacing: 0.5)),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(width: 25),

                // Sağ Kolon: Preview Panel (BarkodTasarimView.axaml Column 1)
                Expanded(
                  child: Container(
                    padding: const EdgeInsets.all(40),
                    decoration: BoxDecoration(
                      color: const Color(0xFF161B22),
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(color: const Color(0x22FFFFFF)),
                    ),
                    child: Stack(
                      children: [
                        const Align(
                          alignment: Alignment.topCenter,
                          child: Text(
                            'ÖNİZLEME',
                            style: TextStyle(color: Color(0x40FFFFFF), fontWeight: FontWeight.bold, fontSize: 16, letterSpacing: 2),
                          ),
                        ),
                        Center(
                          child: Container(
                            // 1 mm = 3.78 px (Converter={StaticResource MathMultiplyConverter})
                            width: (_etiketGenislik * 3.78).clamp(120.0, 500.0),
                            height: (_etiketYukseklik * 3.78).clamp(80.0, 320.0),
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              color: Colors.white,
                              borderRadius: BorderRadius.circular(6),
                              boxShadow: const [
                                BoxShadow(
                                  color: Color(0x40000000),
                                  blurRadius: 30,
                                  offset: Offset(0, 10),
                                ),
                              ],
                            ),
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              crossAxisAlignment: CrossAxisAlignment.center,
                              children: [
                                if (_showStokAdi)
                                  Text(
                                    _seciliStok?.ad ?? 'Ürün Adı Buraya Gelecek',
                                    style: const TextStyle(color: Colors.black, fontSize: 13, fontWeight: FontWeight.bold),
                                    textAlign: TextAlign.center,
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                const SizedBox(height: 6),

                                // Barkod Şeritleri Simülasyonu
                                Container(
                                  height: 32,
                                  width: 140,
                                  padding: const EdgeInsets.symmetric(horizontal: 4),
                                  child: Row(
                                    mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                                    children: List.generate(
                                      24,
                                      (i) => Container(
                                        width: (i % 3 == 0) ? 3 : (i % 2 == 0 ? 2 : 1),
                                        color: Colors.black,
                                      ),
                                    ),
                                  ),
                                ),
                                if (_showBarkodNo)
                                  Text(
                                    (_seciliStok?.barkod.isNotEmpty ?? false)
                                        ? _seciliStok!.barkod
                                        : ((_seciliStok?.kod.isNotEmpty ?? false) ? _seciliStok!.kod : '869000000000'),
                                    style: const TextStyle(color: Colors.black, fontSize: 9, fontFamily: 'monospace'),
                                  ),

                                if (_showFiyat) ...[
                                  const SizedBox(height: 6),
                                  Text(
                                    '${_seciliStok != null ? currencyFormat.format(_seciliStok!.satisFiyati) : '0.00 TL'}',
                                    style: const TextStyle(color: Colors.black, fontSize: 16, fontWeight: FontWeight.w900),
                                  ),
                                ],
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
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
