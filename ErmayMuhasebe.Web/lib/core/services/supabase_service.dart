import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../constants/app_constants.dart';
import '../models/app_models.dart';

class SupabaseService {
  static final SupabaseService _instance = SupabaseService._internal();
  factory SupabaseService() => _instance;
  SupabaseService._internal();

  SupabaseClient get client => Supabase.instance.client;

  String currentTenantId = AppConstants.defaultTenantId;
  String currentUsername = '';
  String currentUserRole = 'Admin';
  bool isAuthenticated = false;
  int currentFiscalYear = 2026;
  final ValueNotifier<int> fiscalYearNotifier = ValueNotifier<int>(2026);
  FirmaProfili? cachedFirmaProfili;

  void setFiscalYear(int year) {
    currentFiscalYear = year;
    fiscalYearNotifier.value = year;
  }

  Future<List<int>> fetchMaliYillar() async {
    try {
      final Set<int> yillar = {};

      // 1. Supabase mali_yillar tablosundan çek (Masaüstü ile birebir aynı kaynak)
      try {
        final res = await client
            .from('mali_yillar')
            .select('yil')
            .eq('tenant_id', currentTenantId)
            .eq('is_deleted', false);

        for (final r in res) {
          if (r['yil'] != null) {
            final y = (r['yil'] as num).toInt();
            if (y > 2000) yillar.add(y);
          }
        }
      } catch (e) {
        debugPrint('[SupabaseService] mali_yillar query error: $e');
      }

      // 2. notlar tablosundaki __MALI_YILLAR__ mirror kaydını kontrol et
      if (yillar.isEmpty) {
        try {
          final noteTitle = currentTenantId == 'default' || currentTenantId.isEmpty
              ? '__MALI_YILLAR__'
              : '__MALI_YILLAR_${currentTenantId}__';
          final noteRes = await client
              .from('notlar')
              .select('icerik')
              .eq('tenant_id', currentTenantId)
              .eq('baslik', noteTitle)
              .maybeSingle();

          if (noteRes != null && noteRes['icerik'] != null) {
            final decoded = jsonDecode(noteRes['icerik'].toString());
            if (decoded is List) {
              for (final item in decoded) {
                final y = int.tryParse(item.toString());
                if (y != null && y > 2000) yillar.add(y);
              }
            }
          }
        } catch (_) {}
      }

      final list = yillar.toList()..sort((a, b) => b.compareTo(a));
      return list;
    } catch (e) {
      debugPrint('[SupabaseService] fetchMaliYillar error: $e');
      return [];
    }
  }

  Future<bool> saveMaliYil(int yil) async {
    try {
      final nowStr = DateTime.now().toIso8601String();
      await client.from('mali_yillar').upsert({
        'yil': yil,
        'tenant_id': currentTenantId,
        'mali_yil': yil,
        'is_active': true,
        'is_deleted': false,
        'uuid': 'yil_${currentTenantId}_$yil',
        'aciklama': '$yil Mali Yılı',
        'olusturma_tarihi': nowStr,
        'updated_at': nowStr,
      }, onConflict: 'uuid');

      // notlar tablosuna da masaüstü ile uyumlu aynala
      try {
        final existing = await fetchMaliYillar();
        final set = existing.toSet()..add(yil);
        final list = set.toList()..sort((a, b) => b.compareTo(a));
        final noteTitle = currentTenantId == 'default' || currentTenantId.isEmpty
            ? '__MALI_YILLAR__'
            : '__MALI_YILLAR_${currentTenantId}__';
        await client.from('notlar').upsert({
          'tenant_id': currentTenantId,
          'baslik': noteTitle,
          'icerik': jsonEncode(list),
          'tarih': nowStr,
          'is_deleted': false,
          'updated_at': nowStr,
        });
      } catch (_) {}

      return true;
    } catch (e) {
      debugPrint('[SupabaseService] saveMaliYil error: $e');
      return false;
    }
  }

  static Future<void> initialize() async {
    await Supabase.initialize(
      url: AppConstants.supabaseUrl,
      anonKey: AppConstants.supabaseAnonKey,
      realtimeClientOptions: const RealtimeClientOptions(eventsPerSecond: 10),
    );
  }

  static int generateWebId() => AppConstants.generateWebId();
  static String generateUuid() => AppConstants.generateUuid();
  static String generateWebDocumentNo([String type = 'FTR', DateTime? date]) =>
      AppConstants.generateWebDocumentNo(type, date);

  FirmaProfili? cachedFirmaProfili;

  /// Sanitizes a username for safe PostgREST queries (rejects/strips `,`, `.`, `(`, `)`, `*`, `\`)
  static String sanitizeUsername(String raw) {
    return raw
        .trim()
        .toLowerCase()
        .replaceAll(RegExp(r'[,.*()\\"\x00-\x1F]'), '');
  }

  /// Safely decodes a Base64 salt, falling back to UTF-8 bytes if not valid Base64 (matching Desktop AuthService.cs)
  static List<int> decodeSaltBytes(String storedSalt) {
    final trimmed = storedSalt.trim();
    if (trimmed.isEmpty) return <int>[];
    try {
      return base64Decode(trimmed);
    } catch (_) {
      return utf8.encode(trimmed);
    }
  }

  /// Computes a PBKDF2$ password hash matching Desktop AuthService.cs (100,000 iterations, 32-byte SHA256)
  static String hashPasswordPbkdf2(String password, List<int> saltBytes) {
    final service = SupabaseService();
    final key = service._derivePbkdf2(password, saltBytes, 100000, 32);
    return 'PBKDF2\$${base64Encode(key)}';
  }

  /// Verifies a password against a stored hash + salt matching Desktop AuthService.cs:
  /// - Primary: PBKDF2$ + Base64(32B at 100,000 iterations)
  /// - Legacy fallback: Base64-encoded SHA256 (salted `password + storedSalt` or unsalted `password`).
  /// - Never allows plaintext equality or lowercase hex fallback.
  static bool verifyPasswordHash({
    required String password,
    required String storedHash,
    String storedSalt = '',
  }) {
    final p = password;
    final hash = storedHash.trim();
    if (p.isEmpty || hash.isEmpty) return false;

    if (hash.startsWith('PBKDF2\$')) {
      final saltBytes = decodeSaltBytes(storedSalt);
      final derived = hashPasswordPbkdf2(p, saltBytes);
      return derived == hash;
    }

    // Desktop-compatible Base64 SHA256 legacy fallback (salted & unsalted)
    final unsaltedB64 = base64Encode(sha256.convert(utf8.encode(p)).bytes);
    if (hash == unsaltedB64) return true;

    if (storedSalt.trim().isNotEmpty) {
      final saltedB64 = base64Encode(
        sha256.convert(utf8.encode('$p${storedSalt.trim()}')).bytes,
      );
      if (hash == saltedB64) return true;
    }

    return false;
  }

  // --- AUTHENTICATION ---
  Future<bool> login(String username, String password) async {
    try {
      final cleanU = sanitizeUsername(username);
      final p = password.trim();
      if (cleanU.isEmpty || p.isEmpty) return false;

      // 1. Safe query on 'kullanicilar' scoped to tenant_id, active and non-deleted
      Map<String, dynamic>? response;
      try {
        response = await client
            .from('kullanicilar')
            .select()
            .eq('tenant_id', currentTenantId)
            .eq('is_deleted', false)
            .ilike('kullanici_adi', cleanU)
            .maybeSingle();
      } catch (_) {}

      response ??= await client
          .from('kullanicilar')
          .select()
          .eq('tenant_id', currentTenantId)
          .eq('is_deleted', false)
          .ilike('username', cleanU)
          .maybeSingle();

      if (response == null) {
        // RPC fallback: get_user_salt + verify_user_login
        try {
          final saltRes = await client.rpc(
            'get_user_salt',
            params: {
              'p_username': cleanU,
              'p_tenant_id': currentTenantId,
            },
          );
          final saltStr = saltRes?.toString() ?? '';
          if (saltStr.isNotEmpty) {
            final computedHash = hashPasswordPbkdf2(p, decodeSaltBytes(saltStr));
            final verifyRes = await client.rpc(
              'verify_user_login',
              params: {
                'p_username': cleanU,
                'p_password_hash': computedHash,
                'p_tenant_id': currentTenantId,
              },
            );
            if (verifyRes == true || (verifyRes is Map && verifyRes['success'] == true)) {
              currentUsername = cleanU;
              currentUserRole = 'Admin';
              isAuthenticated = true;
              return true;
            }
          }
        } catch (_) {}
        return false;
      }

      // Enforce active & non-deleted status
      if (response['is_deleted'] == true) return false;
      if (response['is_active'] == false || response['aktif_mi'] == false) {
        return false;
      }

      final storedHash =
          (response['password_hash'] ?? response['sifre'] ?? '').toString();
      final storedSalt = (response['password_salt'] ?? '').toString();

      bool isValid = verifyPasswordHash(
        password: p,
        storedHash: storedHash,
        storedSalt: storedSalt,
      );

      // Optional RPC verification check
      if (isValid) {
        try {
          await client.rpc(
            'verify_user_login',
            params: {
              'p_username': cleanU,
              'p_password_hash': storedHash,
              'p_tenant_id': currentTenantId,
            },
          );
        } catch (_) {}

        currentUsername =
            (response['kullanici_adi'] ?? response['username'] ?? cleanU)
                .toString();
        currentUserRole =
            (response['role'] ?? response['rol'] ?? 'Admin').toString();
        currentTenantId =
            (response['tenant_id'] ?? AppConstants.defaultTenantId).toString();
        isAuthenticated = true;
        return true;
      }
      return false;
    } catch (e) {
      debugPrint('[SupabaseService] Login Error: $e');
      return false;
    }
  }

  /// Verifies password for the current user (or admin / factory_reset_password from firma_profili)
  Future<bool> verifyPassword(String password) async {
    final p = password.trim();
    if (p.isEmpty) return false;
    try {
      final targetUser =
          sanitizeUsername(currentUsername.isNotEmpty ? currentUsername : 'admin');
      Map<String, dynamic>? userRow;
      try {
        userRow = await client
            .from('kullanicilar')
            .select()
            .eq('tenant_id', currentTenantId)
            .eq('is_deleted', false)
            .ilike('kullanici_adi', targetUser)
            .maybeSingle();
      } catch (_) {}
      userRow ??= await client
          .from('kullanicilar')
          .select()
          .eq('tenant_id', currentTenantId)
          .eq('is_deleted', false)
          .ilike('username', targetUser)
          .maybeSingle();

      if (userRow != null &&
          userRow['is_deleted'] != true &&
          userRow['is_active'] != false &&
          userRow['aktif_mi'] != false) {
        final storedHash =
            (userRow['password_hash'] ?? userRow['sifre'] ?? '').toString();
        final storedSalt = (userRow['password_salt'] ?? '').toString();
        if (verifyPasswordHash(
          password: p,
          storedHash: storedHash,
          storedSalt: storedSalt,
        )) {
          return true;
        }
      }

      // Check factory_reset_password on firma_profili if configured
      final profili = cachedFirmaProfili ?? await fetchFirmaProfili();
      if (profili.factoryResetPassword.isNotEmpty) {
        if (verifyPasswordHash(
          password: p,
          storedHash: profili.factoryResetPassword,
        )) {
          return true;
        }
      }
    } catch (e) {
      debugPrint('[SupabaseService] verifyPassword error: $e');
    }
    return false;
  }

  /// Updates the current user's password in `kullanicilar` using PBKDF2$ hash + random Base64 salt
  Future<bool> updateUserPassword({
    required String currentPassword,
    required String newPassword,
  }) async {
    final newP = newPassword.trim();
    if (newP.length < 4) return false;
    final verified = await verifyPassword(currentPassword);
    if (!verified) return false;

    try {
      final saltBytes = List<int>.generate(
        16,
        (i) => (DateTime.now().microsecondsSinceEpoch + i * 31) & 0xff,
      );
      final saltB64 = base64Encode(saltBytes);
      final newHash = hashPasswordPbkdf2(newP, saltBytes);
      final targetUser =
          sanitizeUsername(currentUsername.isNotEmpty ? currentUsername : 'admin');
      final now = DateTime.now().toUtc().toIso8601String();

      await client
          .from('kullanicilar')
          .update({
            'password_hash': newHash,
            'sifre': newHash,
            'password_salt': saltB64,
            'updated_at': now,
          })
          .eq('tenant_id', currentTenantId)
          .eq('is_deleted', false)
          .ilike('kullanici_adi', targetUser);
      return true;
    } catch (e) {
      debugPrint('[SupabaseService] updateUserPassword error: $e');
      return false;
    }
  }

  /// Updates the current user's username in `kullanicilar` after verifying security password
  Future<bool> updateUsername({
    required String currentPassword,
    required String newUsername,
  }) async {
    final cleanNew = sanitizeUsername(newUsername);
    if (cleanNew.length < 3) return false;
    final verified = await verifyPassword(currentPassword);
    if (!verified) return false;

    try {
      final targetUser =
          sanitizeUsername(currentUsername.isNotEmpty ? currentUsername : 'admin');
      final now = DateTime.now().toUtc().toIso8601String();

      await client
          .from('kullanicilar')
          .update({
            'kullanici_adi': cleanNew,
            'username': cleanNew,
            'updated_at': now,
          })
          .eq('tenant_id', currentTenantId)
          .eq('is_deleted', false)
          .ilike('kullanici_adi', targetUser);
      currentUsername = cleanNew;
      return true;
    } catch (e) {
      debugPrint('[SupabaseService] updateUsername error: $e');
      return false;
    }
  }

  void logout() {
    isAuthenticated = false;
    currentUsername = '';
  }

  // --- CARİLER ---
  Future<List<CariKart>> fetchCariler() async {
    try {
      final data = await client
          .from('cariler')
          .select()
          .eq('tenant_id', currentTenantId)
          .eq('is_deleted', false)
          .order('unvan', ascending: true);

      return (data as List).map((e) => CariKart.fromJson(e)).toList();
    } catch (e) {
      debugPrint('[SupabaseService] fetchCariler error: $e');
      return [];
    }
  }

  Future<bool> saveCari(CariKart cari) async {
    try {
      final finalUuid = cari.uuid.isNotEmpty
          ? cari.uuid
          : AppConstants.generateUuid();
      final idInt = int.tryParse(cari.id);
      final isNewRecord = idInt == null || idInt <= 0;
      final finalId = isNewRecord ? AppConstants.generateWebId() : idInt;
      final hasOpeningMove = isNewRecord && cari.acilisBakiye != 0;

      // Eğer yeni cari için açılış hareketi oluşturulacaksa, çift sayımı (double-count)
      // önlemek adına başlangıç borç/alacak/bakiye değerlerini 0 yazıp saveCariHareket'e bırakıyoruz.
      final initialBorc = hasOpeningMove ? 0.0 : cari.borc;
      final initialAlacak = hasOpeningMove ? 0.0 : cari.alacak;
      final initialBakiye = hasOpeningMove ? 0.0 : (cari.borc - cari.alacak);

      final payload = <String, dynamic>{
        'id': finalId,
        'uuid': finalUuid,
        'tenant_id': currentTenantId,
        'kod': cari.kod,
        'cari_kodu': cari.kod,
        'unvan': cari.unvan,
        'grup': cari.grup,
        'cari_turu': cari.grup,
        'yetkili_kisi': cari.yetkili,
        'telefon': cari.telefon,
        'telefon2': cari.cepTelefon,
        'gsm': cari.cepTelefon,
        'eposta': cari.eposta,
        'email': cari.eposta,
        'sehir': cari.sehir,
        'il': cari.sehir,
        'ilce': cari.ilce,
        'vergi_no': cari.vergiNo,
        'tc_kimlik_no': cari.tcNo.isNotEmpty ? cari.tcNo : cari.vergiNo,
        'vergi_dairesi': cari.vergiDairesi,
        'adres': cari.adres,
        'sevk_adresi': cari.sevkAdresi,
        'iban': cari.iban,
        'odeme_plani': cari.odemePlani,
        'vade_gun': cari.vadeGunu,
        'kredi_limiti': cari.riskLimiti,
        'risk_limiti': cari.riskLimiti,
        'notlar': cari.aciklama,
        'bakiye': initialBakiye,
        'borc': initialBorc,
        'alacak': initialAlacak,
        'borc_tutari': initialBorc,
        'alacak_tutari': initialAlacak,
        'is_active': true,
        'is_deleted': false,
        'mali_yil': currentFiscalYear,
        'device_id': 'web-client',
        'updated_at': DateTime.now().toUtc().toIso8601String(),
      };

      await client.from('cariler').upsert(payload, onConflict: 'uuid');

      // Yeni cari ve açılış bakiyesi girildiyse tekil hareket kaydı oluştur
      if (hasOpeningMove) {
        final isBorc = cari.acilisBakiye > 0;
        final hareket = CariHareket(
          id: AppConstants.generateWebId().toString(),
          uuid: AppConstants.generateUuid(),
          cariId: finalId.toString(),
          cariUuid: finalUuid,
          cariUnvan: cari.unvan,
          tarih: DateTime(currentFiscalYear, 1, 1),
          islemTuru: 'Açılış / Devir Fişi',
          evrakNo: 'DVR-$currentFiscalYear-${cari.kod}',
          borc: isBorc ? cari.acilisBakiye : 0.0,
          alacak: !isBorc ? cari.acilisBakiye.abs() : 0.0,
          bakiye: cari.acilisBakiye,
          aciklama: 'Açılış Bakiyesi',
        );
        await saveCariHareket(hareket);
      }

      return true;
    } catch (e, st) {
      debugPrint('[SupabaseService] saveCari error: $e\n$st');
      return false;
    }
  }

  Future<bool> deleteCari(String idOrUuid) async {
    try {
      final now = DateTime.now().toUtc().toIso8601String();
      final idInt = int.tryParse(idOrUuid);
      var query = client
          .from('cariler')
          .update({
            'is_deleted': true,
            'deleted_at': now,
            'updated_at': now,
          })
          .eq('tenant_id', currentTenantId);
      if (idInt != null && idInt > 0) {
        await query.eq('id', idInt);
      } else {
        await query.eq('uuid', idOrUuid);
      }
      return true;
    } catch (e) {
      debugPrint('[SupabaseService] deleteCari error: $e');
      return false;
    }
  }

  // --- STOKLAR ---
  Future<List<StokKart>> fetchStoklar() async {
    try {
      final data = await client
          .from('stoklar')
          .select()
          .eq('tenant_id', currentTenantId)
          .eq('is_deleted', false)
          .order('stok_adi', ascending: true);

      return (data as List).map((e) => StokKart.fromJson(e)).toList();
    } catch (e) {
      debugPrint('[SupabaseService] fetchStoklar error: $e');
      return [];
    }
  }

  Future<bool> saveStok(StokKart stok) async {
    try {
      final finalUuid = stok.uuid.isNotEmpty
          ? stok.uuid
          : AppConstants.generateUuid();
      final idInt = int.tryParse(stok.id);
      final finalId = (idInt != null && idInt > 0)
          ? idInt
          : AppConstants.generateWebId();

      final payload = <String, dynamic>{
        'id': finalId,
        'uuid': finalUuid,
        'tenant_id': currentTenantId,
        'stok_kodu': stok.kod,
        'kod': stok.kod,
        'stok_adi': stok.ad,
        'grup': stok.kategori,
        'grup_adi': stok.kategori,
        'birim': stok.birim,
        'barkod': stok.barkod,
        'alis_fiyati': stok.alisFiyati,
        'satis_fiyati': stok.satisFiyati,
        'ortalama_alis_fiyati':
            stok.ortalamaAlisFiyati > 0 ? stok.ortalamaAlisFiyati : stok.alisFiyati,
        'ortalama_satis_fiyati':
            stok.ortalamaSatisFiyati > 0 ? stok.ortalamaSatisFiyati : stok.satisFiyati,
        'kdv_orani': stok.kdvOrani,
        'miktar': stok.miktar,
        'mevcut_miktar': stok.miktar,
        'kritik_seviye': stok.kritikSeviye,
        'kritik_miktar': stok.kritikSeviye,
        'aciklama': stok.aciklama,
        'is_active': true,
        'is_deleted': false,
        'mali_yil': currentFiscalYear,
        'updated_at': DateTime.now().toUtc().toIso8601String(),
      };

      await client.from('stoklar').upsert(payload, onConflict: 'uuid');
      return true;
    } catch (e, st) {
      debugPrint('[SupabaseService] saveStok error: $e\n$st');
      return false;
    }
  }

  /// Toplu Stok Kartı Yükleme (Batch Upsert - Excel İçe Aktarma İçin)
  /// 50'şerli parçalar halinde yükleyerek performansı maksimize eder.
  Future<int> saveStoklarBatch(
    List<StokKart> stoklar, {
    void Function(int current, int total)? onProgress,
  }) async {
    if (stoklar.isEmpty) return 0;
    int successCount = 0;
    const batchSize = 50;

    for (int i = 0; i < stoklar.length; i += batchSize) {
      final end = (i + batchSize < stoklar.length) ? i + batchSize : stoklar.length;
      final batch = stoklar.sublist(i, end);

      final payloads = batch.map((stok) {
        final finalUuid = stok.uuid.isNotEmpty
            ? stok.uuid
            : AppConstants.generateUuid();
        final idInt = int.tryParse(stok.id);
        final finalId = (idInt != null && idInt > 0)
            ? idInt
            : AppConstants.generateWebId();

        final payload = <String, dynamic>{
          'id': finalId,
          'uuid': finalUuid,
          'tenant_id': currentTenantId,
          'stok_kodu': stok.kod,
          'kod': stok.kod,
          'stok_adi': stok.ad,
          'grup': stok.kategori.isNotEmpty ? stok.kategori : 'Genel',
          'grup_adi': stok.kategori.isNotEmpty ? stok.kategori : 'Genel',
          'birim': stok.birim.isNotEmpty ? stok.birim : 'Adet',
          'barkod': stok.barkod,
          'alis_fiyati': stok.alisFiyati,
          'satis_fiyati': stok.satisFiyati,
          'ortalama_alis_fiyati':
              stok.ortalamaAlisFiyati > 0 ? stok.ortalamaAlisFiyati : stok.alisFiyati,
          'ortalama_satis_fiyati':
              stok.ortalamaSatisFiyati > 0 ? stok.ortalamaSatisFiyati : stok.satisFiyati,
          'kdv_orani': stok.kdvOrani,
          'miktar': stok.miktar,
          'mevcut_miktar': stok.miktar,
          'kritik_seviye': stok.kritikSeviye,
          'kritik_miktar': stok.kritikSeviye,
          'aciklama': stok.aciklama,
          'is_active': true,
          'is_deleted': false,
          'mali_yil': currentFiscalYear,
          'updated_at': DateTime.now().toUtc().toIso8601String(),
        };
        return payload;
      }).toList();

      try {
        await client.from('stoklar').upsert(payloads, onConflict: 'uuid');
        successCount += batch.length;
      } catch (e) {
        debugPrint('[SupabaseService] saveStoklarBatch batch hatası: $e');
        // Batch başarısız olursa tek tek dene
        for (final item in batch) {
          final ok = await saveStok(item);
          if (ok) successCount++;
        }
      }

      if (onProgress != null) {
        onProgress(successCount, stoklar.length);
      }
    }
    return successCount;
  }

  /// Bozuk/anlamsız karakterler içeren (binary bozulması) stok kartlarını temizler
  Future<int> cleanCorruptedStoklar() async {
    try {
      final res = await client
          .from('stoklar')
          .select('uuid, kod, stok_kodu, ad, stok_adi')
          .eq('tenant_id', currentTenantId)
          .eq('is_deleted', false);

      final list = (res as List<dynamic>? ?? []);
      int cleaned = 0;
      final badUuids = <String>[];

      final badCharRegex = RegExp(r'[\uFFFD\x00-\x08\x0B\x0C\x0E-\x1F]');
      for (final row in list) {
        final kod = (row['kod'] ?? row['stok_kodu'] ?? '').toString();
        final ad = (row['ad'] ?? row['stok_adi'] ?? '').toString();
        final uuid = (row['uuid'] ?? '').toString();

        if (uuid.isEmpty) continue;

        // Kod veya Ad içinde Unicode REPLACEMENT CHARACTER veya binary karakter varsa bozuktur
        if (kod.contains('\uFFFD') || ad.contains('\uFFFD') ||
            badCharRegex.hasMatch(kod) || badCharRegex.hasMatch(ad) ||
            kod.contains('\$') || kod.startsWith('+N') || kod.contains('VLe')) {
          badUuids.add(uuid);
        }
      }

      if (badUuids.isNotEmpty) {
        for (final u in badUuids) {
          await deleteStok(u);
          cleaned++;
        }
      }
      return cleaned;
    } catch (e) {
      debugPrint('[SupabaseService] cleanCorruptedStoklar hatası: $e');
      return 0;
    }
  }

  Future<bool> deleteStok(String idOrUuid) async {
    try {
      final now = DateTime.now().toUtc().toIso8601String();
      final idInt = int.tryParse(idOrUuid);
      var query = client
          .from('stoklar')
          .update({
            'is_deleted': true,
            'deleted_at': now,
            'updated_at': now,
          })
          .eq('tenant_id', currentTenantId);
      if (idInt != null && idInt > 0) {
        await query.eq('id', idInt);
      } else {
        await query.eq('uuid', idOrUuid);
      }
      return true;
    } catch (e) {
      debugPrint('[SupabaseService] deleteStok error: $e');
      return false;
    }
  }

  // --- CARİ HAREKETLER (EKSTRE) ---
  Future<List<CariHareket>> fetchCariHareketler(
    String cariUuid, [
    String cariId = '',
  ]) async {
    try {
      var query = client
          .from('cari_hareketler')
          .select()
          .eq('tenant_id', currentTenantId)
          .eq('is_deleted', false)
          .eq('mali_yil', currentFiscalYear);

      final parsedFirstAsInt = int.tryParse(cariUuid);
      if (cariUuid.isNotEmpty && parsedFirstAsInt == null) {
        query = query.eq('cari_uuid', cariUuid);
      } else if (parsedFirstAsInt != null && parsedFirstAsInt > 0) {
        query = query.eq('cari_id', parsedFirstAsInt);
      } else if (cariId.isNotEmpty && cariId != '0') {
        query = query.eq('cari_id', int.tryParse(cariId) ?? 0);
      }

      final data = await query.order('tarih', ascending: false);
      return (data as List).map((e) => CariHareket.fromJson(e)).toList();
    } catch (e) {
      debugPrint('[SupabaseService] fetchCariHareketler error: $e');
      return [];
    }
  }

  Future<bool> saveCariHareket(CariHareket hareket) async {
    try {
      final now = DateTime.now().toUtc().toIso8601String();
      final idInt = int.tryParse(hareket.id);
      final finalId = (idInt != null && idInt > 0)
          ? idInt
          : AppConstants.generateWebId();
      final finalUuid = (hareket.uuid.isNotEmpty && hareket.uuid != '0')
          ? hareket.uuid
          : AppConstants.generateUuid();

      int? resolvedCariId = int.tryParse(hareket.cariId);
      String resolvedCariUuid = hareket.cariUuid;
      if (resolvedCariUuid.isEmpty && resolvedCariId == null && hareket.cariId.isNotEmpty) {
        resolvedCariUuid = hareket.cariId;
      }

      final payload = <String, dynamic>{
        'id': finalId,
        'uuid': finalUuid,
        'tenant_id': currentTenantId,
        'cari_id': resolvedCariId,
        'cari_uuid': resolvedCariUuid,
        'cari_unvan': hareket.cariUnvan,
        'evrak_no': hareket.evrakNo,
        'islem_turu': hareket.islemTuru,
        'aciklama': hareket.aciklama,
        'borc': hareket.borc,
        'alacak': hareket.alacak,
        'tarih': hareket.tarih.toIso8601String(),
        'vade_tarihi': hareket.vadeTarihi?.toIso8601String(),
        'mali_yil': currentFiscalYear,
        'is_deleted': false,
        'updated_at': now,
      };

      await client.from('cari_hareketler').upsert(payload, onConflict: 'uuid');

      // Cari Kart Bakiye Güncelleme
      final cariTarget = resolvedCariUuid.isNotEmpty
          ? resolvedCariUuid
          : hareket.cariId;
      if (cariTarget.isNotEmpty) {
        var cQuery = client
            .from('cariler')
            .select('bakiye, borc, alacak')
            .eq('tenant_id', currentTenantId);
        final isInt = int.tryParse(cariTarget) != null;
        final cariResp = isInt
            ? await cQuery.eq('id', int.parse(cariTarget)).maybeSingle()
            : await cQuery.eq('uuid', cariTarget).maybeSingle();

        if (cariResp != null) {
          final currentBorc = (cariResp['borc'] as num?)?.toDouble() ?? 0.0;
          final currentAlacak = (cariResp['alacak'] as num?)?.toDouble() ?? 0.0;
          final newBorc = currentBorc + hareket.borc;
          final newAlacak = currentAlacak + hareket.alacak;
          final newBakiye = newBorc - newAlacak;

          var uQuery = client
              .from('cariler')
              .update({
                'borc': newBorc,
                'alacak': newAlacak,
                'bakiye': newBakiye,
                'updated_at': now,
              })
              .eq('tenant_id', currentTenantId);
          if (isInt) {
            await uQuery.eq('id', int.parse(cariTarget));
          } else {
            await uQuery.eq('uuid', cariTarget);
          }
        }
      }
      return true;
    } catch (e) {
      debugPrint('[SupabaseService] saveCariHareket error: $e');
      return false;
    }
  }

  Future<bool> deleteCariHareket(CariHareket hareket) async {
    try {
      final now = DateTime.now().toUtc().toIso8601String();
      // 1. Soft-delete hareket
      if (hareket.uuid.isNotEmpty) {
        await client
            .from('cari_hareketler')
            .update({'is_deleted': true, 'deleted_at': now, 'updated_at': now})
            .eq('tenant_id', currentTenantId)
            .eq('uuid', hareket.uuid);
      } else if (hareket.id.isNotEmpty && hareket.id != '0') {
        await client
            .from('cari_hareketler')
            .update({'is_deleted': true, 'deleted_at': now, 'updated_at': now})
            .eq('tenant_id', currentTenantId)
            .eq('id', int.tryParse(hareket.id) ?? 0);
      }

      // 2. Cari Kart Bakiyesini Geri Düzelt
      final cariTarget = hareket.cariUuid.isNotEmpty ? hareket.cariUuid : hareket.cariId;
      if (cariTarget.isNotEmpty) {
        final isInt = int.tryParse(cariTarget) != null;
        var cQuery = client
            .from('cariler')
            .select('bakiye, borc, alacak')
            .eq('tenant_id', currentTenantId);
        final cariResp = isInt
            ? await cQuery.eq('id', int.parse(cariTarget)).maybeSingle()
            : await cQuery.eq('uuid', cariTarget).maybeSingle();

        if (cariResp != null) {
          final currentBorc = (cariResp['borc'] as num?)?.toDouble() ?? 0.0;
          final currentAlacak = (cariResp['alacak'] as num?)?.toDouble() ?? 0.0;
          final newBorc = (currentBorc - hareket.borc).clamp(0.0, double.infinity);
          final newAlacak = (currentAlacak - hareket.alacak).clamp(0.0, double.infinity);
          final newBakiye = newBorc - newAlacak;

          var uQuery = client
              .from('cariler')
              .update({
                'borc': newBorc,
                'alacak': newAlacak,
                'bakiye': newBakiye,
                'updated_at': now,
              })
              .eq('tenant_id', currentTenantId);
          if (isInt) {
            await uQuery.eq('id', int.parse(cariTarget));
          } else {
            await uQuery.eq('uuid', cariTarget);
          }
        }
      }
      return true;
    } catch (e) {
      debugPrint('[SupabaseService] deleteCariHareket error: $e');
      return false;
    }
  }

  // --- STOK HAREKETLER ---
  Future<List<StokHareket>> fetchStokHareketler(
    String stokUuid, [
    String stokId = '',
  ]) async {
    try {
      var query = client
          .from('stok_hareketler')
          .select()
          .eq('tenant_id', currentTenantId)
          .eq('is_deleted', false)
          .eq('mali_yil', currentFiscalYear);

      final parsedFirstAsInt = int.tryParse(stokUuid);
      if (stokUuid.isNotEmpty && parsedFirstAsInt == null) {
        query = query.eq('stok_uuid', stokUuid);
      } else if (parsedFirstAsInt != null && parsedFirstAsInt > 0) {
        query = query.eq('stok_id', parsedFirstAsInt);
      } else if (stokId.isNotEmpty && stokId != '0') {
        query = query.eq('stok_id', int.tryParse(stokId) ?? 0);
      }

      final data = await query.order('tarih', ascending: false);
      return (data as List).map((e) => StokHareket.fromJson(e)).toList();
    } catch (e) {
      debugPrint('[SupabaseService] fetchStokHareketler error: $e');
      return [];
    }
  }

  Future<bool> saveStokHareket(StokHareket hareket) async {
    try {
      final now = DateTime.now().toUtc().toIso8601String();
      final idInt = int.tryParse(hareket.id);
      final finalId = (idInt != null && idInt > 0)
          ? idInt
          : AppConstants.generateWebId();
      final finalUuid = (hareket.uuid.isNotEmpty && hareket.uuid != '0')
          ? hareket.uuid
          : AppConstants.generateUuid();
      final isGiris = hareket.hareketTuru.toUpperCase().contains('GİR') ||
          hareket.hareketTuru.toUpperCase().contains('GIR') ||
          hareket.giren > 0;

      int? resolvedStokId = int.tryParse(hareket.stokId);
      String resolvedStokUuid = hareket.stokUuid;
      if (resolvedStokUuid.isEmpty && resolvedStokId == null && hareket.stokId.isNotEmpty) {
        resolvedStokUuid = hareket.stokId;
      }

      final payload = <String, dynamic>{
        'id': finalId,
        'uuid': finalUuid,
        'tenant_id': currentTenantId,
        'stok_id': resolvedStokId ?? 0,
        'stok_uuid': resolvedStokUuid,
        'stok_kodu': hareket.stokKodu,
        'stok_adi': hareket.stokAdi,
        'tarih': hareket.tarih.toIso8601String(),
        'evrak_no': hareket.evrakNo,
        'islem_turu': hareket.hareketTuru,
        'hareket_turu': hareket.hareketTuru,
        'miktar': hareket.miktar,
        'giren': isGiris ? hareket.miktar : 0.0,
        'cikan': isGiris ? 0.0 : hareket.miktar,
        'birim': hareket.birim,
        'fiyat': hareket.birimFiyat,
        'birim_fiyat': hareket.birimFiyat,
        'toplam_tutar': hareket.toplamTutar,
        'aciklama': hareket.aciklama,
        'mali_yil': currentFiscalYear,
        'is_deleted': false,
        'updated_at': now,
      };

      await client.from('stok_hareketler').upsert(payload, onConflict: 'uuid');

      // Stok Kartı Mevcut Miktarını Güncelle
      final stokTarget = resolvedStokUuid.isNotEmpty
          ? resolvedStokUuid
          : hareket.stokId;
      if (stokTarget.isNotEmpty && stokTarget != '0') {
        final isInt = int.tryParse(stokTarget) != null;
        var sQuery = client
            .from('stoklar')
            .select('miktar')
            .eq('tenant_id', currentTenantId);
        final sResp = isInt
            ? await sQuery.eq('id', int.parse(stokTarget)).maybeSingle()
            : await sQuery.eq('uuid', stokTarget).maybeSingle();

        if (sResp != null) {
          final curMiktar = (sResp['miktar'] as num?)?.toDouble() ?? 0.0;
          final newMiktar = isGiris
              ? (curMiktar + hareket.miktar)
              : (curMiktar - hareket.miktar);

          var uQuery = client
              .from('stoklar')
              .update({
                'miktar': newMiktar,
                'mevcut_miktar': newMiktar,
                'updated_at': now,
              })
              .eq('tenant_id', currentTenantId);
          if (isInt) {
            await uQuery.eq('id', int.parse(stokTarget));
          } else {
            await uQuery.eq('uuid', stokTarget);
          }
        }
      }
      return true;
    } catch (e) {
      debugPrint('[SupabaseService] saveStokHareket error: $e');
      return false;
    }
  }

  Future<bool> deleteStokHareket(StokHareket hareket) async {
    try {
      final now = DateTime.now().toUtc().toIso8601String();
      // 1. Soft delete stok hareketi
      if (hareket.uuid.isNotEmpty) {
        await client
            .from('stok_hareketler')
            .update({'is_deleted': true, 'deleted_at': now, 'updated_at': now})
            .eq('tenant_id', currentTenantId)
            .eq('uuid', hareket.uuid);
      } else if (hareket.id.isNotEmpty && hareket.id != '0') {
        await client
            .from('stok_hareketler')
            .update({'is_deleted': true, 'deleted_at': now, 'updated_at': now})
            .eq('tenant_id', currentTenantId)
            .eq('id', int.tryParse(hareket.id) ?? 0);
      }

      // 2. Stok Miktarını Geri Düzelt
      final stokTarget = hareket.stokUuid.isNotEmpty
          ? hareket.stokUuid
          : hareket.stokId;
      if (stokTarget.isNotEmpty && stokTarget != '0') {
        final isInt = int.tryParse(stokTarget) != null;
        var sQuery = client
            .from('stoklar')
            .select('miktar')
            .eq('tenant_id', currentTenantId);
        final sResp = isInt
            ? await sQuery.eq('id', int.parse(stokTarget)).maybeSingle()
            : await sQuery.eq('uuid', stokTarget).maybeSingle();

        if (sResp != null) {
          final curMiktar = (sResp['miktar'] as num?)?.toDouble() ?? 0.0;
          final isGiris = hareket.hareketTuru.toUpperCase().contains('GİR') ||
              hareket.hareketTuru.toUpperCase().contains('GIR') ||
              hareket.giren > 0;
          final newMiktar = isGiris
              ? (curMiktar - hareket.miktar)
              : (curMiktar + hareket.miktar);

          var uQuery = client
              .from('stoklar')
              .update({
                'miktar': newMiktar,
                'mevcut_miktar': newMiktar,
                'updated_at': now,
              })
              .eq('tenant_id', currentTenantId);
          if (isInt) {
            await uQuery.eq('id', int.parse(stokTarget));
          } else {
            await uQuery.eq('uuid', stokTarget);
          }
        }
      }
      return true;
    } catch (e) {
      debugPrint('[SupabaseService] deleteStokHareket error: $e');
      return false;
    }
  }

  // --- FATURALAR & DETAYLAR ---
  Future<List<Fatura>> fetchFaturalar() async {
    try {
      final data = await client
          .from('faturalar')
          .select()
          .eq('tenant_id', currentTenantId)
          .eq('is_deleted', false)
          .eq('mali_yil', currentFiscalYear)
          .order('tarih', ascending: false);

      return (data as List).map((e) => Fatura.fromJson(e)).toList();
    } catch (e) {
      debugPrint('[SupabaseService] fetchFaturalar error: $e');
      return [];
    }
  }

  Future<List<FaturaDetay>> fetchFaturaDetaylar(String faturaUuid) async {
    try {
      final data = await client
          .from('fatura_detaylar')
          .select()
          .eq('tenant_id', currentTenantId)
          .eq('fatura_uuid', faturaUuid)
          .eq('is_deleted', false);

      return (data as List).map((e) => FaturaDetay.fromJson(e)).toList();
    } catch (e) {
      debugPrint('[SupabaseService] fetchFaturaDetaylar error: $e');
      return [];
    }
  }

  Future<bool> saveFaturaWithDetails(
    Fatura fatura,
    List<FaturaDetay> detaylar,
  ) async {
    try {
      final turLower = fatura.tur.toLowerCase();
      final isIade = turLower.contains('iade') || fatura.tur.contains('İade');
      final isSatisBase = turLower.contains('sat');
      final isSatisIade = isSatisBase && isIade;
      final isAlisIade = !isSatisBase && isIade;

      // Stok yönü: Alış Faturası veya Satış İade -> Stok Girişi (giren)
      // Satış Faturası veya Alış İade -> Stok Çıkışı (cikan)
      final isStockInflow = (!isSatisBase && !isIade) || isSatisIade;
      // Cari/Finans yönü: Satış Faturası veya Alış İade -> Cari Borç / Tahsilat (giren)
      // Alış Faturası veya Satış İade -> Cari Alacak / Ödeme (cikan)
      final isCariDebit = (isSatisBase && !isIade) || isAlisIade;

      final isCashOrCard =
          fatura.odemeSekli == 'Nakit' ||
          fatura.odemeSekli == 'Kredi Kartı' ||
          fatura.odemeSekli == 'Banka Havalesi';

      final now = DateTime.now().toUtc().toIso8601String();
      final faturaIdInt = int.tryParse(fatura.id);
      final finalFaturaId = (faturaIdInt != null && faturaIdInt > 0)
          ? faturaIdInt
          : AppConstants.generateWebId();
      final finalFaturaUuid = (fatura.uuid.isNotEmpty && fatura.uuid != '0')
          ? fatura.uuid
          : AppConstants.generateUuid();
      final finalFaturaNo = fatura.faturaNo.isNotEmpty
          ? fatura.faturaNo
          : AppConstants.generateWebDocumentNo('FTR', fatura.tarih);
      final finalMaliYil = fatura.maliYil > 0 ? fatura.maliYil : currentFiscalYear;

      final isKapali = isCashOrCard || fatura.isKapali;
      final odenenTutar = isCashOrCard ? fatura.genelToplam : fatura.odenen;
      final kalanTutar = isKapali
          ? 0.0
          : (fatura.genelToplam - odenenTutar).clamp(0.0, double.infinity);
      final odemeDurumu = isKapali
          ? 'Kapalı'
          : (odenenTutar > 0 ? 'Kısmi Ödendi' : 'Açık');

      // 1. Fatura Ana Kayıt Payload
      final faturaPayload = <String, dynamic>{
        'id': finalFaturaId,
        'uuid': finalFaturaUuid,
        'tenant_id': currentTenantId,
        'fatura_no': finalFaturaNo,
        'tur': fatura.tur,
        'fatura_turu': fatura.tur,
        'fatura_tipi': fatura.faturaTipi.isNotEmpty ? fatura.faturaTipi : fatura.tur,
        'cari_id': int.tryParse(fatura.cariId),
        'cari_uuid': fatura.cariUuid,
        'cari_unvan': fatura.cariUnvan,
        'tarih': fatura.tarih.toIso8601String(),
        'vade_tarihi': fatura.vadeTarihi?.toIso8601String(),
        'ara_toplam': fatura.araToplam,
        'kdv_toplam': fatura.kdvToplam,
        'genel_toplam': fatura.genelToplam,
        'iskonto_toplam': fatura.iskontoToplam,
        'tevkifat_toplam': fatura.tevkifatToplam,
        'odenecek_tutar': fatura.odenecekTutar,
        'odenen': odenenTutar,
        'kalan_tutar': kalanTutar,
        'is_kapali': isKapali,
        'odeme_durumu': odemeDurumu,
        'odeme_sekli': fatura.odemeSekli,
        'kasa_id': int.tryParse(fatura.kasaId),
        'banka_id': int.tryParse(fatura.bankaId),
        'baglanti_evrak_no': fatura.baglantiEvrakNo,
        'mali_yil': finalMaliYil,
        'aciklama': fatura.aciklama,
        'durum': fatura.durum,
        'is_deleted': false,
        'updated_at': now,
      };

      // Her detay satırı için benzersiz UUID ve Web ID hazırla ('0' hatasını engelle)
      final detailPayloads = <Map<String, dynamic>>[];
      for (final d in detaylar) {
        final dIdInt = int.tryParse(d.id);
        final finalDetayId = (dIdInt != null && dIdInt > 0)
            ? dIdInt
            : AppConstants.generateWebId();
        final finalDetayUuid = (d.uuid.isNotEmpty && d.uuid != '0')
            ? d.uuid
            : ((d.id.isNotEmpty && d.id != '0' && dIdInt == null)
                  ? d.id
                  : AppConstants.generateUuid());

        detailPayloads.add({
          'id': finalDetayId,
          'uuid': finalDetayUuid,
          'tenant_id': currentTenantId,
          'fatura_id': finalFaturaId,
          'fatura_uuid': finalFaturaUuid,
          'stok_id': int.tryParse(d.stokId),
          'stok_uuid': d.stokUuid,
          'stok_kodu': d.stokKodu,
          'stok_adi': d.stokAdi,
          'miktar': d.miktar,
          'birim': d.birim,
          'birim_fiyat': d.birimFiyat,
          'fiyat': d.birimFiyat,
          'kdv_orani': d.kdvOrani,
          'kdv_tutari': d.kdvTutari,
          'iskonto_orani': d.iskontoOrani,
          'iskonto_tutari': d.iskontoTutari,
          'tevkifat_orani': d.tevkifatOrani,
          'tevkifat_tutari': d.tevkifatTutari,
          'tevkifat_kodu': d.tevkifatKodu,
          'toplam_tutar': d.toplamTutar,
          'tutar': d.toplamTutar,
          'mali_yil': finalMaliYil,
          'is_deleted': false,
          'updated_at': now,
        });
      }

      // Öncelik 1: Atomik PostgreSQL RPC (save_invoice_atomic)
      try {
        final atomicPayload = {
          'idempotency_key': 'inv_${currentTenantId}_${finalFaturaUuid}_$now',
          'tenant_id': currentTenantId,
          'fatura': faturaPayload,
          'detaylar': detailPayloads,
        };
        final rpcRes = await client.rpc(
          'save_invoice_atomic',
          params: {'p_payload': atomicPayload},
        );
        if (rpcRes is Map && (rpcRes['status'] == 'success' || rpcRes['status'] == 'duplicate' || rpcRes['success'] == true)) {
          return true;
        }
      } catch (rpcErr) {
        debugPrint('[SupabaseService] save_invoice_atomic RPC fallback: $rpcErr');
      }

      // Öncelik 2 (Fallback): Düzenleme durumunda eski hareketleri geri al / temizle
      await _cleanupExistingInvoiceMovements(
        faturaUuid: finalFaturaUuid,
        evrakNo: finalFaturaNo,
        now: now,
      );

      await client.from('faturalar').upsert(faturaPayload, onConflict: 'uuid');

      // 2. Fatura Detayları & Stok Hareketleri
      for (int i = 0; i < detaylar.length; i++) {
        final d = detaylar[i];
        final dPayload = detailPayloads[i];
        await client.from('fatura_detaylar').upsert(dPayload, onConflict: 'uuid');

        final shPayload = <String, dynamic>{
          'id': AppConstants.generateWebId(),
          'uuid': AppConstants.generateUuid(),
          'tenant_id': currentTenantId,
          'fatura_id': finalFaturaId,
          'fatura_uuid': finalFaturaUuid,
          'stok_id': int.tryParse(d.stokId),
          'stok_uuid': d.stokUuid,
          'stok_kodu': d.stokKodu,
          'stok_adi': d.stokAdi,
          'evrak_no': finalFaturaNo,
          'islem_turu': fatura.tur,
          'hareket_turu': isStockInflow ? 'GİRİŞ' : 'ÇIKIŞ',
          'miktar': d.miktar,
          'birim': d.birim,
          'fiyat': d.birimFiyat,
          'birim_fiyat': d.birimFiyat,
          'toplam_tutar': d.toplamTutar,
          'giren': isStockInflow ? d.miktar : 0.0,
          'cikan': isStockInflow ? 0.0 : d.miktar,
          'tarih': fatura.tarih.toIso8601String(),
          'mali_yil': finalMaliYil,
          'is_deleted': false,
          'updated_at': now,
        };
        await client.from('stok_hareketler').upsert(shPayload, onConflict: 'uuid');

        // Stok kartında mevcut miktarı düş/artır
        final stokTarget = d.stokUuid.isNotEmpty ? d.stokUuid : d.stokId;
        if (stokTarget.isNotEmpty && stokTarget != '0') {
          final isInt = int.tryParse(stokTarget) != null;
          var sQuery = client
              .from('stoklar')
              .select('miktar')
              .eq('tenant_id', currentTenantId);
          final sResp = isInt
              ? await sQuery.eq('id', int.parse(stokTarget)).maybeSingle()
              : await sQuery.eq('uuid', stokTarget).maybeSingle();

          if (sResp != null) {
            final curMiktar = (sResp['miktar'] as num?)?.toDouble() ?? 0.0;
            final newMiktar = isStockInflow
                ? (curMiktar + d.miktar)
                : (curMiktar - d.miktar);
            var uQuery = client
                .from('stoklar')
                .update({
                  'miktar': newMiktar,
                  'mevcut_miktar': newMiktar,
                  'updated_at': now,
                })
                .eq('tenant_id', currentTenantId);
            if (isInt) {
              await uQuery.eq('id', int.parse(stokTarget));
            } else {
              await uQuery.eq('uuid', stokTarget);
            }
          }
        }
      }

      // 3. Cari Hareket Oluştur
      final hasCari = (fatura.cariId.isNotEmpty && fatura.cariId != '0') ||
          fatura.cariUuid.isNotEmpty;

      if (hasCari) {
        final chPayload = <String, dynamic>{
          'id': AppConstants.generateWebId(),
          'uuid': AppConstants.generateUuid(),
          'tenant_id': currentTenantId,
          'cari_id': int.tryParse(fatura.cariId),
          'cari_uuid': fatura.cariUuid,
          'cari_unvan': fatura.cariUnvan,
          'fatura_id': finalFaturaId,
          'fatura_uuid': finalFaturaUuid,
          'evrak_no': finalFaturaNo,
          'islem_turu': fatura.tur,
          'aciklama':
              'Fatura: $finalFaturaNo (${fatura.odemeSekli}) ${fatura.aciklama}',
          'borc': isCariDebit ? fatura.genelToplam : 0.0,
          'alacak': isCariDebit ? 0.0 : fatura.genelToplam,
          'tarih': fatura.tarih.toIso8601String(),
          'vade_tarihi': fatura.vadeTarihi?.toIso8601String(),
          'mali_yil': finalMaliYil,
          'is_deleted': false,
          'updated_at': now,
        };
        await client.from('cari_hareketler').upsert(chPayload, onConflict: 'uuid');

        // Eğer peşin (Nakit/Kart/Banka) ise cariye kapatma tahsilat/ödeme hareketi de işlenir
        if (isCashOrCard) {
          final chKapama = <String, dynamic>{
            'id': AppConstants.generateWebId(),
            'uuid': AppConstants.generateUuid(),
            'tenant_id': currentTenantId,
            'cari_id': int.tryParse(fatura.cariId),
            'cari_uuid': fatura.cariUuid,
            'cari_unvan': fatura.cariUnvan,
            'fatura_id': finalFaturaId,
            'fatura_uuid': finalFaturaUuid,
            'evrak_no': finalFaturaNo,
            'islem_turu': isCariDebit
                ? 'Fatura Tahsilatı (${fatura.odemeSekli})'
                : 'Fatura Ödemesi (${fatura.odemeSekli})',
            'aciklama': 'Tahsilat/Ödeme: $finalFaturaNo',
            'borc': isCariDebit ? 0.0 : fatura.genelToplam,
            'alacak': isCariDebit ? fatura.genelToplam : 0.0,
            'tarih': fatura.tarih.toIso8601String(),
            'mali_yil': finalMaliYil,
            'is_deleted': false,
            'updated_at': now,
          };
          await client.from('cari_hareketler').upsert(chKapama, onConflict: 'uuid');
        } else {
          // Açık hesap ise cari bakiyesini güncelle
          final cariTarget = fatura.cariUuid.isNotEmpty
              ? fatura.cariUuid
              : fatura.cariId;
          final isInt = int.tryParse(cariTarget) != null;
          var cQuery = client
              .from('cariler')
              .select('bakiye, borc, alacak')
              .eq('tenant_id', currentTenantId);
          final cResp = isInt
              ? await cQuery.eq('id', int.parse(cariTarget)).maybeSingle()
              : await cQuery.eq('uuid', cariTarget).maybeSingle();

          if (cResp != null) {
            final curBorc = (cResp['borc'] as num?)?.toDouble() ?? 0.0;
            final curAlacak = (cResp['alacak'] as num?)?.toDouble() ?? 0.0;
            final newBorc = isCariDebit
                ? (curBorc + fatura.genelToplam)
                : curBorc;
            final newAlacak = !isCariDebit
                ? (curAlacak + fatura.genelToplam)
                : curAlacak;
            final newBakiye = newBorc - newAlacak;

            var uQuery = client
                .from('cariler')
                .update({
                  'borc': newBorc,
                  'alacak': newAlacak,
                  'bakiye': newBakiye,
                  'updated_at': now,
                })
                .eq('tenant_id', currentTenantId);
            if (isInt) {
              await uQuery.eq('id', int.parse(cariTarget));
            } else {
              await uQuery.eq('uuid', cariTarget);
            }
          }
        }
      }

      // 4. Otomatik Kasa / Banka Finans Entegrasyonu
      if (fatura.odemeSekli == 'Nakit' &&
          fatura.kasaId.isNotEmpty &&
          fatura.kasaId != '0') {
        final khPayload = <String, dynamic>{
          'id': AppConstants.generateWebId(),
          'uuid': AppConstants.generateUuid(),
          'tenant_id': currentTenantId,
          'kasa_id': int.tryParse(fatura.kasaId),
          'evrak_no': finalFaturaNo,
          'islem_turu': isCariDebit
              ? 'Fatura Tahsilatı (Nakit)'
              : 'Fatura Ödemesi (Nakit)',
          'cari_unvan': fatura.cariUnvan,
          'giren': isCariDebit ? fatura.genelToplam : 0.0,
          'cikan': isCariDebit ? 0.0 : fatura.genelToplam,
          'tutar': fatura.genelToplam,
          'aciklama': 'Fatura: $finalFaturaNo ${fatura.aciklama}',
          'tarih': fatura.tarih.toIso8601String(),
          'mali_yil': finalMaliYil,
          'is_deleted': false,
          'updated_at': now,
        };
        await client.from('kasa_hareketler').upsert(khPayload, onConflict: 'uuid');

        final kResp = await client
            .from('kasalar')
            .select('bakiye')
            .eq('tenant_id', currentTenantId)
            .eq('id', int.tryParse(fatura.kasaId) ?? 0)
            .maybeSingle();
        if (kResp != null) {
          final cur = (kResp['bakiye'] as num?)?.toDouble() ?? 0.0;
          final newBak = isCariDebit
              ? (cur + fatura.genelToplam)
              : (cur - fatura.genelToplam);
          await client
              .from('kasalar')
              .update({'bakiye': newBak, 'updated_at': now})
              .eq('tenant_id', currentTenantId)
              .eq('id', int.tryParse(fatura.kasaId) ?? 0);
        }
      } else if ((fatura.odemeSekli == 'Kredi Kartı' ||
              fatura.odemeSekli == 'Banka Havalesi') &&
          fatura.bankaId.isNotEmpty &&
          fatura.bankaId != '0') {
        final girenTutar = isCariDebit ? fatura.genelToplam : 0.0;
        final cikanTutar = isCariDebit ? 0.0 : fatura.genelToplam;
        final bhPayload = <String, dynamic>{
          'id': AppConstants.generateWebId(),
          'uuid': AppConstants.generateUuid(),
          'tenant_id': currentTenantId,
          'banka_id': int.tryParse(fatura.bankaId),
          'evrak_no': finalFaturaNo,
          'islem_turu': isCariDebit
              ? 'Fatura Tahsilatı (${fatura.odemeSekli})'
              : 'Fatura Ödemesi (${fatura.odemeSekli})',
          'cari_unvan': fatura.cariUnvan,
          'giren': girenTutar,
          'cikan': cikanTutar,
          'yatan': girenTutar,
          'ceken': cikanTutar,
          'gelir': girenTutar,
          'gider': cikanTutar,
          'tutar': fatura.genelToplam,
          'aciklama': 'Fatura: $finalFaturaNo ${fatura.aciklama}',
          'tarih': fatura.tarih.toIso8601String(),
          'mali_yil': finalMaliYil,
          'is_deleted': false,
          'updated_at': now,
        };
        await client.from('banka_hareketler').upsert(bhPayload, onConflict: 'uuid');

        final bResp = await client
            .from('bankalar')
            .select('bakiye')
            .eq('tenant_id', currentTenantId)
            .eq('id', int.tryParse(fatura.bankaId) ?? 0)
            .maybeSingle();
        if (bResp != null) {
          final cur = (bResp['bakiye'] as num?)?.toDouble() ?? 0.0;
          final newBak = isCariDebit
              ? (cur + fatura.genelToplam)
              : (cur - fatura.genelToplam);
          await client
              .from('bankalar')
              .update({'bakiye': newBak, 'updated_at': now})
              .eq('tenant_id', currentTenantId)
              .eq('id', int.tryParse(fatura.bankaId) ?? 0);
        }
      }

      return true;
    } catch (e) {
      debugPrint('[SupabaseService] saveFaturaWithDetails error: $e');
      return false;
    }
  }

  /// Fatura düzenleme veya silme öncesinde mevcut hareketleri geri alır ve soft-delete yapar.
  Future<void> _cleanupExistingInvoiceMovements({
    required String faturaUuid,
    required String evrakNo,
    required String now,
  }) async {
    if (faturaUuid.isEmpty) return;
    try {
      final existingFat = await client
          .from('faturalar')
          .select('uuid, fatura_no')
          .eq('tenant_id', currentTenantId)
          .eq('uuid', faturaUuid)
          .eq('is_deleted', false)
          .maybeSingle();
      if (existingFat == null) return;

      final oldEvrakNo = (existingFat['fatura_no'] ?? evrakNo).toString();

      // 1. Eski stok hareketlerini geri al ve soft-delete yap
      final oldStokMoves = await client
          .from('stok_hareketler')
          .select()
          .eq('tenant_id', currentTenantId)
          .eq('evrak_no', oldEvrakNo)
          .eq('is_deleted', false);
      for (final row in (oldStokMoves as List)) {
        final giren = (row['giren'] as num?)?.toDouble() ?? 0.0;
        final cikan = (row['cikan'] as num?)?.toDouble() ?? 0.0;
        final stokUuid = (row['stok_uuid'] ?? '').toString();
        final stokId = (row['stok_id'] as num?)?.toInt() ?? 0;

        if (stokUuid.isNotEmpty || stokId > 0) {
          var sQuery = client
              .from('stoklar')
              .select('miktar')
              .eq('tenant_id', currentTenantId);
          final sResp = stokUuid.isNotEmpty
              ? await sQuery.eq('uuid', stokUuid).maybeSingle()
              : await sQuery.eq('id', stokId).maybeSingle();
          if (sResp != null) {
            final cur = (sResp['miktar'] as num?)?.toDouble() ?? 0.0;
            final restored = cur - giren + cikan;
            var uQuery = client
                .from('stoklar')
                .update({
                  'miktar': restored,
                  'mevcut_miktar': restored,
                  'updated_at': now,
                })
                .eq('tenant_id', currentTenantId);
            if (stokUuid.isNotEmpty) {
              await uQuery.eq('uuid', stokUuid);
            } else {
              await uQuery.eq('id', stokId);
            }
          }
        }
      }
      await client
          .from('stok_hareketler')
          .update({'is_deleted': true, 'deleted_at': now, 'updated_at': now})
          .eq('tenant_id', currentTenantId)
          .eq('evrak_no', oldEvrakNo);

      // 2. Eski fatura detaylarını soft-delete yap
      await client
          .from('fatura_detaylar')
          .update({'is_deleted': true, 'deleted_at': now, 'updated_at': now})
          .eq('tenant_id', currentTenantId)
          .eq('fatura_uuid', faturaUuid);

      // 3. Eski cari hareketlerini geri al ve soft-delete yap
      final oldCariMoves = await client
          .from('cari_hareketler')
          .select()
          .eq('tenant_id', currentTenantId)
          .eq('fatura_uuid', faturaUuid)
          .eq('is_deleted', false);
      for (final row in (oldCariMoves as List)) {
        final borc = (row['borc'] as num?)?.toDouble() ?? 0.0;
        final alacak = (row['alacak'] as num?)?.toDouble() ?? 0.0;
        final cariUuid = (row['cari_uuid'] ?? '').toString();
        final cariId = (row['cari_id'] as num?)?.toInt() ?? 0;

        if (cariUuid.isNotEmpty || cariId > 0) {
          var cQuery = client
              .from('cariler')
              .select('borc, alacak, bakiye')
              .eq('tenant_id', currentTenantId);
          final cResp = cariUuid.isNotEmpty
              ? await cQuery.eq('uuid', cariUuid).maybeSingle()
              : await cQuery.eq('id', cariId).maybeSingle();
          if (cResp != null) {
            final curBorc = (cResp['borc'] as num?)?.toDouble() ?? 0.0;
            final curAlacak = (cResp['alacak'] as num?)?.toDouble() ?? 0.0;
            final newBorc = (curBorc - borc).clamp(0.0, double.infinity);
            final newAlacak = (curAlacak - alacak).clamp(0.0, double.infinity);
            var uQuery = client
                .from('cariler')
                .update({
                  'borc': newBorc,
                  'alacak': newAlacak,
                  'bakiye': newBorc - newAlacak,
                  'updated_at': now,
                })
                .eq('tenant_id', currentTenantId);
            if (cariUuid.isNotEmpty) {
              await uQuery.eq('uuid', cariUuid);
            } else {
              await uQuery.eq('id', cariId);
            }
          }
        }
      }
      await client
          .from('cari_hareketler')
          .update({'is_deleted': true, 'deleted_at': now, 'updated_at': now})
          .eq('tenant_id', currentTenantId)
          .eq('fatura_uuid', faturaUuid);

      // 4. Eski kasa ve banka hareketlerini geri al ve soft-delete yap
      if (oldEvrakNo.isNotEmpty) {
        final oldKasaMoves = await client
            .from('kasa_hareketler')
            .select()
            .eq('tenant_id', currentTenantId)
            .eq('evrak_no', oldEvrakNo)
            .eq('is_deleted', false);
        for (final row in (oldKasaMoves as List)) {
          final giren = (row['giren'] as num?)?.toDouble() ?? 0.0;
          final cikan = (row['cikan'] as num?)?.toDouble() ?? 0.0;
          final kasaId = (row['kasa_id'] as num?)?.toInt() ?? 0;
          if (kasaId > 0) {
            final kResp = await client
                .from('kasalar')
                .select('bakiye')
                .eq('tenant_id', currentTenantId)
                .eq('id', kasaId)
                .maybeSingle();
            if (kResp != null) {
              final cur = (kResp['bakiye'] as num?)?.toDouble() ?? 0.0;
              await client
                  .from('kasalar')
                  .update({'bakiye': cur - giren + cikan, 'updated_at': now})
                  .eq('tenant_id', currentTenantId)
                  .eq('id', kasaId);
            }
          }
        }
        await client
            .from('kasa_hareketler')
            .update({'is_deleted': true, 'deleted_at': now, 'updated_at': now})
            .eq('tenant_id', currentTenantId)
            .eq('evrak_no', oldEvrakNo);

        final oldBankaMoves = await client
            .from('banka_hareketler')
            .select()
            .eq('tenant_id', currentTenantId)
            .eq('evrak_no', oldEvrakNo)
            .eq('is_deleted', false);
        for (final row in (oldBankaMoves as List)) {
          final giren = ((row['giren'] ?? row['yatan'] ?? row['gelir']) as num?)?.toDouble() ?? 0.0;
          final cikan = ((row['cikan'] ?? row['ceken'] ?? row['gider']) as num?)?.toDouble() ?? 0.0;
          final bankaId = (row['banka_id'] as num?)?.toInt() ?? 0;
          if (bankaId > 0) {
            final bResp = await client
                .from('bankalar')
                .select('bakiye')
                .eq('tenant_id', currentTenantId)
                .eq('id', bankaId)
                .maybeSingle();
            if (bResp != null) {
              final cur = (bResp['bakiye'] as num?)?.toDouble() ?? 0.0;
              await client
                  .from('bankalar')
                  .update({'bakiye': cur - giren + cikan, 'updated_at': now})
                  .eq('tenant_id', currentTenantId)
                  .eq('id', bankaId);
            }
          }
        }
        await client
            .from('banka_hareketler')
            .update({'is_deleted': true, 'deleted_at': now, 'updated_at': now})
            .eq('tenant_id', currentTenantId)
            .eq('evrak_no', oldEvrakNo);
      }
    } catch (e) {
      debugPrint('[SupabaseService] _cleanupExistingInvoiceMovements warning: $e');
    }
  }

  // --- DÖNÜŞÜM İŞ AKIŞLARI (TEKLİF -> SİPARİŞ -> FATURA) ---
  Future<String?> convertTeklifToSiparis(String teklifUuid) async {
    try {
      final tResp = await client
          .from('teklifler')
          .select()
          .eq('tenant_id', currentTenantId)
          .eq('uuid', teklifUuid)
          .maybeSingle();
      if (tResp == null) return null;

      final teklif = Teklif.fromJson(tResp);
      final tDetaylar = await fetchTeklifDetaylar(teklifUuid);

      final now = DateTime.now();
      final siparisNo = AppConstants.generateWebDocumentNo('SIP', now);
      final siparisUuid = AppConstants.generateUuid();

      final siparis = Siparis(
        id: AppConstants.generateWebId().toString(),
        uuid: siparisUuid,
        siparisNo: siparisNo,
        tur: teklif.tur,
        cariId: teklif.cariId,
        cariUuid: teklif.cariUuid,
        cariUnvan: teklif.cariUnvan,
        tarih: now,
        teslimTarihi: now.add(const Duration(days: 7)),
        araToplam: teklif.araToplam,
        kdvToplam: teklif.kdvToplam,
        genelToplam: teklif.genelToplam,
        durum: 'Onaylandı',
        aciklama:
            'Tekliften dönüştürüldü: ${teklif.teklifNo}. ${teklif.aciklama}',
        donusenEvrakNo: teklif.teklifNo,
        donusenEvrakTuru: 'Teklif',
        maliYil: currentFiscalYear,
      );

      final siparisDetaylar = tDetaylar.map((d) {
        return SiparisDetay(
          id: AppConstants.generateWebId().toString(),
          uuid: AppConstants.generateUuid(),
          stokId: d.stokId,
          stokUuid: d.stokUuid,
          stokKodu: d.stokKodu,
          stokAdi: d.stokAdi,
          birim: d.birim,
          miktar: d.miktar,
          birimFiyat: d.birimFiyat,
          kdvOrani: d.kdvOrani,
          kdvTutari: d.kdvTutari,
          toplamTutar: d.toplamTutar,
        );
      }).toList();

      final ok = await saveSiparisWithDetails(siparis, siparisDetaylar);
      if (ok) {
        await client
            .from('teklifler')
            .update({
              'durum': 'Siparişleşti',
              'donusen_evrak_no': siparisNo,
              'donusen_evrak_turu': 'Sipariş',
              'updated_at': now.toUtc().toIso8601String(),
            })
            .eq('tenant_id', currentTenantId)
            .eq('uuid', teklifUuid);
        return siparisNo;
      }
      return null;
    } catch (e) {
      debugPrint('[SupabaseService] convertTeklifToSiparis error: $e');
      return null;
    }
  }

  Future<String?> convertSiparisToFatura(
    String siparisUuid, {
    String odemeSekli = 'Açık Hesap',
    String? kasaId,
    String? bankaId,
  }) async {
    try {
      final sResp = await client
          .from('siparisler')
          .select()
          .eq('tenant_id', currentTenantId)
          .eq('uuid', siparisUuid)
          .maybeSingle();
      if (sResp == null) return null;

      final siparis = Siparis.fromJson(sResp);
      final sDetaylar = await fetchSiparisDetaylar(siparisUuid);

      final now = DateTime.now();
      final faturaNo = AppConstants.generateWebDocumentNo('FTR', now);
      final faturaUuid = AppConstants.generateUuid();
      final faturaTur = siparis.tur.toLowerCase().contains('al')
          ? 'Alış Faturası'
          : 'Satış Faturası';

      final fatura = Fatura(
        id: AppConstants.generateWebId().toString(),
        uuid: faturaUuid,
        faturaNo: faturaNo,
        tur: faturaTur,
        faturaTipi: faturaTur,
        tarih: now,
        vadeTarihi: now.add(const Duration(days: 30)),
        cariId: siparis.cariId,
        cariUuid: siparis.cariUuid,
        cariUnvan: siparis.cariUnvan,
        araToplam: siparis.araToplam,
        kdvToplam: siparis.kdvToplam,
        genelToplam: siparis.genelToplam,
        odemeSekli: odemeSekli,
        kasaId: kasaId ?? '',
        bankaId: bankaId ?? '',
        baglantiEvrakNo: siparis.siparisNo,
        maliYil: currentFiscalYear,
        aciklama:
            'Siparişten faturalandı: ${siparis.siparisNo}. ${siparis.aciklama}',
        durum: 'Onaylandı',
      );

      final faturaDetaylar = sDetaylar.map((d) {
        return FaturaDetay(
          id: AppConstants.generateWebId().toString(),
          uuid: AppConstants.generateUuid(),
          stokId: d.stokId,
          stokUuid: d.stokUuid,
          stokKodu: d.stokKodu,
          stokAdi: d.stokAdi,
          miktar: d.miktar,
          birim: d.birim,
          birimFiyat: d.birimFiyat,
          kdvOrani: d.kdvOrani.toInt(),
          kdvTutari: d.kdvTutari,
          toplamTutar: d.toplamTutar,
        );
      }).toList();

      final ok = await saveFaturaWithDetails(fatura, faturaDetaylar);
      if (ok) {
        await client
            .from('siparisler')
            .update({
              'durum': 'Faturalandı',
              'donusen_evrak_no': faturaNo,
              'donusen_evrak_turu': 'Fatura',
              'updated_at': now.toUtc().toIso8601String(),
            })
            .eq('tenant_id', currentTenantId)
            .eq('uuid', siparisUuid);
        return faturaNo;
      }
      return null;
    } catch (e) {
      debugPrint('[SupabaseService] convertSiparisToFatura error: $e');
      return null;
    }
  }

  Future<String?> convertTeklifToFatura(
    String teklifUuid, {
    String odemeSekli = 'Açık Hesap',
    String? kasaId,
    String? bankaId,
  }) async {
    try {
      final tResp = await client
          .from('teklifler')
          .select()
          .eq('tenant_id', currentTenantId)
          .eq('uuid', teklifUuid)
          .maybeSingle();
      if (tResp == null) return null;

      final teklif = Teklif.fromJson(tResp);
      final tDetaylar = await fetchTeklifDetaylar(teklifUuid);

      final now = DateTime.now();
      final faturaNo = AppConstants.generateWebDocumentNo('FTR', now);
      final faturaUuid = AppConstants.generateUuid();
      final faturaTur = teklif.tur.toLowerCase().contains('al')
          ? 'Alış Faturası'
          : 'Satış Faturası';

      final fatura = Fatura(
        id: AppConstants.generateWebId().toString(),
        uuid: faturaUuid,
        faturaNo: faturaNo,
        tur: faturaTur,
        faturaTipi: faturaTur,
        tarih: now,
        vadeTarihi: now.add(const Duration(days: 30)),
        cariId: teklif.cariId,
        cariUuid: teklif.cariUuid,
        cariUnvan: teklif.cariUnvan,
        araToplam: teklif.araToplam,
        kdvToplam: teklif.kdvToplam,
        genelToplam: teklif.genelToplam,
        odemeSekli: odemeSekli,
        kasaId: kasaId ?? '',
        bankaId: bankaId ?? '',
        baglantiEvrakNo: teklif.teklifNo,
        maliYil: currentFiscalYear,
        aciklama:
            'Tekliften direkt faturalandı: ${teklif.teklifNo}. ${teklif.aciklama}',
        durum: 'Onaylandı',
      );

      final faturaDetaylar = tDetaylar.map((d) {
        return FaturaDetay(
          id: AppConstants.generateWebId().toString(),
          uuid: AppConstants.generateUuid(),
          stokId: d.stokId,
          stokUuid: d.stokUuid,
          stokKodu: d.stokKodu,
          stokAdi: d.stokAdi,
          miktar: d.miktar,
          birim: d.birim,
          birimFiyat: d.birimFiyat,
          kdvOrani: d.kdvOrani.toInt(),
          kdvTutari: d.kdvTutari,
          toplamTutar: d.toplamTutar,
        );
      }).toList();

      final ok = await saveFaturaWithDetails(fatura, faturaDetaylar);
      if (ok) {
        await client
            .from('teklifler')
            .update({
              'durum': 'Faturalandı',
              'donusen_evrak_no': faturaNo,
              'donusen_evrak_turu': 'Fatura',
              'updated_at': now.toUtc().toIso8601String(),
            })
            .eq('tenant_id', currentTenantId)
            .eq('uuid', teklifUuid);
        return faturaNo;
      }
      return null;
    } catch (e) {
      debugPrint('[SupabaseService] convertTeklifToFatura error: $e');
      return null;
    }
  }

  Future<bool> deleteFatura(String idOrUuid) async {
    try {
      final now = DateTime.now().toUtc().toIso8601String();
      final idInt = int.tryParse(idOrUuid);

      var findQuery = client
          .from('faturalar')
          .select('id, uuid, fatura_no')
          .eq('tenant_id', currentTenantId);
      final fatRow = (idInt != null && idInt > 0)
          ? await findQuery.eq('id', idInt).maybeSingle()
          : await findQuery.eq('uuid', idOrUuid).maybeSingle();

      final targetUuid = (fatRow?['uuid'] ?? (idInt == null ? idOrUuid : '')).toString();
      final targetEvrakNo = (fatRow?['fatura_no'] ?? '').toString();

      // Tüm bağlı stok, cari, kasa, banka hareketlerini geri al ve soft-delete yap
      if (targetUuid.isNotEmpty) {
        await _cleanupExistingInvoiceMovements(
          faturaUuid: targetUuid,
          evrakNo: targetEvrakNo,
          now: now,
        );
      }

      var delQuery = client
          .from('faturalar')
          .update({'is_deleted': true, 'deleted_at': now, 'updated_at': now})
          .eq('tenant_id', currentTenantId);
      if (idInt != null && idInt > 0) {
        await delQuery.eq('id', idInt);
      } else {
        await delQuery.eq('uuid', idOrUuid);
      }

      return true;
    } catch (e) {
      debugPrint('[SupabaseService] deleteFatura error: $e');
      return false;
    }
  }

  // --- KASA & BANKA ---
  Future<List<KasaBankaHesap>> fetchKasaBanka() async {
    try {
      final kasalar = await client
          .from('kasalar')
          .select()
          .eq('tenant_id', currentTenantId)
          .eq('is_deleted', false);

      final bankalar = await client
          .from('bankalar')
          .select()
          .eq('tenant_id', currentTenantId)
          .eq('is_deleted', false);

      final list = <KasaBankaHesap>[];
      for (final k in kasalar) {
        list.add(
          KasaBankaHesap(
            id: k['id']?.toString() ?? '',
            hesapAdi: k['kasa_adi'] ?? k['hesap_adi'] ?? k['ad'] ?? '',
            hesapTuru: 'Kasa',
            hesapNo: k['kasa_kodu'] ?? '',
            bakiye: (k['bakiye'] as num?)?.toDouble() ?? 0.0,
            paraBirimi: k['para_birimi'] ?? 'TL',
          ),
        );
      }
      for (final b in bankalar) {
        list.add(
          KasaBankaHesap(
            id: b['id']?.toString() ?? '',
            hesapAdi: b['banka_adi'] ?? b['hesap_adi'] ?? '',
            hesapTuru: 'Banka',
            hesapNo: b['iban'] ?? b['hesap_no'] ?? '',
            bakiye: (b['bakiye'] as num?)?.toDouble() ?? 0.0,
            paraBirimi: b['para_birimi'] ?? 'TL',
          ),
        );
      }
      return list;
    } catch (e) {
      debugPrint('[SupabaseService] fetchKasaBanka error: $e');
      return [];
    }
  }

  /// Kasa veya Banka hesabına ait hareketleri N+1 olmadan doğrudan ilgili tablodan çeker.
  Future<List<KasaBankaHareket>> fetchHesapHareketler(
    KasaBankaHesap hesap,
  ) async {
    try {
      final isKasa = hesap.hesapTuru.toLowerCase().contains('kasa');
      final table = isKasa ? 'kasa_hareketler' : 'banka_hareketler';
      final idCol = isKasa ? 'kasa_id' : 'banka_id';
      final idInt = int.tryParse(hesap.id);

      var query = client
          .from(table)
          .select()
          .eq('tenant_id', currentTenantId)
          .eq('is_deleted', false)
          .eq('mali_yil', currentFiscalYear);

      if (idInt != null && idInt > 0) {
        query = query.eq(idCol, idInt);
      }

      final data = await query.order('tarih', ascending: false);
      return (data as List).map((row) {
        final map = Map<String, dynamic>.from(row as Map);
        map['hesap_turu'] = isKasa ? 'Kasa' : 'Banka';
        map['hesap_adi'] = hesap.hesapAdi;
        return KasaBankaHareket.fromJson(map);
      }).toList();
    } catch (e) {
      debugPrint('[SupabaseService] fetchHesapHareketler error: $e');
      return [];
    }
  }

  Future<bool> saveKasaBankaHesap(KasaBankaHesap hesap) async {
    try {
      final isKasa = hesap.hesapTuru.toLowerCase().contains('kasa');
      final now = DateTime.now().toUtc().toIso8601String();
      final idInt = int.tryParse(hesap.id);
      final finalId = (idInt != null && idInt > 0)
          ? idInt
          : AppConstants.generateWebId();

      if (isKasa) {
        final payload = {
          'id': finalId,
          'uuid': AppConstants.generateUuid(),
          'tenant_id': currentTenantId,
          'kasa_adi': hesap.hesapAdi,
          'kasa_kodu': hesap.hesapNo,
          'bakiye': hesap.bakiye,
          'para_birimi': hesap.paraBirimi,
          'is_deleted': false,
          'updated_at': now,
        };
        await client.from('kasalar').upsert(payload, onConflict: 'uuid');
      } else {
        final payload = {
          'id': finalId,
          'uuid': AppConstants.generateUuid(),
          'tenant_id': currentTenantId,
          'banka_adi': hesap.hesapAdi,
          'iban': hesap.hesapNo,
          'bakiye': hesap.bakiye,
          'para_birimi': hesap.paraBirimi,
          'is_deleted': false,
          'updated_at': now,
        };
        await client.from('bankalar').upsert(payload, onConflict: 'uuid');
      }
      return true;
    } catch (e) {
      debugPrint('[SupabaseService] saveKasaBankaHesap error: $e');
      return false;
    }
  }

  Future<bool> saveFinansHareket(KasaBankaHareket hareket) async {
    try {
      final isKasa = hareket.hesapTuru.toLowerCase().contains('kasa');
      final now = DateTime.now().toUtc().toIso8601String();
      final idInt = int.tryParse(hareket.id);
      final finalId = (idInt != null && idInt > 0)
          ? idInt
          : AppConstants.generateWebId();
      final finalUuid = (hareket.uuid.isNotEmpty && hareket.uuid != '0')
          ? hareket.uuid
          : AppConstants.generateUuid();

      if (isKasa) {
        await client.from('kasa_hareketler').insert({
          'id': finalId,
          'uuid': finalUuid,
          'tenant_id': currentTenantId,
          'kasa_id': int.tryParse(hareket.hesapId),
          'evrak_no': hareket.evrakNo,
          'islem_turu': hareket.islemTuru,
          'cari_unvan': hareket.cariUnvan,
          'giren': hareket.giren,
          'cikan': hareket.cikan,
          'tutar': hareket.tutar,
          'aciklama': hareket.aciklama,
          'tarih': hareket.tarih.toIso8601String(),
          'mali_yil': currentFiscalYear,
          'is_deleted': false,
          'updated_at': now,
        });

        // Kasa bakiye güncelle
        final kResp = await client
            .from('kasalar')
            .select('bakiye')
            .eq('tenant_id', currentTenantId)
            .eq('id', int.tryParse(hareket.hesapId) ?? 0)
            .maybeSingle();
        if (kResp != null) {
          final cur = (kResp['bakiye'] as num?)?.toDouble() ?? 0.0;
          final newBak = cur + hareket.giren - hareket.cikan;
          await client
              .from('kasalar')
              .update({'bakiye': newBak, 'updated_at': now})
              .eq('tenant_id', currentTenantId)
              .eq('id', int.tryParse(hareket.hesapId) ?? 0);
        }
      } else {
        await client.from('banka_hareketler').insert({
          'id': finalId,
          'uuid': finalUuid,
          'tenant_id': currentTenantId,
          'banka_id': int.tryParse(hareket.hesapId),
          'evrak_no': hareket.evrakNo,
          'islem_turu': hareket.islemTuru,
          'cari_unvan': hareket.cariUnvan,
          'giren': hareket.giren,
          'cikan': hareket.cikan,
          'yatan': hareket.giren,
          'ceken': hareket.cikan,
          'gelir': hareket.giren,
          'gider': hareket.cikan,
          'tutar': hareket.tutar,
          'aciklama': hareket.aciklama,
          'tarih': hareket.tarih.toIso8601String(),
          'mali_yil': currentFiscalYear,
          'is_deleted': false,
          'updated_at': now,
        });

        // Banka bakiye güncelle
        final bResp = await client
            .from('bankalar')
            .select('bakiye')
            .eq('tenant_id', currentTenantId)
            .eq('id', int.tryParse(hareket.hesapId) ?? 0)
            .maybeSingle();
        if (bResp != null) {
          final cur = (bResp['bakiye'] as num?)?.toDouble() ?? 0.0;
          final newBak = cur + hareket.giren - hareket.cikan;
          await client
              .from('bankalar')
              .update({'bakiye': newBak, 'updated_at': now})
              .eq('tenant_id', currentTenantId)
              .eq('id', int.tryParse(hareket.hesapId) ?? 0);
        }
      }
      return true;
    } catch (e) {
      debugPrint('[SupabaseService] saveFinansHareket error: $e');
      return false;
    }
  }

  // --- SİPARİŞLER ---
  Future<List<Siparis>> fetchSiparisler() async {
    try {
      final data = await client
          .from('siparisler')
          .select()
          .eq('tenant_id', currentTenantId)
          .eq('is_deleted', false)
          .order('tarih', ascending: false);

      return (data as List).map((e) => Siparis.fromJson(e)).toList();
    } catch (e) {
      debugPrint('[SupabaseService] fetchSiparisler error: $e');
      return [];
    }
  }

  Future<List<SiparisDetay>> fetchSiparisDetaylar(String siparisUuid) async {
    try {
      final data = await client
          .from('siparis_detaylar')
          .select()
          .eq('tenant_id', currentTenantId)
          .eq('siparis_uuid', siparisUuid)
          .eq('is_deleted', false);

      return (data as List).map((e) => SiparisDetay.fromJson(e)).toList();
    } catch (e) {
      debugPrint('[SupabaseService] fetchSiparisDetaylar error: $e');
      return [];
    }
  }

  Future<bool> saveSiparisWithDetails(
    Siparis siparis,
    List<SiparisDetay> detaylar,
  ) async {
    try {
      final now = DateTime.now().toUtc().toIso8601String();
      final payload = siparis.toJson();
      final sIdInt = int.tryParse(siparis.id);
      payload['id'] = (sIdInt != null && sIdInt > 0)
          ? sIdInt
          : AppConstants.generateWebId();
      payload['uuid'] = (siparis.uuid.isNotEmpty && siparis.uuid != '0')
          ? siparis.uuid
          : AppConstants.generateUuid();
      payload['tenant_id'] = currentTenantId;
      payload['is_deleted'] = false;
      payload['updated_at'] = now;

      await client.from('siparisler').upsert(payload, onConflict: 'uuid');

      // Eski sipariş detaylarını soft-delete yapıp yenilerini yaz
      await client
          .from('siparis_detaylar')
          .update({'is_deleted': true, 'deleted_at': now, 'updated_at': now})
          .eq('tenant_id', currentTenantId)
          .eq('siparis_uuid', payload['uuid']);

      for (final d in detaylar) {
        final dPayload = d.toJson();
        final dIdInt = int.tryParse(d.id);
        dPayload['id'] = (dIdInt != null && dIdInt > 0)
            ? dIdInt
            : AppConstants.generateWebId();
        dPayload['uuid'] = (d.uuid.isNotEmpty && d.uuid != '0')
            ? d.uuid
            : AppConstants.generateUuid();
        dPayload['tenant_id'] = currentTenantId;
        dPayload['siparis_uuid'] = payload['uuid'];
        dPayload['is_deleted'] = false;
        dPayload['updated_at'] = now;
        await client.from('siparis_detaylar').upsert(dPayload, onConflict: 'uuid');
      }
      return true;
    } catch (e) {
      debugPrint('[SupabaseService] saveSiparisWithDetails error: $e');
      return false;
    }
  }

  Future<bool> updateSiparisDurum(String uuid, String durum) async {
    try {
      await client
          .from('siparisler')
          .update({
            'durum': durum,
            'updated_at': DateTime.now().toUtc().toIso8601String(),
          })
          .eq('tenant_id', currentTenantId)
          .eq('uuid', uuid);
      return true;
    } catch (e) {
      debugPrint('[SupabaseService] updateSiparisDurum error: $e');
      return false;
    }
  }

  Future<bool> deleteSiparis(String uuid) async {
    try {
      final now = DateTime.now().toUtc().toIso8601String();
      await client
          .from('siparisler')
          .update({'is_deleted': true, 'deleted_at': now, 'updated_at': now})
          .eq('tenant_id', currentTenantId)
          .eq('uuid', uuid);
      await client
          .from('siparis_detaylar')
          .update({'is_deleted': true, 'deleted_at': now, 'updated_at': now})
          .eq('tenant_id', currentTenantId)
          .eq('siparis_uuid', uuid);
      return true;
    } catch (e) {
      debugPrint('[SupabaseService] deleteSiparis error: $e');
      return false;
    }
  }

  // --- TEKLİFLER ---
  Future<List<Teklif>> fetchTeklifler() async {
    try {
      final data = await client
          .from('teklifler')
          .select()
          .eq('tenant_id', currentTenantId)
          .eq('is_deleted', false)
          .order('tarih', ascending: false);

      return (data as List).map((e) => Teklif.fromJson(e)).toList();
    } catch (e) {
      debugPrint('[SupabaseService] fetchTeklifler error: $e');
      return [];
    }
  }

  Future<List<TeklifDetay>> fetchTeklifDetaylar(String teklifUuid) async {
    try {
      final data = await client
          .from('teklif_detaylar')
          .select()
          .eq('tenant_id', currentTenantId)
          .eq('teklif_uuid', teklifUuid)
          .eq('is_deleted', false);

      return (data as List).map((e) => TeklifDetay.fromJson(e)).toList();
    } catch (e) {
      debugPrint('[SupabaseService] fetchTeklifDetaylar error: $e');
      return [];
    }
  }

  Future<bool> saveTeklifWithDetails(
    Teklif teklif,
    List<TeklifDetay> detaylar,
  ) async {
    try {
      final now = DateTime.now().toUtc().toIso8601String();
      final payload = teklif.toJson();
      final tIdInt = int.tryParse(teklif.id);
      payload['id'] = (tIdInt != null && tIdInt > 0)
          ? tIdInt
          : AppConstants.generateWebId();
      payload['uuid'] = (teklif.uuid.isNotEmpty && teklif.uuid != '0')
          ? teklif.uuid
          : AppConstants.generateUuid();
      payload['tenant_id'] = currentTenantId;
      payload['is_deleted'] = false;
      payload['updated_at'] = now;

      await client.from('teklifler').upsert(payload, onConflict: 'uuid');

      await client
          .from('teklif_detaylar')
          .update({'is_deleted': true, 'deleted_at': now, 'updated_at': now})
          .eq('tenant_id', currentTenantId)
          .eq('teklif_uuid', payload['uuid']);

      for (final d in detaylar) {
        final dPayload = d.toJson();
        final dIdInt = int.tryParse(d.id);
        dPayload['id'] = (dIdInt != null && dIdInt > 0)
            ? dIdInt
            : AppConstants.generateWebId();
        dPayload['uuid'] = (d.uuid.isNotEmpty && d.uuid != '0')
            ? d.uuid
            : AppConstants.generateUuid();
        dPayload['tenant_id'] = currentTenantId;
        dPayload['teklif_uuid'] = payload['uuid'];
        dPayload['is_deleted'] = false;
        dPayload['updated_at'] = now;
        await client.from('teklif_detaylar').upsert(dPayload, onConflict: 'uuid');
      }
      return true;
    } catch (e) {
      debugPrint('[SupabaseService] saveTeklifWithDetails error: $e');
      return false;
    }
  }

  Future<bool> updateTeklifDurum(String uuid, String durum) async {
    try {
      await client
          .from('teklifler')
          .update({
            'durum': durum,
            'updated_at': DateTime.now().toUtc().toIso8601String(),
          })
          .eq('tenant_id', currentTenantId)
          .eq('uuid', uuid);
      return true;
    } catch (e) {
      debugPrint('[SupabaseService] updateTeklifDurum error: $e');
      return false;
    }
  }

  Future<bool> deleteTeklif(String uuid) async {
    try {
      final now = DateTime.now().toUtc().toIso8601String();
      await client
          .from('teklifler')
          .update({'is_deleted': true, 'deleted_at': now, 'updated_at': now})
          .eq('tenant_id', currentTenantId)
          .eq('uuid', uuid);
      await client
          .from('teklif_detaylar')
          .update({'is_deleted': true, 'deleted_at': now, 'updated_at': now})
          .eq('tenant_id', currentTenantId)
          .eq('teklif_uuid', uuid);
      return true;
    } catch (e) {
      debugPrint('[SupabaseService] deleteTeklif error: $e');
      return false;
    }
  }

  // --- GÖREVLER ---
  Future<List<Gorev>> fetchGorevler() async {
    try {
      final data = await client
          .from('gorevler')
          .select()
          .eq('tenant_id', currentTenantId)
          .eq('is_deleted', false)
          .order('created_at', ascending: false);

      return (data as List).map((e) => Gorev.fromJson(e)).toList();
    } catch (e) {
      debugPrint('[SupabaseService] fetchGorevler error: $e');
      return [];
    }
  }

  Future<bool> saveGorev(Gorev gorev) async {
    try {
      final payload = gorev.toJson();
      payload['tenant_id'] = currentTenantId;
      final idInt = int.tryParse(gorev.id);
      payload['id'] = (idInt != null && idInt > 0)
          ? idInt
          : AppConstants.generateWebId();
      payload['uuid'] = (gorev.id.isNotEmpty && idInt == null)
          ? gorev.id
          : AppConstants.generateUuid();
      payload['is_deleted'] = false;
      payload['updated_at'] = DateTime.now().toUtc().toIso8601String();

      await client.from('gorevler').upsert(payload, onConflict: 'uuid');
      return true;
    } catch (e) {
      debugPrint('[SupabaseService] saveGorev error: $e');
      return false;
    }
  }

  Future<bool> updateGorevDurum(String idOrUuid, String durum) async {
    try {
      final idInt = int.tryParse(idOrUuid);
      var query = client
          .from('gorevler')
          .update({
            'durum': durum,
            'updated_at': DateTime.now().toUtc().toIso8601String(),
          })
          .eq('tenant_id', currentTenantId);
      if (idInt != null && idInt > 0) {
        await query.eq('id', idInt);
      } else {
        await query.eq('uuid', idOrUuid);
      }
      return true;
    } catch (e) {
      debugPrint('[SupabaseService] updateGorevDurum error: $e');
      return false;
    }
  }

  Future<bool> deleteGorev(String idOrUuid) async {
    try {
      final now = DateTime.now().toUtc().toIso8601String();
      final idInt = int.tryParse(idOrUuid);
      var query = client
          .from('gorevler')
          .update({
            'is_deleted': true,
            'deleted_at': now,
            'updated_at': now,
          })
          .eq('tenant_id', currentTenantId);
      if (idInt != null && idInt > 0) {
        await query.eq('id', idInt);
      } else {
        await query.eq('uuid', idOrUuid);
      }
      return true;
    } catch (e) {
      debugPrint('[SupabaseService] deleteGorev error: $e');
      return false;
    }
  }

  // --- MÜŞTERİ TAKİP / CRM ---
  Future<List<Map<String, dynamic>>> fetchMusteriTakipKlasorler() async {
    try {
      final data = await client
          .from('musteri_takip_klasorler')
          .select()
          .eq('tenant_id', currentTenantId)
          .eq('is_deleted', false)
          .order('updated_at', ascending: false);
      return List<Map<String, dynamic>>.from(data as List);
    } catch (e) {
      debugPrint('[SupabaseService] fetchMusteriTakipKlasorler error: $e');
      return [];
    }
  }

  Future<bool> saveMusteriTakipKlasor(Map<String, dynamic> klasor) async {
    try {
      final now = DateTime.now().toUtc().toIso8601String();
      final payload = Map<String, dynamic>.from(klasor);
      payload['id'] ??= AppConstants.generateWebId();
      payload['uuid'] ??= AppConstants.generateUuid();
      payload['tenant_id'] = currentTenantId;
      payload['is_deleted'] = false;
      payload['updated_at'] = now;
      await client
          .from('musteri_takip_klasorler')
          .upsert(payload, onConflict: 'uuid');
      return true;
    } catch (e) {
      debugPrint('[SupabaseService] saveMusteriTakipKlasor error: $e');
      return false;
    }
  }

  Future<bool> deleteMusteriTakipKlasor(String idOrUuid) async {
    try {
      final now = DateTime.now().toUtc().toIso8601String();
      final idInt = int.tryParse(idOrUuid);
      var query = client
          .from('musteri_takip_klasorler')
          .update({'is_deleted': true, 'deleted_at': now, 'updated_at': now})
          .eq('tenant_id', currentTenantId);
      if (idInt != null && idInt > 0) {
        await query.eq('id', idInt);
      } else {
        await query.eq('uuid', idOrUuid);
      }
      return true;
    } catch (e) {
      debugPrint('[SupabaseService] deleteMusteriTakipKlasor error: $e');
      return false;
    }
  }

  Future<List<MusteriTakipNot>> fetchMusteriNotlari([
    String cariId = '',
  ]) async {
    try {
      var query = client
          .from('musteri_takip_detaylar')
          .select()
          .eq('tenant_id', currentTenantId)
          .eq('is_deleted', false);

      if (cariId.isNotEmpty && cariId != '0') {
        final idInt = int.tryParse(cariId);
        if (idInt != null && idInt > 0) {
          query = query.eq('cari_id', idInt);
        }
      }

      final data = await query.order('tarih', ascending: false);
      return (data as List).map((e) => MusteriTakipNot.fromJson(e)).toList();
    } catch (e) {
      debugPrint('[SupabaseService] fetchMusteriNotlari error: $e');
      return [];
    }
  }

  Future<bool> saveMusteriNotu(MusteriTakipNot not) async {
    try {
      final payload = not.toJson();
      final idInt = int.tryParse(not.id);
      payload['id'] = (idInt != null && idInt > 0)
          ? idInt
          : AppConstants.generateWebId();
      payload['uuid'] = (not.uuid.isNotEmpty && not.uuid != '0')
          ? not.uuid
          : AppConstants.generateUuid();
      payload['tenant_id'] = currentTenantId;
      payload['is_deleted'] = false;
      payload['updated_at'] = DateTime.now().toUtc().toIso8601String();

      await client
          .from('musteri_takip_detaylar')
          .upsert(payload, onConflict: 'uuid');
      return true;
    } catch (e) {
      debugPrint('[SupabaseService] saveMusteriNotu error: $e');
      return false;
    }
  }

  Future<bool> deleteMusteriNotu(String uuid) async {
    try {
      final now = DateTime.now().toUtc().toIso8601String();
      await client
          .from('musteri_takip_detaylar')
          .update({
            'is_deleted': true,
            'deleted_at': now,
            'updated_at': now,
          })
          .eq('tenant_id', currentTenantId)
          .eq('uuid', uuid);
      return true;
    } catch (e) {
      debugPrint('[SupabaseService] deleteMusteriNotu error: $e');
      return false;
    }
  }

  // --- FİRMA PROFİLİ / AYARLAR ---
  Future<FirmaProfili> fetchFirmaProfili() async {
    try {
      final data = await client
          .from('firma_profili')
          .select()
          .eq('tenant_id', currentTenantId)
          .maybeSingle();

      if (data != null) {
        final profili = FirmaProfili.fromJson(data);
        cachedFirmaProfili = profili;
        return profili;
      }
      final fallback = FirmaProfili();
      cachedFirmaProfili ??= fallback;
      return fallback;
    } catch (e) {
      debugPrint('[SupabaseService] fetchFirmaProfili error: $e');
      return cachedFirmaProfili ?? FirmaProfili();
    }
  }

  Future<bool> saveFirmaProfili(FirmaProfili profili) async {
    try {
      final payload = profili.toJson();
      payload['tenant_id'] = currentTenantId;
      payload['id'] = 1;
      payload['updated_at'] = DateTime.now().toUtc().toIso8601String();

      await client.from('firma_profili').upsert(payload);
      cachedFirmaProfili = profili;
      return true;
    } catch (e) {
      debugPrint('[SupabaseService] saveFirmaProfili error: $e');
      return false;
    }
  }

  // --- ÇEK & SENET ---
  Future<List<CekSenet>> fetchCekler({String? durum, String? tur}) async {
    try {
      final list = <CekSenet>[];

      // 1. cekler tablosu (Master SQL)
      var cekQuery = client
          .from('cekler')
          .select()
          .eq('tenant_id', currentTenantId)
          .eq('is_deleted', false);
      if (durum != null && durum.isNotEmpty && durum != 'Tümü') {
        cekQuery = cekQuery.eq('durum', durum);
      }
      if (tur != null && tur.isNotEmpty && tur != 'Tümü') {
        cekQuery = cekQuery.eq('tur', tur);
      }
      final cekData = await cekQuery.order('vade_tarihi', ascending: true);
      list.addAll((cekData as List).map((e) => CekSenet.fromJson(e)));

      // 2. senetler tablosu (Master SQL)
      try {
        var senetQuery = client
            .from('senetler')
            .select()
            .eq('tenant_id', currentTenantId)
            .eq('is_deleted', false);
        if (durum != null && durum.isNotEmpty && durum != 'Tümü') {
          senetQuery = senetQuery.eq('durum', durum);
        }
        if (tur != null && tur.isNotEmpty && tur != 'Tümü') {
          senetQuery = senetQuery.eq('tur', tur);
        }
        final senetData = await senetQuery.order('vade_tarihi', ascending: true);
        for (final row in (senetData as List)) {
          final map = Map<String, dynamic>.from(row as Map);
          map['evrak_turu'] ??= 'Senet';
          list.add(CekSenet.fromJson(map));
        }
      } catch (_) {}

      return list;
    } catch (e) {
      debugPrint('[SupabaseService] fetchCekler error: $e');
      return [];
    }
  }

  Future<bool> saveCek(CekSenet cek) async {
    try {
      final payload = cek.toJson();
      final idInt = int.tryParse(cek.id);
      payload['id'] = (idInt != null && idInt > 0)
          ? idInt
          : AppConstants.generateWebId();
      payload['uuid'] = (cek.uuid.isNotEmpty && cek.uuid != '0')
          ? cek.uuid
          : AppConstants.generateUuid();
      payload['tenant_id'] = currentTenantId;
      payload['is_deleted'] = false;
      payload['updated_at'] = DateTime.now().toUtc().toIso8601String();
      final targetTable = cek.evrakTuru.toLowerCase().contains('senet')
          ? 'senetler'
          : 'cekler';
      try {
        await client.from(targetTable).upsert(payload, onConflict: 'uuid');
      } catch (_) {
        await client.from('cekler').upsert(payload, onConflict: 'uuid');
      }
      return true;
    } catch (e) {
      debugPrint('[SupabaseService] saveCek error: $e');
      return false;
    }
  }

  Future<bool> updateCekDurum(
    String uuid,
    String yeniDurum, {
    String? ciroCariId,
    String? ciroCariUnvan,
    String? kasaId,
    String? bankaId,
    String? tahsilHesapId,
  }) async {
    try {
      final now = DateTime.now().toUtc().toIso8601String();
      final updateData = <String, dynamic>{
        'durum': yeniDurum,
        'updated_at': now,
      };
      if (ciroCariId != null) {
        updateData['ciro_edilen_cari_id'] = int.tryParse(ciroCariId);
      }
      if (ciroCariUnvan != null) {
        updateData['ciro_edilen_cari_unvan'] = ciroCariUnvan;
      }

      await client
          .from('cekler')
          .update(updateData)
          .eq('tenant_id', currentTenantId)
          .eq('uuid', uuid);
      try {
        await client
            .from('senetler')
            .update(updateData)
            .eq('tenant_id', currentTenantId)
            .eq('uuid', uuid);
      } catch (_) {}
      return true;
    } catch (e) {
      debugPrint('[SupabaseService] updateCekDurum error: $e');
      return false;
    }
  }

  Future<bool> deleteCek(String uuid) async {
    try {
      final now = DateTime.now().toUtc().toIso8601String();
      await client
          .from('cekler')
          .update({
            'is_deleted': true,
            'deleted_at': now,
            'updated_at': now,
          })
          .eq('tenant_id', currentTenantId)
          .eq('uuid', uuid);
      try {
        await client
            .from('senetler')
            .update({
              'is_deleted': true,
              'deleted_at': now,
              'updated_at': now,
            })
            .eq('tenant_id', currentTenantId)
            .eq('uuid', uuid);
      } catch (_) {}
      return true;
    } catch (e) {
      debugPrint('[SupabaseService] deleteCek error: $e');
      return false;
    }
  }

  // --- KREDİ KARTI / POS ---
  Future<List<KrediKartiIslem>> fetchKrediKartiIslemleri() async {
    try {
      final data = await client
          .from('kredi_karti_islemler')
          .select()
          .eq('tenant_id', currentTenantId)
          .eq('is_deleted', false)
          .order('tarih', ascending: false);
      return (data as List).map((e) => KrediKartiIslem.fromJson(e)).toList();
    } catch (e) {
      debugPrint('[SupabaseService] fetchKrediKartiIslemleri error: $e');
      return [];
    }
  }

  Future<bool> saveKrediKartiIslem(KrediKartiIslem islem) async {
    try {
      final payload = islem.toJson();
      final idInt = int.tryParse(islem.id);
      payload['id'] = (idInt != null && idInt > 0)
          ? idInt
          : AppConstants.generateWebId();
      payload['uuid'] = (islem.uuid.isNotEmpty && islem.uuid != '0')
          ? islem.uuid
          : AppConstants.generateUuid();
      payload['tenant_id'] = currentTenantId;
      payload['is_deleted'] = false;
      payload['updated_at'] = DateTime.now().toUtc().toIso8601String();
      await client
          .from('kredi_karti_islemler')
          .upsert(payload, onConflict: 'uuid');
      return true;
    } catch (e) {
      debugPrint('[SupabaseService] saveKrediKartiIslem error: $e');
      return false;
    }
  }

  // --- EFT / HAVALE ---
  Future<List<EftIslem>> fetchEftIslemleri() async {
    try {
      final data = await client
          .from('eft_islemler')
          .select()
          .eq('tenant_id', currentTenantId)
          .eq('is_deleted', false)
          .order('tarih', ascending: false);
      return (data as List).map((e) => EftIslem.fromJson(e)).toList();
    } catch (e) {
      debugPrint('[SupabaseService] fetchEftIslemleri error: $e');
      return [];
    }
  }

  Future<bool> saveEftIslem(EftIslem islem) async {
    try {
      final payload = islem.toJson();
      final idInt = int.tryParse(islem.id);
      payload['id'] = (idInt != null && idInt > 0)
          ? idInt
          : AppConstants.generateWebId();
      payload['uuid'] = (islem.uuid.isNotEmpty && islem.uuid != '0')
          ? islem.uuid
          : AppConstants.generateUuid();
      payload['tenant_id'] = currentTenantId;
      payload['is_deleted'] = false;
      payload['updated_at'] = DateTime.now().toUtc().toIso8601String();
      await client.from('eft_islemler').upsert(payload, onConflict: 'uuid');
      return true;
    } catch (e) {
      debugPrint('[SupabaseService] saveEftIslem error: $e');
      return false;
    }
  }

  // --- VİRMAN TRANSFER (HESAPLAR ARASI) ---
  Future<bool> executeVirmanTransfer(VirmanTransfer virman) async {
    try {
      final now = DateTime.now().toUtc().toIso8601String();

      // 1. Kaynak hesaptan para çıkışı (-)
      final isKaynakKasa = virman.kaynakTuru == 'Kasa';
      if (isKaynakKasa) {
        await client.from('kasa_hareketler').insert({
          'id': AppConstants.generateWebId(),
          'uuid': AppConstants.generateUuid(),
          'tenant_id': currentTenantId,
          'kasa_id': int.tryParse(virman.kaynakId),
          'evrak_no': virman.evrakNo,
          'islem_turu': 'Virman Çıkışı (${virman.hedefAdi})',
          'giren': 0.0,
          'cikan': virman.tutar,
          'tutar': virman.tutar,
          'aciklama':
              'Virman: ${virman.kaynakAdi} -> ${virman.hedefAdi}. ${virman.aciklama}',
          'tarih': virman.tarih.toIso8601String(),
          'mali_yil': currentFiscalYear,
          'is_deleted': false,
          'updated_at': now,
        });

        final kResp = await client
            .from('kasalar')
            .select('bakiye')
            .eq('tenant_id', currentTenantId)
            .eq('id', int.tryParse(virman.kaynakId) ?? 0)
            .maybeSingle();
        if (kResp != null) {
          final cur = (kResp['bakiye'] as num?)?.toDouble() ?? 0.0;
          await client
              .from('kasalar')
              .update({'bakiye': cur - virman.tutar, 'updated_at': now})
              .eq('tenant_id', currentTenantId)
              .eq('id', int.tryParse(virman.kaynakId) ?? 0);
        }
      } else {
        await client.from('banka_hareketler').insert({
          'id': AppConstants.generateWebId(),
          'uuid': AppConstants.generateUuid(),
          'tenant_id': currentTenantId,
          'banka_id': int.tryParse(virman.kaynakId),
          'evrak_no': virman.evrakNo,
          'islem_turu': 'Virman Çıkışı (${virman.hedefAdi})',
          'giren': 0.0,
          'cikan': virman.tutar,
          'yatan': 0.0,
          'ceken': virman.tutar,
          'gelir': 0.0,
          'gider': virman.tutar,
          'tutar': virman.tutar,
          'aciklama':
              'Virman: ${virman.kaynakAdi} -> ${virman.hedefAdi}. ${virman.aciklama}',
          'tarih': virman.tarih.toIso8601String(),
          'mali_yil': currentFiscalYear,
          'is_deleted': false,
          'updated_at': now,
        });

        final bResp = await client
            .from('bankalar')
            .select('bakiye')
            .eq('tenant_id', currentTenantId)
            .eq('id', int.tryParse(virman.kaynakId) ?? 0)
            .maybeSingle();
        if (bResp != null) {
          final cur = (bResp['bakiye'] as num?)?.toDouble() ?? 0.0;
          await client
              .from('bankalar')
              .update({'bakiye': cur - virman.tutar, 'updated_at': now})
              .eq('tenant_id', currentTenantId)
              .eq('id', int.tryParse(virman.kaynakId) ?? 0);
        }
      }

      // 2. Hedef hesaba para girişi (+)
      final isHedefKasa = virman.hedefTuru == 'Kasa';
      if (isHedefKasa) {
        await client.from('kasa_hareketler').insert({
          'id': AppConstants.generateWebId(),
          'uuid': AppConstants.generateUuid(),
          'tenant_id': currentTenantId,
          'kasa_id': int.tryParse(virman.hedefId),
          'evrak_no': virman.evrakNo,
          'islem_turu': 'Virman Girişi (${virman.kaynakAdi})',
          'giren': virman.tutar,
          'cikan': 0.0,
          'tutar': virman.tutar,
          'aciklama':
              'Virman: ${virman.kaynakAdi} -> ${virman.hedefAdi}. ${virman.aciklama}',
          'tarih': virman.tarih.toIso8601String(),
          'mali_yil': currentFiscalYear,
          'is_deleted': false,
          'updated_at': now,
        });

        final kResp = await client
            .from('kasalar')
            .select('bakiye')
            .eq('tenant_id', currentTenantId)
            .eq('id', int.tryParse(virman.hedefId) ?? 0)
            .maybeSingle();
        if (kResp != null) {
          final cur = (kResp['bakiye'] as num?)?.toDouble() ?? 0.0;
          await client
              .from('kasalar')
              .update({'bakiye': cur + virman.tutar, 'updated_at': now})
              .eq('tenant_id', currentTenantId)
              .eq('id', int.tryParse(virman.hedefId) ?? 0);
        }
      } else {
        await client.from('banka_hareketler').insert({
          'id': AppConstants.generateWebId(),
          'uuid': AppConstants.generateUuid(),
          'tenant_id': currentTenantId,
          'banka_id': int.tryParse(virman.hedefId),
          'evrak_no': virman.evrakNo,
          'islem_turu': 'Virman Girişi (${virman.kaynakAdi})',
          'giren': virman.tutar,
          'cikan': 0.0,
          'yatan': virman.tutar,
          'ceken': 0.0,
          'gelir': virman.tutar,
          'gider': 0.0,
          'tutar': virman.tutar,
          'aciklama':
              'Virman: ${virman.kaynakAdi} -> ${virman.hedefAdi}. ${virman.aciklama}',
          'tarih': virman.tarih.toIso8601String(),
          'mali_yil': currentFiscalYear,
          'is_deleted': false,
          'updated_at': now,
        });

        final bResp = await client
            .from('bankalar')
            .select('bakiye')
            .eq('tenant_id', currentTenantId)
            .eq('id', int.tryParse(virman.hedefId) ?? 0)
            .maybeSingle();
        if (bResp != null) {
          final cur = (bResp['bakiye'] as num?)?.toDouble() ?? 0.0;
          await client
              .from('bankalar')
              .update({'bakiye': cur + virman.tutar, 'updated_at': now})
              .eq('tenant_id', currentTenantId)
              .eq('id', int.tryParse(virman.hedefId) ?? 0);
        }
      }

      return true;
    } catch (e) {
      debugPrint('[SupabaseService] executeVirmanTransfer error: $e');
      return false;
    }
  }

  // --- OPERASYONEL ARAÇLAR ---
  Future<int> bulkUpdatePrices({
    String kategori = 'Tümü',
    required double yuzdeOrTutar,
    required bool isYuzde,
    required bool isZam,
    required bool alisFiyatinaUygula,
    required bool satisFiyatinaUygula,
  }) async {
    try {
      final allStoklar = await fetchStoklar();
      final targetStoklar = (kategori == 'Tümü' || kategori.isEmpty)
          ? allStoklar
          : allStoklar.where((s) => s.kategori == kategori).toList();

      int count = 0;
      final now = DateTime.now().toUtc().toIso8601String();

      for (final s in targetStoklar) {
        double newSatis = s.satisFiyati;
        double newAlis = s.alisFiyati;

        if (satisFiyatinaUygula) {
          final delta = isYuzde
              ? (s.satisFiyati * (yuzdeOrTutar / 100))
              : yuzdeOrTutar;
          newSatis = isZam ? (s.satisFiyati + delta) : (s.satisFiyati - delta);
          if (newSatis < 0) newSatis = 0;
        }

        if (alisFiyatinaUygula) {
          final delta = isYuzde
              ? (s.alisFiyati * (yuzdeOrTutar / 100))
              : yuzdeOrTutar;
          newAlis = isZam ? (s.alisFiyati + delta) : (s.alisFiyati - delta);
          if (newAlis < 0) newAlis = 0;
        }

        await client
            .from('stoklar')
            .update({
              'satis_fiyati': newSatis,
              'alis_fiyati': newAlis,
              'updated_at': now,
            })
            .eq('tenant_id', currentTenantId)
            .eq('uuid', s.uuid);
        count++;
      }
      return count;
    } catch (e) {
      debugPrint('[SupabaseService] bulkUpdatePrices error: $e');
      return 0;
    }
  }

  Future<bool> updateBulkStokPrices(Map<String, double> priceUpdates) async {
    try {
      final now = DateTime.now().toUtc().toIso8601String();
      for (final entry in priceUpdates.entries) {
        final idInt = int.tryParse(entry.key);
        var query = client
            .from('stoklar')
            .update({
              'satis_fiyati': entry.value,
              'updated_at': now,
            })
            .eq('tenant_id', currentTenantId);
        if (idInt != null && idInt > 0) {
          await query.eq('id', idInt);
        } else {
          await query.eq('uuid', entry.key);
        }
      }
      return true;
    } catch (e) {
      debugPrint('[SupabaseService] updateBulkStokPrices error: $e');
      return false;
    }
  }

  Future<bool> mergeCariler(String kaynakCariUuid, String hedefCariUuid) async {
    try {
      final now = DateTime.now().toUtc().toIso8601String();
      final hedefResp = await client
          .from('cariler')
          .select()
          .eq('tenant_id', currentTenantId)
          .eq('uuid', hedefCariUuid)
          .maybeSingle();
      if (hedefResp == null) return false;
      final hedefCari = CariKart.fromJson(hedefResp);
      final hedefId = int.tryParse(hedefCari.id) ?? int.tryParse(hedefResp['id']?.toString() ?? '0') ?? 0;

      final kaynakResp = await client
          .from('cariler')
          .select()
          .eq('tenant_id', currentTenantId)
          .eq('uuid', kaynakCariUuid)
          .maybeSingle();
      if (kaynakResp == null) return false;
      final kaynakId = int.tryParse(kaynakResp['id']?.toString() ?? '0') ?? 0;

      // 1. Faturaları aktar (Hem sayısal ID hem UUID ile)
      if (kaynakId > 0) {
        await client
            .from('faturalar')
            .update({
              'cari_id': hedefId,
              'cari_uuid': hedefCari.uuid,
              'cari_unvan': hedefCari.unvan,
              'updated_at': now,
            })
            .eq('tenant_id', currentTenantId)
            .eq('cari_id', kaynakId);
      }
      try {
        await client
            .from('faturalar')
            .update({
              'cari_id': hedefId,
              'cari_uuid': hedefCari.uuid,
              'cari_unvan': hedefCari.unvan,
              'updated_at': now,
            })
            .eq('tenant_id', currentTenantId)
            .eq('cari_uuid', kaynakCariUuid);
      } catch (_) {}

      // 2. Cari hareketleri aktar
      await client
          .from('cari_hareketler')
          .update({
            'cari_id': hedefId,
            'cari_uuid': hedefCari.uuid,
            'cari_unvan': hedefCari.unvan,
            'updated_at': now,
          })
          .eq('tenant_id', currentTenantId)
          .eq('cari_uuid', kaynakCariUuid);

      // Ciro / Yönlendirilmiş hareketleri aktar
      try {
        await client
            .from('cari_hareketler')
            .update({
              'yonlendirilen_cari_id': hedefId,
              'yonlendirilen_cari_unvan': hedefCari.unvan,
              'updated_at': now,
            })
            .eq('tenant_id', currentTenantId)
            .eq('yonlendirilen_cari_id', kaynakId);
      } catch (_) {}

      // 3. Sipariş ve Teklifleri aktar
      try {
        await client
            .from('siparisler')
            .update({
              'cari_id': hedefId,
              'cari_uuid': hedefCari.uuid,
              'cari_unvan': hedefCari.unvan,
              'updated_at': now,
            })
            .eq('tenant_id', currentTenantId)
            .eq('cari_uuid', kaynakCariUuid);
      } catch (_) {}

      try {
        await client
            .from('teklifler')
            .update({
              'cari_id': hedefId,
              'cari_uuid': hedefCari.uuid,
              'cari_unvan': hedefCari.unvan,
              'updated_at': now,
            })
            .eq('tenant_id', currentTenantId)
            .eq('cari_uuid', kaynakCariUuid);
      } catch (_) {}

      // 4. Çek ve Senetleri aktar
      if (kaynakId > 0) {
        try {
          await client
              .from('cekler')
              .update({
                'cari_id': hedefId,
                'cari_unvan': hedefCari.unvan,
                'updated_at': now,
              })
              .eq('tenant_id', currentTenantId)
              .eq('cari_id', kaynakId);
        } catch (_) {}
      }

      // 5. Kaynak cariyi pasife al (soft delete)
      await client
          .from('cariler')
          .update({
            'is_deleted': true,
            'deleted_at': now,
            'updated_at': now,
            'unvan': '[BİRLEŞTİRİLDİ] -> ${hedefCari.unvan}',
          })
          .eq('tenant_id', currentTenantId)
          .eq('uuid', kaynakCariUuid);

      // 6. Hedef carinin bakiyesini yeniden hesapla
      final hareketler = await fetchCariHareketler(hedefCari.uuid);
      double b = 0, a = 0;
      for (final h in hareketler) {
        b += h.borc;
        a += h.alacak;
      }
      await client
          .from('cariler')
          .update({'borc': b, 'alacak': a, 'bakiye': b - a, 'updated_at': now})
          .eq('tenant_id', currentTenantId)
          .eq('uuid', hedefCari.uuid);

      return true;
    } catch (e) {
      debugPrint('[SupabaseService] mergeCariler error: $e');
      return false;
    }
  }

  Future<bool> mergeStoklar(String kaynakStokUuid, String hedefStokUuid) async {
    try {
      final now = DateTime.now().toUtc().toIso8601String();
      final kaynakResp = await client
          .from('stoklar')
          .select()
          .eq('tenant_id', currentTenantId)
          .eq('uuid', kaynakStokUuid)
          .maybeSingle();
      final hedefResp = await client
          .from('stoklar')
          .select()
          .eq('tenant_id', currentTenantId)
          .eq('uuid', hedefStokUuid)
          .maybeSingle();
      if (kaynakResp == null || hedefResp == null) return false;

      final kMiktar = (kaynakResp['miktar'] as num?)?.toDouble() ?? 0.0;
      final hMiktar = (hedefResp['miktar'] as num?)?.toDouble() ?? 0.0;
      final hedefStokAdi = (hedefResp['stok_adi'] ?? hedefResp['ad'] ?? '').toString();

      // 1. Fatura detayları aktar
      await client
          .from('fatura_detaylar')
          .update({
            'stok_id': hedefResp['id'],
            'stok_uuid': hedefStokUuid,
            'stok_adi': hedefStokAdi,
            'updated_at': now,
          })
          .eq('tenant_id', currentTenantId)
          .eq('stok_id', kaynakResp['id']);

      // 2. Stok hareketleri aktar
      await client
          .from('stok_hareketler')
          .update({
            'stok_id': hedefResp['id'],
            'stok_uuid': hedefStokUuid,
            'stok_adi': hedefStokAdi,
            'updated_at': now,
          })
          .eq('tenant_id', currentTenantId)
          .eq('stok_id', kaynakResp['id']);

      // 3. Hedef stok miktarını topla
      await client
          .from('stoklar')
          .update({
            'miktar': hMiktar + kMiktar,
            'mevcut_miktar': hMiktar + kMiktar,
            'updated_at': now,
          })
          .eq('tenant_id', currentTenantId)
          .eq('uuid', hedefStokUuid);

      // 4. Kaynak stoku pasife al (stok_adi sütunu güncellenir, olmayan 'ad' değil)
      await client
          .from('stoklar')
          .update({
            'is_deleted': true,
            'deleted_at': now,
            'miktar': 0,
            'mevcut_miktar': 0,
            'stok_adi': '[BİRLEŞTİRİLDİ] -> $hedefStokAdi',
            'updated_at': now,
          })
          .eq('tenant_id', currentTenantId)
          .eq('uuid', kaynakStokUuid);

      return true;
    } catch (e) {
      debugPrint('[SupabaseService] mergeStoklar error: $e');
      return false;
    }
  }

  Future<bool> saveStokSayim(
    StokSayim sayim,
    List<StokSayimDetay> detaylar,
  ) async {
    try {
      final now = DateTime.now().toUtc().toIso8601String();
      final sayimIdInt = int.tryParse(sayim.id);
      final finalSayimId = (sayimIdInt != null && sayimIdInt > 0)
          ? sayimIdInt
          : AppConstants.generateWebId();
      final finalSayimUuid = (sayim.uuid.isNotEmpty && sayim.uuid != '0')
          ? sayim.uuid
          : AppConstants.generateUuid();

      final payload = sayim.toJson();
      payload['id'] = finalSayimId;
      payload['uuid'] = finalSayimUuid;
      payload['fis_no'] = sayim.sayimNo;
      payload['tenant_id'] = currentTenantId;
      payload['mali_yil'] = currentFiscalYear;
      payload['is_deleted'] = false;
      payload['updated_at'] = now;
      await client
          .from('stok_sayim_fisileri')
          .upsert(payload, onConflict: 'uuid');

      // Sayım detayları ve farkları için stok kartı güncellemesi ve hareket oluşturma
      for (final d in detaylar) {
        try {
          await client.from('stok_sayim_detaylari').upsert({
            'id': AppConstants.generateWebId(),
            'uuid': AppConstants.generateUuid(),
            'tenant_id': currentTenantId,
            'sayim_fisi_id': finalSayimId,
            'stok_id': int.tryParse(d.stokId),
            'stok_kodu': d.stokKodu,
            'stok_adi': d.stokAdi,
            'sistem_miktari': d.mevcutMiktar,
            'sayim_miktari': d.sayilanMiktar,
            'fark_miktari': d.farkMiktari,
            'mali_yil': currentFiscalYear,
            'is_deleted': false,
            'updated_at': now,
          }, onConflict: 'uuid');
        } catch (_) {}

        if (d.farkMiktari != 0) {
          final isFazla = d.farkMiktari > 0;
          await client.from('stok_hareketler').insert({
            'id': AppConstants.generateWebId(),
            'uuid': AppConstants.generateUuid(),
            'tenant_id': currentTenantId,
            'stok_id': int.tryParse(d.stokId),
            'stok_kodu': d.stokKodu,
            'stok_adi': d.stokAdi,
            'evrak_no': sayim.sayimNo,
            'islem_turu': isFazla
                ? 'Sayım Fazlası Giriş'
                : 'Sayım Eksiği Çıkış',
            'hareket_turu': isFazla ? 'GİRİŞ' : 'ÇIKIŞ',
            'miktar': d.farkMiktari.abs(),
            'fiyat': 0.0,
            'giren': isFazla ? d.farkMiktari.abs() : 0.0,
            'cikan': !isFazla ? d.farkMiktari.abs() : 0.0,
            'tarih': sayim.tarih.toIso8601String(),
            'mali_yil': currentFiscalYear,
            'is_deleted': false,
            'updated_at': now,
          });

          final idInt = int.tryParse(d.stokId);
          var uQuery = client
              .from('stoklar')
              .update({
                'miktar': d.sayilanMiktar,
                'mevcut_miktar': d.sayilanMiktar,
                'updated_at': now,
              })
              .eq('tenant_id', currentTenantId);
          if (idInt != null && idInt > 0) {
            await uQuery.eq('id', idInt);
          } else {
            await uQuery.eq('uuid', d.stokId);
          }
        }
      }
      return true;
    } catch (e) {
      debugPrint('[SupabaseService] saveStokSayim error: $e');
      return false;
    }
  }

  // --- PORTFÖY CRM ---
  Future<List<PortfoyMusteri>> fetchPortfoy() async {
    try {
      final data = await client
          .from('portfoy_kartlar')
          .select()
          .eq('tenant_id', currentTenantId)
          .eq('is_deleted', false)
          .order('firma_ismi', ascending: true);
      return (data as List).map((e) => PortfoyMusteri.fromJson(e)).toList();
    } catch (e) {
      debugPrint('[SupabaseService] fetchPortfoy error: $e');
      return [];
    }
  }

  Future<bool> savePortfoy(PortfoyMusteri m) async {
    try {
      final payload = m.toJson();
      final idInt = int.tryParse(m.id);
      payload['id'] = (idInt != null && idInt > 0)
          ? idInt
          : AppConstants.generateWebId();
      payload['uuid'] = (m.uuid.isNotEmpty && m.uuid != '0')
          ? m.uuid
          : AppConstants.generateUuid();
      payload['firma_ismi'] = m.unvan;
      payload['tenant_id'] = currentTenantId;
      payload['is_deleted'] = false;
      payload['updated_at'] = DateTime.now().toUtc().toIso8601String();
      await client.from('portfoy_kartlar').upsert(payload, onConflict: 'uuid');
      return true;
    } catch (e) {
      debugPrint('[SupabaseService] savePortfoy error: $e');
      return false;
    }
  }

  Future<bool> deletePortfoy(String uuid) async {
    try {
      final now = DateTime.now().toUtc().toIso8601String();
      await client
          .from('portfoy_kartlar')
          .update({
            'is_deleted': true,
            'deleted_at': now,
            'updated_at': now,
          })
          .eq('tenant_id', currentTenantId)
          .eq('uuid', uuid);
      return true;
    } catch (e) {
      debugPrint('[SupabaseService] deletePortfoy error: $e');
      return false;
    }
  }

  // --- PORTFÖY KARTLAR (Masaüstü portfoy_kartlar tablosu ile Birebir) ---
  Future<List<PortfoyKart>> fetchPortfoyKartlar() async {
    try {
      final data = await client
          .from('portfoy_kartlar')
          .select()
          .eq('tenant_id', currentTenantId)
          .eq('is_deleted', false)
          .order('firma_ismi', ascending: true);
      return (data as List).map((e) => PortfoyKart.fromJson(e)).toList();
    } catch (e) {
      debugPrint('[SupabaseService] fetchPortfoyKartlar error: $e');
      return [];
    }
  }

  Future<bool> savePortfoyKart(PortfoyKart item) async {
    try {
      final payload = item.toJson();
      final idInt = int.tryParse(item.id);
      payload['id'] = (idInt != null && idInt > 0)
          ? idInt
          : AppConstants.generateWebId();
      payload['uuid'] = (item.uuid.isNotEmpty && item.uuid != '0')
          ? item.uuid
          : AppConstants.generateUuid();
      payload['tenant_id'] = currentTenantId;
      payload['is_deleted'] = false;
      payload['updated_at'] = DateTime.now().toUtc().toIso8601String();
      await client.from('portfoy_kartlar').upsert(payload, onConflict: 'uuid');
      return true;
    } catch (e) {
      debugPrint('[SupabaseService] savePortfoyKart error: $e');
      return false;
    }
  }

  Future<bool> deletePortfoyKart(String idOrUuid) async {
    try {
      final now = DateTime.now().toUtc().toIso8601String();
      final idNum = int.tryParse(idOrUuid);
      var query = client
          .from('portfoy_kartlar')
          .update({
            'is_deleted': true,
            'deleted_at': now,
            'updated_at': now,
          })
          .eq('tenant_id', currentTenantId);
      if (idNum != null && idNum > 0) {
        await query.eq('id', idNum);
      } else {
        await query.eq('uuid', idOrUuid);
      }
      return true;
    } catch (e) {
      debugPrint('[SupabaseService] deletePortfoyKart error: $e');
      return false;
    }
  }

  Future<bool> transferPortfoyToCari(PortfoyKart portfoy) async {
    try {
      final now = DateTime.now().toUtc().toIso8601String();
      final portNo = portfoy.portfoyNo.isNotEmpty
          ? portfoy.portfoyNo
          : 'P-${DateTime.now().millisecondsSinceEpoch.toString().substring(7)}';
      final cariKod = portNo.startsWith('C-') ? portNo : 'C-$portNo';

      final cariPayload = <String, dynamic>{
        'id': AppConstants.generateWebId(),
        'uuid': AppConstants.generateUuid(),
        'tenant_id': currentTenantId,
        'kod': cariKod,
        'cari_kodu': cariKod,
        'unvan': portfoy.firmaIsmi,
        'grup': portfoy.cariTipi,
        'cari_turu': portfoy.cariTipi,
        'yetkili_kisi': portfoy.yetkiliKisi,
        'vade_gun': portfoy.vadeGunu,
        'kredi_limiti': portfoy.riskLimiti,
        'risk_limiti': portfoy.riskLimiti,
        'vergi_no': portfoy.vkn,
        'vergi_dairesi': portfoy.vergiDairesi,
        'gsm': portfoy.gsm,
        'telefon': portfoy.telefon,
        'eposta': portfoy.email,
        'email': portfoy.email,
        'ulke': portfoy.ulke,
        'sehir': portfoy.il,
        'il': portfoy.il,
        'ilce': portfoy.ilce,
        'adres': portfoy.adres,
        'sevk_adresi': portfoy.sevkAdresi,
        'notlar': portfoy.aciklama,
        'borc': portfoy.acilisBakiyesi >= 0 ? portfoy.acilisBakiyesi : 0.0,
        'alacak': portfoy.acilisBakiyesi < 0 ? portfoy.acilisBakiyesi.abs() : 0.0,
        'bakiye': portfoy.acilisBakiyesi,
        'mali_yil': currentFiscalYear,
        'is_deleted': false,
        'created_at': now,
        'updated_at': now,
      };
      await client.from('cariler').insert(cariPayload);
      await deletePortfoyKart(portfoy.uuid.isNotEmpty ? portfoy.uuid : portfoy.id);
      return true;
    } catch (e) {
      debugPrint('[SupabaseService] transferPortfoyToCari error: $e');
      return false;
    }
  }

  // --- BELGE ARŞİVLEME (belge_arsiv tablosu) ---
  Future<List<BelgeArsiv>> fetchBelgeArsiv({String? kategori}) async {
    try {
      var query = client
          .from('belge_arsiv')
          .select()
          .eq('tenant_id', currentTenantId)
          .eq('is_deleted', false);
      if (kategori != null && kategori.isNotEmpty && kategori != 'Genel' && kategori != 'Tümü') {
        query = query.eq('kategori', kategori);
      }
      final data = await query.order('tarih', ascending: false);
      return (data as List).map((e) => BelgeArsiv.fromJson(e)).toList();
    } catch (e) {
      debugPrint('[SupabaseService] fetchBelgeArsiv error: $e');
      return [];
    }
  }

  Future<bool> saveBelgeArsiv(BelgeArsiv belge) async {
    try {
      final payload = belge.toJson();
      final idInt = int.tryParse(belge.id);
      payload['id'] = (idInt != null && idInt > 0)
          ? idInt
          : AppConstants.generateWebId();
      payload['uuid'] = (belge.uuid.isNotEmpty && belge.uuid != '0')
          ? belge.uuid
          : AppConstants.generateUuid();
      payload['tenant_id'] = currentTenantId;
      payload['is_deleted'] = false;
      payload['updated_at'] = DateTime.now().toUtc().toIso8601String();
      await client.from('belge_arsiv').upsert(payload, onConflict: 'uuid');
      return true;
    } catch (e) {
      debugPrint('[SupabaseService] saveBelgeArsiv error: $e');
      return false;
    }
  }

  Future<bool> deleteBelgeArsiv(String idOrUuid) async {
    try {
      final now = DateTime.now().toUtc().toIso8601String();
      final idNum = int.tryParse(idOrUuid);
      var query = client
          .from('belge_arsiv')
          .update({
            'is_deleted': true,
            'deleted_at': now,
            'updated_at': now,
          })
          .eq('tenant_id', currentTenantId);
      if (idNum != null && idNum > 0) {
        await query.eq('id', idNum);
      } else {
        await query.eq('uuid', idOrUuid);
      }
      return true;
    } catch (e) {
      debugPrint('[SupabaseService] deleteBelgeArsiv error: $e');
      return false;
    }
  }

  // --- MÜŞTERİ RİSK LİMİTİ GÜNCELLEME ---
  Future<bool> updateCariRiskLimit(String cariId, double limit) async {
    try {
      final now = DateTime.now().toUtc().toIso8601String();
      final idNum = int.tryParse(cariId);
      var query = client
          .from('cariler')
          .update({
            'kredi_limiti': limit,
            'risk_limiti': limit,
            'updated_at': now,
          })
          .eq('tenant_id', currentTenantId);
      if (idNum != null && idNum > 0) {
        await query.eq('id', idNum);
      } else {
        await query.eq('uuid', cariId);
      }
      return true;
    } catch (e) {
      debugPrint('[SupabaseService] updateCariRiskLimit error: $e');
      return false;
    }
  }

  // Notifier to trigger reactive updates across Dashboard and other views
  final ValueNotifier<int> budgetUpdateNotifier = ValueNotifier<int>(0);

  // In-memory persistent cache for Sales & Budget Targets
  static final Map<int, List<SatisHedefi>> _memoryMonthlyTargets = {};
  static final Map<int, List<HaftalikSatisHedefi>> _memoryWeeklyTargets = {};
  static final Map<int, double> _memoryAnnualTargets = {};

  // --- SATIŞ HEDEFLERİ (Bütçe Planlama Merkezi & Dashboard Paritesi) ---
  Future<List<SatisHedefi>> fetchSatisHedefleri([int? yil]) async {
    final targetYear = yil ?? currentFiscalYear;
    try {
      final data = await client
          .from('satis_hedefleri')
          .select()
          .eq('tenant_id', currentTenantId)
          .order('ay', ascending: true);
      final list = (data as List)
          .map((e) => SatisHedefi.fromJson(Map<String, dynamic>.from(e)))
          .toList();
      final filtered = list.where((h) => h.maliYil == targetYear || h.yil == targetYear).toList();
      if (filtered.isNotEmpty) {
        _memoryMonthlyTargets[targetYear] = filtered;
        return filtered;
      }
    } catch (e) {
      debugPrint('[SupabaseService] fetchSatisHedefleri error: $e');
    }
    return _memoryMonthlyTargets[targetYear] ?? [];
  }

  Future<bool> saveSatisHedefi(SatisHedefi h) async {
    final targetVal = h.hedefCiro > 0 ? h.hedefCiro : h.hedefTutar;
    final year = h.maliYil > 0 ? h.maliYil : currentFiscalYear;

    // In-memory cache update
    final existingList = _memoryMonthlyTargets[year] ?? [];
    existingList.removeWhere((x) => x.ay == h.ay);
    existingList.add(h);
    _memoryMonthlyTargets[year] = existingList;
    budgetUpdateNotifier.value++;

    try {
      final existing = await client
          .from('satis_hedefleri')
          .select('id')
          .eq('tenant_id', currentTenantId)
          .eq('yil', year)
          .eq('ay', h.ay)
          .maybeSingle();

      if (existing != null) {
        await client
            .from('satis_hedefleri')
            .update({
              'hedef_tutar': targetVal,
              'hedef_tutari': targetVal,
              'updated_at': DateTime.now().toUtc().toIso8601String(),
            })
            .eq('tenant_id', currentTenantId)
            .eq('id', existing['id']);
      } else {
        await client.from('satis_hedefleri').insert({
          'id': AppConstants.generateWebId(),
          'uuid': AppConstants.generateUuid(),
          'tenant_id': currentTenantId,
          'yil': year,
          'mali_yil': year,
          'ay': h.ay,
          'hedef_tutar': targetVal,
          'hedef_tutari': targetVal,
          'updated_at': DateTime.now().toUtc().toIso8601String(),
        });
      }
      return true;
    } catch (e) {
      debugPrint('[SupabaseService] saveSatisHedefi error: $e');
      return false;
    }
  }

  Future<List<HaftalikSatisHedefi>> fetchHaftalikSatisHedefleri([int? yil]) async {
    final targetYear = yil ?? currentFiscalYear;
    try {
      final data = await client
          .from('haftalik_satis_hedefleri')
          .select()
          .eq('tenant_id', currentTenantId)
          .order('hafta', ascending: true);
      final list = (data as List)
          .map((e) => HaftalikSatisHedefi.fromJson(Map<String, dynamic>.from(e)))
          .toList();
      final filtered = list.where((h) => h.yil == targetYear).toList();
      if (filtered.isNotEmpty) {
        _memoryWeeklyTargets[targetYear] = filtered;
        return filtered;
      }
    } catch (e) {
      debugPrint('[SupabaseService] fetchHaftalikSatisHedefleri error: $e');
    }
    return _memoryWeeklyTargets[targetYear] ?? [];
  }

  Future<bool> saveHaftalikSatisHedefi(HaftalikSatisHedefi h) async {
    final year = h.yil > 0 ? h.yil : currentFiscalYear;

    final existingList = _memoryWeeklyTargets[year] ?? [];
    existingList.removeWhere((x) => x.hafta == h.hafta);
    existingList.add(h);
    _memoryWeeklyTargets[year] = existingList;
    budgetUpdateNotifier.value++;

    try {
      final existing = await client
          .from('haftalik_satis_hedefleri')
          .select('id')
          .eq('tenant_id', currentTenantId)
          .eq('yil', year)
          .eq('hafta', h.hafta)
          .maybeSingle();

      if (existing != null) {
        await client
            .from('haftalik_satis_hedefleri')
            .update({
              'hedef_tutar': h.hedefTutari,
              'hedef_tutari': h.hedefTutari,
              'updated_at': DateTime.now().toUtc().toIso8601String(),
            })
            .eq('tenant_id', currentTenantId)
            .eq('id', existing['id']);
      } else {
        await client.from('haftalik_satis_hedefleri').insert({
          'id': AppConstants.generateWebId(),
          'uuid': AppConstants.generateUuid(),
          'tenant_id': currentTenantId,
          'yil': year,
          'mali_yil': year,
          'hafta': h.hafta,
          'hafta_no': h.hafta,
          'hedef_tutar': h.hedefTutari,
          'hedef_tutari': h.hedefTutari,
          'updated_at': DateTime.now().toUtc().toIso8601String(),
        });
      }
      return true;
    } catch (e) {
      debugPrint('[SupabaseService] saveHaftalikSatisHedefi error: $e');
      return false;
    }
  }

  Future<bool> saveYillikSatisHedefi({
    required int yil,
    required double hedefTutari,
    String? aciklama,
  }) async {
    _memoryAnnualTargets[yil] = hedefTutari;
    budgetUpdateNotifier.value++;

    try {
      final existing = await client
          .from('yillik_satis_hedefleri')
          .select('id')
          .eq('tenant_id', currentTenantId)
          .eq('yil', yil)
          .maybeSingle();

      if (existing != null) {
        await client
            .from('yillik_satis_hedefleri')
            .update({
              'hedef_tutar': hedefTutari,
              'hedef_tutari': hedefTutari,
              'aciklama': aciklama ?? '$yil Bütçe Hedefi',
              'updated_at': DateTime.now().toUtc().toIso8601String(),
            })
            .eq('tenant_id', currentTenantId)
            .eq('id', existing['id']);
      } else {
        await client.from('yillik_satis_hedefleri').insert({
          'id': AppConstants.generateWebId(),
          'uuid': AppConstants.generateUuid(),
          'tenant_id': currentTenantId,
          'yil': yil,
          'mali_yil': yil,
          'hedef_tutar': hedefTutari,
          'hedef_tutari': hedefTutari,
          'aciklama': aciklama ?? '$yil Bütçe Hedefi',
          'updated_at': DateTime.now().toUtc().toIso8601String(),
        });
      }
      return true;
    } catch (e) {
      debugPrint('[SupabaseService] saveYillikSatisHedefi error: $e');
      return false;
    }
  }

  Future<double?> fetchYillikSatisHedefi(int yil) async {
    try {
      final data = await client
          .from('yillik_satis_hedefleri')
          .select()
          .eq('tenant_id', currentTenantId)
          .eq('yil', yil)
          .maybeSingle();
      if (data != null) {
        final val = (data['hedef_tutari'] as num?)?.toDouble() ??
            (data['hedef_tutar'] as num?)?.toDouble();
        if (val != null && val > 0) {
          _memoryAnnualTargets[yil] = val;
          return val;
        }
      }
    } catch (e) {
      debugPrint('[SupabaseService] fetchYillikSatisHedefi error: $e');
    }
    return _memoryAnnualTargets[yil];
  }

  // ============================================================
  // MASAÜSTÜ BİREBİR: MALİ YIL DEVİR İŞLEMLERİ (YearRolloverService)
  // ============================================================
  Future<Map<String, dynamic>> executeYearRollover({
    required int sourceYear,
    required int targetYear,
    bool transferCariler = true,
    bool transferStoklar = true,
    bool transferKasaBanka = true,
    bool transferCekSenet = true,
    bool excludeZeroBalances = false,
    String template = '{0} Yılı Devir Bakiyesi',
  }) async {
    int carilerCount = 0;
    int stoklarCount = 0;
    int kasalarCount = 0;
    int bankalarCount = 0;
    int ceklerCount = 0;

    try {
      final targetStartDate = DateTime(targetYear, 1, 1, 0, 0, 1).toIso8601String();
      final now = DateTime.now().toUtc().toIso8601String();
      final devirAciklama = template.replaceAll('{0}', sourceYear.toString());

      // 1. Cariler Devri (mevcut cari bakiyesini yerinde 2'ye katlamadan sadece targetYear devir fişi yazılır)
      if (transferCariler) {
        final cariler = await fetchCariler();
        for (final c in cariler) {
          if (excludeZeroBalances && c.bakiye.abs() < 0.01) continue;
          if (c.bakiye.abs() >= 0.01) {
            final isBorc = c.bakiye > 0;
            final dvrUuid = 'DVR-${c.uuid.hashCode.abs()}-$targetYear';
            await client.from('cari_hareketler').upsert({
              'id': AppConstants.generateWebId(),
              'uuid': dvrUuid,
              'tenant_id': currentTenantId,
              'cari_id': int.tryParse(c.id),
              'cari_uuid': c.uuid,
              'cari_unvan': c.unvan,
              'tarih': targetStartDate,
              'islem_turu': 'Açılış / Devir Fişi',
              'evrak_no': 'DVR-$targetYear-${c.kod}',
              'borc': isBorc ? c.bakiye : 0.0,
              'alacak': !isBorc ? c.bakiye.abs() : 0.0,
              'aciklama': devirAciklama,
              'mali_yil': targetYear,
              'is_deleted': false,
              'updated_at': now,
            }, onConflict: 'uuid');
            carilerCount++;
          }
        }
      }

      // 2. Stoklar Devri (mevcut stok miktarını yerinde 2'ye katlamadan sadece targetYear devir hareketi yazılır)
      if (transferStoklar) {
        final stoklar = await fetchStoklar();
        for (final s in stoklar) {
          if (excludeZeroBalances && s.miktar <= 0) continue;
          if (s.miktar > 0) {
            final birimFiyat = s.ortalamaAlisFiyati > 0
                ? s.ortalamaAlisFiyati
                : s.alisFiyati;
            final stkDvrUuid = 'STKDVR-${s.uuid.hashCode.abs()}-$targetYear';
            await client.from('stok_hareketler').upsert({
              'id': AppConstants.generateWebId(),
              'uuid': stkDvrUuid,
              'tenant_id': currentTenantId,
              'stok_id': int.tryParse(s.id),
              'stok_uuid': s.uuid,
              'stok_kodu': s.kod,
              'stok_adi': s.ad,
              'tarih': targetStartDate,
              'islem_turu': 'Devir Girişi',
              'hareket_turu': 'GİRİŞ',
              'evrak_no': 'STK-DVR-$targetYear',
              'miktar': s.miktar,
              'giren': s.miktar,
              'cikan': 0.0,
              'birim': s.birim,
              'fiyat': birimFiyat,
              'birim_fiyat': birimFiyat,
              'toplam_tutar': s.miktar * birimFiyat,
              'aciklama': devirAciklama,
              'mali_yil': targetYear,
              'is_deleted': false,
              'updated_at': now,
            }, onConflict: 'uuid');
            stoklarCount++;
          }
        }
      }

      // 3. Kasa ve Banka Devri
      if (transferKasaBanka) {
        final hesaplar = await fetchKasaBanka();
        for (final h in hesaplar) {
          if (excludeZeroBalances && h.bakiye.abs() < 0.01) continue;
          final isKasa = h.hesapTuru.toLowerCase().contains('kasa');
          if (isKasa) {
            kasalarCount++;
          } else {
            bankalarCount++;
          }
        }
      }

      // 4. Portföydeki Çek ve Senetler
      if (transferCekSenet) {
        final cekler = await fetchCekler(durum: 'Portföyde');
        ceklerCount = cekler.length;
      }

      // 5. Hedef yılı ve kaynak yılı kaydedilen mali yıllara ekle
      await saveMaliYil(sourceYear);
      await saveMaliYil(targetYear);

      return {
        'success': true,
        'message': '$sourceYear yılından $targetYear yılına devir başarıyla tamamlandı.',
        'carilerCount': carilerCount,
        'stoklarCount': stoklarCount,
        'kasalarCount': kasalarCount,
        'bankalarCount': bankalarCount,
        'ceklerCount': ceklerCount,
      };
    } catch (e) {
      debugPrint('[SupabaseService] executeYearRollover error: $e');
      return {
        'success': false,
        'message': 'Devir işlemi hatası: $e',
        'carilerCount': 0,
        'stoklarCount': 0,
        'kasalarCount': 0,
        'bankalarCount': 0,
        'ceklerCount': 0,
      };
    }
  }

  // ============================================================
  // DİNAMİK STOK GRUPLARI YÖNETİMİ (StokGrupDef)
  // ============================================================
  Future<List<StokGrupDef>> fetchStokGruplari() async {
    try {
      final res = await client
          .from('stok_gruplar')
          .select()
          .eq('tenant_id', currentTenantId)
          .eq('is_deleted', false)
          .order('id', ascending: true);
      final list = (res as List)
          .map((e) => StokGrupDef.fromJson(Map<String, dynamic>.from(e)))
          .toList();
      if (list.isEmpty) {
        final defaults = [
          StokGrupDef(id: '', uuid: 'grp_genel', grupAdi: 'Genel', sira: 1),
          StokGrupDef(id: '', uuid: 'grp_hammadde', grupAdi: 'Hammadde', sira: 2),
          StokGrupDef(id: '', uuid: 'grp_mamul', grupAdi: 'Mamül', sira: 3),
          StokGrupDef(id: '', uuid: 'grp_ticari', grupAdi: 'Ticari Mal', sira: 4),
          StokGrupDef(id: '', uuid: 'grp_hizmet', grupAdi: 'Hizmet', sira: 5),
        ];
        for (final d in defaults) {
          await saveStokGrup(d);
        }
        return defaults;
      }
      return list;
    } catch (e) {
      debugPrint('[SupabaseService] fetchStokGruplari error: $e');
      return [
        StokGrupDef(id: '1', uuid: 'grp-1', grupAdi: 'Genel', sira: 1),
        StokGrupDef(id: '2', uuid: 'grp-2', grupAdi: 'Hammadde', sira: 2),
        StokGrupDef(id: '3', uuid: 'grp-3', grupAdi: 'Mamül', sira: 3),
        StokGrupDef(id: '4', uuid: 'grp-4', grupAdi: 'Ticari Mal', sira: 4),
        StokGrupDef(id: '5', uuid: 'grp-5', grupAdi: 'Hizmet', sira: 5),
      ];
    }
  }

  Future<bool> saveStokGrup(StokGrupDef grup) async {
    try {
      final finalUuid = grup.uuid.isNotEmpty
          ? grup.uuid
          : AppConstants.generateUuid();
      final idInt = int.tryParse(grup.id);

      final payload = <String, dynamic>{
        'id': (idInt != null && idInt > 0) ? idInt : AppConstants.generateWebId(),
        'tenant_id': currentTenantId,
        'uuid': finalUuid,
        'grup_adi': grup.grupAdi,
        'aciklama': grup.aciklama ?? '',
        'is_deleted': false,
        'updated_at': DateTime.now().toUtc().toIso8601String(),
      };

      await client.from('stok_gruplar').upsert(payload, onConflict: 'uuid');
      return true;
    } catch (e) {
      debugPrint('[SupabaseService] saveStokGrup error: $e');
      return false;
    }
  }

  Future<bool> deleteStokGrup(String uuid) async {
    try {
      final now = DateTime.now().toUtc().toIso8601String();
      await client
          .from('stok_gruplar')
          .update({
            'is_deleted': true,
            'deleted_at': now,
            'updated_at': now,
          })
          .eq('tenant_id', currentTenantId)
          .eq('uuid', uuid);
      return true;
    } catch (e) {
      debugPrint('[SupabaseService] deleteStokGrup error: $e');
      return false;
    }
  }

  // ============================================================
  // MASAÜSTÜ BİREBİR: EVRAK NO SIRALAMA & DÜZENLEME (EvrakNoDuzenleViewModel)
  // ============================================================
  Future<int> renumberInvoices({
    required String prefix,
    required DateTime startDate,
    required DateTime endDate,
    int startNumber = 1,
    String? turFilter,
  }) async {
    try {
      final faturalar = await fetchFaturalar();
      final filtered = faturalar.where((f) {
        final matchTur = turFilter == null || turFilter == 'Tümü' || f.tur == turFilter;
        final matchDate = f.tarih.isAfter(startDate.subtract(const Duration(days: 1))) &&
            f.tarih.isBefore(endDate.add(const Duration(days: 1)));
        return matchTur && matchDate;
      }).toList();

      filtered.sort((a, b) => a.tarih.compareTo(b.tarih));

      int currentNum = startNumber;
      int updatedCount = 0;
      final now = DateTime.now().toUtc().toIso8601String();

      for (final f in filtered) {
        final formattedNo = '$prefix-${currentNum.toString().padLeft(6, '0')}';
        await client
            .from('faturalar')
            .update({'fatura_no': formattedNo, 'updated_at': now})
            .eq('tenant_id', currentTenantId)
            .eq('uuid', f.uuid);
        currentNum++;
        updatedCount++;
      }
      return updatedCount;
    } catch (e) {
      debugPrint('[SupabaseService] renumberInvoices error: $e');
      return 0;
    }
  }

  // ============================================================
  // MASAÜSTÜ BİREBİR: FİYAT LİSTESİ YÖNETİMİ (FiyatListesiViewModel)
  // ============================================================
  Future<List<FiyatListesiItem>> fetchFiyatListeleri({String? listeAdi}) async {
    try {
      var query = client
          .from('fiyat_listeleri')
          .select()
          .eq('tenant_id', currentTenantId)
          .eq('is_deleted', false);
      if (listeAdi != null && listeAdi != 'Tümü') {
        query = query.eq('liste_adi', listeAdi);
      }
      final res = await query;
      return (res as List)
          .map((e) => FiyatListesiItem.fromJson(Map<String, dynamic>.from(e)))
          .toList();
    } catch (e) {
      debugPrint('[SupabaseService] fetchFiyatListeleri error: $e');
      return [];
    }
  }

  Future<bool> saveFiyatListesi(FiyatListesiItem item) async {
    try {
      final idInt = int.tryParse(item.id);
      final payload = {
        'id': (idInt != null && idInt > 0) ? idInt : AppConstants.generateWebId(),
        'tenant_id': currentTenantId,
        'uuid': (item.uuid.isNotEmpty && item.uuid != '0')
            ? item.uuid
            : AppConstants.generateUuid(),
        'liste_adi': item.listeAdi,
        'stok_uuid': item.stokUuid,
        'stok_kodu': item.stokKodu,
        'stok_adi': item.stokAdi,
        'fiyat': item.fiyat,
        'para_birimi': item.paraBirimi,
        'kdv_orani': item.kdvOrani,
        'is_deleted': false,
        'updated_at': DateTime.now().toUtc().toIso8601String(),
      };
      await client.from('fiyat_listeleri').upsert(payload, onConflict: 'uuid');
      return true;
    } catch (e) {
      debugPrint('[SupabaseService] saveFiyatListesi error: $e');
      return false;
    }
  }

  // Helper PBKDF2
  List<int> _derivePbkdf2(
    String password,
    List<int> salt,
    int iterations,
    int keyLength,
  ) {
    var hmac = Hmac(sha256, utf8.encode(password));
    var blocks = (keyLength / 32).ceil();
    var result = <int>[];

    for (var i = 1; i <= blocks; i++) {
      var block = <int>[
        ...salt,
        (i >> 24) & 0xff,
        (i >> 16) & 0xff,
        (i >> 8) & 0xff,
        i & 0xff,
      ];
      var u = hmac.convert(block).bytes;
      var xor = List<int>.from(u);

      for (var j = 1; j < iterations; j++) {
        u = hmac.convert(u).bytes;
        for (var k = 0; k < u.length; k++) {
          xor[k] ^= u[k];
        }
      }
      result.addAll(xor);
    }
    return result.sublist(0, keyLength);
  }

  // ============================================================
  // MASAÜSTÜ BİREBİR: DAĞITIM VE TESLİMAT ROTASI KALICILIK SERVİSİ (ErmayRoutes.json)
  // ============================================================
  Future<List<Map<String, dynamic>>> fetchRotaDuraklari() async {
    try {
      final res = await client
          .from('ayarlar')
          .select('deger')
          .eq('tenant_id', currentTenantId)
          .eq('anahtar', 'rota_duraklari')
          .maybeSingle();

      if (res != null && res['deger'] != null) {
        final decoded = jsonDecode(res['deger'].toString());
        if (decoded is List) {
          return List<Map<String, dynamic>>.from(decoded);
        }
      }
    } catch (e) {
      debugPrint('[SupabaseService] fetchRotaDuraklari error: $e');
    }
    return [];
  }

  Future<bool> saveRotaDuraklari(List<Map<String, dynamic>> duraklar) async {
    try {
      final jsonStr = jsonEncode(duraklar);
      await client.from('ayarlar').upsert({
        'tenant_id': currentTenantId,
        'anahtar': 'rota_duraklari',
        'deger': jsonStr,
        'updated_at': DateTime.now().toIso8601String(),
      });
      return true;
    } catch (e) {
      debugPrint('[SupabaseService] saveRotaDuraklari error: $e');
      return false;
    }
  }

  // --- FABRİKA AYARLARINA SIFIRLAMA (FACTORY RESET) ---
  Future<bool> executeFactoryReset({String? adminPassword}) async {
    try {
      if (adminPassword != null) {
        final verified = await verifyPassword(adminPassword);
        if (!verified) {
          debugPrint('[SupabaseService] executeFactoryReset: Şifre doğrulanamadı!');
          return false;
        }
      }

      if (currentTenantId.isEmpty) {
        debugPrint('[SupabaseService] executeFactoryReset: tenant_id boş olamaz!');
        return false;
      }

      debugPrint('[SupabaseService] Fabrika ayarlarına sıfırlama işlemi başlatılıyor...');
      final now = DateTime.now().toUtc().toIso8601String();

      // 1. Öncelik: RPC üzerinden tenant-scoped sıfırlama
      try {
        await client.rpc(
          'factory_reset_all_tables',
          params: {'p_tenant_id': currentTenantId},
        );
      } catch (rpcErr) {
        debugPrint('[SupabaseService] factory_reset_all_tables RPC fallback: $rpcErr');
      }

      // 2. Tüm tabloları SADECE currentTenantId için soft-delete yap (fiziksel .delete() veya unscoped .neq('id', -999999) YASAK!)
      final tablesToClear = [
        'fatura_detaylar',
        'faturalar',
        'cari_hareketler',
        'stok_hareketler',
        'stok_sayim_detaylari',
        'stok_sayim_fisileri',
        'kasa_hareketler',
        'banka_hareketler',
        'siparis_detaylar',
        'siparisler',
        'teklif_detaylar',
        'teklifler',
        'musteri_takip_detaylar',
        'musteri_takip_klasorler',
        'gorevler',
        'cekler',
        'senetler',
        'kredi_karti_islemler',
        'eft_islemler',
        'belge_arsiv',
        'portfoy_kartlar',
        'fiyat_listeleri',
        'stok_gruplar',
        'cariler',
        'stoklar',
        'kasalar',
        'bankalar',
        'notlar',
        'mali_yillar',
      ];

      for (final table in tablesToClear) {
        try {
          await client
              .from(table)
              .update({
                'is_deleted': true,
                'deleted_at': now,
                'updated_at': now,
              })
              .eq('tenant_id', currentTenantId);
        } catch (e) {
          debugPrint('[SupabaseService] $table tablosu soft-delete uyarısı: $e');
        }
      }

      // Bellek önbelleklerini temizle ve bildirimleri tetikle
      _memoryMonthlyTargets.clear();
      _memoryWeeklyTargets.clear();
      _memoryAnnualTargets.clear();
      budgetUpdateNotifier.value++;
      fiscalYearNotifier.value = 2026;

      debugPrint('[SupabaseService] Fabrika ayarlarına sıfırlama başarıyla tamamlandı.');
      return true;
    } catch (e) {
      debugPrint('[SupabaseService] executeFactoryReset genel hata: $e');
      return false;
    }
  }
}
