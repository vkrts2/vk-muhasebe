import 'package:flutter/foundation.dart';
import 'package:intl/intl.dart';

import '../models/app_models.dart';
import 'supabase_service.dart';

class NotificationRuleEngine {
  static final NotificationRuleEngine _instance =
      NotificationRuleEngine._internal();
  factory NotificationRuleEngine() => _instance;
  NotificationRuleEngine._internal();

  final ValueNotifier<List<SistemBildirim>> notificationsNotifier =
      ValueNotifier<List<SistemBildirim>>([]);

  int get unreadCount =>
      notificationsNotifier.value.where((n) => !n.okunduMu).length;

  Future<void> runAlertChecks() async {
    final service = SupabaseService();
    final list = <SistemBildirim>[];
    final currencyFormat = NumberFormat.currency(locale: 'tr_TR', symbol: '₺', decimalDigits: 2);

    try {
      final now = DateTime.now();
      final bugun = DateTime(now.year, now.month, now.day);

      // 1 & 2. Düşük Stok & Negatif Stok Denetimi
      final stoklar = await service.fetchStoklar();
      int kritikStokSayisi = 0;
      int negatifStokSayisi = 0;

      for (final s in stoklar) {
        if (s.stokMiktari <= s.kritikSeviye && s.stokMiktari > 0) {
          kritikStokSayisi++;
        } else if (s.stokMiktari < 0) {
          negatifStokSayisi++;
        }
      }

      if (kritikStokSayisi > 0) {
        list.add(
          SistemBildirim(
            id: 'alert_low_stock_${now.millisecondsSinceEpoch}',
            baslik: 'Kritik Stok Uyarısı',
            mesaj: '$kritikStokSayisi ürün kritik asgari seviyenin altına düştü.',
            tip: 'warning',
            tarih: now,
            hedefSayfaIndex: 2, // Stoklar
          ),
        );
      }

      if (negatifStokSayisi > 0) {
        list.add(
          SistemBildirim(
            id: 'alert_neg_stock_${now.millisecondsSinceEpoch}',
            baslik: 'Eksi Bakiye (Negatif Stok)',
            mesaj: '$negatifStokSayisi ürünün deposu eksi bakiyeye düştü!',
            tip: 'danger',
            tarih: now,
            hedefSayfaIndex: 2, // Stoklar
          ),
        );
      }

      // 3, 4, 7, 8. Fatura Vadeleri (Geciken Alacak, Yaklaşan Vade, 60+ Gün Yaşlanan, Vadesi Geçen Borçlar)
      final faturalar = await service.fetchFaturalar();
      int gecikenAlacakSayisi = 0;
      double gecikenAlacakTutar = 0;

      int yaklasanVadeSayisi = 0;
      final yediGunSonra = bugun.add(const Duration(days: 7));

      int yaslananAlacakSayisi = 0;
      final altmisGunOnce = bugun.subtract(const Duration(days: 60));

      int gecikenBorcSayisi = 0;
      double gecikenBorcTutar = 0;

      double bugunSatis = 0;

      for (final f in faturalar) {
        final isSatis = f.tur.toLowerCase().contains('sat');

        // Günlük satış
        if (f.tarih.year == bugun.year && f.tarih.month == bugun.month && f.tarih.day == bugun.day) {
          if (isSatis) bugunSatis += f.genelToplam;
        }

        if (f.vadeTarihi != null) {
          final vDate = DateTime(f.vadeTarihi!.year, f.vadeTarihi!.month, f.vadeTarihi!.day);
          final kalanTutar = f.kalan > 0 ? f.kalan : f.genelToplam;

          if (isSatis) {
            // Vadesi geçmiş alacak
            if (vDate.isBefore(bugun)) {
              gecikenAlacakSayisi++;
              gecikenAlacakTutar += kalanTutar;

              // 60+ gün yaşlanmış alacak
              if (vDate.isBefore(altmisGunOnce)) {
                yaslananAlacakSayisi++;
              }
            } else if (!vDate.isAfter(yediGunSonra)) {
              // 7 gün içinde vadesi gelecek alacak
              yaklasanVadeSayisi++;
            }
          } else {
            // Alış (Borç faturası) vadesi geçmiş
            if (vDate.isBefore(bugun)) {
              gecikenBorcSayisi++;
              gecikenBorcTutar += kalanTutar;
            }
          }
        }
      }

      // Kural 3: Vadesi Geçen Alacaklar
      if (gecikenAlacakSayisi > 0) {
        list.add(
          SistemBildirim(
            id: 'alert_overdue_recv_${now.millisecondsSinceEpoch}',
            baslik: 'Vadesi Geçen Alacaklar',
            mesaj: '$gecikenAlacakSayisi adet faturanın tahsilat vadesi doldu (${currencyFormat.format(gecikenAlacakTutar)}).',
            tip: 'danger',
            tarih: now,
            hedefSayfaIndex: 5, // Vade Takip
          ),
        );
      }

      // Kural 4: Yaklaşan Fatura Vadeleri (Önümüzdeki 7 gün)
      if (yaklasanVadeSayisi > 0) {
        list.add(
          SistemBildirim(
            id: 'alert_upcoming_inv_${now.millisecondsSinceEpoch}',
            baslik: 'Yaklaşan Fatura Vadesi',
            mesaj: '$yaklasanVadeSayisi adet faturanın vadesine 7 günden az kaldı.',
            tip: 'info',
            tarih: now,
            hedefSayfaIndex: 5, // Vade Takip
          ),
        );
      }

      // Kural 5: Cari Risk Limiti Aşımları
      final cariler = await service.fetchCariler();
      int riskAsanCari = 0;
      for (final c in cariler) {
        if (c.riskLimiti > 0 && c.bakiye > c.riskLimiti) {
          riskAsanCari++;
        }
      }

      if (riskAsanCari > 0) {
        list.add(
          SistemBildirim(
            id: 'alert_risk_${now.millisecondsSinceEpoch}',
            baslik: 'Risk Limiti Aşımı',
            mesaj: '$riskAsanCari cari hesabın açık bakiyesi tanımlanan risk limitini aştı!',
            tip: 'warning',
            tarih: now,
            hedefSayfaIndex: 1, // Cariler
          ),
        );
      }

      // Kural 6: Çek / Senet Yaklaşan Vade Uyarısı (2 gün ve daha az)
      final cekler = await service.fetchCekler(durum: 'Portföyde');
      int yaklasanCekSayisi = 0;
      final ikiGunSonra = bugun.add(const Duration(days: 2));

      for (final c in cekler) {
        final cDate = DateTime(c.vadeTarihi.year, c.vadeTarihi.month, c.vadeTarihi.day);
        if (!cDate.isBefore(bugun) && !cDate.isAfter(ikiGunSonra)) {
          yaklasanCekSayisi++;
        }
      }

      if (yaklasanCekSayisi > 0) {
        list.add(
          SistemBildirim(
            id: 'alert_cheque_${now.millisecondsSinceEpoch}',
            baslik: 'Çek / Senet Vade Hatırlatıcı',
            mesaj: '$yaklasanCekSayisi adet evrakın vadesine 2 gün veya daha az kaldı!',
            tip: 'warning',
            tarih: now,
            hedefSayfaIndex: 5, // Vade Takip
          ),
        );
      }

      // Kural 7: 60+ Gün Yaşlanan Alacaklar
      if (yaslananAlacakSayisi > 0) {
        list.add(
          SistemBildirim(
            id: 'alert_aging_${now.millisecondsSinceEpoch}',
            baslik: 'Yaşlandırılmış Alacak Uyarısı (60+ Gün)',
            mesaj: '$yaslananAlacakSayisi adet faturanın tahsilat vadesi 60 günden fazla gecikti!',
            tip: 'danger',
            tarih: now,
            hedefSayfaIndex: 5, // Vade Takip
          ),
        );
      }

      // Kural 8: Vadesi Geçen Borçlar (Tedarikçiye Ödenecekler)
      if (gecikenBorcSayisi > 0) {
        list.add(
          SistemBildirim(
            id: 'alert_overdue_payable_${now.millisecondsSinceEpoch}',
            baslik: 'Vadesi Geçen Tedarikçi Borçları',
            mesaj: '$gecikenBorcSayisi adet alış faturasının ödeme vadesi gecikti (${currencyFormat.format(gecikenBorcTutar)}).',
            tip: 'warning',
            tarih: now,
            hedefSayfaIndex: 5, // Vade Takip
          ),
        );
      }

      // Kural 9: Günlük Finansal Özet
      try {
        final hesaplar = await service.fetchKasaBanka();
        double toplamKasaBanka = 0;
        for (final h in hesaplar) {
          toplamKasaBanka += h.bakiye;
        }

        list.add(
          SistemBildirim(
            id: 'alert_daily_summary_${now.millisecondsSinceEpoch}',
            baslik: 'Günlük Finansal Durum Özeti',
            mesaj: 'Bugünkü Satış: ${currencyFormat.format(bugunSatis)} | Toplam Kasa/Banka Mevcudu: ${currencyFormat.format(toplamKasaBanka)}',
            tip: 'info',
            tarih: now,
            hedefSayfaIndex: 4, // Finans
          ),
        );
      } catch (_) {}

      notificationsNotifier.value = list;
    } catch (e) {
      debugPrint('[NotificationRuleEngine] Error: $e');
    }
  }

  void markAsRead(String id) {
    final current = List<SistemBildirim>.from(notificationsNotifier.value);
    for (final n in current) {
      if (n.id == id) {
        n.okunduMu = true;
      }
    }
    notificationsNotifier.value = current;
  }

  void markAllAsRead() {
    final current = List<SistemBildirim>.from(notificationsNotifier.value);
    for (final n in current) {
      n.okunduMu = true;
    }
    notificationsNotifier.value = current;
  }

  void clearNotifications() {
    notificationsNotifier.value = [];
  }
}
