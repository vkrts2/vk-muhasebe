import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import '../models/app_models.dart';
import 'supabase_service.dart';

/// QuestPDF Merkezi PDF Motoru İstemcisi
/// Masaüstü Avalonia (HttpPdfService) ve Mobil uygulama ile birebir aynı
/// Cloud Run üzerinde koşan QuestPDF C# mikroservisinden PDF baytlarını çeker.
class QuestPdfApiService {
  static const String primaryUrl = 'https://ermay-pdf-api-390930978984.europe-west1.run.app';
  static const String localFallbackUrl = 'http://localhost:5244';

  static String baseUrl = primaryUrl;
  static const Duration timeoutDuration = Duration(seconds: 15);

  /// Sunucuya POST isteği gönderir ve ham PDF baytlarını döndürür
  static Future<Uint8List?> _postPdf(String endpoint, Map<String, dynamic> body) async {
    FirmaProfili? profili = SupabaseService().cachedFirmaProfili;
    if (profili == null) {
      try {
        profili = await SupabaseService().fetchFirmaProfili();
      } catch (_) {}
    }

    final configuredUrl = (profili?.cloudPdfApiUrl ?? '').trim();
    final apiKey = (profili?.cloudPdfApiKey ?? '').trim();
    final effectivePrimary = configuredUrl.isNotEmpty
        ? configuredUrl.replaceAll(RegExp(r'/$'), '')
        : baseUrl;

    final enrichedBody = <String, dynamic>{
      ...body,
      if (profili != null) 'FirmaProfili': profili.toJson(),
    };

    final targets = [
      effectivePrimary,
      if (effectivePrimary != primaryUrl) primaryUrl,
      if (effectivePrimary != localFallbackUrl) localFallbackUrl,
    ];

    for (final url in targets) {
      try {
        final uri = Uri.parse('$url$endpoint');
        final headers = <String, String>{
          'Content-Type': 'application/json',
          'Accept': 'application/pdf',
          if (apiKey.isNotEmpty) 'X-API-Key': apiKey,
        };
        final response = await http
            .post(
              uri,
              headers: headers,
              body: jsonEncode(enrichedBody),
            )
            .timeout(timeoutDuration);

        if (response.statusCode == 200 && response.bodyBytes.isNotEmpty) {
          debugPrint('[QuestPdfApi] Başarılı: $endpoint (${response.bodyBytes.length} bytes)');
          return response.bodyBytes;
        } else {
          debugPrint('[QuestPdfApi] Hata ($url$endpoint): HTTP ${response.statusCode}');
        }
      } catch (e) {
        debugPrint('[QuestPdfApi] İstek hatası ($url$endpoint): $e');
      }
    }
    return null;
  }

  // --- FATURA PDF (Masaüstü Birebir) ---
  static Future<Uint8List?> generateFatura(
    Fatura fatura,
    List<FaturaDetay> detaylar, {
    String? logoBase64,
  }) async {
    final faturaMap = {
      'Id': int.tryParse(fatura.id) ?? 0,
      'Uuid': fatura.uuid,
      'FaturaNo': fatura.faturaNo,
      'Tarih': fatura.tarih.toIso8601String(),
      'VadeTarihi': fatura.vadeTarihi?.toIso8601String() ?? fatura.tarih.toIso8601String(),
      'FaturaTipi': fatura.tur,
      'Tur': fatura.tur,
      'CariId': int.tryParse(fatura.cariId) ?? 0,
      'CariUnvan': fatura.cariUnvan,
      'Aciklama': fatura.aciklama,
      'AraToplam': fatura.araToplam,
      'ToplamKDV': fatura.kdvToplam,
      'KdvToplam': fatura.kdvToplam,
      'GenelToplam': fatura.genelToplam,
      'Durum': fatura.durum,
    };

    final detaylarList = detaylar.map((d) => {
      'Id': int.tryParse(d.id) ?? 0,
      'StokId': int.tryParse(d.stokId) ?? 0,
      'StokKodu': d.stokKodu,
      'StokAdi': d.stokAdi,
      'Miktar': d.miktar,
      'Birim': d.birim,
      'BirimFiyat': d.birimFiyat,
      'KDVOrani': d.kdvOrani,
      'KdvTutari': d.kdvTutari,
      'KDVTutari': d.kdvTutari,
      'ToplamTutar': d.toplamTutar,
      'IskontoOrani': d.iskontoOrani,
      'IskontoTutari': d.iskontoTutari,
    }).toList();

    final payload = {
      'Fatura': faturaMap,
      'Detaylar': detaylarList,
      'LogoBytes': (logoBase64 != null && logoBase64.isNotEmpty) ? base64Decode(logoBase64) : null,
      'ShowLogo': true,
      'Size': 'A4',
      'Orientation': 'Portrait',
    };

    return await _postPdf('/generate/fatura', payload);
  }

  // --- TEKLİF PDF (Masaüstü Birebir) ---
  static Future<Uint8List?> generateTeklif(
    Teklif teklif,
    List<TeklifDetay> detaylar, {
    CariKart? cari,
    String? logoBase64,
  }) async {
    final teklifMap = {
      'Id': int.tryParse(teklif.id) ?? 0,
      'Uuid': teklif.uuid,
      'TeklifNo': teklif.teklifNo,
      'Tarih': teklif.tarih.toIso8601String(),
      'GecerlilikTarihi': teklif.gecerlilikTarihi?.toIso8601String() ?? teklif.tarih.toIso8601String(),
      'CariId': int.tryParse(teklif.cariId) ?? 0,
      'CariUuid': teklif.cariUuid,
      'CariUnvan': teklif.cariUnvan,
      'Aciklama': teklif.aciklama,
      'AraToplam': teklif.araToplam,
      'ToplamKDV': teklif.kdvToplam,
      'GenelToplam': teklif.genelToplam,
      'Durum': teklif.durum,
    };

    final detaylarList = detaylar.map((d) => {
      'Id': int.tryParse(d.id) ?? 0,
      'StokId': int.tryParse(d.stokId) ?? 0,
      'StokKodu': d.stokKodu,
      'StokAdi': d.stokAdi,
      'Miktar': d.miktar,
      'Birim': d.birim,
      'BirimFiyat': d.birimFiyat,
      'KDVOrani': d.kdvOrani,
      'KdvTutari': d.kdvTutari,
      'ToplamTutar': d.toplamTutar,
    }).toList();

    final cariMap = cari != null
        ? {
            'Id': int.tryParse(cari.id) ?? 0,
            'Uuid': cari.uuid,
            'Kod': cari.kod,
            'Unvan': cari.unvan,
            'VergiDairesi': cari.vergiDairesi,
            'VergiNo': cari.vergiNo,
            'Adres': cari.adres,
            'Telefon': cari.telefon,
            'Email': cari.eposta,
          }
        : null;

    final payload = {
      'Teklif': teklifMap,
      'Detaylar': detaylarList,
      'Cari': cariMap,
      'LogoBytes': (logoBase64 != null && logoBase64.isNotEmpty) ? base64Decode(logoBase64) : null,
      'ShowLogo': true,
      'Size': 'A4',
      'Orientation': 'Portrait',
    };

    return await _postPdf('/generate/teklif', payload);
  }

  // --- SİPARİŞ PDF (Masaüstü Birebir) ---
  static Future<Uint8List?> generateSiparis(
    Siparis siparis,
    List<SiparisDetay> detaylar, {
    CariKart? cari,
    String? logoBase64,
  }) async {
    final siparisMap = {
      'Id': int.tryParse(siparis.id) ?? 0,
      'Uuid': siparis.uuid,
      'SiparisNo': siparis.siparisNo,
      'Tarih': siparis.tarih.toIso8601String(),
      'TeslimTarihi': siparis.teslimTarihi?.toIso8601String() ?? siparis.tarih.toIso8601String(),
      'CariId': int.tryParse(siparis.cariId) ?? 0,
      'CariUuid': siparis.cariUuid,
      'CariUnvan': siparis.cariUnvan,
      'Durum': siparis.durum,
      'Aciklama': siparis.aciklama,
      'AraToplam': siparis.araToplam,
      'ToplamKDV': siparis.kdvToplam,
      'GenelToplam': siparis.genelToplam,
    };

    final detaylarList = detaylar.map((d) => {
      'Id': int.tryParse(d.id) ?? 0,
      'StokId': int.tryParse(d.stokId) ?? 0,
      'StokKodu': d.stokKodu,
      'StokAdi': d.stokAdi,
      'Miktar': d.miktar,
      'Birim': d.birim,
      'BirimFiyat': d.birimFiyat,
      'KDVOrani': d.kdvOrani,
      'KdvTutari': d.kdvTutari,
      'ToplamTutar': d.toplamTutar,
    }).toList();

    final cariMap = cari != null
        ? {
            'Id': int.tryParse(cari.id) ?? 0,
            'Uuid': cari.uuid,
            'Kod': cari.kod,
            'Unvan': cari.unvan,
            'VergiDairesi': cari.vergiDairesi,
            'VergiNo': cari.vergiNo,
            'Adres': cari.adres,
            'Telefon': cari.telefon,
            'Email': cari.eposta,
          }
        : null;

    final payload = {
      'Siparis': siparisMap,
      'Detaylar': detaylarList,
      'Cari': cariMap,
      'LogoBytes': (logoBase64 != null && logoBase64.isNotEmpty) ? base64Decode(logoBase64) : null,
      'ShowLogo': true,
      'Size': 'A4',
      'Orientation': 'Portrait',
    };

    return await _postPdf('/generate/siparis', payload);
  }

  // --- CARİ EKSTRE PDF (Masaüstü Birebir) ---
  static Future<Uint8List?> generateCariEkstre(
    CariKart cari,
    List<CariHareket> hareketler, {
    String? logoBase64,
  }) async {
    final cariMap = {
      'Id': int.tryParse(cari.id) ?? 0,
      'Uuid': cari.uuid,
      'Kod': cari.kod,
      'Unvan': cari.unvan,
      'VergiDairesi': cari.vergiDairesi,
      'VergiNo': cari.vergiNo,
      'Adres': cari.adres,
      'Telefon': cari.telefon,
      'Email': cari.eposta,
      'Bakiye': cari.bakiye,
      'Borc': cari.borc,
      'Alacak': cari.alacak,
    };

    final hareketList = hareketler.map((h) => {
      'Id': int.tryParse(h.id) ?? 0,
      'Uuid': h.uuid,
      'Tarih': h.tarih.toIso8601String(),
      'IslemTipi': h.islemTuru,
      'EvrakNo': h.evrakNo,
      'Aciklama': h.aciklama,
      'Borc': h.borc,
      'Alacak': h.alacak,
      'Bakiye': h.bakiye,
    }).toList();

    final payload = {
      'Cari': cariMap,
      'Hareketler': hareketList,
      'LogoBytes': (logoBase64 != null && logoBase64.isNotEmpty) ? base64Decode(logoBase64) : null,
      'ShowLogo': true,
    };

    return await _postPdf('/generate/ekstre', payload);
  }

  // --- TOPLU STOK LİSTESİ PDF (Masaüstü Birebir) ---
  static Future<Uint8List?> generateStokList(
    List<StokKart> stoklar, {
    String? logoBase64,
  }) async {
    final list = stoklar.map((s) => {
      'Id': int.tryParse(s.id) ?? 0,
      'Uuid': s.uuid,
      'Kod': s.kod,
      'StokKodu': s.kod,
      'Ad': s.ad,
      'StokAdi': s.ad,
      'Barkod': s.barkod,
      'Kategori': s.kategori,
      'Birim': s.birim,
      'AlisFiyati': s.alisFiyati,
      'SatisFiyati': s.satisFiyati,
      'KDVOrani': s.kdvOrani,
      'Miktar': s.miktar,
      'KritikSeviye': s.kritikSeviye,
      'Aciklama': s.aciklama,
    }).toList();

    final payload = {
      'Stoklar': list,
      'LogoBytes': (logoBase64 != null && logoBase64.isNotEmpty) ? base64Decode(logoBase64) : null,
      'ShowLogo': true,
    };

    return await _postPdf('/generate/stok-list', payload);
  }

  // --- STOK HAREKETLERİ PDF (Masaüstü Birebir) ---
  static Future<Uint8List?> generateStokHareket(
    StokKart stok,
    List<StokHareket> hareketler, {
    String? logoBase64,
  }) async {
    final stokMap = {
      'Id': int.tryParse(stok.id) ?? 0,
      'Uuid': stok.uuid,
      'Kod': stok.kod,
      'StokKodu': stok.kod,
      'Ad': stok.ad,
      'StokAdi': stok.ad,
      'Birim': stok.birim,
      'Miktar': stok.miktar,
      'AlisFiyati': stok.alisFiyati,
      'SatisFiyati': stok.satisFiyati,
    };

    final hareketList = hareketler.map((h) => {
      'Id': int.tryParse(h.id) ?? 0,
      'Uuid': h.uuid,
      'Tarih': h.tarih.toIso8601String(),
      'IslemTuru': h.islemTuru,
      'BelgeNo': h.evrakNo,
      'GirenMiktar': h.giren,
      'CikanMiktar': h.cikan,
      'BirimFiyat': h.birimFiyat,
      'Aciklama': h.aciklama,
    }).toList();

    final payload = {
      'Stok': stokMap,
      'Hareketler': hareketList,
      'LogoBytes': (logoBase64 != null && logoBase64.isNotEmpty) ? base64Decode(logoBase64) : null,
      'ShowLogo': true,
    };

    return await _postPdf('/generate/stok-hareket', payload);
  }

  // --- GENEL TABLO / RAPOR PDF (Masaüstü Birebir) ---
  static Future<Uint8List?> generateGeneric({
    required String title,
    required List<String> headers,
    required List<List<String>> rows,
    String? subtitle,
    String? logoBase64,
  }) async {
    final payload = {
      'Title': title,
      'Subtitle': subtitle ?? '',
      'Headers': headers,
      'Rows': rows,
      'LogoBytes': (logoBase64 != null && logoBase64.isNotEmpty) ? base64Decode(logoBase64) : null,
      'ShowLogo': true,
    };

    return await _postPdf('/generate/generic', payload);
  }
}
