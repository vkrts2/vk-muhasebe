import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../../core/models/app_models.dart';
import '../../core/services/supabase_service.dart';

class CariBirlestirmeView extends StatefulWidget {
  final List<CariKart>? cariler;
  final VoidCallback? onMerged;

  const CariBirlestirmeView({
    super.key,
    this.cariler,
    this.onMerged,
  });

  @override
  State<CariBirlestirmeView> createState() => _CariBirlestirmeViewState();
}

class _CariBirlestirmeViewState extends State<CariBirlestirmeView> {
  final SupabaseService _db = SupabaseService();
  final NumberFormat _currFormat = NumberFormat.currency(locale: 'tr_TR', symbol: '₺');

  List<CariKart> _cariler = [];
  bool _isLoading = true;

  CariKart? _kaynakCari;
  CariKart? _hedefCari;
  String _statusMessage = 'Birleştirilecek kaynak ve hedef cariyi seçiniz.';
  bool _isProcessing = false;

  final TextEditingController _kaynakSearchCtrl = TextEditingController();
  final TextEditingController _hedefSearchCtrl = TextEditingController();

  @override
  void initState() {
    super.initState();
    _loadCariler();
  }

  Future<void> _loadCariler() async {
    setState(() => _isLoading = true);
    try {
      if (widget.cariler != null && widget.cariler!.isNotEmpty) {
        _cariler = widget.cariler!;
      } else {
        _cariler = await _db.fetchCariler();
      }
    } catch (e) {
      debugPrint('[CariBirlestirmeView] Load error: $e');
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _birlestir() async {
    if (_kaynakCari == null || _hedefCari == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Lütfen kaynak ve hedef cariyi seçiniz.'), backgroundColor: Colors.red),
      );
      return;
    }

    if (_kaynakCari!.id == _hedefCari!.id) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Kaynak ve hedef cari aynı olamaz.'), backgroundColor: Colors.red),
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
            Text('Cari Birleştirmeyi Onaylayın', style: TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.bold)),
          ],
        ),
        content: Text(
          '${_kaynakCari!.unvan} carisine ait tüm faturalar, hareketler ve bakiye ${_hedefCari!.unvan} carisine devredilecek ve kaynak cari sistemden silinecektir.\n\nBu işlem geri alınamaz.',
          style: const TextStyle(color: Colors.white70),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('VAZGEÇ', style: TextStyle(color: Colors.white60))),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF3B82F6)),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('EVET, BİRLEŞTİR', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
          ),
        ],
      ),
    );

    if (confirmed == true) {
      setState(() {
        _isProcessing = true;
        _statusMessage = 'Kayıtlar aktarılıyor ve cari birleştiriliyor...';
      });

      try {
        final success = await _db.mergeCariler(_kaynakCari!.uuid, _hedefCari!.uuid);
        if (mounted) {
          if (success) {
            setState(() {
              _statusMessage = 'Birleştirme başarıyla tamamlandı!';
              _kaynakCari = null;
              _hedefCari = null;
              _kaynakSearchCtrl.clear();
              _hedefSearchCtrl.clear();
              _isProcessing = false;
            });
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(content: Text('Cari birleştirme işlemi başarıyla tamamlandı.'), backgroundColor: Color(0xFF10B981)),
            );
            _loadCariler();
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

  void _showCariPicker({required bool isSource}) {
    showDialog(
      context: context,
      builder: (ctx) {
        String query = '';
        return StatefulBuilder(
          builder: (context, setPickerState) {
            final filtered = _cariler.where((c) {
              if (query.isEmpty) return true;
              final q = query.toLowerCase();
              return c.unvan.toLowerCase().contains(q) || c.cariKod.toLowerCase().contains(q);
            }).toList();

            return AlertDialog(
              backgroundColor: const Color(0xFF161B22),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16), side: const BorderSide(color: Color(0xFF30363D))),
              title: Text(isSource ? 'Silinecek Kaynak Cariyi Seçin' : 'Kalacak Hedef Cariyi Seçin', style: const TextStyle(color: Colors.white, fontSize: 16)),
              content: SizedBox(
                width: 500,
                height: 400,
                child: Column(
                  children: [
                    TextField(
                      style: const TextStyle(color: Colors.white, fontSize: 13),
                      decoration: InputDecoration(
                        hintText: 'Cari ara...',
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
                          final c = filtered[i];
                          return ListTile(
                            title: Text(c.unvan, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 13)),
                            subtitle: Text('${c.cariKod} | Bakiye: ${_currFormat.format(c.bakiye)}', style: const TextStyle(color: Colors.white54, fontSize: 11)),
                            onTap: () {
                              Navigator.pop(ctx);
                              setState(() {
                                if (isSource) {
                                  _kaynakCari = c;
                                  _kaynakSearchCtrl.text = c.unvan;
                                } else {
                                  _hedefCari = c;
                                  _hedefSearchCtrl.text = c.unvan;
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
          // Header (CariBirlestirmeView.axaml Parity)
          Row(
            children: [
              Container(
                width: 50,
                height: 50,
                decoration: BoxDecoration(
                  color: const Color(0x263B82F6),
                  borderRadius: BorderRadius.circular(15),
                ),
                child: const Icon(CupertinoIcons.arrow_merge, color: Color(0xFF3B82F6), size: 26),
              ),
              const SizedBox(width: 15),
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: const [
                  Text('Cari Birleştirme Sihirbazı', style: TextStyle(color: Colors.white, fontSize: 26, fontWeight: FontWeight.bold)),
                  SizedBox(height: 2),
                  Text('Mükerrer açılmış cari kartları tüm hareketleri, bakiyeleri ve belgeleriyle birlikte tek bir kartta birleştirin.', style: TextStyle(color: Color(0xFF9CA3AF), fontSize: 13)),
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
                                  const Text('KAYNAK CARİ (SİLİNECEK)', style: TextStyle(color: Color(0xFFEF4444), fontSize: 16, fontWeight: FontWeight.bold)),
                                  const SizedBox(height: 6),
                                  const Text(
                                    'Bu karttaki tüm borç, alacak ve hareketler aktarılacak ve bu kart silinecektir.',
                                    style: TextStyle(color: Color(0xFF9CA3AF), fontSize: 12),
                                    textAlign: TextAlign.center,
                                  ),
                                  const SizedBox(height: 20),

                                  // Search Field with click to pick
                                  InkWell(
                                    onTap: () => _showCariPicker(isSource: true),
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
                                              _kaynakCari != null ? _kaynakCari!.unvan : 'Silinecek Cariyi Ara...',
                                              style: TextStyle(color: _kaynakCari != null ? Colors.white : Colors.white30, fontSize: 13),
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
                                    child: _kaynakCari == null
                                        ? const Center(child: Text('Cari seçilmedi', style: TextStyle(color: Colors.white38)))
                                        : Column(
                                            crossAxisAlignment: CrossAxisAlignment.start,
                                            children: [
                                              Text(_kaynakCari!.cariKod, style: const TextStyle(color: Color(0xFF9CA3AF), fontSize: 12)),
                                              const SizedBox(height: 4),
                                              Text(_kaynakCari!.unvan, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 14), maxLines: 2),
                                              const Spacer(),
                                              Text(
                                                'Güncel Bakiye: ${_currFormat.format(_kaynakCari!.bakiye)}',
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
                                  const Text('HEDEF CARİ (KALACAK)', style: TextStyle(color: Color(0xFF10B981), fontSize: 16, fontWeight: FontWeight.bold)),
                                  const SizedBox(height: 6),
                                  const Text(
                                    'Tüm veriler bu kart altında toplanacak ve bu kart sistemde kalacaktır.',
                                    style: TextStyle(color: Color(0xFF9CA3AF), fontSize: 12),
                                    textAlign: TextAlign.center,
                                  ),
                                  const SizedBox(height: 20),

                                  // Search Field with click to pick
                                  InkWell(
                                    onTap: () => _showCariPicker(isSource: false),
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
                                              _hedefCari != null ? _hedefCari!.unvan : 'Kalacak Cariyi Ara...',
                                              style: TextStyle(color: _hedefCari != null ? Colors.white : Colors.white30, fontSize: 13),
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
                                    child: _hedefCari == null
                                        ? const Center(child: Text('Cari seçilmedi', style: TextStyle(color: Colors.white38)))
                                        : Column(
                                            crossAxisAlignment: CrossAxisAlignment.start,
                                            children: [
                                              Text(_hedefCari!.cariKod, style: const TextStyle(color: Color(0xFF9CA3AF), fontSize: 12)),
                                              const SizedBox(height: 4),
                                              Text(_hedefCari!.unvan, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 14), maxLines: 2),
                                              const Spacer(),
                                              Text(
                                                'Güncel Bakiye: ${_currFormat.format(_hedefCari!.bakiye)}',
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

                      // Bottom Panel (CariBirlestirmeView.axaml Parity)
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
                                backgroundColor: const Color(0xFF3B82F6),
                                foregroundColor: Colors.white,
                                minimumSize: const Size(250, 48),
                                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                              ),
                              onPressed: _isProcessing ? null : _birlestir,
                              child: _isProcessing
                                  ? const CircularProgressIndicator(color: Colors.white, strokeWidth: 2)
                                  : const Text('BİRLEŞTİRMEYİ BAŞLAT', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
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
