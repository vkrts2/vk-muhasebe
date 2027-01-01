import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../core/models/app_models.dart';
import '../../core/services/supabase_service.dart';
import '../../core/theme/apple_theme.dart';

/// Masaüstü FaturaDetayView.axaml ile 1-e-1 uyumlu Fatura Oluşturma ve Düzenleme Modalı
class FaturaDetayDialog {
  static void show(
    BuildContext context, {
    CariKart? initialCari,
    String initialTur = 'Satış',
    Fatura? existingFatura,
    List<FaturaDetay>? existingDetaylar,
    VoidCallback? onSaved,
  }) async {
    final service = SupabaseService();
    final cariler = await service.fetchCariler();
    final stoklar = await service.fetchStoklar();
    final hesaplar = await service.fetchKasaBanka();

    if (!context.mounted) return;

    String tur = existingFatura?.tur ?? initialTur;
    String odemeSekli = existingFatura?.odemeSekli ?? 'Açık Hesap';
    KasaBankaHesap? selectedHesap = hesaplar.where((h) => h.id == existingFatura?.kasaId || h.id == existingFatura?.bankaId).firstOrNull;
    final noController = TextEditingController(
      text: existingFatura?.faturaNo ??
          '${tur.toUpperCase().startsWith("SAT") ? "SF" : "AF"}-${DateTime.now().year}${DateTime.now().millisecondsSinceEpoch.toString().substring(7)}',
    );
    DateTime tarih = existingFatura?.tarih ?? DateTime.now();
    DateTime? vadeTarihi = existingFatura?.vadeTarihi ?? DateTime.now().add(const Duration(days: 30));
    CariKart? selectedCari = initialCari ?? cariler.where((c) => c.id == existingFatura?.cariId || c.uuid == existingFatura?.cariId).firstOrNull;
    final aciklamaController = TextEditingController(text: existingFatura?.aciklama ?? '');

    List<FaturaDetay> kalemler = existingDetaylar != null ? List.from(existingDetaylar) : [];

    final currencyFormat = NumberFormat.currency(locale: 'tr_TR', symbol: '₺', decimalDigits: 2);
    final dateFormat = DateFormat('dd.MM.yyyy');

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setDlgState) {
          final isDark = Theme.of(context).brightness == Brightness.dark;

          double araToplam = 0;
          double iskontoToplam = 0;
          double kdvToplam = 0;
          double tevkifatToplam = 0;

          for (final k in kalemler) {
            final brut = k.miktar * k.birimFiyat;
            araToplam += brut;
            iskontoToplam += k.iskontoTutari;
            kdvToplam += k.kdvTutari;
            tevkifatToplam += k.tevkifatTutari;
          }
          final genelToplam = araToplam - iskontoToplam + kdvToplam;
          final odenecekTutar = genelToplam - tevkifatToplam;

          void addKalemDialog([FaturaDetay? editKalem]) {
            StokKart? selStok = editKalem != null
                ? stoklar.where((s) => s.id == editKalem.stokId).firstOrNull
                : null;
            final miktarCtrl = TextEditingController(
              text: editKalem != null ? editKalem.miktar.toString() : '1',
            );
            final fiyatCtrl = TextEditingController(
              text: editKalem != null ? editKalem.birimFiyat.toStringAsFixed(2) : '0.00',
            );
            final iskontoCtrl = TextEditingController(
              text: editKalem != null ? editKalem.iskontoOrani.toString() : '0',
            );
            int kdv = editKalem?.kdvOrani ?? 20;
            double tevkifatOrani = editKalem?.tevkifatOrani ?? 0.0;

            showDialog(
              context: context,
              builder: (itemCtx) => StatefulBuilder(
                builder: (context, setItemState) => AlertDialog(
                  backgroundColor: isDark ? const Color(0xFF1E232A) : Colors.white,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(18),
                  ),
                  title: Text(
                    editKalem != null ? 'Fatura Kalemini Düzenle' : 'Faturaya Kalem Ekle',
                    style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16),
                  ),
                  content: SizedBox(
                    width: 440,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        DropdownButtonFormField<StokKart>(
                          value: selStok,
                          decoration: const InputDecoration(
                            labelText: 'Ürün / Hizmet Seçin *',
                          ),
                          items: stoklar
                              .map(
                                (s) => DropdownMenuItem(
                                  value: s,
                                  child: Text('${s.ad} (${s.stokKodu}) - Stok: ${s.miktar}'),
                                ),
                              )
                              .toList(),
                          onChanged: (val) {
                            setItemState(() {
                              selStok = val;
                              if (val != null) {
                                fiyatCtrl.text = (tur.toLowerCase().contains('sat')
                                        ? val.satisFiyati
                                        : val.alisFiyati)
                                    .toStringAsFixed(2);
                                kdv = val.kdvOrani;
                              }
                            });
                          },
                        ),
                        const SizedBox(height: 12),
                        Row(
                          children: [
                            Expanded(
                              child: TextField(
                                controller: miktarCtrl,
                                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                                decoration: const InputDecoration(labelText: 'Miktar'),
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: TextField(
                                controller: fiyatCtrl,
                                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                                decoration: const InputDecoration(labelText: 'Birim Fiyat (₺)'),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 12),
                        Row(
                          children: [
                            Expanded(
                              child: TextField(
                                controller: iskontoCtrl,
                                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                                decoration: const InputDecoration(
                                  labelText: 'İskonto (%)',
                                  suffixText: '%',
                                ),
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: DropdownButtonFormField<int>(
                                value: kdv,
                                decoration: const InputDecoration(labelText: 'KDV Oranı'),
                                items: const [
                                  DropdownMenuItem(value: 0, child: Text('%0 KDV')),
                                  DropdownMenuItem(value: 1, child: Text('%1 KDV')),
                                  DropdownMenuItem(value: 10, child: Text('%10 KDV')),
                                  DropdownMenuItem(value: 20, child: Text('%20 KDV')),
                                ],
                                onChanged: (val) => setItemState(() => kdv = val ?? 20),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 12),
                        DropdownButtonFormField<double>(
                          value: tevkifatOrani,
                          decoration: const InputDecoration(labelText: 'KDV Tevkifatı'),
                          items: const [
                            DropdownMenuItem(value: 0.0, child: Text('Tevkifatsız')),
                            DropdownMenuItem(value: 0.2, child: Text('2/10 Tevkifat')),
                            DropdownMenuItem(value: 0.3, child: Text('3/10 Tevkifat')),
                            DropdownMenuItem(value: 0.5, child: Text('5/10 Tevkifat')),
                            DropdownMenuItem(value: 0.7, child: Text('7/10 Tevkifat')),
                            DropdownMenuItem(value: 0.9, child: Text('9/10 Tevkifat')),
                          ],
                          onChanged: (val) => setItemState(() => tevkifatOrani = val ?? 0.0),
                        ),
                      ],
                    ),
                  ),
                  actions: [
                    TextButton(
                      onPressed: () => Navigator.of(itemCtx).pop(),
                      child: const Text('Vazgeç'),
                    ),
                    ElevatedButton(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppleTheme.appleBlue,
                        foregroundColor: Colors.white,
                      ),
                      onPressed: () {
                        if (selStok == null) return;
                        final miktar = double.tryParse(miktarCtrl.text.replaceAll(',', '.')) ?? 1.0;
                        final birimFiyat = double.tryParse(fiyatCtrl.text.replaceAll(',', '.')) ?? 0.0;
                        final iskoYuzde = double.tryParse(iskontoCtrl.text.replaceAll(',', '.')) ?? 0.0;

                        final brutToplam = miktar * birimFiyat;
                        final iskoTutar = brutToplam * (iskoYuzde / 100.0);
                        final netToplam = brutToplam - iskoTutar;
                        final hamKdv = netToplam * (kdv / 100.0);
                        final tevTutar = hamKdv * tevkifatOrani;
                        final netKdv = hamKdv - tevTutar;
                        final toplam = netToplam + netKdv;

                        setDlgState(() {
                          if (editKalem != null) {
                            kalemler.remove(editKalem);
                          }
                          kalemler.add(
                            FaturaDetay(
                              id: editKalem?.id ?? 'fd_${DateTime.now().microsecondsSinceEpoch}',
                              stokId: selStok!.id,
                              stokAdi: selStok!.ad,
                              miktar: miktar,
                              birim: selStok!.birim,
                              birimFiyat: birimFiyat,
                              kdvOrani: kdv,
                              kdvTutari: netKdv,
                              iskontoOrani: iskoYuzde,
                              iskontoTutari: iskoTutar,
                              tevkifatOrani: tevkifatOrani,
                              tevkifatTutari: tevTutar,
                              tevkifatKodu: tevkifatOrani > 0 ? '${(tevkifatOrani * 10).toInt()}/10' : '',
                              toplamTutar: toplam,
                            ),
                          );
                        });
                        Navigator.of(itemCtx).pop();
                      },
                      child: Text(editKalem != null ? 'Güncelle' : 'Ekle'),
                    ),
                  ],
                ),
              ),
            );
          }

          final uygunHesaplar = hesaplar.where((h) {
            if (odemeSekli == 'Nakit') return h.hesapTuru.toLowerCase().contains('kasa');
            if (odemeSekli == 'Kredi Kartı' || odemeSekli == 'Banka Havalesi') {
              return h.hesapTuru.toLowerCase().contains('banka');
            }
            return false;
          }).toList();

          return AlertDialog(
            backgroundColor: isDark ? const Color(0xFF161B22) : Colors.white,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(20),
              side: const BorderSide(color: Colors.white12),
            ),
            title: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Row(
                  children: [
                    Icon(
                      tur.toLowerCase().contains('sat') ? CupertinoIcons.doc_text : CupertinoIcons.doc_append,
                      color: tur.toLowerCase().contains('sat') ? const Color(0xFF10B981) : const Color(0xFFF59E0B),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      '${tur} Faturası ${existingFatura != null ? "Düzenle" : "Oluştur"}',
                      style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 18),
                    ),
                  ],
                ),
                IconButton(
                  icon: const Icon(CupertinoIcons.xmark_circle_fill, size: 22, color: Colors.grey),
                  onPressed: () => Navigator.of(ctx).pop(),
                ),
              ],
            ),
            content: SizedBox(
              width: 900,
              height: 620,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // SOL PANEL: Temel Fatura Bilgileri
                  SizedBox(
                    width: 320,
                    child: SingleChildScrollView(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          DropdownButtonFormField<String>(
                            value: tur,
                            decoration: const InputDecoration(labelText: 'Fatura Türü *'),
                            items: const [
                              DropdownMenuItem(value: 'Satış', child: Text('Satış Faturası')),
                              DropdownMenuItem(value: 'Alış', child: Text('Alış Faturası')),
                              DropdownMenuItem(value: 'Satış İade', child: Text('Satış İade Faturası')),
                              DropdownMenuItem(value: 'Alış İade', child: Text('Alış İade Faturası')),
                              DropdownMenuItem(value: 'Tevkifatlı Satış', child: Text('Tevkifatlı Satış')),
                            ],
                            onChanged: (val) {
                              if (val != null) setDlgState(() => tur = val);
                            },
                          ),
                          const SizedBox(height: 12),
                          DropdownButtonFormField<CariKart>(
                            value: selectedCari,
                            decoration: const InputDecoration(labelText: 'Cari Hesap *'),
                            items: cariler
                                .map(
                                  (c) => DropdownMenuItem(
                                    value: c,
                                    child: Text(
                                      '${c.unvan} (${c.grup})',
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                                )
                                .toList(),
                            onChanged: (val) {
                              if (val != null) setDlgState(() => selectedCari = val);
                            },
                          ),
                          const SizedBox(height: 12),
                          TextField(
                            controller: noController,
                            decoration: const InputDecoration(labelText: 'Fatura Numarası *'),
                          ),
                          const SizedBox(height: 12),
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
                                    decoration: const InputDecoration(labelText: 'Fatura Tarihi'),
                                    child: Text(dateFormat.format(tarih)),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: InkWell(
                                  onTap: () async {
                                    final d = await showDatePicker(
                                      context: context,
                                      initialDate: vadeTarihi ?? DateTime.now().add(const Duration(days: 30)),
                                      firstDate: DateTime(2020),
                                      lastDate: DateTime(2030),
                                    );
                                    if (d != null) setDlgState(() => vadeTarihi = d);
                                  },
                                  child: InputDecorator(
                                    decoration: const InputDecoration(labelText: 'Vade Tarihi'),
                                    child: Text(vadeTarihi != null ? dateFormat.format(vadeTarihi!) : '-'),
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 12),
                          DropdownButtonFormField<String>(
                            value: odemeSekli,
                            decoration: const InputDecoration(labelText: 'Ödeme Şekli'),
                            items: const [
                              DropdownMenuItem(value: 'Açık Hesap', child: Text('Açık Hesap (Vadeli)')),
                              DropdownMenuItem(value: 'Nakit', child: Text('Nakit (Kasaya İşle)')),
                              DropdownMenuItem(value: 'Kredi Kartı', child: Text('Kredi Kartı / POS')),
                              DropdownMenuItem(value: 'Banka Havalesi', child: Text('Banka Havalesi / EFT')),
                            ],
                            onChanged: (val) {
                              if (val != null) {
                                setDlgState(() {
                                  odemeSekli = val;
                                  selectedHesap = null;
                                });
                              }
                            },
                          ),
                          if (odemeSekli != 'Açık Hesap') ...[
                            const SizedBox(height: 12),
                            DropdownButtonFormField<KasaBankaHesap>(
                              value: selectedHesap,
                              decoration: const InputDecoration(labelText: 'İşlem Hesabı *'),
                              items: uygunHesaplar
                                  .map(
                                    (h) => DropdownMenuItem(
                                      value: h,
                                      child: Text('${h.hesapAdi} (${h.hesapTuru})'),
                                    ),
                                  )
                                  .toList(),
                              onChanged: (val) => setDlgState(() => selectedHesap = val),
                            ),
                          ],
                          const SizedBox(height: 12),
                          TextField(
                            controller: aciklamaController,
                            maxLines: 2,
                            decoration: const InputDecoration(labelText: 'Fatura Açıklaması / Not'),
                          ),
                        ],
                      ),
                    ),
                  ),

                  const VerticalDivider(width: 24, thickness: 1, color: Colors.white12),

                  // SAĞ PANEL: Kalemler Tablosu ve Genel Toplam
                  Expanded(
                    child: Column(
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(
                              'Fatura Kalemleri (${kalemler.length})',
                              style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14),
                            ),
                            ElevatedButton.icon(
                              style: ElevatedButton.styleFrom(
                                backgroundColor: AppleTheme.appleBlue,
                                foregroundColor: Colors.white,
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(10),
                                ),
                              ),
                              onPressed: () => addKalemDialog(),
                              icon: const Icon(CupertinoIcons.plus, size: 16),
                              label: const Text('Kalem Ekle'),
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        Expanded(
                          child: Container(
                            decoration: BoxDecoration(
                              color: isDark ? const Color(0xFF0F1216) : const Color(0xFFF8FAFC),
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(color: Colors.white12),
                            ),
                            child: kalemler.isEmpty
                                ? Center(
                                    child: Column(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Icon(CupertinoIcons.cart_badge_plus, size: 40, color: Colors.grey.shade600),
                                        const SizedBox(height: 8),
                                        Text(
                                          'Henüz kalem eklenmedi.\n"Kalem Ekle" butonuyla ürün veya hizmet seçin.',
                                          textAlign: TextAlign.center,
                                          style: TextStyle(color: Colors.grey.shade500, fontSize: 12),
                                        ),
                                      ],
                                    ),
                                  )
                                : ListView.separated(
                                    itemCount: kalemler.length,
                                    separatorBuilder: (_, __) => const Divider(height: 1, color: Colors.white12),
                                    itemBuilder: (context, idx) {
                                      final k = kalemler[idx];
                                      return ListTile(
                                        dense: true,
                                        title: Text(k.stokAdi, style: const TextStyle(fontWeight: FontWeight.w600)),
                                        subtitle: Text(
                                          '${k.miktar} ${k.birim} x ${currencyFormat.format(k.birimFiyat)}  |  KDV %${k.kdvOrani} (${currencyFormat.format(k.kdvTutari)})  |  İskonto: %${k.iskontoOrani}',
                                          style: const TextStyle(fontSize: 11),
                                        ),
                                        trailing: Row(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            Text(
                                              currencyFormat.format(k.toplamTutar),
                                              style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: Color(0xFF10B981)),
                                            ),
                                            IconButton(
                                              icon: const Icon(CupertinoIcons.pencil, size: 16, color: Colors.cyan),
                                              onPressed: () => addKalemDialog(k),
                                            ),
                                            IconButton(
                                              icon: const Icon(CupertinoIcons.trash, size: 16, color: Colors.redAccent),
                                              onPressed: () => setDlgState(() => kalemler.removeAt(idx)),
                                            ),
                                          ],
                                        ),
                                      );
                                    },
                                  ),
                          ),
                        ),
                        const SizedBox(height: 12),
                        // Alt Özet Kartı
                        Container(
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: 0.04),
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(color: Colors.white12),
                          ),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text('Ara Toplam: ${currencyFormat.format(araToplam)}', style: const TextStyle(fontSize: 12, color: Colors.white70)),
                                  if (iskontoToplam > 0)
                                    Text('İskonto: -${currencyFormat.format(iskontoToplam)}', style: const TextStyle(fontSize: 12, color: Colors.amber)),
                                  Text('KDV Toplamı: +${currencyFormat.format(kdvToplam)}', style: const TextStyle(fontSize: 12, color: Colors.white70)),
                                ],
                              ),
                              Column(
                                crossAxisAlignment: CrossAxisAlignment.end,
                                children: [
                                  Text(
                                    'GENEL TOPLAM: ${currencyFormat.format(genelToplam)}',
                                    style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14, color: Colors.white),
                                  ),
                                  if (tevkifatToplam > 0)
                                    Text('Tevkifat: -${currencyFormat.format(tevkifatToplam)}', style: const TextStyle(fontSize: 12, color: Colors.orange)),
                                  Text(
                                    'ÖDENECEK TUTAR: ${currencyFormat.format(odenecekTutar)}',
                                    style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16, color: Color(0xFF10B981)),
                                  ),
                                ],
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
            actions: [
              TextButton(
                onPressed: () => Navigator.of(ctx).pop(),
                child: const Text('İptal'),
              ),
              ElevatedButton.icon(
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF10B981),
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
                icon: const Icon(CupertinoIcons.checkmark_alt, size: 18),
                label: const Text('FATURAYI KAYDET', style: TextStyle(fontWeight: FontWeight.bold)),
                onPressed: () async {
                  if (selectedCari == null) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(content: Text('Lütfen bir Cari Hesap seçin!')),
                    );
                    return;
                  }
                  if (kalemler.isEmpty) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(content: Text('Faturaya en az 1 kalem eklemelisiniz!')),
                    );
                    return;
                  }
                  if (odemeSekli != 'Açık Hesap' && selectedHesap == null) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(content: Text('Lütfen bir Kasa veya Banka hesabı seçin!')),
                    );
                    return;
                  }

                  final fatura = Fatura(
                    id: existingFatura?.id ?? '0',
                    uuid: existingFatura?.uuid ?? 'fat_${DateTime.now().microsecondsSinceEpoch}',
                    faturaNo: noController.text.trim(),
                    tur: tur,
                    cariId: selectedCari!.id,
                    cariUnvan: selectedCari!.unvan,
                    tarih: tarih,
                    vadeTarihi: vadeTarihi,
                    araToplam: araToplam,
                    kdvToplam: kdvToplam,
                    genelToplam: genelToplam,
                    iskontoToplam: iskontoToplam,
                    tevkifatToplam: tevkifatToplam,
                    odenecekTutar: odenecekTutar,
                    odemeSekli: odemeSekli,
                    kasaId: selectedHesap != null && selectedHesap!.hesapTuru.toLowerCase().contains('kasa') ? selectedHesap!.id : '',
                    bankaId: selectedHesap != null && selectedHesap!.hesapTuru.toLowerCase().contains('banka') ? selectedHesap!.id : '',
                    baglantiEvrakNo: '',
                    maliYil: DateTime.now().year,
                    aciklama: aciklamaController.text.trim(),
                    durum: 'Onaylandı',
                  );

                  final ok = await service.saveFaturaWithDetails(fatura, kalemler);
                  if (ok) {
                    if (context.mounted) {
                      Navigator.of(ctx).pop();
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(content: Text('${fatura.faturaNo} faturası başarıyla kaydedildi.')),
                      );
                      onSaved?.call();
                    }
                  } else {
                    if (context.mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(content: Text('Fatura kaydedilirken bir hata oluştu!')),
                      );
                    }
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

