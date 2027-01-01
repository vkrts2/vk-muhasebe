import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../core/models/app_models.dart';
import '../../core/services/supabase_service.dart';
import '../../core/theme/apple_theme.dart';
import '../faturalar/fatura_detay_dialog.dart';
import 'cari_ekstre_dialog.dart';
import 'cari_transaction_dialog.dart';

/// Masaüstü CariDetayWindow.axaml ile 1-e-1 Uyumlu 360 Derece Cari Detay Ekranı
class CariDetayDialog {
  static void show(
    BuildContext context, {
    required CariKart cari,
    VoidCallback? onRefreshNeeded,
  }) {
    showDialog(
      context: context,
      barrierDismissible: true,
      builder: (ctx) => _CariDetayDialogContent(
        cari: cari,
        onRefreshNeeded: onRefreshNeeded,
      ),
    );
  }
}

class _CariDetayDialogContent extends StatefulWidget {
  final CariKart cari;
  final VoidCallback? onRefreshNeeded;

  const _CariDetayDialogContent({
    required this.cari,
    this.onRefreshNeeded,
  });

  @override
  State<_CariDetayDialogContent> createState() => _CariDetayDialogContentState();
}

class _CariDetayDialogContentState extends State<_CariDetayDialogContent> with SingleTickerProviderStateMixin {
  final _currencyFormat = NumberFormat.currency(locale: 'tr_TR', symbol: '₺', decimalDigits: 2);
  final _dateFormat = DateFormat('dd.MM.yyyy');

  late TabController _tabController;
  bool _isLoading = true;

  List<CariHareket> _hareketler = [];
  List<Fatura> _faturalar = [];
  List<Siparis> _siparisler = [];
  List<Teklif> _teklifler = [];
  List<CekSenet> _cekler = [];

  double _toplamSatis = 0.0;
  double _toplamAlis = 0.0;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 5, vsync: this);
    _loadCariAllData();
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  Future<void> _loadCariAllData() async {
    setState(() => _isLoading = true);
    final service = SupabaseService();
    try {
      final hareketler = await service.fetchCariHareketler(widget.cari.uuid);
      final allFaturalar = await service.fetchFaturalar();
      final allSiparisler = await service.fetchSiparisler();
      final allTeklifler = await service.fetchTeklifler();
      final allCekler = await service.fetchCekler();

      final cariFaturalar = allFaturalar.where((f) => f.cariId == widget.cari.id || f.cariId == widget.cari.uuid).toList();
      final cariSiparisler = allSiparisler.where((s) => s.cariId == widget.cari.id || s.cariUuid == widget.cari.uuid).toList();
      final cariTeklifler = allTeklifler.where((t) => t.cariId == widget.cari.id || t.cariUuid == widget.cari.uuid).toList();
      final cariCekler = allCekler.where((c) => c.cariId == widget.cari.id || c.cariUnvan == widget.cari.unvan).toList();

      double satis = 0;
      double alis = 0;
      for (final f in cariFaturalar) {
        if (f.tur.toLowerCase().contains('sat')) {
          satis += f.genelToplam;
        } else {
          alis += f.genelToplam;
        }
      }

      if (mounted) {
        setState(() {
          _hareketler = hareketler;
          _faturalar = cariFaturalar;
          _siparisler = cariSiparisler;
          _teklifler = cariTeklifler;
          _cekler = cariCekler;
          _toplamSatis = satis;
          _toplamAlis = alis;
          _isLoading = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.cari;
    final bakiye = c.bakiye;
    final bakiyeColor = bakiye > 0
        ? const Color(0xFF10B981)
        : (bakiye < 0 ? const Color(0xFFEF4444) : Colors.grey);

    final riskDoluluk = c.riskLimiti > 0 ? (bakiye.abs() / c.riskLimiti).clamp(0.0, 1.0) : 0.0;

    return Dialog(
      backgroundColor: const Color(0xFF161B22),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: const BorderSide(color: Color(0xFF30363D)),
      ),
      insetPadding: const EdgeInsets.symmetric(horizontal: 40, vertical: 24),
      child: SizedBox(
        width: 1100,
        height: 750,
        child: Column(
          children: [
            // 1. ÜST HEADER & CARİ ÖZET KARTI
            Container(
              padding: const EdgeInsets.all(22),
              decoration: const BoxDecoration(
                color: Color(0xFF11151C),
                border: Border(bottom: BorderSide(color: Color(0xFF30363D))),
                borderRadius: BorderRadius.only(topLeft: Radius.circular(20), topRight: Radius.circular(20)),
              ),
              child: Column(
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Container(
                        width: 52,
                        height: 52,
                        decoration: BoxDecoration(
                          color: const Color(0x263B82F6),
                          borderRadius: BorderRadius.circular(14),
                        ),
                        child: const Icon(CupertinoIcons.person_crop_circle_fill, color: Color(0xFF3B82F6), size: 32),
                      ),
                      const SizedBox(width: 16),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Text(
                                  c.unvan,
                                  style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 18, color: Colors.white),
                                ),
                                const SizedBox(width: 10),
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                  decoration: BoxDecoration(
                                    color: c.grup == 'Müşteri' ? const Color(0x2610B981) : const Color(0x26F59E0B),
                                    borderRadius: BorderRadius.circular(6),
                                  ),
                                  child: Text(
                                    c.grup,
                                    style: TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.bold,
                                      color: c.grup == 'Müşteri' ? const Color(0xFF10B981) : const Color(0xFFF59E0B),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 4),
                            Text(
                              'Cari Kodu: ${c.kod}  •  Yetkili: ${c.yetkili.isNotEmpty ? c.yetkili : "-"}  •  Tel: ${c.telefon.isNotEmpty ? c.telefon : c.cepTelefon}  •  İl/İlçe: ${c.sehir}/${c.ilce}',
                              style: const TextStyle(fontSize: 12, color: Color(0xFF94A3B8)),
                            ),
                          ],
                        ),
                      ),

                      // Hızlı Aksiyon Butonları
                      Wrap(
                        spacing: 8,
                        children: [
                          ElevatedButton.icon(
                            style: ElevatedButton.styleFrom(
                              backgroundColor: const Color(0xFF10B981),
                              foregroundColor: Colors.white,
                              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                            ),
                            icon: const Icon(CupertinoIcons.arrow_down_left_circle_fill, size: 15),
                            label: const Text('Tahsilat', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12)),
                            onPressed: () {
                              CariTransactionDialog.show(
                                context,
                                cari: c,
                                islemTuru: 'Tahsilat',
                                onSaved: () {
                                  _loadCariAllData();
                                  widget.onRefreshNeeded?.call();
                                },
                              );
                            },
                          ),
                          ElevatedButton.icon(
                            style: ElevatedButton.styleFrom(
                              backgroundColor: const Color(0xFFEF4444),
                              foregroundColor: Colors.white,
                              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                            ),
                            icon: const Icon(CupertinoIcons.arrow_up_right_circle_fill, size: 15),
                            label: const Text('Ödeme', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12)),
                            onPressed: () {
                              CariTransactionDialog.show(
                                context,
                                cari: c,
                                islemTuru: 'Ödeme',
                                onSaved: () {
                                  _loadCariAllData();
                                  widget.onRefreshNeeded?.call();
                                },
                              );
                            },
                          ),
                          OutlinedButton.icon(
                            style: OutlinedButton.styleFrom(
                              foregroundColor: Colors.white,
                              side: const BorderSide(color: Color(0xFF3B82F6)),
                              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                            ),
                            icon: const Icon(CupertinoIcons.doc_text_search, size: 15, color: Color(0xFF3B82F6)),
                            label: const Text('Detaylı Ekstre', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12)),
                            onPressed: () {
                              CariEkstreDialog.show(
                                context,
                                cari: c,
                                hareketler: _hareketler,
                              );
                            },
                          ),
                          IconButton(
                            icon: const Icon(CupertinoIcons.xmark_circle_fill, color: Colors.white60, size: 24),
                            onPressed: () => Navigator.of(context).pop(),
                          ),
                        ],
                      ),
                    ],
                  ),
                  const SizedBox(height: 18),

                  // 4'LÜ KPI KARTLARI
                  Row(
                    children: [
                      _buildKpiCard('Açık Bakiye', _currencyFormat.format(bakiye.abs()), bakiyeColor, bakiye > 0 ? 'Alacağımız Var' : (bakiye < 0 ? 'Borcumuz Var' : 'Bakiye Kapalı')),
                      const SizedBox(width: 14),
                      _buildKpiCard('Toplam Satış Cirosu', _currencyFormat.format(_toplamSatis), const Color(0xFF10B981), '${_faturalar.where((f) => f.tur.contains("Sat")).length} Fatura'),
                      const SizedBox(width: 14),
                      _buildKpiCard('Toplam Alış Hacmi', _currencyFormat.format(_toplamAlis), const Color(0xFFF59E0B), '${_faturalar.where((f) => f.tur.contains("Al")).length} Fatura'),
                      const SizedBox(width: 14),
                      _buildRiskCard(c.riskLimiti, riskDoluluk),
                    ],
                  ),
                ],
              ),
            ),

            // 2. SEKME BAŞLIKLARI
            Container(
              decoration: const BoxDecoration(
                color: Color(0xFF0D1117),
                border: Border(bottom: BorderSide(color: Color(0xFF30363D))),
              ),
              child: TabBar(
                controller: _tabController,
                indicatorColor: const Color(0xFF3B82F6),
                labelColor: const Color(0xFF3B82F6),
                unselectedLabelColor: Colors.white60,
                tabs: [
                  Tab(text: 'Hesap Hareketleri (${_hareketler.length})'),
                  Tab(text: 'Faturalar (${_faturalar.length})'),
                  Tab(text: 'Siparişler (${_siparisler.length})'),
                  Tab(text: 'Teklifler (${_teklifler.length})'),
                  Tab(text: 'Çek / Senet (${_cekler.length})'),
                ],
              ),
            ),

            // 3. SEKME İÇERİKLERİ
            Expanded(
              child: _isLoading
                  ? const Center(child: CupertinoActivityIndicator(radius: 14, color: Color(0xFF3B82F6)))
                  : TabBarView(
                      controller: _tabController,
                      children: [
                        // Tab 1: Hareketler
                        _buildHareketlerTab(),
                        // Tab 2: Faturalar
                        _buildFaturalarTab(),
                        // Tab 3: Siparişler
                        _buildSiparislerTab(),
                        // Tab 4: Teklifler
                        _buildTekliflerTab(),
                        // Tab 5: Çekler
                        _buildCeklerTab(),
                      ],
                    ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildKpiCard(String title, String value, Color color, String sub) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        decoration: BoxDecoration(
          color: const Color(0xFF161B22),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: const Color(0xFF30363D)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title, style: const TextStyle(fontSize: 11, color: Colors.white60)),
            const SizedBox(height: 4),
            Text(value, style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: color)),
            const SizedBox(height: 2),
            Text(sub, style: TextStyle(fontSize: 10.5, color: color.withValues(alpha: 0.8))),
          ],
        ),
      ),
    );
  }

  Widget _buildRiskCard(double limit, double doluluk) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        decoration: BoxDecoration(
          color: const Color(0xFF161B22),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: const Color(0xFF30363D)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Risk Limiti Kullanımı', style: TextStyle(fontSize: 11, color: Colors.white60)),
            const SizedBox(height: 4),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(limit > 0 ? _currencyFormat.format(limit) : 'Tanımsız', style: const TextStyle(fontSize: 14, fontWeight: FontWeight.bold, color: Colors.white)),
                Text('%${(doluluk * 100).toStringAsFixed(0)}', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: doluluk > 0.8 ? Colors.red : Colors.green)),
              ],
            ),
            const SizedBox(height: 6),
            ClipRRect(
              borderRadius: BorderRadius.circular(4),
              child: LinearProgressIndicator(
                value: doluluk,
                minHeight: 5,
                backgroundColor: const Color(0xFF21262D),
                valueColor: AlwaysStoppedAnimation(doluluk > 0.8 ? const Color(0xFFEF4444) : const Color(0xFF10B981)),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildHareketlerTab() {
    if (_hareketler.isEmpty) {
      return const Center(child: Text('Kayıtlı cari hareket bulunamadı.', style: TextStyle(color: Colors.white38)));
    }
    return ListView.separated(
      itemCount: _hareketler.length,
      separatorBuilder: (_, __) => const Divider(height: 1, color: Color(0xFF21262D)),
      itemBuilder: (_, idx) {
        final h = _hareketler[idx];
        final isBorc = h.borc > 0;
        return ListTile(
          dense: true,
          leading: Icon(
            isBorc ? CupertinoIcons.arrow_up_right_circle_fill : CupertinoIcons.arrow_down_left_circle_fill,
            color: isBorc ? const Color(0xFFEF4444) : const Color(0xFF10B981),
          ),
          title: Text('${h.islemTuru} - ${h.evrakNo}', style: const TextStyle(fontWeight: FontWeight.w600, color: Colors.white, fontSize: 13)),
          subtitle: Text('${_dateFormat.format(h.tarih)} • ${h.aciklama}', style: const TextStyle(color: Colors.white60, fontSize: 11)),
          trailing: Text(
            isBorc ? '+${_currencyFormat.format(h.borc)}' : '-${_currencyFormat.format(h.alacak)}',
            style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: isBorc ? const Color(0xFFEF4444) : const Color(0xFF10B981)),
          ),
        );
      },
    );
  }

  Widget _buildFaturalarTab() {
    if (_faturalar.isEmpty) {
      return const Center(child: Text('Kayıtlı fatura bulunamadı.', style: TextStyle(color: Colors.white38)));
    }
    return ListView.separated(
      itemCount: _faturalar.length,
      separatorBuilder: (_, __) => const Divider(height: 1, color: Color(0xFF21262D)),
      itemBuilder: (_, idx) {
        final f = _faturalar[idx];
        return ListTile(
          dense: true,
          leading: const Icon(CupertinoIcons.doc_text_fill, color: Color(0xFF60A5FA)),
          title: Text('${f.tur} Faturası - ${f.faturaNo}', style: const TextStyle(fontWeight: FontWeight.w600, color: Colors.white, fontSize: 13)),
          subtitle: Text('Tarih: ${_dateFormat.format(f.tarih)} • Vade: ${f.vadeTarihi != null ? _dateFormat.format(f.vadeTarihi!) : "-"}', style: const TextStyle(color: Colors.white60, fontSize: 11)),
          trailing: Text(_currencyFormat.format(f.genelToplam), style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: Colors.white)),
        );
      },
    );
  }

  Widget _buildSiparislerTab() {
    if (_siparisler.isEmpty) {
      return const Center(child: Text('Kayıtlı sipariş bulunamadı.', style: TextStyle(color: Colors.white38)));
    }
    return ListView.separated(
      itemCount: _siparisler.length,
      separatorBuilder: (_, __) => const Divider(height: 1, color: Color(0xFF21262D)),
      itemBuilder: (_, idx) {
        final s = _siparisler[idx];
        return ListTile(
          dense: true,
          leading: const Icon(CupertinoIcons.cart_fill, color: Color(0xFFF59E0B)),
          title: Text('${s.tur} Siparişi - ${s.siparisNo}', style: const TextStyle(fontWeight: FontWeight.w600, color: Colors.white, fontSize: 13)),
          subtitle: Text('Tarih: ${_dateFormat.format(s.tarih)} • Durum: ${s.durum}', style: const TextStyle(color: Colors.white60, fontSize: 11)),
          trailing: Text(_currencyFormat.format(s.genelToplam), style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: Colors.white)),
        );
      },
    );
  }

  Widget _buildTekliflerTab() {
    if (_teklifler.isEmpty) {
      return const Center(child: Text('Kayıtlı teklif bulunamadı.', style: TextStyle(color: Colors.white38)));
    }
    return ListView.separated(
      itemCount: _teklifler.length,
      separatorBuilder: (_, __) => const Divider(height: 1, color: Color(0xFF21262D)),
      itemBuilder: (_, idx) {
        final t = _teklifler[idx];
        return ListTile(
          dense: true,
          leading: const Icon(CupertinoIcons.tag_fill, color: Color(0xFFEC4899)),
          title: Text('Teklif - ${t.teklifNo}', style: const TextStyle(fontWeight: FontWeight.w600, color: Colors.white, fontSize: 13)),
          subtitle: Text('Tarih: ${_dateFormat.format(t.tarih)} • Durum: ${t.durum}', style: const TextStyle(color: Colors.white60, fontSize: 11)),
          trailing: Text(_currencyFormat.format(t.genelToplam), style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: Colors.white)),
        );
      },
    );
  }

  Widget _buildCeklerTab() {
    if (_cekler.isEmpty) {
      return const Center(child: Text('Kayıtlı çek veya senet bulunamadı.', style: TextStyle(color: Colors.white38)));
    }
    return ListView.separated(
      itemCount: _cekler.length,
      separatorBuilder: (_, __) => const Divider(height: 1, color: Color(0xFF21262D)),
      itemBuilder: (_, idx) {
        final c = _cekler[idx];
        return ListTile(
          dense: true,
          leading: const Icon(CupertinoIcons.money_dollar_circle_fill, color: Color(0xFF10B981)),
          title: Text('${c.tur} - ${c.evrakNo} (${c.banka})', style: const TextStyle(fontWeight: FontWeight.w600, color: Colors.white, fontSize: 13)),
          subtitle: Text('Vade: ${c.vade != null ? _dateFormat.format(c.vade!) : "-"} • Durum: ${c.durum}', style: const TextStyle(color: Colors.white60, fontSize: 11)),
          trailing: Text(_currencyFormat.format(c.tutar), style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: Color(0xFF10B981))),
        );
      },
    );
  }
}

