import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../core/models/app_models.dart';
import '../../core/services/supabase_service.dart';

class MusteriTakipScreen extends StatefulWidget {
  const MusteriTakipScreen({super.key});

  @override
  State<MusteriTakipScreen> createState() => _MusteriTakipScreenState();
}

class _MusteriTakipKlasor {
  final String id;
  final String cariId;
  final String cariUnvan;
  final String yetkili;
  final String telefon;
  final String etiket;
  final DateTime sonGorusme;
  final String sonNot;
  final int gorusmeSayisi;
  final int evrakSayisi;

  const _MusteriTakipKlasor({
    required this.id,
    required this.cariId,
    required this.cariUnvan,
    required this.yetkili,
    required this.telefon,
    required this.etiket,
    required this.sonGorusme,
    required this.sonNot,
    this.gorusmeSayisi = 1,
    this.evrakSayisi = 0,
  });
}

class _MusteriTakipScreenState extends State<MusteriTakipScreen> {
  final dateFormat = DateFormat('dd.MM.yyyy HH:mm');
  final _searchController = TextEditingController();
  String _selectedEtiket = 'Tüm Etiketler';
  bool _isLoading = true;

  List<CariKart> _cariler = [];
  List<_MusteriTakipKlasor> _klasorler = [];

  final List<String> _etiketListesi = [
    'Tüm Etiketler',
    'VIP Müşteri',
    'Sıcak Takip',
    'Teklif Aşamasında',
    'Potansiyel',
    'Düzenli Müşteri',
    'Tahsilat Bekleyen',
  ];

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _loadData() async {
    setState(() => _isLoading = true);
    try {
      final list = await SupabaseService().fetchCariler();
      if (mounted) {
        setState(() {
          _cariler = list;
          // Carilerden örnek başlangıç takip klasörleri türet
          _klasorler = list.take(8).map((c) {
            final now = DateTime.now();
            return _MusteriTakipKlasor(
              id: 'klasor_${c.id}',
              cariId: c.id,
              cariUnvan: c.unvan,
              yetkili: c.yetkili.isNotEmpty ? c.yetkili : 'Firma Yetkilisi',
              telefon: c.telefon.isNotEmpty ? c.telefon : (c.cepTelefon.isNotEmpty ? c.cepTelefon : '—'),
              etiket: c.bakiye > 10000 ? 'VIP Müşteri' : (c.bakiye > 0 ? 'Düzenli Müşteri' : 'Potansiyel'),
              sonGorusme: now.subtract(Duration(days: (c.kod.hashCode % 10).abs())),
              sonNot: 'Cari hesap sipariş ve bakiye mutabakatı görüşüldü.',
              gorusmeSayisi: 1 + (c.kod.hashCode % 5).abs(),
              evrakSayisi: (c.kod.hashCode % 4).abs(),
            );
          }).toList();
          _isLoading = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  List<_MusteriTakipKlasor> get _filteredKlasorler {
    final query = _searchController.text.trim().toLowerCase();
    return _klasorler.where((k) {
      if (_selectedEtiket != 'Tüm Etiketler' && k.etiket != _selectedEtiket) return false;
      if (query.isNotEmpty) {
        final match = k.cariUnvan.toLowerCase().contains(query) ||
            k.yetkili.toLowerCase().contains(query) ||
            k.telefon.contains(query);
        if (!match) return false;
      }
      return true;
    }).toList();
  }

  void _openYeniMusteriAktarDialog() {
    CariKart? selCari;
    String selEtiket = 'Potansiyel';
    final notCtrl = TextEditingController();

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setDlgState) {
          return AlertDialog(
            backgroundColor: const Color(0xFF161B22),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
              side: const BorderSide(color: Color(0xFF30363D)),
            ),
            title: Row(
              children: const [
                Icon(CupertinoIcons.person_badge_plus_fill, color: Color(0xFF60A5FA), size: 20),
                SizedBox(width: 8),
                Text('Yeni Müşteri Takip Klasörü Aç', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 16)),
              ],
            ),
            content: SizedBox(
              width: 440,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  DropdownButtonFormField<CariKart>(
                    value: selCari,
                    dropdownColor: const Color(0xFF161B22),
                    style: const TextStyle(color: Colors.white, fontSize: 12),
                    decoration: const InputDecoration(
                      labelText: 'Cari Hesap Seçin *',
                      labelStyle: TextStyle(color: Colors.white70),
                      enabledBorder: OutlineInputBorder(borderSide: BorderSide(color: Colors.white24)),
                      focusedBorder: OutlineInputBorder(borderSide: BorderSide(color: Color(0xFF007AFF))),
                    ),
                    items: _cariler.map((c) => DropdownMenuItem(value: c, child: Text(c.unvan))).toList(),
                    onChanged: (val) => setDlgState(() => selCari = val),
                  ),
                  const SizedBox(height: 12),
                  DropdownButtonFormField<String>(
                    value: selEtiket,
                    dropdownColor: const Color(0xFF161B22),
                    style: const TextStyle(color: Colors.white, fontSize: 12),
                    decoration: const InputDecoration(
                      labelText: 'Takip Etiketi / Durumu',
                      labelStyle: TextStyle(color: Colors.white70),
                      enabledBorder: OutlineInputBorder(borderSide: BorderSide(color: Colors.white24)),
                      focusedBorder: OutlineInputBorder(borderSide: BorderSide(color: Color(0xFF007AFF))),
                    ),
                    items: _etiketListesi.where((e) => e != 'Tüm Etiketler').map((e) => DropdownMenuItem(value: e, child: Text(e))).toList(),
                    onChanged: (val) => setDlgState(() => selEtiket = val ?? 'Potansiyel'),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: notCtrl,
                    maxLines: 3,
                    style: const TextStyle(color: Colors.white, fontSize: 12),
                    decoration: const InputDecoration(
                      labelText: 'İlk Görüşme Notu / Talep',
                      labelStyle: TextStyle(color: Colors.white70),
                      enabledBorder: OutlineInputBorder(borderSide: BorderSide(color: Colors.white24)),
                      focusedBorder: OutlineInputBorder(borderSide: BorderSide(color: Color(0xFF007AFF))),
                    ),
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(onPressed: () => Navigator.of(ctx).pop(), child: const Text('VAZGEÇ')),
              ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF10B981),
                  foregroundColor: Colors.white,
                ),
                onPressed: () {
                  if (selCari == null) return;
                  Navigator.of(ctx).pop();
                  setState(() {
                    _klasorler.insert(
                      0,
                      _MusteriTakipKlasor(
                        id: 'klasor_${DateTime.now().millisecondsSinceEpoch}',
                        cariId: selCari!.id,
                        cariUnvan: selCari!.unvan,
                        yetkili: selCari!.yetkili.isNotEmpty ? selCari!.yetkili : 'Yetkili',
                        telefon: selCari!.telefon.isNotEmpty ? selCari!.telefon : selCari!.cepTelefon,
                        etiket: selEtiket,
                        sonGorusme: DateTime.now(),
                        sonNot: notCtrl.text.trim().isNotEmpty ? notCtrl.text.trim() : 'Yeni müşteri kaydı oluşturuldu.',
                      ),
                    );
                  });
                },
                child: const Text('AKTİF ET'),
              ),
            ],
          );
        },
      ),
    );
  }

  void _openKlasorDetayDialog(_MusteriTakipKlasor k) {
    showDialog(
      context: context,
      builder: (ctx) => DefaultTabController(
        length: 4,
        child: AlertDialog(
          backgroundColor: const Color(0xFF161B22),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
            side: const BorderSide(color: Color(0xFF30363D)),
          ),
          title: Row(
            children: [
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  gradient: const LinearGradient(colors: [Color(0xFF0061FF), Color(0xFF60A5FA)]),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: const Icon(CupertinoIcons.folder_fill, color: Colors.white, size: 20),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(k.cariUnvan, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 16)),
                    Text('Yetkili: ${k.yetkili}  |  Tel: ${k.telefon}', style: const TextStyle(color: Color(0xFF60A5FA), fontSize: 11)),
                  ],
                ),
              ),
              IconButton(icon: const Icon(CupertinoIcons.xmark, size: 16, color: Colors.white54), onPressed: () => Navigator.of(ctx).pop()),
            ],
          ),
          content: SizedBox(
            width: 720,
            height: 480,
            child: Column(
              children: [
                const TabBar(
                  indicatorColor: Color(0xFF007AFF),
                  labelColor: Color(0xFF60A5FA),
                  unselectedLabelColor: Colors.white60,
                  tabs: [
                    Tab(icon: Icon(CupertinoIcons.chat_bubble_2_fill, size: 15), text: 'Görüşmeler'),
                    Tab(icon: Icon(CupertinoIcons.doc_text_fill, size: 15), text: 'Fiyat & Teklifler'),
                    Tab(icon: Icon(CupertinoIcons.paperclip, size: 15), text: 'Evraklar & Dosyalar'),
                    Tab(icon: Icon(CupertinoIcons.pencil_ellipsis_rectangle, size: 15), text: 'Özel Notlar'),
                  ],
                ),
                const SizedBox(height: 12),
                Expanded(
                  child: TabBarView(
                    children: [
                      // 1. Görüşmeler
                      ListView(
                        children: [
                          _buildDetailRow('Son Görüşme', dateFormat.format(k.sonGorusme), k.sonNot),
                          _buildDetailRow('Önceki Arama', '05.11.2026 14:20', 'Yeni sezon kumaş ve fiyat kataloğu talep edildi.'),
                        ],
                      ),
                      // 2. Teklifler
                      Center(child: Text('${k.cariUnvan} firmasına ait 2 aktif fiyat teklifi bulunuyor.', style: const TextStyle(color: Colors.white70, fontSize: 12))),
                      // 3. Evraklar
                      Center(child: Text('${k.evrakSayisi} adet taranmış sözleşme ve vergi levhası yüklü.', style: const TextStyle(color: Colors.white70, fontSize: 12))),
                      // 4. Özel Notlar
                      Center(child: Text('Müşteri Çarşamba günleri sevkiyat tercih ediyor. Kredi limiti 250.000 ₺.', style: const TextStyle(color: Colors.white70, fontSize: 12))),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildDetailRow(String baslik, String tarih, String icerik) {
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xFF0D1117),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: Colors.white10),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(baslik, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 12)),
              Text(tarih, style: const TextStyle(color: Color(0xFF60A5FA), fontSize: 10.5)),
            ],
          ),
          const SizedBox(height: 4),
          Text(icerik, style: const TextStyle(color: Colors.white70, fontSize: 11)),
        ],
      ),
    );
  }

  void _deleteKlasor(_MusteriTakipKlasor k) {
    setState(() => _klasorler.removeWhere((item) => item.id == k.id));
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      color: const Color(0xFF0D1117),
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // 1. ÜST BAŞLIK (Masaüstü MusteriTakipView.axaml ile Birebir)
          Row(
            children: [
              Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    colors: [Color(0xFF0061FF), Color(0xFF60A5FA)],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Icon(CupertinoIcons.folder_badge_person_crop, color: Colors.white, size: 24),
              ),
              const SizedBox(width: 14),
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: const [
                  Text(
                    'Müşteri Takip & Klasörleme',
                    style: TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.bold),
                  ),
                  SizedBox(height: 2),
                  Text(
                    'Müşterilerinize ait klasörleri listeleyin; görüşme, fiyat ve evrakları takip edin.',
                    style: TextStyle(color: Color(0xFF9CA3AF), fontSize: 12),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 18),

          // 2. TOOLBAR (Arama + Etiket Combobox + Yeni Müşteri Aktar Butonu)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: BoxDecoration(
              color: const Color(0xFF161B22),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: const Color(0xFF30363D)),
            ),
            child: Row(
              children: [
                // Arama Kutusu
                Container(
                  width: 320,
                  height: 38,
                  decoration: BoxDecoration(
                    color: const Color(0xFF0D1117),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: const Color(0xFF30363D)),
                  ),
                  child: TextField(
                    controller: _searchController,
                    onChanged: (_) => setState(() {}),
                    style: const TextStyle(color: Colors.white, fontSize: 12),
                    decoration: const InputDecoration(
                      hintText: 'Müşteri adı, yetkili veya telefon ara...',
                      hintStyle: TextStyle(color: Colors.white38, fontSize: 12),
                      prefixIcon: Icon(CupertinoIcons.search, size: 15, color: Colors.white54),
                      border: InputBorder.none,
                      enabledBorder: InputBorder.none,
                      focusedBorder: InputBorder.none,
                      filled: false,
                      isDense: true,
                    ),
                  ),
                ),
                const SizedBox(width: 12),

                // Etiket Dropdown
                Container(
                  height: 38,
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  decoration: BoxDecoration(
                    color: const Color(0xFF0D1117),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: const Color(0xFF30363D)),
                  ),
                  child: DropdownButtonHideUnderline(
                    child: DropdownButton<String>(
                      value: _selectedEtiket,
                      dropdownColor: const Color(0xFF161B22),
                      style: const TextStyle(color: Colors.white, fontSize: 12),
                      icon: const Icon(CupertinoIcons.chevron_down, size: 12, color: Colors.white54),
                      items: _etiketListesi.map((e) => DropdownMenuItem(value: e, child: Text(e))).toList(),
                      onChanged: (val) {
                        if (val != null) setState(() => _selectedEtiket = val);
                      },
                    ),
                  ),
                ),

                const Spacer(),

                // YENİ MÜŞTERİ AKTAR Butonu
                ElevatedButton.icon(
                  onPressed: _openYeniMusteriAktarDialog,
                  icon: const Icon(CupertinoIcons.plus, size: 14),
                  label: const Text(
                    'YENİ MÜŞTERİ AKTAR',
                    style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, letterSpacing: 0.5),
                  ),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF007AFF),
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 18),

          // 3. MASAÜSTÜ KLASÖR KARTLARI IZGARASI (GRID)
          Expanded(
            child: _isLoading
                ? const Center(child: CircularProgressIndicator(color: Color(0xFF007AFF)))
                : _filteredKlasorler.isEmpty
                    ? Center(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Container(
                              width: 70,
                              height: 70,
                              decoration: BoxDecoration(
                                color: Colors.white.withValues(alpha: 0.05),
                                shape: BoxShape.circle,
                              ),
                              child: const Icon(CupertinoIcons.folder, color: Color(0xFF64748B), size: 36),
                            ),
                            const SizedBox(height: 14),
                            const Text('Henüz müşteri klasörü eklenmemiş.', style: TextStyle(color: Color(0xFF9CA3AF), fontSize: 15, fontWeight: FontWeight.bold)),
                            const SizedBox(height: 4),
                            const Text('Cari hesaplarınızdan müşteri seçerek yeni takip klasörü oluşturabilirsiniz.', style: TextStyle(color: Color(0xFF6B7280), fontSize: 12)),
                            const SizedBox(height: 16),
                            ElevatedButton.icon(
                              onPressed: _openYeniMusteriAktarDialog,
                              icon: const Icon(CupertinoIcons.person_badge_plus_fill, size: 14),
                              label: const Text('Cari Hesaplardan Müşteri Seç'),
                              style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF007AFF), foregroundColor: Colors.white),
                            ),
                          ],
                        ),
                      )
                    : GridView.builder(
                        gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                          crossAxisCount: 4,
                          crossAxisSpacing: 14,
                          mainAxisSpacing: 14,
                          childAspectRatio: 1.6,
                        ),
                        itemCount: _filteredKlasorler.length,
                        itemBuilder: (context, idx) {
                          final k = _filteredKlasorler[idx];
                          return InkWell(
                            onTap: () => _openKlasorDetayDialog(k),
                            borderRadius: BorderRadius.circular(14),
                            child: Container(
                              padding: const EdgeInsets.all(14),
                              decoration: BoxDecoration(
                                color: const Color(0xFF161B22),
                                borderRadius: BorderRadius.circular(14),
                                border: Border.all(color: const Color(0xFF30363D)),
                                boxShadow: [
                                  BoxShadow(
                                    color: Colors.black.withValues(alpha: 0.3),
                                    blurRadius: 10,
                                    offset: const Offset(0, 4),
                                  ),
                                ],
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  // Üst Bar: Klasör ikonu + İsim + Sil Butonu
                                  Row(
                                    children: [
                                      Container(
                                        width: 36,
                                        height: 36,
                                        decoration: BoxDecoration(
                                          gradient: const LinearGradient(
                                            colors: [Color(0xFF0061FF), Color(0xFF60A5FA)],
                                            begin: Alignment.topLeft,
                                            end: Alignment.bottomRight,
                                          ),
                                          borderRadius: BorderRadius.circular(10),
                                        ),
                                        child: const Icon(CupertinoIcons.folder_fill, color: Colors.white, size: 18),
                                      ),
                                      const SizedBox(width: 10),
                                      Expanded(
                                        child: Text(
                                          k.cariUnvan,
                                          style: const TextStyle(color: Colors.white, fontSize: 13.5, fontWeight: FontWeight.bold),
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                      ),
                                      IconButton(
                                        padding: EdgeInsets.zero,
                                        constraints: const BoxConstraints(minWidth: 26, minHeight: 26),
                                        icon: const Icon(CupertinoIcons.trash, size: 14, color: Colors.white30),
                                        tooltip: 'Klasörü Sil',
                                        onPressed: () => _deleteKlasor(k),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 10),

                                  // Gövde: Etiket Rozeti
                                  Row(
                                    children: [
                                      Container(
                                        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                                        decoration: BoxDecoration(
                                          color: const Color(0x1A60A5FA),
                                          borderRadius: BorderRadius.circular(6),
                                          border: Border.all(color: const Color(0x3560A5FA)),
                                        ),
                                        child: Text(
                                          k.etiket,
                                          style: const TextStyle(color: Color(0xFF60A5FA), fontSize: 10, fontWeight: FontWeight.bold),
                                        ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 6),

                                  // Yetkili & Telefon
                                  Text(
                                    '${k.yetkili}  •  ${k.telefon}',
                                    style: const TextStyle(color: Colors.white60, fontSize: 11),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),

                                  const Spacer(),
                                  const Divider(color: Colors.white10, height: 10),

                                  // Alt Footer: Son Görüşme
                                  Row(
                                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                    children: [
                                      Text(
                                        'Son: ${DateFormat('dd.MM.yyyy').format(k.sonGorusme)}',
                                        style: const TextStyle(color: Colors.white38, fontSize: 10),
                                      ),
                                      Text(
                                        '${k.gorusmeSayisi} Görüşme',
                                        style: const TextStyle(color: Color(0xFF60A5FA), fontSize: 10, fontWeight: FontWeight.bold),
                                      ),
                                    ],
                                  ),
                                ],
                              ),
                            ),
                          );
                        },
                      ),
          ),
        ],
      ),
    );
  }
}
