import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import '../models/app_models.dart';

class TcmbCurrencyService {
  static final TcmbCurrencyService _instance = TcmbCurrencyService._internal();
  factory TcmbCurrencyService() => _instance;
  TcmbCurrencyService._internal();

  List<DovizKur> cachedRates = [];
  DateTime? lastFetchTime;
  final ValueNotifier<List<DovizKur>> ratesNotifier = ValueNotifier<List<DovizKur>>([]);

  // Varsayılan kurlar (çevrimdışı veya ağ erişimi yokken kullanılan güvenli başlangıç kurları)
  List<DovizKur> getDefaultRates() {
    final now = DateTime.now();
    return [
      DovizKur(
        kod: 'USD',
        ad: 'ABD Doları',
        alis: 36.85,
        satis: 37.10,
        efektifAlis: 36.75,
        efektifSatis: 37.20,
        degisim: 0.0,
        tarih: now,
      ),
      DovizKur(
        kod: 'EUR',
        ad: 'Euro',
        alis: 38.45,
        satis: 38.75,
        efektifAlis: 38.35,
        efektifSatis: 38.85,
        degisim: 0.0,
        tarih: now,
      ),
      DovizKur(
        kod: 'GBP',
        ad: 'İngiliz Sterlini',
        alis: 46.10,
        satis: 46.50,
        efektifAlis: 46.00,
        efektifSatis: 46.65,
        degisim: 0.0,
        tarih: now,
      ),
      DovizKur(
        kod: 'CHF',
        ad: 'İsviçre Frangı',
        alis: 41.20,
        satis: 41.55,
        efektifAlis: 41.10,
        efektifSatis: 41.70,
        degisim: 0.0,
        tarih: now,
      ),
    ];
  }

  /// TCMB today.xml içeriğini ayrıştırarak gerçek ForexBuying/ForexSelling/BanknoteBuying/BanknoteSelling değerlerini üretir.
  List<DovizKur> parseTcmbXml(String xmlBody, [DateTime? timestamp]) {
    final now = timestamp ?? DateTime.now();
    final targetCodes = {
      'USD': 'ABD Doları',
      'EUR': 'Euro',
      'GBP': 'İngiliz Sterlini',
      'CHF': 'İsviçre Frangı',
    };
    final result = <DovizKur>[];

    double extractTag(String block, String tag) {
      final match = RegExp('<$tag>([^<]*)</$tag>').firstMatch(block);
      if (match == null) return 0.0;
      final raw = match.group(1)?.trim().replaceAll(',', '.') ?? '';
      return double.tryParse(raw) ?? 0.0;
    }

    for (final entry in targetCodes.entries) {
      final code = entry.key;
      final blockMatch = RegExp(
        '<Currency[^>]*CurrencyCode="$code"[^>]*>([\\s\\S]*?)</Currency>',
      ).firstMatch(xmlBody);
      if (blockMatch != null) {
        final block = blockMatch.group(1) ?? '';
        final unitVal = extractTag(block, 'Unit');
        final unit = unitVal > 0 ? unitVal : 1.0;
        final forexBuying = extractTag(block, 'ForexBuying') / unit;
        final forexSelling = extractTag(block, 'ForexSelling') / unit;
        final banknoteBuying = extractTag(block, 'BanknoteBuying') / unit;
        final banknoteSelling = extractTag(block, 'BanknoteSelling') / unit;

        if (forexBuying > 0 || forexSelling > 0) {
          result.add(
            DovizKur(
              kod: code,
              ad: entry.value,
              alis: double.parse(forexBuying.toStringAsFixed(4)),
              satis: double.parse(
                (forexSelling > 0 ? forexSelling : forexBuying).toStringAsFixed(4),
              ),
              efektifAlis: double.parse(
                (banknoteBuying > 0 ? banknoteBuying : forexBuying).toStringAsFixed(4),
              ),
              efektifSatis: double.parse(
                (banknoteSelling > 0 ? banknoteSelling : forexSelling).toStringAsFixed(4),
              ),
              degisim: 0.0,
              tarih: now,
            ),
          );
        }
      }
    }
    return result;
  }

  Future<List<DovizKur>> fetchLiveRates({bool forceRefresh = false}) =>
      fetchTcmbRates(forceRefresh: forceRefresh);

  Future<List<DovizKur>> fetchTcmbRates({bool forceRefresh = false}) async {
    // 10 dakikalık önbellek kontrolü (forceRefresh değilse)
    if (!forceRefresh &&
        cachedRates.isNotEmpty &&
        lastFetchTime != null &&
        DateTime.now().difference(lastFetchTime!).inMinutes < 10) {
      return cachedRates;
    }

    // 1. Öncelik: Resmi TCMB Günlük Kur XML Servisi (Masaüstü TcmbCurrencyService ile birebir)
    try {
      final tcmbUri = Uri.parse('https://www.tcmb.gov.tr/kurlar/today.xml');
      final tcmbRes = await http.get(tcmbUri).timeout(const Duration(seconds: 4));
      if (tcmbRes.statusCode == 200 && tcmbRes.body.contains('<Tarih_Date')) {
        final parsed = parseTcmbXml(utf8.decode(tcmbRes.bodyBytes, allowMalformed: true));
        if (parsed.isNotEmpty) {
          cachedRates = parsed;
          lastFetchTime = DateTime.now();
          ratesNotifier.value = List.from(cachedRates);
          return cachedRates;
        }
      }
    } catch (e) {
      debugPrint('[TcmbCurrencyService] TCMB XML direct fetch fallback (CORS/Network): $e');
    }

    try {
      // 2. Öncelik (Web Tarayıcı CORS Fallback): Frankfurter API (Resmi ECB orta kurları)
      final uri = Uri.parse('https://api.frankfurter.app/latest?from=USD&to=TRY,EUR,GBP,CHF');
      final res = await http.get(uri).timeout(const Duration(seconds: 4));

      if (res.statusCode == 200) {
        final data = jsonDecode(res.body);
        final rates = data['rates'] as Map<String, dynamic>?;
        if (rates != null && rates.containsKey('TRY')) {
          final usdTry = (rates['TRY'] as num).toDouble();
          final eurRate = (rates['EUR'] as num?)?.toDouble() ?? 0.92;
          final gbpRate = (rates['GBP'] as num?)?.toDouble() ?? 0.78;
          final chfRate = (rates['CHF'] as num?)?.toDouble() ?? 0.88;

          final eurTry = usdTry / eurRate;
          final gbpTry = usdTry / gbpRate;
          final chfTry = usdTry / chfRate;

          final now = DateTime.now();
          final newRates = <DovizKur>[
            DovizKur(
              kod: 'USD',
              ad: 'ABD Doları',
              alis: double.parse(usdTry.toStringAsFixed(4)),
              satis: double.parse(usdTry.toStringAsFixed(4)),
              efektifAlis: double.parse(usdTry.toStringAsFixed(4)),
              efektifSatis: double.parse(usdTry.toStringAsFixed(4)),
              degisim: 0.0,
              tarih: now,
            ),
            DovizKur(
              kod: 'EUR',
              ad: 'Euro',
              alis: double.parse(eurTry.toStringAsFixed(4)),
              satis: double.parse(eurTry.toStringAsFixed(4)),
              efektifAlis: double.parse(eurTry.toStringAsFixed(4)),
              efektifSatis: double.parse(eurTry.toStringAsFixed(4)),
              degisim: 0.0,
              tarih: now,
            ),
            DovizKur(
              kod: 'GBP',
              ad: 'İngiliz Sterlini',
              alis: double.parse(gbpTry.toStringAsFixed(4)),
              satis: double.parse(gbpTry.toStringAsFixed(4)),
              efektifAlis: double.parse(gbpTry.toStringAsFixed(4)),
              efektifSatis: double.parse(gbpTry.toStringAsFixed(4)),
              degisim: 0.0,
              tarih: now,
            ),
            DovizKur(
              kod: 'CHF',
              ad: 'İsviçre Frangı',
              alis: double.parse(chfTry.toStringAsFixed(4)),
              satis: double.parse(chfTry.toStringAsFixed(4)),
              efektifAlis: double.parse(chfTry.toStringAsFixed(4)),
              efektifSatis: double.parse(chfTry.toStringAsFixed(4)),
              degisim: 0.0,
              tarih: now,
            ),
          ];

          cachedRates = newRates;
          lastFetchTime = now;
          ratesNotifier.value = List.from(cachedRates);
          return cachedRates;
        }
      }
    } catch (e) {
      debugPrint('[TcmbCurrencyService] Primary API error: $e');
    }

    // 3. Yedek: open.er-api.com
    try {
      final uri = Uri.parse('https://open.er-api.com/v6/latest/USD');
      final res = await http.get(uri).timeout(const Duration(seconds: 4));

      if (res.statusCode == 200) {
        final data = jsonDecode(res.body);
        final rates = data['rates'] as Map<String, dynamic>?;
        if (rates != null && rates.containsKey('TRY')) {
          final usdTry = (rates['TRY'] as num).toDouble();
          final eurRate = (rates['EUR'] as num?)?.toDouble() ?? 0.92;
          final gbpRate = (rates['GBP'] as num?)?.toDouble() ?? 0.78;
          final chfRate = (rates['CHF'] as num?)?.toDouble() ?? 0.88;

          final eurTry = usdTry / eurRate;
          final gbpTry = usdTry / gbpRate;
          final chfTry = usdTry / chfRate;

          final now = DateTime.now();
          final newRates = <DovizKur>[
            DovizKur(
              kod: 'USD',
              ad: 'ABD Doları',
              alis: double.parse(usdTry.toStringAsFixed(4)),
              satis: double.parse(usdTry.toStringAsFixed(4)),
              efektifAlis: double.parse(usdTry.toStringAsFixed(4)),
              efektifSatis: double.parse(usdTry.toStringAsFixed(4)),
              degisim: 0.0,
              tarih: now,
            ),
            DovizKur(
              kod: 'EUR',
              ad: 'Euro',
              alis: double.parse(eurTry.toStringAsFixed(4)),
              satis: double.parse(eurTry.toStringAsFixed(4)),
              efektifAlis: double.parse(eurTry.toStringAsFixed(4)),
              efektifSatis: double.parse(eurTry.toStringAsFixed(4)),
              degisim: 0.0,
              tarih: now,
            ),
            DovizKur(
              kod: 'GBP',
              ad: 'İngiliz Sterlini',
              alis: double.parse(gbpTry.toStringAsFixed(4)),
              satis: double.parse(gbpTry.toStringAsFixed(4)),
              efektifAlis: double.parse(gbpTry.toStringAsFixed(4)),
              efektifSatis: double.parse(gbpTry.toStringAsFixed(4)),
              degisim: 0.0,
              tarih: now,
            ),
            DovizKur(
              kod: 'CHF',
              ad: 'İsviçre Frangı',
              alis: double.parse(chfTry.toStringAsFixed(4)),
              satis: double.parse(chfTry.toStringAsFixed(4)),
              efektifAlis: double.parse(chfTry.toStringAsFixed(4)),
              efektifSatis: double.parse(chfTry.toStringAsFixed(4)),
              degisim: 0.0,
              tarih: now,
            ),
          ];

          cachedRates = newRates;
          lastFetchTime = now;
          ratesNotifier.value = List.from(cachedRates);
          return cachedRates;
        }
      }
    } catch (e) {
      debugPrint('[TcmbCurrencyService] Backup API error: $e');
    }

    // 3. Fallback: Varsayılan güncel kurlar
    if (cachedRates.isEmpty) {
      cachedRates = getDefaultRates();
    }
    lastFetchTime = DateTime.now();
    ratesNotifier.value = List.from(cachedRates);
    return cachedRates;
  }

  double convert({
    required double amount,
    String? from,
    String? fromCurrency,
    String? to,
    String? toCurrency,
  }) =>
      convertCurrency(
        tutar: amount,
        kaynakParaBirimi: from ?? fromCurrency ?? 'TRY',
        hedefParaBirimi: to ?? toCurrency ?? 'TRY',
      );

  double convertCurrency({
    required double tutar,
    required String kaynakParaBirimi,
    required String hedefParaBirimi,
  }) {
    if (kaynakParaBirimi == hedefParaBirimi) return tutar;
    if (cachedRates.isEmpty) cachedRates = getDefaultRates();

    double tlKarsiligi = tutar;
    if (kaynakParaBirimi != 'TL' && kaynakParaBirimi != 'TRY') {
      final kur = cachedRates.firstWhere(
        (k) => k.kod == kaynakParaBirimi,
        orElse: () => DovizKur(
          kod: kaynakParaBirimi,
          ad: '',
          alis: 1,
          satis: 1,
          tarih: DateTime.now(),
        ),
      );
      tlKarsiligi = tutar * kur.satis;
    }

    if (hedefParaBirimi == 'TL' || hedefParaBirimi == 'TRY') {
      return tlKarsiligi;
    } else {
      final hedefKur = cachedRates.firstWhere(
        (k) => k.kod == hedefParaBirimi,
        orElse: () => DovizKur(
          kod: hedefParaBirimi,
          ad: '',
          alis: 1,
          satis: 1,
          tarih: DateTime.now(),
        ),
      );
      return hedefKur.satis > 0 ? (tlKarsiligi / hedefKur.satis) : tlKarsiligi;
    }
  }
}
