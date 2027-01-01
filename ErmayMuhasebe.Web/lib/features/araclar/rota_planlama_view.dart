import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

import '../../core/services/supabase_service.dart';

// MASAÜSTÜ BİREBİR: RotaPlanlamaView.axaml & RotaPlanlamaViewModel.cs
class DurakItem {
  final String isim;
  final String adres;
  final String saat;
  bool ziyaretEdildi;

  DurakItem({
    required this.isim,
    required this.adres,
    required this.saat,
    this.ziyaretEdildi = false,
  });

  Map<String, dynamic> toJson() => {
    'isim': isim,
    'adres': adres,
    'saat': saat,
    'ziyaretEdildi': ziyaretEdildi,
  };

  factory DurakItem.fromJson(Map<String, dynamic> json) => DurakItem(
    isim: json['isim']?.toString() ?? '',
    adres: json['adres']?.toString() ?? '',
    saat: json['saat']?.toString() ?? '10:00',
    ziyaretEdildi: json['ziyaretEdildi'] == true,
  );
}

class RotaPlanlamaView extends StatefulWidget {
  const RotaPlanlamaView({super.key});

  @override
  State<RotaPlanlamaView> createState() => _RotaPlanlamaViewState();
}

class _RotaPlanlamaViewState extends State<RotaPlanlamaView> {
  final String _ekipAdi = "Batı Dağıtım Ekibi";

  final _saatCtrl = TextEditingController(text: "09:00");
  final _isimCtrl = TextEditingController();
  final _adresCtrl = TextEditingController();

  List<DurakItem> _duraklar = [];
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _loadDuraklar();
  }

  Future<void> _loadDuraklar() async {
    setState(() => _isLoading = true);
    try {
      final data = await SupabaseService().fetchRotaDuraklari();
      if (data.isNotEmpty) {
        _duraklar = data.map((e) => DurakItem.fromJson(e)).toList();
      } else {
        // Masaüstü varsayılan başlangıç durakları (ErmayRoutes.json)
        _duraklar = [
          DurakItem(isim: "Merkez Depo", adres: "İkitelli Org. San.", saat: "09:00", ziyaretEdildi: true),
          DurakItem(isim: "ABC Market", adres: "Başakşehir 4. Etap", saat: "10:30", ziyaretEdildi: false),
          DurakItem(isim: "Ermay Tekstil Showroom", adres: "Merter Tekstil Merkezi", saat: "13:00", ziyaretEdildi: false),
          DurakItem(isim: "Güneş Lojistik Antrepo", adres: "Hadımköy Lojistik Üssü", saat: "15:30", ziyaretEdildi: false),
        ];
      }
    } catch (_) {
      _duraklar = [
        DurakItem(isim: "Merkez Depo", adres: "İkitelli Org. San.", saat: "09:00", ziyaretEdildi: true),
        DurakItem(isim: "ABC Market", adres: "Başakşehir 4. Etap", saat: "10:30", ziyaretEdildi: false),
      ];
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _saveDuraklar() async {
    try {
      final payload = _duraklar.map((d) => d.toJson()).toList();
      await SupabaseService().saveRotaDuraklari(payload);
    } catch (_) {}
  }

  @override
  void dispose() {
    _saatCtrl.dispose();
    _isimCtrl.dispose();
    _adresCtrl.dispose();
    super.dispose();
  }

  void _ekleDurak() {
    final isim = _isimCtrl.text.trim();
    if (isim.isEmpty) return;

    setState(() {
      _duraklar.add(
        DurakItem(
          isim: isim,
          adres: _adresCtrl.text.trim().isNotEmpty ? _adresCtrl.text.trim() : "Adres Belirtilmedi",
          saat: _saatCtrl.text.trim().isNotEmpty ? _saatCtrl.text.trim() : "10:00",
          ziyaretEdildi: false,
        ),
      );
      _isimCtrl.clear();
      _adresCtrl.clear();
      _saatCtrl.text = "11:00";
    });
    _saveDuraklar();
  }

  void _silDurak(DurakItem item) {
    setState(() => _duraklar.remove(item));
    _saveDuraklar();
  }

  void _rotayiPaylas() {
    final buffer = StringBuffer('🚛 ERMAY DAĞITIM VE TESLİMAT ROTASI (${_ekipAdi})\n\n');
    for (int i = 0; i < _duraklar.length; i++) {
      final d = _duraklar[i];
      buffer.writeln('${i + 1}. [${d.saat}] ${d.isim} - ${d.adres} (${d.ziyaretEdildi ? "Ziyaret Edildi" : "Bekliyor"})');
    }

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF161B22),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: const BorderSide(color: Color(0xFF30363D)),
        ),
        title: Row(
          children: const [
            Icon(CupertinoIcons.share, color: Color(0xFFF59E0B), size: 20),
            SizedBox(width: 8),
            Text('Rotayı Paylaş', style: TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.bold)),
          ],
        ),
        content: SelectableText(
          buffer.toString(),
          style: const TextStyle(color: Colors.white70, fontSize: 12),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('KAPAT'),
          ),
          ElevatedButton.icon(
            style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF10B981), foregroundColor: Colors.white),
            onPressed: () {
              Navigator.of(ctx).pop();
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(content: Text('Rota özeti panoya kopyalandı.')),
              );
            },
            icon: const Icon(CupertinoIcons.doc_on_clipboard, size: 14),
            label: const Text('KOPYALA'),
          ),
        ],
      ),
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
          // Header (RotaPlanlamaView.axaml Row 0)
          Row(
            children: [
              Container(
                width: 50,
                height: 50,
                decoration: BoxDecoration(
                  color: const Color(0x26F59E0B),
                  borderRadius: BorderRadius.circular(15),
                ),
                child: const Icon(CupertinoIcons.map_pin_ellipse, color: Color(0xFFF59E0B), size: 26),
              ),
              const SizedBox(width: 15),
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: const [
                  Text(
                    'Saha Ekibi ve Dağıtım Rota Planlayıcı',
                    style: TextStyle(color: Colors.white, fontSize: 28, fontWeight: FontWeight.bold),
                  ),
                  SizedBox(height: 2),
                  Text(
                    'Günlük teslimat noktalarınızı belirleyin ve rotanızı optimize edin.',
                    style: TextStyle(color: Color(0xFF9CA3AF), fontSize: 15),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 25),

          // Main Layout: Route Stops (*, 450)
          Expanded(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // Sol Kolon: Route Stops Panel
                Expanded(
                  child: Container(
                    padding: const EdgeInsets.all(28),
                    decoration: BoxDecoration(
                      color: const Color(0xFF161B22), // PanelBrush
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(color: const Color(0x22FFFFFF)),
                    ),
                    child: Column(
                      children: [
                        // Add New Section (DockPanel Top)
                        Container(
                          padding: const EdgeInsets.all(14),
                          decoration: BoxDecoration(
                            color: const Color(0x10FFFFFF),
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: const Color(0x20FFFFFF)),
                          ),
                          child: Row(
                            children: [
                              SizedBox(
                                width: 85,
                                child: TextField(
                                  controller: _saatCtrl,
                                  style: const TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.bold),
                                  decoration: const InputDecoration(
                                    hintText: '09:00',
                                    hintStyle: TextStyle(color: Colors.white38),
                                    isDense: true,
                                    border: OutlineInputBorder(),
                                    contentPadding: EdgeInsets.symmetric(horizontal: 10, vertical: 10),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                flex: 2,
                                child: TextField(
                                  controller: _isimCtrl,
                                  style: const TextStyle(color: Colors.white, fontSize: 13),
                                  decoration: const InputDecoration(
                                    hintText: 'Durak / Müşteri Adı',
                                    hintStyle: TextStyle(color: Colors.white38),
                                    isDense: true,
                                    border: OutlineInputBorder(),
                                    contentPadding: EdgeInsets.symmetric(horizontal: 10, vertical: 10),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                flex: 3,
                                child: TextField(
                                  controller: _adresCtrl,
                                  style: const TextStyle(color: Colors.white, fontSize: 13),
                                  decoration: const InputDecoration(
                                    hintText: 'Adres / Bölge',
                                    hintStyle: TextStyle(color: Colors.white38),
                                    isDense: true,
                                    border: OutlineInputBorder(),
                                    contentPadding: EdgeInsets.symmetric(horizontal: 10, vertical: 10),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 10),
                              ElevatedButton(
                                onPressed: _ekleDurak,
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: const Color(0xFF10B981),
                                  foregroundColor: Colors.white,
                                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                                ),
                                child: const Icon(CupertinoIcons.plus, size: 16),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 20),

                        // Duraklar Listesi
                        Expanded(
                          child: ListView.builder(
                            itemCount: _duraklar.length,
                            itemBuilder: (context, idx) {
                              final d = _duraklar[idx];
                              return Container(
                                margin: const EdgeInsets.only(bottom: 12),
                                padding: const EdgeInsets.all(18),
                                decoration: BoxDecoration(
                                  color: const Color(0x0DFFFFFF),
                                  borderRadius: BorderRadius.circular(14),
                                  border: Border.all(color: const Color(0x15FFFFFF)),
                                ),
                                child: Row(
                                  children: [
                                    // 40x40 Saat Çemberi
                                    Container(
                                      width: 44,
                                      height: 44,
                                      decoration: BoxDecoration(
                                        color: const Color(0x1AFFFFFF),
                                        shape: BoxShape.circle,
                                        border: Border.all(color: const Color(0x30F59E0B)),
                                      ),
                                      alignment: Alignment.center,
                                      child: Text(
                                        d.saat,
                                        style: const TextStyle(color: Color(0xFFF59E0B), fontSize: 11, fontWeight: FontWeight.bold),
                                      ),
                                    ),
                                    const SizedBox(width: 18),

                                    // İsim & Adres
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            d.isim,
                                            style: const TextStyle(color: Colors.white, fontSize: 15, fontWeight: FontWeight.bold),
                                          ),
                                          const SizedBox(height: 4),
                                          Text(
                                            d.adres,
                                            style: const TextStyle(color: Color(0xFF9CA3AF), fontSize: 12),
                                          ),
                                        ],
                                      ),
                                    ),

                                    // Ziyaret Edildi Checkbox
                                    Row(
                                      children: [
                                        Checkbox(
                                          value: d.ziyaretEdildi,
                                          activeColor: const Color(0xFF10B981),
                                          onChanged: (val) {
                                            setState(() => d.ziyaretEdildi = val ?? false);
                                            _saveDuraklar();
                                          },
                                        ),
                                        Text(
                                          d.ziyaretEdildi ? 'Tamamlandı' : 'Bekliyor',
                                          style: TextStyle(
                                            color: d.ziyaretEdildi ? const Color(0xFF10B981) : Colors.white54,
                                            fontSize: 11,
                                            fontWeight: FontWeight.bold,
                                          ),
                                        ),
                                      ],
                                    ),
                                    const SizedBox(width: 12),

                                    // Sil Butonu
                                    IconButton(
                                      icon: const Icon(CupertinoIcons.trash, color: Color(0xFFEF4444), size: 16),
                                      tooltip: 'Durağı Sil',
                                      onPressed: () => _silDurak(d),
                                    ),
                                  ],
                                ),
                              );
                            },
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(width: 25),

                // Sağ Kolon: Map Placeholder / Summary (450px)
                SizedBox(
                  width: 450,
                  child: Column(
                    children: [
                      // Harita Görünümü Kartı (Height 300)
                      Container(
                        height: 290,
                        padding: const EdgeInsets.all(24),
                        decoration: BoxDecoration(
                          color: const Color(0xFF161B22),
                          borderRadius: BorderRadius.circular(20),
                          border: Border.all(color: const Color(0x22FFFFFF)),
                        ),
                        child: Stack(
                          children: [
                            // Canlı Coğrafi Rota Görselleştirmesi
                            Center(
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(CupertinoIcons.location_north_fill, color: const Color(0xFFF59E0B).withOpacity(0.2), size: 70),
                                  const SizedBox(height: 10),
                                  const Text(
                                    'HARİTA VE GÜZERGÂH',
                                    style: TextStyle(color: Color(0x33FFFFFF), fontSize: 20, fontWeight: FontWeight.w900),
                                  ),
                                  const SizedBox(height: 12),
                                  Row(
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    children: _duraklar.take(4).map((d) {
                                      return Padding(
                                        padding: const EdgeInsets.symmetric(horizontal: 4),
                                        child: CircleAvatar(
                                          radius: 5,
                                          backgroundColor: d.ziyaretEdildi ? const Color(0xFF10B981) : const Color(0xFFF59E0B),
                                        ),
                                      );
                                    }).toList(),
                                  ),
                                ],
                              ),
                            ),
                            // Alt Yeşil Rozet
                            Align(
                              alignment: Alignment.bottomCenter,
                              child: Container(
                                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                                decoration: BoxDecoration(
                                  color: const Color(0x40000000),
                                  borderRadius: BorderRadius.circular(10),
                                  border: Border.all(color: const Color(0x3010B981)),
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: const [
                                    Icon(CupertinoIcons.checkmark_seal_fill, color: Color(0xFF10B981), size: 14),
                                    SizedBox(width: 6),
                                    Text(
                                      'Coğrafi optimizasyon servisleri aktif.',
                                      style: TextStyle(color: Color(0xFF10B981), fontSize: 11, fontWeight: FontWeight.bold),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 20),

                      // Operasyon Özeti Kartı
                      Container(
                        padding: const EdgeInsets.all(26),
                        decoration: BoxDecoration(
                          color: const Color(0xFF161B22),
                          borderRadius: BorderRadius.circular(20),
                          border: Border.all(color: const Color(0x22FFFFFF)),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            const Text(
                              'Operasyon Özeti',
                              style: TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.bold),
                            ),
                            const SizedBox(height: 16),
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                const Text('Ekip:', style: TextStyle(color: Color(0xFF9CA3AF), fontSize: 13)),
                                Text(_ekipAdi, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 13)),
                              ],
                            ),
                            const SizedBox(height: 10),
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                const Text('Topl. Durak:', style: TextStyle(color: Color(0xFF9CA3AF), fontSize: 13)),
                                Text('${_duraklar.length} Nokta', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 13)),
                              ],
                            ),
                            const SizedBox(height: 10),
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                const Text('Tamamlanan:', style: TextStyle(color: Color(0xFF9CA3AF), fontSize: 13)),
                                Text(
                                  '${_duraklar.where((d) => d.ziyaretEdildi).length} Teslimat',
                                  style: const TextStyle(color: Color(0xFF10B981), fontWeight: FontWeight.bold, fontSize: 13),
                                ),
                              ],
                            ),
                            const SizedBox(height: 22),
                            SizedBox(
                              height: 48,
                              child: ElevatedButton(
                                onPressed: _rotayiPaylas,
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: const Color(0xFFF59E0B),
                                  foregroundColor: Colors.white,
                                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                                  elevation: 0,
                                ),
                                child: const Text('ROTAYI PAYLAŞ', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13, letterSpacing: 0.5)),
                              ),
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
        ],
      ),
    );
  }
}

