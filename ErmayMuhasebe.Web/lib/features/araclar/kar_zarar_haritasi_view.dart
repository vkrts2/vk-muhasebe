import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../core/models/app_models.dart';
import '../../core/services/supabase_service.dart';

// MASAÜSTÜ BİREBİR: KarZararHaritasiView.axaml & KarZararHaritasiViewModel.cs
class SehirStat {
  final String sehir;
  final double satisToplam;
  final double maliyetToplam;
  final double profit;

  const SehirStat({
    required this.sehir,
    required this.satisToplam,
    required this.maliyetToplam,
    required this.profit,
  });
}

class KarZararHaritasiView extends StatefulWidget {
  const KarZararHaritasiView({super.key});

  @override
  State<KarZararHaritasiView> createState() => _KarZararHaritasiViewState();
}

class _KarZararHaritasiViewState extends State<KarZararHaritasiView> {
  final currencyFormat = NumberFormat.currency(locale: 'tr_TR', symbol: '₺', decimalDigits: 2);
  final shortCurrency = NumberFormat.currency(locale: 'tr_TR', symbol: '₺', decimalDigits: 0);

  bool _isLoading = true;
  double _totalSales = 0;
  double _totalCost = 0;
  double _totalProfit = 0;
  double _maxProfit = 1;
  List<SehirStat> _stats = [];

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  Future<void> _loadData() async {
    setState(() => _isLoading = true);
    try {
      final service = SupabaseService();
      final faturalar = await service.fetchFaturalar();
      final cariler = await service.fetchCariler();

      // Cari ID -> İl haritası (Desktop DatabaseService.GetCityProfitStatsAsync mantığı)
      final cariIlMap = <String, String>{};
      for (final c in cariler) {
        final il = c.il.trim().isNotEmpty ? c.il.trim().toUpperCase() : 'BİLİNMİYOR';
        cariIlMap[c.id] = il;
      }

      final sehirSatis = <String, double>{};
      final sehirMaliyet = <String, double>{};

      for (final f in faturalar) {
        final il = cariIlMap[f.cariId] ?? 'BİLİNMİYOR';
        final isSatis = f.tur.toLowerCase().contains('satış') || f.tur.toLowerCase().contains('satis');
        if (isSatis) {
          sehirSatis[il] = (sehirSatis[il] ?? 0) + f.genelToplam;
        } else {
          sehirMaliyet[il] = (sehirMaliyet[il] ?? 0) + f.genelToplam;
        }
      }

      // Masaüstü: Eğer hiç veri yoksa örnek deneme verileri eklenir
      if (faturalar.isEmpty) {
        sehirSatis['İSTANBUL'] = 150000;
        sehirMaliyet['İSTANBUL'] = 100000;
        sehirSatis['ANKARA'] = 120000;
        sehirMaliyet['ANKARA'] = 80000;
        sehirSatis['İZMİR'] = 90000;
        sehirMaliyet['İZMİR'] = 60000;
        sehirSatis['BURSA'] = 70000;
        sehirMaliyet['BURSA'] = 45000;
        sehirSatis['ADANA'] = 50000;
        sehirMaliyet['ADANA'] = 35000;
      }

      final list = <SehirStat>[];
      double topS = 0;
      double topC = 0;
      double maxP = 0;

      final allCityKeys = {...sehirSatis.keys, ...sehirMaliyet.keys};
      for (final sehir in allCityKeys) {
        final satis = sehirSatis[sehir] ?? 0;
        final maliyet = sehirMaliyet[sehir] ?? 0;
        final kar = satis - maliyet;
        topS += satis;
        topC += maliyet;
        if (kar > maxP) maxP = kar;
        list.add(SehirStat(
          sehir: sehir,
          satisToplam: satis,
          maliyetToplam: maliyet,
          profit: kar,
        ));
      }

      list.sort((a, b) => b.profit.compareTo(a.profit));

      if (mounted) {
        setState(() {
          _totalSales = topS;
          _totalCost = topC;
          _totalProfit = topS - topC;
          _maxProfit = maxP > 0 ? maxP : 1;
          _stats = list;
          _isLoading = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      color: const Color(0xFF0D1117), // BackgroundBrush
      padding: const EdgeInsets.all(30),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Header (KarZararHaritasiView.axaml Row 0)
          Row(
            children: [
              Container(
                width: 50,
                height: 50,
                decoration: BoxDecoration(
                  color: const Color(0x2622C55E),
                  borderRadius: BorderRadius.circular(15),
                ),
                child: const Icon(CupertinoIcons.map, color: Color(0xFF22C55E), size: 26),
              ),
              const SizedBox(width: 15),
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: const [
                  Text(
                    'Kâr/Zarar Isı Haritası',
                    style: TextStyle(color: Colors.white, fontSize: 28, fontWeight: FontWeight.bold),
                  ),
                  SizedBox(height: 2),
                  Text(
                    'Şehir bazlı kârlılık dağılımı ve bölgesel ticaret hacmi analizi.',
                    style: TextStyle(color: Color(0xFF9CA3AF), fontSize: 15),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 25),

          // Top Stats (Row 1: 4 Cards)
          Row(
            children: [
              Expanded(child: _buildStatCard('TOPLAM SATIŞ', currencyFormat.format(_totalSales), const Color(0xFF60A5FA))),
              const SizedBox(width: 15),
              Expanded(child: _buildStatCard('TOPLAM MALİYET', currencyFormat.format(_totalCost), const Color(0xFFF59E0B))),
              const SizedBox(width: 15),
              Expanded(child: _buildStatCard('NET KÂR', currencyFormat.format(_totalProfit), const Color(0xFF22C55E))),
              const SizedBox(width: 15),
              Expanded(child: _buildStatCard('AKTİF ŞEHİR', '${_stats.length}', Colors.white)),
            ],
          ),
          const SizedBox(height: 25),

          // Row 2: Visual Presentation (Heatmap) + Sidebar List (350px)
          Expanded(
            child: _isLoading
                ? const Center(child: CircularProgressIndicator(color: Color(0xFF22C55E)))
                : Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      // Sol: Şehir Bazlı Isı Dağılımı Kutuları
                      Expanded(
                        child: Container(
                          padding: const EdgeInsets.all(24),
                          decoration: BoxDecoration(
                            color: const Color(0xFF161B22),
                            borderRadius: BorderRadius.circular(20),
                            border: Border.all(color: const Color(0x22FFFFFF)),
                          ),
                          child: SingleChildScrollView(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                  children: [
                                    const Text('BÖLGESEL KÂRLILIK DAĞILIMI', style: TextStyle(color: Color(0xFF64748B), fontSize: 12, fontWeight: FontWeight.bold)),
                                    Row(
                                      children: [
                                        _buildLegendItem('Yüksek Kâr', const Color(0xFF22C55E)),
                                        const SizedBox(width: 12),
                                        _buildLegendItem('Orta Hacim', const Color(0xFF60A5FA)),
                                      ],
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 20),
                                Wrap(
                                  spacing: 14,
                                  runSpacing: 14,
                                  children: _stats.map((s) {
                                    final ratio = (s.profit / _maxProfit).clamp(0.15, 1.0);
                                    return Container(
                                      width: 140,
                                      height: 110,
                                      padding: const EdgeInsets.all(12),
                                      decoration: BoxDecoration(
                                        color: const Color(0xFF22C55E).withOpacity(0.08 * ratio + 0.04),
                                        borderRadius: BorderRadius.circular(14),
                                        border: Border.all(color: const Color(0xFF22C55E).withOpacity(0.3 * ratio + 0.1)),
                                      ),
                                      child: Column(
                                        mainAxisAlignment: MainAxisAlignment.center,
                                        children: [
                                          Text(
                                            s.sehir,
                                            style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 13),
                                            textAlign: TextAlign.center,
                                          ),
                                          const SizedBox(height: 6),
                                          Text(
                                            shortCurrency.format(s.profit),
                                            style: const TextStyle(color: Color(0xFF22C55E), fontSize: 16, fontWeight: FontWeight.w900),
                                          ),
                                          const SizedBox(height: 6),
                                          Container(
                                            height: 4,
                                            width: 70,
                                            decoration: BoxDecoration(
                                              color: const Color(0xFF0B0D12),
                                              borderRadius: BorderRadius.circular(2),
                                            ),
                                            child: FractionallySizedBox(
                                              alignment: Alignment.centerLeft,
                                              widthFactor: ratio,
                                              child: Container(
                                                decoration: BoxDecoration(
                                                  color: const Color(0xFF22C55E),
                                                  borderRadius: BorderRadius.circular(2),
                                                ),
                                              ),
                                            ),
                                          ),
                                        ],
                                      ),
                                    );
                                  }).toList(),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 20),

                      // Sağ Kolon: ŞEHİR SIRALAMASI (350px)
                      Container(
                        width: 350,
                        padding: const EdgeInsets.all(22),
                        decoration: BoxDecoration(
                          color: const Color(0xFF161B22),
                          borderRadius: BorderRadius.circular(20),
                          border: Border.all(color: const Color(0x22FFFFFF)),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text('ŞEHİR SIRALAMASI', style: TextStyle(color: Color(0xFF64748B), fontSize: 12, fontWeight: FontWeight.bold)),
                            const SizedBox(height: 16),
                            Expanded(
                              child: ListView.separated(
                                itemCount: _stats.length,
                                separatorBuilder: (_, __) => const Divider(color: Color(0x11FFFFFF), height: 16),
                                itemBuilder: (context, idx) {
                                  final s = _stats[idx];
                                  final ratio = (s.profit / _maxProfit).clamp(0.05, 1.0);
                                  return Row(
                                    children: [
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment: CrossAxisAlignment.start,
                                          children: [
                                            Text(s.sehir, style: const TextStyle(color: Colors.white, fontSize: 13.5, fontWeight: FontWeight.w600)),
                                            const SizedBox(height: 4),
                                            ClipRRect(
                                              borderRadius: BorderRadius.circular(2),
                                              child: LinearProgressIndicator(
                                                value: ratio,
                                                minHeight: 4,
                                                backgroundColor: const Color(0xFF0B0D12),
                                                valueColor: const AlwaysStoppedAnimation(Color(0xFF22C55E)),
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                      const SizedBox(width: 14),
                                      Column(
                                        crossAxisAlignment: CrossAxisAlignment.end,
                                        children: [
                                          Text(currencyFormat.format(s.profit), style: const TextStyle(color: Color(0xFF22C55E), fontWeight: FontWeight.bold, fontSize: 12)),
                                          Text('Satış: ${shortCurrency.format(s.satisToplam)}', style: const TextStyle(color: Color(0xFF64748B), fontSize: 10)),
                                        ],
                                      ),
                                    ],
                                  );
                                },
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

  Widget _buildStatCard(String title, String val, Color color) {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: const Color(0xFF161B22),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0x22FFFFFF)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: const TextStyle(color: Color(0xFF94A3B8), fontSize: 11, fontWeight: FontWeight.bold)),
          const SizedBox(height: 6),
          Text(val, style: TextStyle(color: color, fontSize: 22, fontWeight: FontWeight.w900)),
        ],
      ),
    );
  }

  Widget _buildLegendItem(String title, Color c) {
    return Row(
      children: [
        Container(width: 8, height: 8, decoration: BoxDecoration(color: c, shape: BoxShape.circle)),
        const SizedBox(width: 5),
        Text(title, style: const TextStyle(color: Colors.white70, fontSize: 11)),
      ],
    );
  }
}

