import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import '../../core/models/app_models.dart';
import '../../core/services/supabase_service.dart';

class UrunBirlestirmeView extends StatefulWidget {
  final List<StokKart>? stoklar;
  final VoidCallback? onMerged;

  const UrunBirlestirmeView({
    super.key,
    this.stoklar,
    this.onMerged,
  });

  @override
  State<UrunBirlestirmeView> createState() => _UrunBirlestirmeViewState();
}

class _UrunBirlestirmeViewState extends State<UrunBirlestirmeView> {
  final SupabaseService _db = SupabaseService();

  List<StokKart> _stoklar = [];
  bool _isLoading = true;

  StokKart? _kaynakStok;
  StokKart? _hedefStok;
  String _statusMessage = 'Birleştirilecek kaynak ve hedef ürünü seçiniz.';
  bool _isProcessing = false;

  final TextEditingController _kaynakSearchCtrl = TextEditingController();
  final TextEditingController _hedefSearchCtrl = TextEditingController();

  @override
  void initState() {
    super.initState();
    _loadStoklar();
  }

  Future<void> _loadStoklar() async {
    setState(() => _isLoading = true);
    try {
      if (widget.stoklar != null && widget.stoklar!.isNotEmpty) {
        _stoklar = widget.stoklar!;
      } else {
        _stoklar = await _db.fetchStoklar();
      }
    } catch (e) {
      debugPrint('[UrunBirlestirmeView] Load error: $e');
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _birlestir() async {
    if (_kaynakStok == null || _hedefStok == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Lütfen kaynak ve hedef ürünü seçiniz.'), backgroundColor: Colors.red),
      );
      return;
    }

    if (_kaynakStok!.id == _hedefStok!.id) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Kaynak ve hedef ürün aynı olamaz.'), backgroundColor: Colors.red),
      );
      return;
    }

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF080A0C),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16), side: const BorderSide(color: Color(0x33FFFFFF))),
        title: Row(
          children: const [
            Icon(CupertinoIcons.exclamationmark_triangle_fill, color: Color(0xFFFF416C), size: 24),
            SizedBox(width: 10),
            Text('Ürün Birleştirmeyi Onaylayın', style: TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.bold)),
          ],
        ),
        content: Text(
          '${_kaynakStok!.ad} stok miktarı (${_kaynakStok!.miktar} ${_kaynakStok!.birim}) ${_hedefStok!.ad} ürününe aktarılacak ve fatura kalemleri güncellenecektir.\n\nBu işlem geri alınamaz.',
          style: const TextStyle(color: Colors.white70),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('VAZGEÇ', style: TextStyle(color: Colors.white60))),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFFEC4899)),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('EVET, BİRLEŞTİR', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
          ),
        ],
      ),
    );

    if (confirmed == true) {
      setState(() {
        _isProcessing = true;
        _statusMessage = 'Miktarlar ve fatura hareketleri aktarılıyor...';
      });

      try {
        final success = await _db.mergeStoklar(_kaynakStok!.uuid, _hedefStok!.uuid);
        if (mounted) {
          if (success) {
            setState(() {
              _statusMessage = 'Ürün birleştirme başarıyla tamamlandı!';
              _kaynakStok = null;
              _hedefStok = null;
              _kaynakSearchCtrl.clear();
              _hedefSearchCtrl.clear();
              _isProcessing = false;
            });
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(content: Text('Ürün birleştirme işlemi başarıyla tamamlandı.'), backgroundColor: Color(0xFF10B981)),
            );
            _loadStoklar();
            widget.onMerged?.call();
          } else {
            setState(() {
              _statusMessage = 'Birleştirme sırasında hata oluştu.';
              _isProcessing = false;
            });
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(content: Text('Birleştirme hatası.'), backgroundColor: Colors.red),
            );
          }
        }
      } catch (e) {
        if (mounted) {
          setState(() {
            _statusMessage = 'Hata: $e';
            _isProcessing = false;
          });
        }
      }
    }
  }

  void _showStokPicker({required bool isSource}) {
    showDialog(
      context: context,
      builder: (ctx) {
        String query = '';
        return StatefulBuilder(
          builder: (context, setPickerState) {
            final filtered = _stoklar.where((s) {
              if (query.isEmpty) return true;
              final q = query.toLowerCase();
              return s.ad.toLowerCase().contains(q) || s.kod.toLowerCase().contains(q);
            }).toList();

            return AlertDialog(
              backgroundColor: const Color(0xFF161B22),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16), side: const BorderSide(color: Color(0xFF30363D))),
              title: Text(isSource ? 'Silinecek Kaynak Ürünü Seçin' : 'Kalacak Hedef Ürünü Seçin', style: const TextStyle(color: Colors.white, fontSize: 16)),
              content: SizedBox(
                width: 500,
                height: 400,
                child: Column(
                  children: [
                    TextField(
                      style: const TextStyle(color: Colors.white, fontSize: 13),
                      decoration: InputDecoration(
                        hintText: 'Ürün ara...',
                        hintStyle: const TextStyle(color: Colors.white30, fontSize: 12),
                        prefixIcon: const Icon(CupertinoIcons.search, color: Colors.white30, size: 16),
                        filled: true,
                        fillColor: const Color(0xFF0D1117),
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
                      ),
                      onChanged: (v) => setPickerState(() => query = v.trim()),
                    ),
                    const SizedBox(height: 12),
                    Expanded(
                      child: ListView.builder(
                        itemCount: filtered.length,
                        itemBuilder: (context, i) {
                          final s = filtered[i];
                          return ListTile(
                            title: Text(s.ad, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 13)),
                            subtitle: Text('${s.kod} | Mevcut: ${s.miktar} ${s.birim}', style: const TextStyle(color: Colors.white54, fontSize: 11)),
                            onTap: () {
                              Navigator.pop(ctx);
                              setState(() {
                                if (isSource) {
                                  _kaynakStok = s;
                                  _kaynakSearchCtrl.text = s.ad;
                                } else {
                                  _hedefStok = s;
                                  _hedefSearchCtrl.text = s.ad;
                                }
                              });
                            },
                          );
                        },
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(30),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header (UrunBirlestirmeView.axaml Parity)
          Row(
            children: [
              Container(
                width: 50,
                height: 50,
                decoration: BoxDecoration(
                  color: const Color(0x26EC4899),
                  borderRadius: BorderRadius.circular(15),
                ),
                child: const Icon(CupertinoIcons.cube_box_fill, color: Color(0xFFEC4899), size: 26),
              ),
              const SizedBox(width: 15),
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: const [
                  Text('Ürün Birleştirme Sihirbazı', style: TextStyle(color: Colors.white, fontSize: 26, fontWeight: FontWeight.bold)),
                  SizedBox(height: 2),
                  Text('Mükerrer açılmış stok kartlarını tüm hareketleriyle birlikte tek bir kartta birleştirin.', style: TextStyle(color: Color(0xFF9CA3AF), fontSize: 13)),
                ],
              ),
            ],
          ),
          const SizedBox(height: 30),

          // 3-Column Content
          Expanded(
            child: _isLoading
                ? const Center(child: CircularProgressIndicator())
                : Column(
                    children: [
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          // Left: Source Item (Silinecek)
                          Expanded(
                            child: Container(
                              padding: const EdgeInsets.all(24),
                              decoration: BoxDecoration(
                                color: const Color(0xFF161B22),
                                borderRadius: BorderRadius.circular(20),
                                border: Border.all(color: const Color(0xFF30363D)),
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.center,
                                children: [
                                  const Text('KAYNAK ÜRÜN (SİLİNECEK)', style: TextStyle(color: Color(0xFFEF4444), fontSize: 16, fontWeight: FontWeight.bold)),
                                  const SizedBox(height: 6),
                                  const Text(
                                    'Bu karttaki tüm miktarlar ve hareketler aktarılacak ve bu kart silinecektir.',
                                    style: TextStyle(color: Color(0xFF9CA3AF), fontSize: 12),
                                    textAlign: TextAlign.center,
                                  ),
                                  const SizedBox(height: 20),

                                  // Search Field with click to pick
                                  InkWell(
                                    onTap: () => _showStokPicker(isSource: true),
                                    child: Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                                      decoration: BoxDecoration(
                                        color: const Color(0xFF0D1117),
                                        borderRadius: BorderRadius.circular(8),
                                        border: Border.all(color: const Color(0xFF30363D)),
                                      ),
                                      child: Row(
                                        children: [
                                          const Icon(CupertinoIcons.search, color: Colors.white30, size: 16),
                                          const SizedBox(width: 10),
                                          Expanded(
                                            child: Text(
                                              _kaynakStok != null ? _kaynakStok!.ad : 'Silinecek Ürünü Ara...',
                                              style: TextStyle(color: _kaynakStok != null ? Colors.white : Colors.white30, fontSize: 13),
                                            ),
                                          ),
                                          const Icon(CupertinoIcons.chevron_down, color: Colors.white30, size: 14),
                                        ],
                                      ),
                                    ),
                                  ),
                                  const SizedBox(height: 20),

                                  // Info Card
                                  Container(
                                    width: double.infinity,
                                    height: 140,
                                    padding: const EdgeInsets.all(18),
                                    decoration: BoxDecoration(
                                      color: const Color(0x10FFFFFF),
                                      borderRadius: BorderRadius.circular(12),
                                      border: Border.all(color: const Color(0x20FFFFFF)),
                                    ),
                                    child: _kaynakStok == null
                                        ? const Center(child: Text('Ürün seçilmedi', style: TextStyle(color: Colors.white38)))
                                        : Column(
                                            crossAxisAlignment: CrossAxisAlignment.start,
                                            children: [
                                              Text(_kaynakStok!.kod, style: const TextStyle(color: Color(0xFF9CA3AF), fontSize: 12)),
                                              const SizedBox(height: 4),
                                              Text(_kaynakStok!.ad, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 14), maxLines: 2),
                                              const Spacer(),
                                              Text(
                                                'Mevcut: ${_kaynakStok!.miktar} ${_kaynakStok!.birim}',
                                                style: const TextStyle(color: Color(0xFFEF4444), fontWeight: FontWeight.bold, fontSize: 14),
                                              ),
                                            ],
                                          ),
                                  ),
                                ],
                              ),
                            ),
                          ),

                          // Middle Arrow
                          Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 120),
                            child: const Icon(CupertinoIcons.arrow_right, color: Color(0xFF9CA3AF), size: 40),
                          ),

                          // Right: Destination Item (Kalacak)
                          Expanded(
                            child: Container(
                              padding: const EdgeInsets.all(24),
                              decoration: BoxDecoration(
                                color: const Color(0xFF161B22),
                                borderRadius: BorderRadius.circular(20),
                                border: Border.all(color: const Color(0xFF30363D)),
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.center,
                                children: [
                                  const Text('HEDEF ÜRÜN (KALACAK)', style: TextStyle(color: Color(0xFF10B981), fontSize: 16, fontWeight: FontWeight.bold)),
                                  const SizedBox(height: 6),
                                  const Text(
                                    'Tüm veriler bu kart altında toplanacak ve bu kart sistemde kalacaktır.',
                                    style: TextStyle(color: Color(0xFF9CA3AF), fontSize: 12),
                                    textAlign: TextAlign.center,
                                  ),
                                  const SizedBox(height: 20),

                                  // Search Field with click to pick
                                  InkWell(
                                    onTap: () => _showStokPicker(isSource: false),
                                    child: Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                                      decoration: BoxDecoration(
                                        color: const Color(0xFF0D1117),
                                        borderRadius: BorderRadius.circular(8),
                                        border: Border.all(color: const Color(0xFF30363D)),
                                      ),
                                      child: Row(
                                        children: [
                                          const Icon(CupertinoIcons.search, color: Colors.white30, size: 16),
                                          const SizedBox(width: 10),
                                          Expanded(
                                            child: Text(
                                              _hedefStok != null ? _hedefStok!.ad : 'Kalacak Ürünü Ara...',
                                              style: TextStyle(color: _hedefStok != null ? Colors.white : Colors.white30, fontSize: 13),
                                            ),
                                          ),
                                          const Icon(CupertinoIcons.chevron_down, color: Colors.white30, size: 14),
                                        ],
                                      ),
                                    ),
                                  ),
                                  const SizedBox(height: 20),

                                  // Info Card
                                  Container(
                                    width: double.infinity,
                                    height: 140,
                                    padding: const EdgeInsets.all(18),
                                    decoration: BoxDecoration(
                                      color: const Color(0x10FFFFFF),
                                      borderRadius: BorderRadius.circular(12),
                                      border: Border.all(color: const Color(0x20FFFFFF)),
                                    ),
                                    child: _hedefStok == null
                                        ? const Center(child: Text('Ürün seçilmedi', style: TextStyle(color: Colors.white38)))
                                        : Column(
                                            crossAxisAlignment: CrossAxisAlignment.start,
                                            children: [
                                              Text(_hedefStok!.kod, style: const TextStyle(color: Color(0xFF9CA3AF), fontSize: 12)),
                                              const SizedBox(height: 4),
                                              Text(_hedefStok!.ad, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 14), maxLines: 2),
                                              const Spacer(),
                                              Text(
                                                'Mevcut: ${_hedefStok!.miktar} ${_hedefStok!.birim}',
                                                style: const TextStyle(color: Color(0xFF10B981), fontWeight: FontWeight.bold, fontSize: 14),
                                              ),
                                            ],
                                          ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ),
                      const Spacer(),

                      // Bottom Panel (UrunBirlestirmeView.axaml Parity)
                      Container(
                        padding: const EdgeInsets.all(24),
                        decoration: BoxDecoration(
                          color: const Color(0xFF1F2937).withOpacity(0.4),
                          borderRadius: BorderRadius.circular(20),
                          border: Border.all(color: const Color(0x20FFFFFF)),
                        ),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Text('BİRLEŞTİRME DURUMU', style: TextStyle(color: Color(0xFF9CA3AF), fontSize: 11, fontWeight: FontWeight.bold)),
                                const SizedBox(height: 4),
                                Text(_statusMessage, style: const TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.w600)),
                              ],
                            ),
                            ElevatedButton(
                              style: ElevatedButton.styleFrom(
                                backgroundColor: const Color(0xFFEC4899),
                                foregroundColor: Colors.white,
                                minimumSize: const Size(250, 48),
                                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                              ),
                              onPressed: _isProcessing ? null : _birlestir,
                              child: _isProcessing
                                  ? const CircularProgressIndicator(color: Colors.white, strokeWidth: 2)
                                  : const Text('İŞLEMİ BAŞLAT', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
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
