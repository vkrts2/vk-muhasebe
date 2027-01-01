import 'dart:typed_data';

import 'package:flutter/foundation.dart';
import 'package:intl/intl.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';

import '../models/app_models.dart';
import 'quest_pdf_api_service.dart';

class PdfReportGenerator {
  static final currencyFormat = NumberFormat.currency(
    locale: 'tr_TR',
    symbol: '₺',
    decimalDigits: 2,
  );
  static final dateFormat = DateFormat('dd.MM.yyyy');

  static Future<Uint8List> generateReportPdf({
    String? reportTitle,
    String? category,
    FirmaProfili? firma,
    List<String>? headers,
    List<List<String>>? rows,
    Map<String, String>? summaryItems,
    String? dateRangeText,
    String? cariText,
    dynamic template,
    DateTime? startDate,
    DateTime? endDate,
    List<Fatura>? faturalar,
    List<CariKart>? cariler,
    List<StokKart>? stoklar,
    List<CekSenet>? cekler,
    List<KasaBankaHesap>? hesaplar,
    PdfPageFormat? pageFormat,
  }) async {
    final title = reportTitle ?? (template != null ? template.title.toString() : 'Rapor');
    final cat = category ?? (template != null ? template.category.toString() : 'Genel');
    final company = firma ?? FirmaProfili();
    
    pw.Font regularFont;
    pw.Font boldFont;
    try {
      regularFont = await PdfGoogleFonts.robotoRegular();
      boldFont = await PdfGoogleFonts.robotoBold();
    } catch (_) {
      regularFont = pw.Font.helvetica();
      boldFont = pw.Font.helveticaBold();
    }

    List<String> tableHeaders;
    List<List<String>> tableRows;

    if (headers != null && rows != null) {
      tableHeaders = headers;
      tableRows = rows;
    } else if (cat.toLowerCase().contains('cari') && cariler != null && cariler.isNotEmpty) {
      tableHeaders = ['Cari Kodu', 'Ünvan', 'Yetkili', 'Borç (₺)', 'Alacak (₺)', 'Bakiye (₺)'];
      tableRows = cariler.map((c) => [
        c.kod.isNotEmpty ? c.kod : '-',
        c.unvan,
        c.yetkili.isNotEmpty ? c.yetkili : '-',
        currencyFormat.format(c.borc),
        currencyFormat.format(c.alacak),
        currencyFormat.format(c.bakiye),
      ]).toList();
    } else if (cat.toLowerCase().contains('stok') && stoklar != null && stoklar.isNotEmpty) {
      tableHeaders = ['Stok Kodu', 'Ürün Adı', 'Birim', 'Mevcut Miktar', 'Alış Fiyatı (₺)', 'Satış Fiyatı (₺)'];
      tableRows = stoklar.map((s) => [
        s.kod.isNotEmpty ? s.kod : '-',
        s.ad,
        s.birim,
        s.miktar.toStringAsFixed(2),
        currencyFormat.format(s.alisFiyati),
        currencyFormat.format(s.satisFiyati),
      ]).toList();
    } else if (faturalar != null && faturalar.isNotEmpty) {
      tableHeaders = ['Evrak No', 'Tarih', 'İşlem / Cari', 'Genel Toplam (₺)'];
      tableRows = faturalar.map((f) => [
        f.faturaNo,
        dateFormat.format(f.tarih),
        '${f.tur} - ${f.cariUnvan}',
        currencyFormat.format(f.genelToplam),
      ]).toList();
    } else {
      tableHeaders = headers ?? ['İşlem / Kayıt', 'Tarih', 'Açıklama', 'Tutar (₺)'];
      tableRows = rows ?? <List<String>>[];
    }

    // --- QUESTPDF BİREBİR MOTOR ENTEGRASYONU ---
    try {
      final questBytes = await QuestPdfApiService.generateGeneric(
        title: title,
        headers: tableHeaders,
        rows: tableRows,
        subtitle: cat,
      );
      if (questBytes != null && questBytes.isNotEmpty) {
        return questBytes;
      }
    } catch (e) {
      debugPrint('[PdfReportGenerator] QuestPDF generic fallback: $e');
    }

    final pdf = pw.Document();

    pdf.addPage(
      pw.MultiPage(
        pageFormat: pageFormat ?? PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(32),
        theme: pw.ThemeData.withFont(base: regularFont, bold: boldFont),
        header: (context) =>
            _buildHeader(company, title, dateRangeText, cariText),
        footer: (context) => _buildFooter(context),
        build: (context) => [
          pw.SizedBox(height: 12),
          // Data Table
          pw.TableHelper.fromTextArray(
            headers: tableHeaders,
            data: tableRows,
            headerStyle: pw.TextStyle(
              fontSize: 10,
              fontWeight: pw.FontWeight.bold,
              color: PdfColors.white,
            ),
            headerDecoration: const pw.BoxDecoration(
              color: PdfColor.fromInt(0xFF1E293B),
            ),
            rowDecoration: const pw.BoxDecoration(
              border: pw.Border(
                bottom: pw.BorderSide(color: PdfColors.grey300, width: 0.5),
              ),
            ),
            cellStyle: const pw.TextStyle(fontSize: 9),
            cellAlignment: pw.Alignment.centerLeft,
            cellAlignments: {
              for (int i = 0; i < tableHeaders.length; i++)
                if (tableHeaders[i].contains('₺') ||
                    tableHeaders[i].contains('Tutar') ||
                    tableHeaders[i].contains('Bakiye') ||
                    tableHeaders[i].contains('Borç') ||
                    tableHeaders[i].contains('Alacak') ||
                    tableHeaders[i].contains('Miktar'))
                  i: pw.Alignment.centerRight,
            },
            cellPadding: const pw.EdgeInsets.symmetric(
              vertical: 5,
              horizontal: 6,
            ),
          ),
          if (summaryItems != null && summaryItems.isNotEmpty) ...[
            pw.SizedBox(height: 16),
            pw.Align(
              alignment: pw.Alignment.centerRight,
              child: pw.Container(
                width: 250,
                padding: const pw.EdgeInsets.all(10),
                decoration: pw.BoxDecoration(
                  color: const PdfColor.fromInt(0xFFF8FAFC),
                  borderRadius: pw.BorderRadius.circular(6),
                  border: pw.Border.all(color: PdfColors.grey300),
                ),
                child: pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.stretch,
                  children: summaryItems.entries.map((e) {
                    final isTotal =
                        e.key.toLowerCase().contains('toplam') ||
                        e.key.toLowerCase().contains('net');
                    return pw.Padding(
                      padding: const pw.EdgeInsets.symmetric(vertical: 2),
                      child: pw.Row(
                        mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                        children: [
                          pw.Text(
                            e.key,
                            style: pw.TextStyle(
                              fontSize: isTotal ? 10 : 9,
                              fontWeight: isTotal
                                  ? pw.FontWeight.bold
                                  : pw.FontWeight.normal,
                            ),
                          ),
                          pw.Text(
                            e.value,
                            style: pw.TextStyle(
                              fontSize: isTotal ? 10 : 9,
                              fontWeight: isTotal
                                  ? pw.FontWeight.bold
                                  : pw.FontWeight.normal,
                              color: isTotal
                                  ? const PdfColor.fromInt(0xFF0F172A)
                                  : PdfColors.black,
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
        ],
      ),
    );

    return pdf.save();
  }

  static Future<Uint8List> generateCariEkstrePdf({
    required CariKart cari,
    required List<CariHareket> hareketler,
    FirmaProfili? firma,
    DateTime? baslangic,
    DateTime? bitis,
  }) async {
    final company = firma ?? FirmaProfili();

    // QuestPDF Birebir Ekstre Motoru
    try {
      final questBytes = await QuestPdfApiService.generateCariEkstre(
        cari,
        hareketler,
      );
      if (questBytes != null && questBytes.isNotEmpty) {
        return questBytes;
      }
    } catch (e) {
      debugPrint('[PdfReportGenerator] QuestPDF ekstre fallback: $e');
    }

    final dateRange = (baslangic != null && bitis != null)
        ? '${dateFormat.format(baslangic)} - ${dateFormat.format(bitis)}'
        : 'Tüm Zamanlar';

    double topBorc = 0;
    double topAlacak = 0;
    for (final h in hareketler) {
      topBorc += h.borc;
      topAlacak += h.alacak;
    }
    final netBakiye = topBorc - topAlacak;

    final rows = hareketler.map((h) => [
      dateFormat.format(h.tarih),
      h.islemTuru,
      h.evrakNo,
      h.aciklama,
      h.borc > 0 ? currencyFormat.format(h.borc) : '-',
      h.alacak > 0 ? currencyFormat.format(h.alacak) : '-',
      currencyFormat.format(h.bakiye),
    ]).toList();

    return generateReportPdf(
      reportTitle: 'HESAP EKSTRESİ',
      category: 'Cari Hesap',
      firma: company,
      dateRangeText: dateRange,
      cariText: '${cari.unvan} (${cari.kod})',
      headers: ['Tarih', 'İşlem Türü', 'Evrak No', 'Açıklama', 'Borç (₺)', 'Alacak (₺)', 'Bakiye (₺)'],
      rows: rows,
      summaryItems: {
        'Toplam Borç': currencyFormat.format(topBorc),
        'Toplam Alacak': currencyFormat.format(topAlacak),
        'Net Bakiye': currencyFormat.format(netBakiye),
        'Bakiye Durumu': netBakiye > 0 ? 'BORÇLU (Alacağımız Var)' : (netBakiye < 0 ? 'ALACAKLI (Borcumuz Var)' : 'KAPALI (Bakiye 0)'),
      },
    );
  }

  static Future<Uint8List> generateCariYaslandirmaPdf({
    required List<CariKart> cariler,
    FirmaProfili? firma,
  }) async {
    final company = firma ?? FirmaProfili();
    final rows = cariler.map((c) {
      final b = c.bakiye;
      return [
        c.kod,
        c.unvan,
        c.grup,
        currencyFormat.format(b > 0 ? b : 0),
        currencyFormat.format(b < 0 ? -b : 0),
        currencyFormat.format(b),
        b > 0 ? 'Borçlu' : (b < 0 ? 'Alacaklı' : 'Sıfır'),
      ];
    }).toList();

    double topBorc = cariler.fold(0.0, (acc, c) => acc + (c.bakiye > 0 ? c.bakiye : 0));
    double topAlacak = cariler.fold(0.0, (acc, c) => acc + (c.bakiye < 0 ? -c.bakiye : 0));

    return generateReportPdf(
      reportTitle: 'CARİ YAŞLANDIRMA VE BAKİYE ANALİZİ',
      category: 'Cari Risk ve Yaşlandırma',
      firma: company,
      headers: ['Cari Kodu', 'Ünvan', 'Grubu', 'Müşteri Borcu', 'Tedarikçi Alacağı', 'Net Bakiye', 'Durum'],
      rows: rows,
      summaryItems: {
        'Toplam Müşteri Alacaklarımız': currencyFormat.format(topBorc),
        'Toplam Tedarikçi Borçlarımız': currencyFormat.format(topAlacak),
        'Genel Cari Net Dengesi': currencyFormat.format(topBorc - topAlacak),
      },
    );
  }

  static Future<Uint8List> generateStokListesiPdf({
    required List<StokKart> stoklar,
    FirmaProfili? firma,
  }) async {
    final company = firma ?? FirmaProfili();

    // QuestPDF Birebir Stok Listesi Motoru
    try {
      final questBytes = await QuestPdfApiService.generateStokList(
        stoklar,
      );
      if (questBytes != null && questBytes.isNotEmpty) {
        return questBytes;
      }
    } catch (e) {
      debugPrint('[PdfReportGenerator] QuestPDF stok-list fallback: $e');
    }

    final rows = stoklar.map((s) => [
      s.stokKodu,
      s.stokAdi,
      s.barkod,
      s.kategori,
      s.birim,
      currencyFormat.format(s.alisFiyati),
      currencyFormat.format(s.satisFiyati),
      '%${s.kdvOrani.toStringAsFixed(0)}',
      s.miktar.toStringAsFixed(2),
      currencyFormat.format(s.miktar * s.satisFiyati),
    ]).toList();

    double toplamEnvanterDegeri = stoklar.fold(0.0, (acc, s) => acc + (s.miktar * s.alisFiyati));
    double toplamSatisDegeri = stoklar.fold(0.0, (acc, s) => acc + (s.miktar * s.satisFiyati));

    return generateReportPdf(
      reportTitle: 'TOPLU STOK RAPORU',
      category: 'Stok Yönetimi',
      firma: company,
      pageFormat: PdfPageFormat.a4.landscape,
      headers: ['Kod', 'Stok Adı', 'Barkod', 'Grup', 'Birim', 'Alış (₺)', 'Satış (₺)', 'KDV', 'Mevcut', 'Toplam Değer'],
      rows: rows,
      summaryItems: {
        'Toplam Stok Kalemi': '${stoklar.length} Adet',
        'Toplam Maliyet Değeri (Alış)': currencyFormat.format(toplamEnvanterDegeri),
        'Toplam Piyasa Değeri (Satış)': currencyFormat.format(toplamSatisDegeri),
      },
    );
  }

  static Future<Uint8List> generateStokHareketleriPdf({
    required StokKart stok,
    required List<StokHareket> hareketler,
    FirmaProfili? firma,
  }) async {
    final company = firma ?? FirmaProfili();

    // QuestPDF Birebir Stok Hareketleri Motoru
    try {
      final questBytes = await QuestPdfApiService.generateStokHareket(
        stok,
        hareketler,
      );
      if (questBytes != null && questBytes.isNotEmpty) {
        return questBytes;
      }
    } catch (e) {
      debugPrint('[PdfReportGenerator] QuestPDF stok-hareket fallback: $e');
    }

    final rows = hareketler.map((h) => [
      dateFormat.format(h.tarih),
      h.islemTuru,
      h.evrakNo,
      h.aciklama,
      h.giren > 0 ? h.giren.toStringAsFixed(2) : '-',
      h.cikan > 0 ? h.cikan.toStringAsFixed(2) : '-',
      h.kalanMiktar.toStringAsFixed(2),
    ]).toList();

    double topGiren = hareketler.fold(0.0, (acc, h) => acc + h.giren);
    double topCikan = hareketler.fold(0.0, (acc, h) => acc + h.cikan);

    return generateReportPdf(
      reportTitle: 'STOK HAREKET RAPORU',
      category: 'Stok Hareket',
      firma: company,
      cariText: '${stok.stokAdi} (${stok.stokKodu}) - Kategori: ${stok.kategori}',
      headers: ['Tarih', 'İşlem Türü', 'Evrak No', 'Açıklama', 'Giriş', 'Çıkış', 'Kalan Stok'],
      rows: rows,
      summaryItems: {
        'Toplam Giriş Miktarı': '${topGiren.toStringAsFixed(2)} ${stok.birim}',
        'Toplam Çıkış Miktarı': '${topCikan.toStringAsFixed(2)} ${stok.birim}',
        'Mevcut Kalan Miktar': '${stok.miktar.toStringAsFixed(2)} ${stok.birim}',
      },
    );
  }

  static pw.Widget _buildHeader(
    FirmaProfili firma,
    String reportTitle,
    String? dateRangeText,
    String? cariText,
  ) {
    return pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      children: [
        pw.Row(
          mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          children: [
            pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                pw.Text(
                  firma.unvan.isNotEmpty
                      ? firma.unvan
                      : 'ERMAY TİCARET VE SANAYİ',
                  style: pw.TextStyle(
                    fontSize: 13,
                    fontWeight: pw.FontWeight.bold,
                    color: const PdfColor.fromInt(0xFF0F172A),
                  ),
                ),
                pw.SizedBox(height: 2),
                pw.Text(
                  'V.D: ${firma.vergiDairesi} - V.No: ${firma.vergiNo}  |  Tel: ${firma.telefon}',
                  style: const pw.TextStyle(
                    fontSize: 8,
                    color: PdfColors.grey700,
                  ),
                ),
                if (firma.adres.isNotEmpty)
                  pw.Text(
                    firma.adres,
                    style: const pw.TextStyle(
                      fontSize: 8,
                      color: PdfColors.grey700,
                    ),
                  ),
              ],
            ),
            pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.end,
              children: [
                pw.Text(
                  reportTitle,
                  style: pw.TextStyle(
                    fontSize: 15,
                    fontWeight: pw.FontWeight.bold,
                    color: const PdfColor.fromInt(0xFF0284C7),
                  ),
                ),
                pw.SizedBox(height: 2),
                pw.Text(
                  'Rapor Tarihi: ${dateFormat.format(DateTime.now())} ${DateFormat('HH:mm').format(DateTime.now())}',
                  style: const pw.TextStyle(
                    fontSize: 8,
                    color: PdfColors.grey600,
                  ),
                ),
                if (dateRangeText != null && dateRangeText.isNotEmpty)
                  pw.Text(
                    'Dönem: $dateRangeText',
                    style: pw.TextStyle(
                      fontSize: 8,
                      fontWeight: pw.FontWeight.bold,
                    ),
                  ),
                if (cariText != null && cariText.isNotEmpty)
                  pw.Text(
                    'Cari: $cariText',
                    style: pw.TextStyle(
                      fontSize: 8,
                      fontWeight: pw.FontWeight.bold,
                    ),
                  ),
              ],
            ),
          ],
        ),
        pw.SizedBox(height: 8),
        pw.Divider(thickness: 1, color: const PdfColor.fromInt(0xFF0284C7)),
      ],
    );
  }

  static pw.Widget _buildFooter(pw.Context context) {
    return pw.Container(
      alignment: pw.Alignment.centerRight,
      margin: const pw.EdgeInsets.only(top: 10),
      child: pw.Row(
        mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
        children: [
          pw.Text(
            'Ermay Muhasebe 2026 Kurumsal Raporlama Sistemi',
            style: const pw.TextStyle(fontSize: 8, color: PdfColors.grey500),
          ),
          pw.Text(
            'Sayfa ${context.pageNumber} / ${context.pagesCount}',
            style: const pw.TextStyle(fontSize: 8, color: PdfColors.grey600),
          ),
        ],
      ),
    );
  }

  // =========================================================================
  // KURUMSAL FATURA / E-ARŞİV BELGE BASKI MOTORU (QuestPDF Birebir Counterpart)
  // =========================================================================
  static Future<Uint8List> generateFaturaDocumentPdf({
    required Fatura fatura,
    required List<FaturaDetay> detaylar,
    FirmaProfili? firma,
    CariKart? cari,
  }) async {
    final company = firma ?? FirmaProfili();

    // QuestPDF Birebir Fatura Motoru
    try {
      final questBytes = await QuestPdfApiService.generateFatura(
        fatura,
        detaylar,
      );
      if (questBytes != null && questBytes.isNotEmpty) {
        return questBytes;
      }
    } catch (e) {
      debugPrint('[PdfReportGenerator] QuestPDF fatura fallback: $e');
    }

    final pdf = pw.Document();
    final regularFont = await PdfGoogleFonts.robotoRegular();
    final boldFont = await PdfGoogleFonts.robotoBold();

    final isSatis = fatura.tur.toLowerCase().contains('sat');
    final docTitle = isSatis ? 'SATIŞ FATURASI' : 'ALIŞ FATURASI';

    pdf.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(28),
        theme: pw.ThemeData.withFont(base: regularFont, bold: boldFont),
        header: (context) => _buildDocumentHeader(
          company: company,
          docTitle: docTitle,
          docNo: fatura.faturaNo,
          tarih: fatura.tarih,
          vadeTarihi: fatura.vadeTarihi,
          odemeSekli: fatura.odemeSekli,
        ),
        footer: (context) => _buildFooter(context),
        build: (context) => [
          pw.SizedBox(height: 10),
          // Cari Bilgileri Kutusu
          _buildCariBox(
            unvan: fatura.cariUnvan,
            yetkili: cari?.yetkili ?? '',
            vergiDairesi: cari?.vergiDairesi ?? '',
            vergiNo: cari?.vergiNo ?? cari?.tcNo ?? '',
            adres: cari?.adres ?? '',
            ilIlce: '${cari?.ilce ?? ''} ${cari?.il ?? ''}'.trim(),
            telefon: cari?.telefon ?? '',
          ),
          pw.SizedBox(height: 14),

          // Kalemler Tablosu
          pw.TableHelper.fromTextArray(
            headers: [
              'No',
              'Stok Kodu',
              'Mal / Hizmet Açıklaması',
              'Miktar',
              'Birim',
              'Birim Fiyat',
              'İsk %',
              'KDV %',
              'Tutar'
            ],
            data: List.generate(detaylar.length, (idx) {
              final d = detaylar[idx];
              return [
                '${idx + 1}',
                d.stokKodu.isNotEmpty ? d.stokKodu : '-',
                d.stokAdi,
                d.miktar.toStringAsFixed(2),
                d.birim,
                currencyFormat.format(d.birimFiyat),
                d.iskontoOrani > 0 ? '%${d.iskontoOrani.toStringAsFixed(0)}' : '-',
                '%${d.kdvOrani}',
                currencyFormat.format(d.toplamTutar),
              ];
            }),
            headerStyle: pw.TextStyle(fontSize: 8.5, fontWeight: pw.FontWeight.bold, color: PdfColors.white),
            headerDecoration: const pw.BoxDecoration(color: PdfColor.fromInt(0xFF1E293B)),
            rowDecoration: const pw.BoxDecoration(
              border: pw.Border(bottom: pw.BorderSide(color: PdfColors.grey300, width: 0.5)),
            ),
            cellStyle: const pw.TextStyle(fontSize: 8),
            cellAlignment: pw.Alignment.centerLeft,
            cellAlignments: {
              0: pw.Alignment.center,
              3: pw.Alignment.centerRight,
              4: pw.Alignment.center,
              5: pw.Alignment.centerRight,
              6: pw.Alignment.center,
              7: pw.Alignment.center,
              8: pw.Alignment.centerRight,
            },
          ),
          pw.SizedBox(height: 14),

          // Alt Toplamlar ve Yazı ile Tutar Bölümü
          pw.Row(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              // Sol Alan: Yazı ile tutar & Kaşe İmza
              pw.Expanded(
                flex: 55,
                child: pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.start,
                  children: [
                    pw.Container(
                      padding: const pw.EdgeInsets.all(8),
                      decoration: pw.BoxDecoration(
                        color: const PdfColor.fromInt(0xFFF8FAFC),
                        border: pw.Border.all(color: PdfColors.grey300, width: 0.8),
                        borderRadius: pw.BorderRadius.circular(6),
                      ),
                      child: pw.Column(
                        crossAxisAlignment: pw.CrossAxisAlignment.start,
                        children: [
                          pw.Text(
                            'YALNIZ: ${yaziylaTutar(fatura.odenecekTutar > 0 ? fatura.odenecekTutar : fatura.genelToplam)}',
                            style: pw.TextStyle(fontSize: 8, fontWeight: pw.FontWeight.bold, color: const PdfColor.fromInt(0xFF0F172A)),
                          ),
                          if (fatura.aciklama.isNotEmpty) ...[
                            pw.SizedBox(height: 4),
                            pw.Text('Not: ${fatura.aciklama}', style: const pw.TextStyle(fontSize: 7.5, color: PdfColors.grey700)),
                          ],
                        ],
                      ),
                    ),
                    pw.SizedBox(height: 20),
                    pw.Row(
                      mainAxisAlignment: pw.MainAxisAlignment.spaceAround,
                      children: [
                        pw.Column(
                          children: [
                            pw.Text('Teslim Eden', style: pw.TextStyle(fontSize: 8, fontWeight: pw.FontWeight.bold)),
                            pw.SizedBox(height: 25),
                            pw.Text('İmza / Kaşe', style: const pw.TextStyle(fontSize: 7, color: PdfColors.grey600)),
                          ],
                        ),
                        pw.Column(
                          children: [
                            pw.Text('Teslim Alan', style: pw.TextStyle(fontSize: 8, fontWeight: pw.FontWeight.bold)),
                            pw.SizedBox(height: 25),
                            pw.Text('İmza / Kaşe', style: const pw.TextStyle(fontSize: 7, color: PdfColors.grey600)),
                          ],
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              pw.SizedBox(width: 16),

              // Sağ Alan: Matrah ve Toplamlar Kutusu
              pw.Expanded(
                flex: 45,
                child: pw.Container(
                  padding: const pw.EdgeInsets.all(10),
                  decoration: pw.BoxDecoration(
                    border: pw.Border.all(color: PdfColors.grey400, width: 0.8),
                    borderRadius: pw.BorderRadius.circular(6),
                  ),
                  child: pw.Column(
                    children: [
                      _buildSummaryRow('Ara Toplam', currencyFormat.format(fatura.araToplam)),
                      if (fatura.iskontoToplam > 0)
                        _buildSummaryRow('Toplam İskonto', '-${currencyFormat.format(fatura.iskontoToplam)}', color: PdfColors.red700),
                      _buildSummaryRow('KDV Toplamı', currencyFormat.format(fatura.kdvToplam)),
                      if (fatura.tevkifatToplam > 0)
                        _buildSummaryRow('Tevkifat Tutarı', '-${currencyFormat.format(fatura.tevkifatToplam)}', color: PdfColors.amber800),
                      pw.Divider(thickness: 1, color: const PdfColor.fromInt(0xFF0284C7)),
                      _buildSummaryRow(
                        'GENEL TOPLAM',
                        currencyFormat.format(fatura.odenecekTutar > 0 ? fatura.odenecekTutar : fatura.genelToplam),
                        isBold: true,
                        fontSize: 11,
                        color: const PdfColor.fromInt(0xFF0284C7),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );

    return pdf.save();
  }

  // =========================================================================
  // KURUMSAL SİPARİŞ BELGE BASKI MOTORU
  // =========================================================================
  static Future<Uint8List> generateSiparisDocumentPdf({
    required Siparis siparis,
    required List<SiparisDetay> detaylar,
    FirmaProfili? firma,
    CariKart? cari,
  }) async {
    final company = firma ?? FirmaProfili();

    // QuestPDF Birebir Sipariş Motoru
    try {
      final questBytes = await QuestPdfApiService.generateSiparis(
        siparis,
        detaylar,
        cari: cari,
      );
      if (questBytes != null && questBytes.isNotEmpty) {
        return questBytes;
      }
    } catch (e) {
      debugPrint('[PdfReportGenerator] QuestPDF siparis fallback: $e');
    }

    final pdf = pw.Document();
    final regularFont = await PdfGoogleFonts.robotoRegular();
    final boldFont = await PdfGoogleFonts.robotoBold();

    pdf.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(28),
        theme: pw.ThemeData.withFont(base: regularFont, bold: boldFont),
        header: (context) => _buildDocumentHeader(
          company: company,
          docTitle: 'SİPARİŞ FORMU',
          docNo: siparis.siparisNo,
          tarih: siparis.tarih,
          vadeTarihi: siparis.teslimTarihi,
          odemeSekli: siparis.durum,
        ),
        footer: (context) => _buildFooter(context),
        build: (context) => [
          pw.SizedBox(height: 10),
          _buildCariBox(
            unvan: siparis.cariUnvan,
            yetkili: cari?.yetkili ?? '',
            vergiDairesi: cari?.vergiDairesi ?? '',
            vergiNo: cari?.vergiNo ?? '',
            adres: cari?.adres ?? '',
            ilIlce: '${cari?.ilce ?? ''} ${cari?.il ?? ''}'.trim(),
            telefon: cari?.telefon ?? '',
          ),
          pw.SizedBox(height: 14),
          pw.TableHelper.fromTextArray(
            headers: ['No', 'Stok Kodu', 'Ürün / Hizmet', 'Miktar', 'Birim', 'Birim Fiyat', 'KDV %', 'Tutar'],
            data: List.generate(detaylar.length, (idx) {
              final d = detaylar[idx];
              return [
                '${idx + 1}',
                d.stokKodu.isNotEmpty ? d.stokKodu : '-',
                d.stokAdi,
                d.miktar.toStringAsFixed(2),
                d.birim,
                currencyFormat.format(d.birimFiyat),
                '%${d.kdvOrani}',
                currencyFormat.format(d.toplamTutar),
              ];
            }),
            headerStyle: pw.TextStyle(fontSize: 8.5, fontWeight: pw.FontWeight.bold, color: PdfColors.white),
            headerDecoration: const pw.BoxDecoration(color: PdfColor.fromInt(0xFF0F766E)),
            rowDecoration: const pw.BoxDecoration(
              border: pw.Border(bottom: pw.BorderSide(color: PdfColors.grey300, width: 0.5)),
            ),
            cellStyle: const pw.TextStyle(fontSize: 8),
            cellAlignment: pw.Alignment.centerLeft,
            cellAlignments: {
              0: pw.Alignment.center,
              3: pw.Alignment.centerRight,
              4: pw.Alignment.center,
              5: pw.Alignment.centerRight,
              6: pw.Alignment.center,
              7: pw.Alignment.centerRight,
            },
          ),
          pw.SizedBox(height: 14),
          pw.Row(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              pw.Expanded(
                flex: 55,
                child: pw.Container(
                  padding: const pw.EdgeInsets.all(8),
                  decoration: pw.BoxDecoration(
                    color: const PdfColor.fromInt(0xFFF8FAFC),
                    border: pw.Border.all(color: PdfColors.grey300, width: 0.8),
                    borderRadius: pw.BorderRadius.circular(6),
                  ),
                  child: pw.Column(
                    crossAxisAlignment: pw.CrossAxisAlignment.start,
                    children: [
                      pw.Text(
                        'YALNIZ: ${yaziylaTutar(siparis.genelToplam)}',
                        style: pw.TextStyle(fontSize: 8, fontWeight: pw.FontWeight.bold, color: const PdfColor.fromInt(0xFF0F172A)),
                      ),
                      if (siparis.aciklama.isNotEmpty) ...[
                        pw.SizedBox(height: 4),
                        pw.Text('Açıklama: ${siparis.aciklama}', style: const pw.TextStyle(fontSize: 7.5, color: PdfColors.grey700)),
                      ],
                    ],
                  ),
                ),
              ),
              pw.SizedBox(width: 16),
              pw.Expanded(
                flex: 45,
                child: pw.Container(
                  padding: const pw.EdgeInsets.all(10),
                  decoration: pw.BoxDecoration(
                    border: pw.Border.all(color: PdfColors.grey400, width: 0.8),
                    borderRadius: pw.BorderRadius.circular(6),
                  ),
                  child: pw.Column(
                    children: [
                      _buildSummaryRow('Ara Toplam', currencyFormat.format(siparis.araToplam)),
                      _buildSummaryRow('KDV Toplamı', currencyFormat.format(siparis.kdvToplam)),
                      pw.Divider(thickness: 1, color: const PdfColor.fromInt(0xFF0F766E)),
                      _buildSummaryRow('SİPARİŞ TOPLAMI', currencyFormat.format(siparis.genelToplam), isBold: true, fontSize: 11, color: const PdfColor.fromInt(0xFF0F766E)),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );

    return pdf.save();
  }

  // =========================================================================
  // KURUMSAL TEKLİF BELGE BASKI MOTORU
  // =========================================================================
  static Future<Uint8List> generateTeklifDocumentPdf({
    required Teklif teklif,
    required List<TeklifDetay> detaylar,
    FirmaProfili? firma,
    CariKart? cari,
  }) async {
    final company = firma ?? FirmaProfili();

    // QuestPDF Birebir Teklif Motoru
    try {
      final questBytes = await QuestPdfApiService.generateTeklif(
        teklif,
        detaylar,
        cari: cari,
      );
      if (questBytes != null && questBytes.isNotEmpty) {
        return questBytes;
      }
    } catch (e) {
      debugPrint('[PdfReportGenerator] QuestPDF teklif fallback: $e');
    }

    final pdf = pw.Document();
    final regularFont = await PdfGoogleFonts.robotoRegular();
    final boldFont = await PdfGoogleFonts.robotoBold();

    pdf.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(28),
        theme: pw.ThemeData.withFont(base: regularFont, bold: boldFont),
        header: (context) => _buildDocumentHeader(
          company: company,
          docTitle: 'TEKLİF FORMU',
          docNo: teklif.teklifNo,
          tarih: teklif.tarih,
          vadeTarihi: teklif.gecerlilikTarihi,
          odemeSekli: teklif.durum,
        ),
        footer: (context) => _buildFooter(context),
        build: (context) => [
          pw.SizedBox(height: 10),
          _buildCariBox(
            unvan: teklif.cariUnvan,
            yetkili: cari?.yetkili ?? '',
            vergiDairesi: cari?.vergiDairesi ?? '',
            vergiNo: cari?.vergiNo ?? '',
            adres: cari?.adres ?? '',
            ilIlce: '${cari?.ilce ?? ''} ${cari?.il ?? ''}'.trim(),
            telefon: cari?.telefon ?? '',
          ),
          pw.SizedBox(height: 14),
          pw.TableHelper.fromTextArray(
            headers: ['No', 'Stok Kodu', 'Ürün / Hizmet', 'Miktar', 'Birim', 'Birim Fiyat', 'KDV %', 'Tutar'],
            data: List.generate(detaylar.length, (idx) {
              final d = detaylar[idx];
              return [
                '${idx + 1}',
                d.stokKodu.isNotEmpty ? d.stokKodu : '-',
                d.stokAdi,
                d.miktar.toStringAsFixed(2),
                d.birim,
                currencyFormat.format(d.birimFiyat),
                '%${d.kdvOrani}',
                currencyFormat.format(d.toplamTutar),
              ];
            }),
            headerStyle: pw.TextStyle(fontSize: 8.5, fontWeight: pw.FontWeight.bold, color: PdfColors.white),
            headerDecoration: const pw.BoxDecoration(color: PdfColor.fromInt(0xFF7C3AED)),
            rowDecoration: const pw.BoxDecoration(
              border: pw.Border(bottom: pw.BorderSide(color: PdfColors.grey300, width: 0.5)),
            ),
            cellStyle: const pw.TextStyle(fontSize: 8),
            cellAlignment: pw.Alignment.centerLeft,
            cellAlignments: {
              0: pw.Alignment.center,
              3: pw.Alignment.centerRight,
              4: pw.Alignment.center,
              5: pw.Alignment.centerRight,
              6: pw.Alignment.center,
              7: pw.Alignment.centerRight,
            },
          ),
          pw.SizedBox(height: 14),
          pw.Row(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              pw.Expanded(
                flex: 55,
                child: pw.Container(
                  padding: const pw.EdgeInsets.all(8),
                  decoration: pw.BoxDecoration(
                    color: const PdfColor.fromInt(0xFFF8FAFC),
                    border: pw.Border.all(color: PdfColors.grey300, width: 0.8),
                    borderRadius: pw.BorderRadius.circular(6),
                  ),
                  child: pw.Column(
                    crossAxisAlignment: pw.CrossAxisAlignment.start,
                    children: [
                      pw.Text(
                        'YALNIZ: ${yaziylaTutar(teklif.genelToplam)}',
                        style: pw.TextStyle(fontSize: 8, fontWeight: pw.FontWeight.bold, color: const PdfColor.fromInt(0xFF0F172A)),
                      ),
                      if (teklif.aciklama.isNotEmpty) ...[
                        pw.SizedBox(height: 4),
                        pw.Text('Teklif Şartları: ${teklif.aciklama}', style: const pw.TextStyle(fontSize: 7.5, color: PdfColors.grey700)),
                      ],
                    ],
                  ),
                ),
              ),
              pw.SizedBox(width: 16),
              pw.Expanded(
                flex: 45,
                child: pw.Container(
                  padding: const pw.EdgeInsets.all(10),
                  decoration: pw.BoxDecoration(
                    border: pw.Border.all(color: PdfColors.grey400, width: 0.8),
                    borderRadius: pw.BorderRadius.circular(6),
                  ),
                  child: pw.Column(
                    children: [
                      _buildSummaryRow('Ara Toplam', currencyFormat.format(teklif.araToplam)),
                      _buildSummaryRow('KDV Toplamı', currencyFormat.format(teklif.kdvToplam)),
                      pw.Divider(thickness: 1, color: const PdfColor.fromInt(0xFF7C3AED)),
                      _buildSummaryRow('TEKLİF TOPLAMI', currencyFormat.format(teklif.genelToplam), isBold: true, fontSize: 11, color: const PdfColor.fromInt(0xFF7C3AED)),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );

    return pdf.save();
  }

  // Belge Üst Bilgisi (Header)
  static pw.Widget _buildDocumentHeader({
    required FirmaProfili company,
    required String docTitle,
    required String docNo,
    required DateTime tarih,
    DateTime? vadeTarihi,
    String? odemeSekli,
  }) {
    return pw.Column(
      children: [
        pw.Row(
          mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          children: [
            // Sol: Firma Bilgileri
            pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                pw.Text(
                  company.unvan.isNotEmpty ? company.unvan : 'ERMAY TİCARET VE SANAYİ',
                  style: pw.TextStyle(fontSize: 14, fontWeight: pw.FontWeight.bold, color: const PdfColor.fromInt(0xFF0F172A)),
                ),
                pw.SizedBox(height: 3),
                pw.Text('V.Dairesi: ${company.vergiDairesi}  |  V.No: ${company.vergiNo}', style: const pw.TextStyle(fontSize: 8, color: PdfColors.grey700)),
                pw.Text(company.adres.isNotEmpty ? company.adres : 'İstanbul, Türkiye', style: const pw.TextStyle(fontSize: 8, color: PdfColors.grey700)),
                pw.Text('Tel: ${company.telefon}  |  E-Posta: ${company.email}', style: const pw.TextStyle(fontSize: 8, color: PdfColors.grey700)),
                if (company.iban.isNotEmpty)
                  pw.Text('IBAN: ${company.iban}', style: pw.TextStyle(fontSize: 7.5, fontWeight: pw.FontWeight.bold, color: const PdfColor.fromInt(0xFF0284C7))),
              ],
            ),
            // Sağ: Belge Rozeti & Numarası
            pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.end,
              children: [
                pw.Container(
                  padding: const pw.EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: pw.BoxDecoration(
                    color: const PdfColor.fromInt(0xFF0284C7),
                    borderRadius: pw.BorderRadius.circular(4),
                  ),
                  child: pw.Text(
                    docTitle,
                    style: pw.TextStyle(fontSize: 11, fontWeight: pw.FontWeight.bold, color: PdfColors.white),
                  ),
                ),
                pw.SizedBox(height: 5),
                pw.Text('Evrak No: $docNo', style: pw.TextStyle(fontSize: 9.5, fontWeight: pw.FontWeight.bold)),
                pw.Text('Tarih: ${dateFormat.format(tarih)}', style: const pw.TextStyle(fontSize: 8.5)),
                if (vadeTarihi != null)
                  pw.Text('Vade: ${dateFormat.format(vadeTarihi)}', style: pw.TextStyle(fontSize: 8.5, fontWeight: pw.FontWeight.bold, color: PdfColors.red800)),
                if (odemeSekli != null && odemeSekli.isNotEmpty)
                  pw.Text('Şekil: $odemeSekli', style: const pw.TextStyle(fontSize: 8, color: PdfColors.grey700)),
              ],
            ),
          ],
        ),
        pw.SizedBox(height: 8),
        pw.Divider(thickness: 1, color: const PdfColor.fromInt(0xFF0284C7)),
      ],
    );
  }

  // Müşteri / Cari Bilgileri Kutusu
  static pw.Widget _buildCariBox({
    required String unvan,
    required String yetkili,
    required String vergiDairesi,
    required String vergiNo,
    required String adres,
    required String ilIlce,
    required String telefon,
  }) {
    return pw.Container(
      padding: const pw.EdgeInsets.all(10),
      decoration: pw.BoxDecoration(
        color: const PdfColor.fromInt(0xFFF1F5F9),
        border: pw.Border.all(color: const PdfColor.fromInt(0xFFCBD5E1), width: 0.8),
        borderRadius: pw.BorderRadius.circular(6),
      ),
      child: pw.Row(
        mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
        children: [
          pw.Expanded(
            flex: 6,
            child: pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                pw.Text('SAYIN (MÜŞTERİ / TEDARİKÇİ):', style: const pw.TextStyle(fontSize: 7.5, color: PdfColors.grey600)),
                pw.Text(unvan, style: pw.TextStyle(fontSize: 10.5, fontWeight: pw.FontWeight.bold, color: const PdfColor.fromInt(0xFF0F172A))),
                if (yetkili.isNotEmpty)
                  pw.Text('Yetkili: $yetkili', style: const pw.TextStyle(fontSize: 8, color: PdfColors.grey700)),
                if (adres.isNotEmpty)
                  pw.Text('Adres: $adres', style: const pw.TextStyle(fontSize: 8, color: PdfColors.grey700)),
                if (ilIlce.isNotEmpty)
                  pw.Text('Şehir: $ilIlce', style: const pw.TextStyle(fontSize: 8, color: PdfColors.grey700)),
              ],
            ),
          ),
          pw.Expanded(
            flex: 4,
            child: pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.end,
              children: [
                if (vergiDairesi.isNotEmpty || vergiNo.isNotEmpty)
                  pw.Text('Vergi Dairesi / No: $vergiDairesi - $vergiNo', style: const pw.TextStyle(fontSize: 8, color: PdfColors.grey800)),
                if (telefon.isNotEmpty)
                  pw.Text('Telefon: $telefon', style: const pw.TextStyle(fontSize: 8, color: PdfColors.grey800)),
              ],
            ),
          ),
        ],
      ),
    );
  }

  static pw.Widget _buildSummaryRow(
    String label,
    String value, {
    bool isBold = false,
    double fontSize = 9,
    PdfColor? color,
  }) {
    return pw.Padding(
      padding: const pw.EdgeInsets.symmetric(vertical: 2),
      child: pw.Row(
        mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
        children: [
          pw.Text(
            label,
            style: pw.TextStyle(
              fontSize: fontSize,
              fontWeight: isBold ? pw.FontWeight.bold : pw.FontWeight.normal,
              color: color ?? PdfColors.grey800,
            ),
          ),
          pw.Text(
            value,
            style: pw.TextStyle(
              fontSize: fontSize,
              fontWeight: isBold ? pw.FontWeight.bold : pw.FontWeight.normal,
              color: color ?? PdfColors.grey900,
            ),
          ),
        ],
      ),
    );
  }

  // Sayıyı Türkçe Yazıya Çevirme Motoru
  static String yaziylaTutar(double tutar) {
    if (tutar <= 0) return 'SIFIR TÜRK LİRASI';
    final birler = ['', 'BİR', 'İKİ', 'ÜÇ', 'DÖRT', 'BEŞ', 'ALTI', 'YEDİ', 'SEKİZ', 'DOKUZ'];
    final onlar = ['', 'ON', 'YİRMİ', 'OTUZ', 'KIRK', 'ELLİ', 'ALTMIŞ', 'YETMİŞ', 'SEKSEN', 'DOKSAN'];

    int tamKisim = tutar.floor();
    int kurus = ((tutar - tamKisim) * 100).round();

    String ucBasamak(int sayi) {
      String sonuc = '';
      int yuzler = sayi ~/ 100;
      int onlarBas = (sayi % 100) ~/ 10;
      int birlerBas = sayi % 10;
      if (yuzler > 1) {
        sonuc += '${birler[yuzler]} YÜZ ';
      } else if (yuzler == 1) {
        sonuc += 'YÜZ ';
      }
      if (onlarBas > 0) sonuc += '${onlar[onlarBas]} ';
      if (birlerBas > 0) sonuc += '${birler[birlerBas]} ';
      return sonuc;
    }

    String metin = '';
    int milyar = tamKisim ~/ 1000000000;
    int milyon = (tamKisim % 1000000000) ~/ 1000000;
    int bin = (tamKisim % 1000000) ~/ 1000;
    int kalan = tamKisim % 1000;

    if (milyar > 0) metin += '${ucBasamak(milyar)} MİLYAR ';
    if (milyon > 0) metin += '${ucBasamak(milyon)} MİLYON ';
    if (bin > 1) {
      metin += '${ucBasamak(bin)} BİN ';
    } else if (bin == 1) {
      metin += 'BİN ';
    }
    if (kalan > 0) metin += ucBasamak(kalan);

    metin = metin.trim();
    if (metin.isEmpty) metin = 'SIFIR';
    metin += ' TÜRK LİRASI';

    if (kurus > 0) {
      int kOnlar = kurus ~/ 10;
      int kBirler = kurus % 10;
      String kurusMetin = '${onlar[kOnlar]} ${birler[kBirler]}'.trim();
      metin += ' $kurusMetin KURUŞ';
    }

    return metin.replaceAll(RegExp(r'\s+'), ' ');
  }
}
