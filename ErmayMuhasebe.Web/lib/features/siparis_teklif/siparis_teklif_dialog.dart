import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../core/models/app_models.dart';
import '../../core/services/supabase_service.dart';

class SiparisTeklifDialog {
  static Future<void> show(
    BuildContext context, {
    required bool isSiparis,
    VoidCallback? onSaved,
  }) async {
    final dateFormat = DateFormat('dd.MM.yyyy');
    final service = SupabaseService();
    final cariler = await service.fetchCariler();

    if (!context.mounted) return;

    final noCtrl = TextEditingController(
      text: (isSiparis ? 'SIP-' : 'TKL-') +
          DateTime.now().year.toString() +
          '-' +
          DateTime.now().millisecondsSinceEpoch.toString().substring(7),
    );
    DateTime tarih = DateTime.now();
    DateTime? teslim = DateTime.now().add(const Duration(days: 7));
    CariKart? selectedCari = cariler.isNotEmpty ? cariler.first : null;
    final aciklamaCtrl = TextEditingController();
    final tutarCtrl = TextEditingController(text: '0,00');

    await showDialog(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setDlgState) {
          final isDark = Theme.of(context).brightness == Brightness.dark;
          final accentColor = isSiparis ? const Color(0xFFF97316) : const Color(0xFF007ACC);

          return AlertDialog(
            backgroundColor: isDark ? const Color(0xFF161B22) : Colors.white,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
              side: BorderSide(color: isDark ? const Color(0xFF30363D) : Colors.black12),
            ),
            title: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: accentColor.withValues(alpha: 0.15),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Icon(
                    isSiparis ? CupertinoIcons.cart_fill : CupertinoIcons.doc_text_fill,
                    color: accentColor,
                    size: 20,
                  ),
                ),
                const SizedBox(width: 10),
                Text(
                  isSiparis ? 'Yeni Sipariş Kaydı' : 'Yeni Fiyat Teklifi',
                  style: TextStyle(
                    color: isDark ? Colors.white : Colors.black87,
                    fontWeight: FontWeight.bold,
                    fontSize: 16,
                  ),
                ),
              ],
            ),
            content: SizedBox(
              width: 480,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: noCtrl,
                          style: TextStyle(color: isDark ? Colors.white : Colors.black87, fontSize: 13),
                          decoration: InputDecoration(
                            labelText: isSiparis ? 'Sipariş No' : 'Teklif No',
                            labelStyle: TextStyle(color: isDark ? Colors.white70 : Colors.black54),
                            isDense: true,
                            enabledBorder: OutlineInputBorder(
                              borderSide: BorderSide(color: isDark ? Colors.white24 : Colors.black26),
                            ),
                            focusedBorder: OutlineInputBorder(
                              borderSide: BorderSide(color: accentColor),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: InkWell(
                          onTap: () async {
                            final d = await showDatePicker(
                              context: context,
                              initialDate: tarih,
                              firstDate: DateTime(2020),
                              lastDate: DateTime(2035),
                            );
                            if (d != null) setDlgState(() => tarih = d);
                          },
                          child: Container(
                            height: 48,
                            padding: const EdgeInsets.symmetric(horizontal: 10),
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(4),
                              border: Border.all(color: isDark ? Colors.white24 : Colors.black26),
                            ),
                            child: Row(
                              children: [
                                Icon(CupertinoIcons.calendar, size: 16, color: accentColor),
                                const SizedBox(width: 8),
                                Text(
                                  dateFormat.format(tarih),
                                  style: TextStyle(color: isDark ? Colors.white : Colors.black87, fontSize: 12),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  DropdownButtonFormField<CariKart>(
                    value: selectedCari,
                    dropdownColor: isDark ? const Color(0xFF161B22) : Colors.white,
                    style: TextStyle(color: isDark ? Colors.white : Colors.black87, fontSize: 13),
                    decoration: InputDecoration(
                      labelText: 'Cari Hesap Seçimi *',
                      labelStyle: TextStyle(color: isDark ? Colors.white70 : Colors.black54),
                      enabledBorder: OutlineInputBorder(
                        borderSide: BorderSide(color: isDark ? Colors.white24 : Colors.black26),
                      ),
                      focusedBorder: OutlineInputBorder(
                        borderSide: BorderSide(color: accentColor),
                      ),
                    ),
                    items: cariler
                        .map((c) => DropdownMenuItem(
                              value: c,
                              child: Text(
                                '${c.unvan} (${c.vergiNo.isNotEmpty ? c.vergiNo : c.sehir})',
                                overflow: TextOverflow.ellipsis,
                              ),
                            ))
                        .toList(),
                    onChanged: (val) => setDlgState(() => selectedCari = val),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: tutarCtrl,
                    keyboardType: TextInputType.number,
                    style: TextStyle(
                      color: isDark ? Colors.white : Colors.black87,
                      fontSize: 14,
                      fontWeight: FontWeight.bold,
                    ),
                    decoration: InputDecoration(
                      labelText: 'Genel Toplam Tutar (₺)',
                      labelStyle: TextStyle(color: isDark ? Colors.white70 : Colors.black54),
                      prefixText: '₺ ',
                      enabledBorder: OutlineInputBorder(
                        borderSide: BorderSide(color: isDark ? Colors.white24 : Colors.black26),
                      ),
                      focusedBorder: OutlineInputBorder(
                        borderSide: BorderSide(color: accentColor),
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: aciklamaCtrl,
                    style: TextStyle(color: isDark ? Colors.white : Colors.black87, fontSize: 12),
                    decoration: InputDecoration(
                      labelText: 'Açıklama / Detay / Notlar',
                      labelStyle: TextStyle(color: isDark ? Colors.white70 : Colors.black54),
                      enabledBorder: OutlineInputBorder(
                        borderSide: BorderSide(color: isDark ? Colors.white24 : Colors.black26),
                      ),
                      focusedBorder: OutlineInputBorder(
                        borderSide: BorderSide(color: accentColor),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(ctx).pop(),
                child: Text('VAZGEÇ', style: TextStyle(color: isDark ? Colors.white54 : Colors.black45)),
              ),
              ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor: accentColor,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                ),
                onPressed: () async {
                  if (selectedCari == null) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(content: Text('Lütfen bir cari hesap seçin.')),
                    );
                    return;
                  }
                  final cleanStr = tutarCtrl.text.replaceAll('₺', '').replaceAll(' ', '').replaceAll('.', '').replaceAll(',', '.');
                  final tutar = double.tryParse(cleanStr) ?? 0;
                  Navigator.of(ctx).pop();

                  final sService = SupabaseService();
                  if (isSiparis) {
                    final sip = Siparis(
                      id: '0',
                      uuid: 'sip_${DateTime.now().millisecondsSinceEpoch}',
                      siparisNo: noCtrl.text.trim(),
                      tarih: tarih,
                      teslimTarihi: teslim,
                      cariId: selectedCari!.id,
                      cariUnvan: selectedCari!.unvan,
                      araToplam: tutar,
                      kdvToplam: 0,
                      genelToplam: tutar,
                      durum: 'Beklemede',
                      aciklama: aciklamaCtrl.text.trim(),
                    );
                    await sService.saveSiparisWithDetails(sip, []);
                    if (context.mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(content: Text('${sip.siparisNo} siparişi başarıyla kaydedildi.')),
                      );
                    }
                  } else {
                    final tkl = Teklif(
                      id: '0',
                      uuid: 'tkl_${DateTime.now().millisecondsSinceEpoch}',
                      teklifNo: noCtrl.text.trim(),
                      tarih: tarih,
                      gecerlilikTarihi: teslim,
                      cariId: selectedCari!.id,
                      cariUnvan: selectedCari!.unvan,
                      araToplam: tutar,
                      kdvToplam: 0,
                      genelToplam: tutar,
                      durum: 'Gönderildi',
                      aciklama: aciklamaCtrl.text.trim(),
                    );
                    await sService.saveTeklifWithDetails(tkl, []);
                    if (context.mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(content: Text('${tkl.teklifNo} teklifi başarıyla kaydedildi.')),
                      );
                    }
                  }
                  onSaved?.call();
                },
                child: const Text('KAYDET', style: TextStyle(fontWeight: FontWeight.bold)),
              ),
            ],
          );
        },
      ),
    );
  }
}
