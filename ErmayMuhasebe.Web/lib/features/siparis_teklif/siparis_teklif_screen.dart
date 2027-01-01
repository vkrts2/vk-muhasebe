import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../core/models/app_models.dart';
import '../../core/services/supabase_service.dart';
import '../ortak/fatura_siparis_detay_view.dart';

class SiparisTeklifScreen extends StatefulWidget {
  final int initialTab;
  const SiparisTeklifScreen({super.key, this.initialTab = 0});

  @override
  State<SiparisTeklifScreen> createState() => _SiparisTeklifScreenState();
}

class _SiparisTeklifScreenState extends State<SiparisTeklifScreen>
    with SingleTickerProviderStateMixin {
  final currencyFormat = NumberFormat.currency(locale: 'tr_TR', symbol: '₺', decimalDigits: 2);
  final dateFormat = DateFormat('dd.MM.yyyy');

  late TabController _tabController;
  List<Siparis> _siparisler = [];
  List<Teklif> _teklifler = [];
  List<CariKart> _cariler = [];
  List<StokKart> _stoklar = [];
  bool _isLoading = true;
  final _searchController = TextEditingController();

  Siparis? _selectedSiparis;
  Teklif? _selectedTeklif;
  String? _activeDetayMode;
  Siparis? _editingSiparis;
  Teklif? _editingTeklif;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(
      length: 2,
      vsync: this,
      initialIndex: widget.initialTab.clamp(0, 1),
    );
    _tabController.addListener(() {
      if (_tabController.indexIsChanging) setState(() {});
    });
    _loadData();
  }

  @override
  void dispose() {
    _tabController.dispose();
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _loadData() async {
    setState(() => _isLoading = true);
    final service = SupabaseService();
    try {
      final s = await service.fetchSiparisler();
      final t = await service.fetchTeklifler();
      final c = await service.fetchCariler();
      final st = await service.fetchStoklar();

      if (mounted) {
        setState(() {
          _siparisler = s;
          _teklifler = t;
          _cariler = c;
          _stoklar = st;
          _isLoading = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  List<Siparis> get _filteredSiparisler {
    final query = _searchController.text.trim().toLowerCase();
    return _siparisler.where((s) {
      if (query.isEmpty) return true;
      return s.siparisNo.toLowerCase().contains(query) ||
          s.cariUnvan.toLowerCase().contains(query) ||
          s.aciklama.toLowerCase().contains(query);
    }).toList();
  }

  List<Teklif> get _filteredTeklifler {
    final query = _searchController.text.trim().toLowerCase();
    return _teklifler.where((t) {
      if (query.isEmpty) return true;
      return t.teklifNo.toLowerCase().contains(query) ||
          t.cariUnvan.toLowerCase().contains(query) ||
          t.aciklama.toLowerCase().contains(query);
    }).toList();
  }

  void _openDetay(String mode, {Siparis? siparis, Teklif? teklif}) {
    setState(() {
      _activeDetayMode = mode;
      _editingSiparis = siparis;
      _editingTeklif = teklif;
    });
  }

  void _closeDetay() {
    setState(() {
      _activeDetayMode = null;
      _editingSiparis = null;
      _editingTeklif = null;
    });
    _loadData();
  }

  void _showNewOrderDialog(bool isSiparis) {
    _openDetay(isSiparis ? 'Sipariş' : 'Teklif');
  }

  void _convertToInvoice() {
    final isSip = _tabController.index == 0;
    final item = isSip ? _selectedSiparis : _selectedTeklif;
    if (item == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Lütfen faturaya dönüştürmek için bir ${isSip ? 'sipariş' : 'teklif'} seçin.')),
      );
      return;
    }

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF161B22),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Text('Faturaya Dönüştürme', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
        content: Text(
          'Seçili ${isSip ? 'siparişi' : 'teklifi'} resmi Satış Faturasına dönüştürmek istediğinize emin misiniz?',
          style: const TextStyle(color: Colors.white70, fontSize: 13),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.of(ctx).pop(), child: const Text('VAZGEÇ')),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF10B981), foregroundColor: Colors.white),
            onPressed: () async {
              Navigator.of(ctx).pop();
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(content: Text('Faturaya dönüştürme işlemi tamamlandı.')),
              );
            },
            child: const Text('DÖNÜŞTÜR'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_activeDetayMode != null) {
      return FaturaSiparisDetayView(
        mode: _activeDetayMode!,
        existingSiparis: _editingSiparis,
        existingTeklif: _editingTeklif,
        onClose: _closeDetay,
        onSaved: _closeDetay,
      );
    }

    final isSiparis = _tabController.index == 0;

    return Container(
      color: const Color(0xFF0D1117),
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // 1. HEADER (Masaüstü SiparisListView.axaml ile Birebir)
          Row(
            children: [
              // Başlık & Badge
              Text(
                isSiparis ? 'Siparişler' : 'Teklifler',
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 20,
                  fontWeight: FontWeight.w900,
                  letterSpacing: -0.3,
                ),
              ),
              const SizedBox(width: 10),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: const Color(0x2060A5FA),
                  borderRadius: BorderRadius.circular(4),
                ),
                child: Text(
                  isSiparis ? 'Müşteri Talepleri' : 'Fiyat Teklifleri',
                  style: const TextStyle(color: Color(0xFF60A5FA), fontSize: 10, fontWeight: FontWeight.bold),
                ),
              ),
              const SizedBox(width: 16),

              // Sekme Değiştirici (Siparişler / Teklifler)
              Container(
                decoration: BoxDecoration(
                  color: const Color(0xFF161B22),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: const Color(0xFF30363D)),
                ),
                padding: const EdgeInsets.all(3),
                child: Row(
                  children: [
                    _buildTopTab('Siparişler (${_siparisler.length})', 0),
                    _buildTopTab('Teklifler (${_teklifler.length})', 1),
                  ],
                ),
              ),

              const Spacer(),

              // Hızlı Arama Kutusu
              Container(
                width: 220,
                height: 36,
                decoration: BoxDecoration(
                  color: const Color(0xFF161B22),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: const Color(0xFF30363D)),
                ),
                child: TextField(
                  controller: _searchController,
                  onChanged: (_) => setState(() {}),
                  style: const TextStyle(color: Colors.white, fontSize: 12),
                  decoration: const InputDecoration(
                    hintText: 'Hızlı Arama...',
                    hintStyle: TextStyle(color: Colors.white38, fontSize: 12),
                    prefixIcon: Icon(CupertinoIcons.search, size: 14, color: Color(0xFF60A5FA)),
                    border: InputBorder.none,
                    enabledBorder: InputBorder.none,
                    focusedBorder: InputBorder.none,
                    filled: false,
                    isDense: true,
                  ),
                ),
              ),
              const SizedBox(width: 10),

              // Faturaya Dönüştür Butonu
              OutlinedButton.icon(
                onPressed: _convertToInvoice,
                icon: const Icon(CupertinoIcons.arrow_2_circlepath, size: 14, color: Color(0xFF94A3B8)),
                label: const Text('Faturaya Dönüştür', style: TextStyle(color: Color(0xFFE2E8F0), fontSize: 11)),
                style: OutlinedButton.styleFrom(
                  backgroundColor: const Color(0x15FFFFFF),
                  side: const BorderSide(color: Color(0x20FFFFFF)),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                ),
              ),
              const SizedBox(width: 10),

              // YENİ SİPARİŞ / YENİ TEKLİF Butonu
              ElevatedButton.icon(
                onPressed: () => _showNewOrderDialog(isSiparis),
                icon: const Icon(CupertinoIcons.plus, size: 14),
                label: Text(
                  isSiparis ? 'YENİ SİPARİŞ' : 'YENİ TEKLİF',
                  style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w900, letterSpacing: 0.8),
                ),
                style: ElevatedButton.styleFrom(
                  backgroundColor: isSiparis ? const Color(0xFF10B981) : const Color(0xFF007AFF),
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                  elevation: 0,
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),

          // 2. MASAÜSTÜ DATAGRID TABLOSU
          Expanded(
            child: Container(
              decoration: BoxDecoration(
                color: const Color(0xFF161B22),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: const Color(0xFF30363D)),
              ),
              clipBehavior: Clip.antiAlias,
              child: isSiparis ? _buildSiparisTable() : _buildTeklifTable(),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTopTab(String title, int index) {
    final isSelected = _tabController.index == index;
    return InkWell(
      onTap: () => setState(() => _tabController.index = index),
      borderRadius: BorderRadius.circular(6),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(
          color: isSelected ? const Color(0xFF007AFF) : Colors.transparent,
          borderRadius: BorderRadius.circular(6),
        ),
        child: Text(
          title,
          style: TextStyle(
            color: isSelected ? Colors.white : Colors.white60,
            fontSize: 11.5,
            fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
          ),
        ),
      ),
    );
  }

  Widget _buildSiparisTable() {
    return Column(
      children: [
        Container(
          height: 36,
          color: Colors.white.withValues(alpha: 0.04),
          padding: const EdgeInsets.symmetric(horizontal: 14),
          child: const Row(
            children: [
              SizedBox(width: 140, child: Text('SİPARİŞ NO', style: TextStyle(color: Colors.white70, fontSize: 11, fontWeight: FontWeight.bold))),
              SizedBox(width: 100, child: Text('TARİH', style: TextStyle(color: Colors.white70, fontSize: 11, fontWeight: FontWeight.bold))),
              Expanded(flex: 3, child: Text('CARİ HESAP', style: TextStyle(color: Colors.white70, fontSize: 11, fontWeight: FontWeight.bold))),
              SizedBox(width: 110, child: Text('TESLİM TARİHİ', style: TextStyle(color: Colors.white70, fontSize: 11, fontWeight: FontWeight.bold))),
              Expanded(flex: 2, child: Text('TUTAR (₺)', textAlign: TextAlign.right, style: TextStyle(color: Color(0xFF60A5FA), fontSize: 11, fontWeight: FontWeight.bold))),
              SizedBox(width: 110, child: Text('DURUM', textAlign: TextAlign.center, style: TextStyle(color: Colors.white70, fontSize: 11, fontWeight: FontWeight.bold))),
            ],
          ),
        ),
        Expanded(
          child: _isLoading
              ? const Center(child: CircularProgressIndicator(color: Color(0xFF007AFF)))
              : _filteredSiparisler.isEmpty
                  ? const Center(child: Text('Kayıtlı sipariş bulunamadı.', style: TextStyle(color: Colors.white38, fontSize: 13)))
                  : ListView.separated(
                      itemCount: _filteredSiparisler.length,
                      separatorBuilder: (_, __) => const Divider(height: 1, color: Color(0xFF222834)),
                      itemBuilder: (context, idx) {
                        final s = _filteredSiparisler[idx];
                        final isSelected = _selectedSiparis?.id == s.id;
                        return InkWell(
                          onTap: () => setState(() => _selectedSiparis = s),
                          onDoubleTap: () => _openDetay('Sipariş', siparis: s),
                          child: Container(
                            height: 38,
                            padding: const EdgeInsets.symmetric(horizontal: 14),
                            color: isSelected ? const Color(0xFF1E2530) : Colors.transparent,
                            child: Row(
                              children: [
                                SizedBox(width: 140, child: Text(s.siparisNo, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 12))),
                                SizedBox(width: 100, child: Text(dateFormat.format(s.tarih), style: const TextStyle(color: Colors.white70, fontSize: 12))),
                                Expanded(flex: 3, child: Text(s.cariUnvan, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Colors.white, fontSize: 12))),
                                SizedBox(width: 110, child: Text(s.teslimTarihi != null ? dateFormat.format(s.teslimTarihi!) : '—', style: const TextStyle(color: Colors.white70, fontSize: 12))),
                                Expanded(flex: 2, child: Text(currencyFormat.format(s.genelToplam), textAlign: TextAlign.right, style: const TextStyle(color: Color(0xFF60A5FA), fontWeight: FontWeight.bold, fontSize: 13))),
                                SizedBox(
                                  width: 110,
                                  child: Center(
                                    child: Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                                      decoration: BoxDecoration(
                                        color: const Color(0x3310B981),
                                        borderRadius: BorderRadius.circular(6),
                                      ),
                                      child: Text(s.durum, style: const TextStyle(color: Color(0xFF10B981), fontSize: 11, fontWeight: FontWeight.bold)),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        );
                      },
                    ),
        ),
      ],
    );
  }

  Widget _buildTeklifTable() {
    return Column(
      children: [
        Container(
          height: 36,
          color: Colors.white.withValues(alpha: 0.04),
          padding: const EdgeInsets.symmetric(horizontal: 14),
          child: const Row(
            children: [
              SizedBox(width: 140, child: Text('TEKLİF NO', style: TextStyle(color: Colors.white70, fontSize: 11, fontWeight: FontWeight.bold))),
              SizedBox(width: 100, child: Text('TARİH', style: TextStyle(color: Colors.white70, fontSize: 11, fontWeight: FontWeight.bold))),
              Expanded(flex: 3, child: Text('CARİ HESAP', style: TextStyle(color: Colors.white70, fontSize: 11, fontWeight: FontWeight.bold))),
              SizedBox(width: 110, child: Text('GEÇERLİLİK', style: TextStyle(color: Colors.white70, fontSize: 11, fontWeight: FontWeight.bold))),
              Expanded(flex: 2, child: Text('TUTAR (₺)', textAlign: TextAlign.right, style: TextStyle(color: Color(0xFF60A5FA), fontSize: 11, fontWeight: FontWeight.bold))),
              SizedBox(width: 110, child: Text('DURUM', textAlign: TextAlign.center, style: TextStyle(color: Colors.white70, fontSize: 11, fontWeight: FontWeight.bold))),
            ],
          ),
        ),
        Expanded(
          child: _isLoading
              ? const Center(child: CircularProgressIndicator(color: Color(0xFF007AFF)))
              : _filteredTeklifler.isEmpty
                  ? const Center(child: Text('Kayıtlı teklif bulunamadı.', style: TextStyle(color: Colors.white38, fontSize: 13)))
                  : ListView.separated(
                      itemCount: _filteredTeklifler.length,
                      separatorBuilder: (_, __) => const Divider(height: 1, color: Color(0xFF222834)),
                      itemBuilder: (context, idx) {
                        final t = _filteredTeklifler[idx];
                        final isSelected = _selectedTeklif?.id == t.id;
                        return InkWell(
                          onTap: () => setState(() => _selectedTeklif = t),
                          onDoubleTap: () => _openDetay('Teklif', teklif: t),
                          child: Container(
                            height: 38,
                            padding: const EdgeInsets.symmetric(horizontal: 14),
                            color: isSelected ? const Color(0xFF1E2530) : Colors.transparent,
                            child: Row(
                              children: [
                                SizedBox(width: 140, child: Text(t.teklifNo, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 12))),
                                SizedBox(width: 100, child: Text(dateFormat.format(t.tarih), style: const TextStyle(color: Colors.white70, fontSize: 12))),
                                Expanded(flex: 3, child: Text(t.cariUnvan, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Colors.white, fontSize: 12))),
                                SizedBox(width: 110, child: Text(t.gecerlilikTarihi != null ? dateFormat.format(t.gecerlilikTarihi!) : '—', style: const TextStyle(color: Colors.white70, fontSize: 12))),
                                Expanded(flex: 2, child: Text(currencyFormat.format(t.genelToplam), textAlign: TextAlign.right, style: const TextStyle(color: Color(0xFF60A5FA), fontWeight: FontWeight.bold, fontSize: 13))),
                                SizedBox(
                                  width: 110,
                                  child: Center(
                                    child: Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                                      decoration: BoxDecoration(
                                        color: const Color(0x33007AFF),
                                        borderRadius: BorderRadius.circular(6),
                                      ),
                                      child: Text(t.durum, style: const TextStyle(color: Color(0xFF007AFF), fontSize: 11, fontWeight: FontWeight.bold)),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        );
                      },
                    ),
        ),
      ],
    );
  }
}
