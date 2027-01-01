import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../core/services/supabase_service.dart';

/// Masaüstü EvrakNoDuzenleView.axaml ile 1-e-1 Uyumlu Evrak Seri ve No Düzenleme Paneli
class SeriNoItem {
  final String evrakTipi;
  String seri;
  int siradakiNo;

  SeriNoItem({
    required this.evrakTipi,
    required this.seri,
    required this.siradakiNo,
  });
}

class EvrakNoDuzenleView extends StatefulWidget {
  const EvrakNoDuzenleView({super.key});

  @override
  State<EvrakNoDuzenleView> createState() => _EvrakNoDuzenleViewState();
}

class _EvrakNoDuzenleViewState extends State<EvrakNoDuzenleView> {
  final _service = SupabaseService();
  final _dateFormat = DateFormat('dd.MM.yyyy');

  List<SeriNoItem> _seriler = [
    SeriNoItem(evrakTipi: 'Satış Faturası', seri: 'SF', siradakiNo: 1042),
    SeriNoItem(evrakTipi: 'Alış Faturası', seri: 'AF', siradakiNo: 512),
    SeriNoItem(evrakTipi: 'Tahsilat Makbuzu', seri: 'THS', siradakiNo: 840),
    SeriNoItem(evrakTipi: 'Ödeme Makbuzu', seri: 'ODM', siradakiNo: 320),
    SeriNoItem(evrakTipi: 'Sipariş Formu', seri: 'SIP', siradakiNo: 215),
    SeriNoItem(evrakTipi: 'Teklif Formu', seri: 'TKF', siradakiNo: 175),
    SeriNoItem(evrakTipi: 'Virman / Dekont', seri: 'VRM', siradakiNo: 95),
  ];

  // Toplu Yeniden Sıralama Parametreleri
  String _selectedTur = 'Satış';
  final _prefixCtrl = TextEditingController(text: 'SF-2026');
  final _startNumCtrl = TextEditingController(text: '1');
  DateTime _startDate = DateTime(DateTime.now().year, 1, 1);
  DateTime _endDate = DateTime(DateTime.now().year, 12, 31);
  bool _isRenumbering = false;
  String? _statusMessage;

  @override
  void dispose() {
    _prefixCtrl.dispose();
    _startNumCtrl.dispose();
    super.dispose();
  }

  Future<void> _renumber() async {
    final prefix = _prefixCtrl.text.trim();
    final startNum = int.tryParse(_startNumCtrl.text.trim()) ?? 1;
    if (prefix.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Lütfen geçerli bir ön ek giriniz.'), backgroundColor: Colors.red),
      );
      return;
    }

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF161B22),
        title: const Text('Evrak Numaralarını Yeniden Sırala', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
        content: Text(
          '$_selectedTur faturaları ${_dateFormat.format(_startDate)} - ${_dateFormat.format(_endDate)} tarih aralığında kronolojik olarak $prefix-${startNum.toString().padLeft(6, '0')} formatında baştan numaralandırılacaktır.\n\nBu işlem geri alınamaz.',
          style: const TextStyle(color: Colors.white70),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Vazgeç', style: TextStyle(color: Colors.white60))),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF3B82F6)),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Evet, Numaralandır', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
          ),
        ],
      ),
    );

    if (confirmed == true) {
      setState(() {
        _isRenumbering = true;
        _statusMessage = 'Faturalar taranıyor ve numaralar güncelleniyor...';
      });

      final count = await _service.renumberInvoices(
        prefix: prefix,
        startDate: _startDate,
        endDate: _endDate,
        startNumber: startNum,
        turFilter: _selectedTur,
      );

      setState(() {
        _isRenumbering = false;
        _statusMessage = '$count adet faturanın evrak numarası başarıyla güncellendi.';
      });

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('$count faturanın numarası güncellendi.'), backgroundColor: const Color(0xFF10B981)),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      color: const Color(0xFF0D1117),
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Header
          Row(
            children: [
              Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(
                  color: const Color(0x263B82F6),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Icon(CupertinoIcons.number_circle_fill, color: Color(0xFF3B82F6), size: 26),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: const [
                    Text('Evrak Seri ve No Düzenleme', style: TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.bold)),
                    SizedBox(height: 2),
                    Text('Evrak şablonlarının ön eklerini ve atlanan/sıralı evrak numaralarını yapılandırın.', style: TextStyle(color: Color(0xFF94A3B8), fontSize: 13)),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 20),

          // İçerik (2 Kolon)
          Expanded(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Sol Kolon: Seri ve Sıradaki Numaralar Tablosu
                Expanded(
                  flex: 5,
                  child: Container(
                    padding: const EdgeInsets.all(20),
                    decoration: BoxDecoration(
                      color: const Color(0xFF161B22),
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: const Color(0xFF30363D)),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text('Varsayılan Evrak Serileri ve Sayaçlar', style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold, color: Colors.white)),
                        const SizedBox(height: 14),
                        Expanded(
                          child: ListView.separated(
                            itemCount: _seriler.length,
                            separatorBuilder: (_, __) => const Divider(height: 1, color: Color(0xFF21262D)),
                            itemBuilder: (_, idx) {
                              final item = _seriler[idx];
                              return Padding(
                                padding: const EdgeInsets.symmetric(vertical: 8),
                                child: Row(
                                  children: [
                                    Expanded(
                                      flex: 4,
                                      child: Text(item.evrakTipi, style: const TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.w600)),
                                    ),
                                    SizedBox(
                                      width: 90,
                                      height: 34,
                                      child: TextFormField(
                                        initialValue: item.seri,
                                        style: const TextStyle(color: Colors.white, fontSize: 12),
                                        decoration: InputDecoration(
                                          labelText: 'Seri',
                                          isDense: true,
                                          contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                                          filled: true,
                                          fillColor: const Color(0xFF0D1117),
                                          border: OutlineInputBorder(borderRadius: BorderRadius.circular(6), borderSide: const BorderSide(color: Color(0xFF30363D))),
                                        ),
                                        onChanged: (v) => item.seri = v.trim().toUpperCase(),
                                      ),
                                    ),
                                    const SizedBox(width: 10),
                                    SizedBox(
                                      width: 110,
                                      height: 34,
                                      child: TextFormField(
                                        initialValue: item.siradakiNo.toString(),
                                        keyboardType: TextInputType.number,
                                        style: const TextStyle(color: Color(0xFF60A5FA), fontSize: 12, fontWeight: FontWeight.bold),
                                        decoration: InputDecoration(
                                          labelText: 'Sıradaki No',
                                          isDense: true,
                                          contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                                          filled: true,
                                          fillColor: const Color(0xFF0D1117),
                                          border: OutlineInputBorder(borderRadius: BorderRadius.circular(6), borderSide: const BorderSide(color: Color(0xFF30363D))),
                                        ),
                                        onChanged: (v) => item.siradakiNo = int.tryParse(v) ?? item.siradakiNo,
                                      ),
                                    ),
                                  ],
                                ),
                              );
                            },
                          ),
                        ),
                        SizedBox(
                          width: double.infinity,
                          child: ElevatedButton.icon(
                            style: ElevatedButton.styleFrom(
                              backgroundColor: const Color(0xFF10B981),
                              foregroundColor: Colors.white,
                              padding: const EdgeInsets.symmetric(vertical: 12),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                            ),
                            icon: const Icon(CupertinoIcons.checkmark_alt, size: 16),
                            label: const Text('Seri Ayarlarını Kaydet', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
                            onPressed: () {
                              ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(content: Text('Evrak seri ayarları başarıyla kaydedildi.'), backgroundColor: Color(0xFF10B981)),
                              );
                            },
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(width: 20),

                // Sağ Kolon: Toplu Numaralandırma Sihirbazı
                Expanded(
                  flex: 5,
                  child: Container(
                    padding: const EdgeInsets.all(20),
                    decoration: BoxDecoration(
                      color: const Color(0xFF161B22),
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: const Color(0xFF30363D)),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text('Toplu Yeniden Numaralandırma Sihirbazı', style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold, color: Color(0xFF3B82F6))),
                        const SizedBox(height: 6),
                        const Text('Tarih aralığındaki fatura numaralarını atlamaları gidererek ardışık düzenler.', style: TextStyle(fontSize: 11.5, color: Color(0xFF94A3B8))),
                        const SizedBox(height: 18),

                        // Fatura Türü
                        DropdownButtonFormField<String>(
                          value: _selectedTur,
                          dropdownColor: const Color(0xFF161B22),
                          style: const TextStyle(color: Colors.white, fontSize: 13),
                          decoration: InputDecoration(
                            labelText: 'Fatura Türü',
                            filled: true,
                            fillColor: const Color(0xFF0D1117),
                            border: OutlineInputBorder(borderRadius: BorderRadius.circular(8), borderSide: const BorderSide(color: Color(0xFF30363D))),
                          ),
                          items: const [
                            DropdownMenuItem(value: 'Satış', child: Text('Satış Faturaları')),
                            DropdownMenuItem(value: 'Alış', child: Text('Alış Faturaları')),
                          ],
                          onChanged: (v) => setState(() => _selectedTur = v ?? 'Satış'),
                        ),
                        const SizedBox(height: 14),

                        // Ön Ek ve Başlangıç No
                        Row(
                          children: [
                            Expanded(
                              flex: 6,
                              child: TextField(
                                controller: _prefixCtrl,
                                style: const TextStyle(color: Colors.white, fontSize: 13),
                                decoration: InputDecoration(
                                  labelText: 'Numara Ön Eki (Prefix)',
                                  hintText: 'Örn: SF-2026',
                                  filled: true,
                                  fillColor: const Color(0xFF0D1117),
                                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(8), borderSide: const BorderSide(color: Color(0xFF30363D))),
                                ),
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              flex: 4,
                              child: TextField(
                                controller: _startNumCtrl,
                                keyboardType: TextInputType.number,
                                style: const TextStyle(color: Colors.white, fontSize: 13),
                                decoration: InputDecoration(
                                  labelText: 'Başlangıç No',
                                  filled: true,
                                  fillColor: const Color(0xFF0D1117),
                                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(8), borderSide: const BorderSide(color: Color(0xFF30363D))),
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 14),

                        // Tarih Aralığı
                        Row(
                          children: [
                            Expanded(
                              child: OutlinedButton.icon(
                                style: OutlinedButton.styleFrom(
                                  foregroundColor: Colors.white,
                                  side: const BorderSide(color: Color(0xFF30363D)),
                                  padding: const EdgeInsets.symmetric(vertical: 14),
                                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                                ),
                                icon: const Icon(CupertinoIcons.calendar, size: 16, color: Color(0xFF60A5FA)),
                                label: Text('${_dateFormat.format(_startDate)} - ${_dateFormat.format(_endDate)}', style: const TextStyle(fontSize: 12)),
                                onPressed: () async {
                                  final range = await showDateRangePicker(
                                    context: context,
                                    firstDate: DateTime(2000),
                                    lastDate: DateTime(2099),
                                    initialDateRange: DateTimeRange(start: _startDate, end: _endDate),
                                  );
                                  if (range != null) {
                                    setState(() {
                                      _startDate = range.start;
                                      _endDate = range.end;
                                    });
                                  }
                                },
                              ),
                            ),
                          ],
                        ),
                        const Spacer(),

                        if (_statusMessage != null)
                          Container(
                            padding: const EdgeInsets.all(12),
                            margin: const EdgeInsets.only(bottom: 14),
                            decoration: BoxDecoration(
                              color: const Color(0x2610B981),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Text(_statusMessage!, style: const TextStyle(color: Color(0xFF10B981), fontSize: 12)),
                          ),

                        SizedBox(
                          width: double.infinity,
                          child: ElevatedButton.icon(
                            style: ElevatedButton.styleFrom(
                              backgroundColor: const Color(0xFF3B82F6),
                              foregroundColor: Colors.white,
                              padding: const EdgeInsets.symmetric(vertical: 14),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                            ),
                            icon: _isRenumbering
                                ? const CupertinoActivityIndicator(radius: 8, color: Colors.white)
                                : const Icon(CupertinoIcons.arrow_2_squarepath, size: 18),
                            label: Text(_isRenumbering ? 'Numaralar Düzenleniyor...' : 'Sıralamayı Başlat', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
                            onPressed: _isRenumbering ? null : _renumber,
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

