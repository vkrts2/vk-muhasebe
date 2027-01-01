import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../core/models/app_models.dart';
import '../../core/services/supabase_service.dart';
import '../../core/theme/apple_theme.dart';

/// Masaüstü TransactionDialog.axaml ile birebir uyumlu Finansal İşlem Modalı
class CariTransactionDialog {
  static void show(
    BuildContext context, {
    required CariKart cari,
    required String islemTuru, // 'Tahsilat', 'Ödeme', 'Alacak Dekontu', 'Borç Dekontu'
    VoidCallback? onSaved,
  }) async {
    final service = SupabaseService();
    final hesaplar = await service.fetchKasaBanka();

    if (!context.mounted) return;

    final isDark = Theme.of(context).brightness == Brightness.dark;
    final isAlacak = islemTuru == 'Tahsilat' || islemTuru == 'Alacak Dekontu';
    final isDekont = islemTuru.contains('Dekont');

    String yontem = isDekont ? 'Virman Dekontu' : 'Nakit';
    KasaBankaHesap? selectedHesap = hesaplar.where((h) {
      if (yontem == 'Nakit') return h.hesapTuru.toLowerCase().contains('kasa');
      return h.hesapTuru.toLowerCase().contains('banka');
    }).firstOrNull;

    final prefix = islemTuru.startsWith('Tahsilat')
        ? 'THS'
        : islemTuru.startsWith('Ödeme')
            ? 'ODM'
            : islemTuru.startsWith('Alacak')
                ? 'ALK'
                : 'BRC';

    final evrakCtrl = TextEditingController(
      text: '$prefix-${DateTime.now().millisecondsSinceEpoch.toString().substring(7)}',
    );
    final tutarCtrl = TextEditingController();
    final aciklamaCtrl = TextEditingController(text: '$islemTuru işlemi - ${cari.unvan}');
    DateTime tarih = DateTime.now();

    final currencyFormat = NumberFormat.currency(locale: 'tr_TR', symbol: '₺', decimalDigits: 2);
    final dateFormat = DateFormat('dd.MM.yyyy');

    bool isSaving = false;

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setDlgState) {
          final uygunHesaplar = hesaplar.where((h) {
            if (yontem == 'Nakit') return h.hesapTuru.toLowerCase().contains('kasa');
            if (yontem == 'Banka / Havale / EFT' || yontem == 'Kredi Kartı') {
              return h.hesapTuru.toLowerCase().contains('banka');
            }
            return false;
          }).toList();

          return AlertDialog(
            backgroundColor: isDark ? const Color(0xFF161B22) : Colors.white,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(18),
              side: const BorderSide(color: Colors.white12),
            ),
            title: Row(
              children: [
                Icon(
                  isAlacak ? CupertinoIcons.arrow_down_left_circle_fill : CupertinoIcons.arrow_up_right_circle_fill,
                  color: isAlacak ? const Color(0xFF10B981) : const Color(0xFFF59E0B),
                  size: 26,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '$islemTuru İşlemi',
                        style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                      ),
                      Text(
                        'Cari: ${cari.unvan} (${cari.kod})',
                        style: const TextStyle(fontSize: 12, color: Color(0xFF60A5FA), fontWeight: FontWeight.normal),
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
              width: 480,
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Güncel Bakiye Göstergesi
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.04),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: Colors.white10),
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          const Text('Carinin Mevcut Bakiyesi:', style: TextStyle(fontSize: 12, color: Colors.white70)),
                          Text(
                            currencyFormat.format(cari.bakiye),
                            style: TextStyle(
                              fontWeight: FontWeight.bold,
                              fontSize: 13,
                              color: cari.bakiye > 0
                                  ? const Color(0xFFEF4444)
                                  : (cari.bakiye < 0 ? const Color(0xFF10B981) : Colors.white),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 14),

                    // Tutar
                    TextField(
                      controller: tutarCtrl,
                      keyboardType: const TextInputType.numberWithOptions(decimal: true),
                      style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                      decoration: const InputDecoration(
                        labelText: 'İşlem Tutarı (₺) *',
                        prefixIcon: Icon(CupertinoIcons.money_dollar, color: Color(0xFF10B981)),
                        border: OutlineInputBorder(),
                      ),
                    ),
                    const SizedBox(height: 12),

                    // Tarih & Evrak No
                    Row(
                      children: [
                        Expanded(
                          child: InkWell(
                            onTap: () async {
                              final d = await showDatePicker(
                                context: context,
                                initialDate: tarih,
                                firstDate: DateTime(2020),
                                lastDate: DateTime(2030),
                              );
                              if (d != null) setDlgState(() => tarih = d);
                            },
                            child: InputDecorator(
                              decoration: const InputDecoration(
                                labelText: 'İşlem Tarihi',
                                prefixIcon: Icon(CupertinoIcons.calendar, size: 18),
                                border: OutlineInputBorder(),
                              ),
                              child: Text(dateFormat.format(tarih)),
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: TextField(
                            controller: evrakCtrl,
                            decoration: const InputDecoration(
                              labelText: 'Evrak / Makbuz No',
                              prefixIcon: Icon(CupertinoIcons.doc_plaintext, size: 18),
                              border: OutlineInputBorder(),
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),

                    // Ödeme Yöntemi
                    DropdownButtonFormField<String>(
                      value: yontem,
                      decoration: const InputDecoration(
                        labelText: 'Ödeme / İşlem Yöntemi *',
                        prefixIcon: Icon(CupertinoIcons.creditcard, size: 18),
                        border: OutlineInputBorder(),
                      ),
                      items: const [
                        DropdownMenuItem(value: 'Nakit', child: Text('Nakit (Kasa Hareketi)')),
                        DropdownMenuItem(value: 'Banka / Havale / EFT', child: Text('Banka Havale / EFT')),
                        DropdownMenuItem(value: 'Kredi Kartı', child: Text('Kredi Kartı / POS')),
                        DropdownMenuItem(value: 'Çek / Senet', child: Text('Çek / Senet')),
                        DropdownMenuItem(value: 'Virman Dekontu', child: Text('Virman / Cari Dekontu')),
                      ],
                      onChanged: (val) {
                        if (val != null) {
                          setDlgState(() {
                            yontem = val;
                            selectedHesap = uygunHesaplar.firstOrNull;
                          });
                        }
                      },
                    ),

                    if (yontem != 'Virman Dekontu' && yontem != 'Çek / Senet') ...[
                      const SizedBox(height: 12),
                      DropdownButtonFormField<KasaBankaHesap>(
                        value: selectedHesap,
                        decoration: InputDecoration(
                          labelText: yontem == 'Nakit' ? 'Giriş/Çıkış Yapılacak Kasa *' : 'İlgili Banka Hesabı *',
                          prefixIcon: Icon(
                            yontem == 'Nakit' ? CupertinoIcons.archivebox : CupertinoIcons.building_2_fill,
                            size: 18,
                          ),
                          border: const OutlineInputBorder(),
                        ),
                        items: uygunHesaplar
                            .map(
                              (h) => DropdownMenuItem(
                                value: h,
                                child: Text('${h.hesapAdi} (${currencyFormat.format(h.bakiye)})'),
                              ),
                            )
                            .toList(),
                        onChanged: (val) => setDlgState(() => selectedHesap = val),
                      ),
                    ],

                    const SizedBox(height: 12),
                    TextField(
                      controller: aciklamaCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Açıklama',
                        prefixIcon: Icon(CupertinoIcons.text_alignleft, size: 18),
                        border: OutlineInputBorder(),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(ctx).pop(),
                child: const Text('VAZGEÇ'),
              ),
              ElevatedButton.icon(
                style: ElevatedButton.styleFrom(
                  backgroundColor: isAlacak ? const Color(0xFF10B981) : const Color(0xFFF59E0B),
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                ),
                icon: isSaving
                    ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2))
                    : const Icon(CupertinoIcons.checkmark_alt, size: 18),
                label: Text(
                  isSaving ? 'Kaydediliyor...' : 'İŞLEMİ KAYDET',
                  style: const TextStyle(fontWeight: FontWeight.bold),
                ),
                onPressed: isSaving
                    ? null
                    : () async {
                        final tutar = double.tryParse(tutarCtrl.text.replaceAll(',', '.')) ?? 0.0;
                        if (tutar <= 0) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(content: Text('Lütfen geçerli bir tutar girin!')),
                          );
                          return;
                        }

                        if ((yontem == 'Nakit' || yontem.contains('Banka')) && selectedHesap == null) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(content: Text('Lütfen işlem görecek Kasa veya Banka hesabını seçin!')),
                          );
                          return;
                        }

                        setDlgState(() => isSaving = true);

                        // 1. Cari Hareket Oluştur
                        final ch = CariHareket(
                          id: '0',
                          uuid: 'ch_${DateTime.now().millisecondsSinceEpoch}',
                          cariId: cari.id,
                          cariUuid: cari.uuid,
                          cariUnvan: cari.unvan,
                          tarih: tarih,
                          islemTuru: '$islemTuru ($yontem)',
                          evrakNo: evrakCtrl.text.trim(),
                          borc: isAlacak ? 0.0 : tutar,
                          alacak: isAlacak ? tutar : 0.0,
                          bakiye: cari.bakiye + (isAlacak ? -tutar : tutar),
                          aciklama: aciklamaCtrl.text.trim(),
                        );
                        await service.saveCariHareket(ch);

                        // 2. Kasa / Banka Hareketi ve Bakiye Güncelleme
                        if (selectedHesap != null) {
                          final fnh = KasaBankaHareket(
                            id: '0',
                            uuid: 'fnh_${DateTime.now().millisecondsSinceEpoch}',
                            hesapId: selectedHesap!.id,
                            hesapTuru: selectedHesap!.hesapTuru,
                            evrakNo: evrakCtrl.text.trim(),
                            islemTuru: isAlacak ? 'Cari Tahsilatı ($islemTuru)' : 'Cari Ödemesi ($islemTuru)',
                            cariUnvan: cari.unvan,
                            tutar: tutar,
                            giren: isAlacak ? tutar : 0.0,
                            cikan: !isAlacak ? tutar : 0.0,
                            aciklama: '${cari.unvan} - ${aciklamaCtrl.text.trim()}',
                            tarih: tarih,
                          );
                          await service.saveFinansHareket(fnh);
                        }

                        if (context.mounted) {
                          Navigator.of(ctx).pop();
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(content: Text('$islemTuru başarıyla kaydedildi.')),
                          );
                          onSaved?.call();
                        }
                      },
              ),
            ],
          );
        },
      ),
    );
  }
}

