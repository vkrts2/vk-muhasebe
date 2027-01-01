import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../../core/models/app_models.dart';
import '../../core/services/tcmb_currency_service.dart';

class DovizOtomasyonView extends StatefulWidget {
  const DovizOtomasyonView({super.key});

  @override
  State<DovizOtomasyonView> createState() => _DovizOtomasyonViewState();
}

class _DovizOtomasyonViewState extends State<DovizOtomasyonView> {
  final TcmbCurrencyService _currencyService = TcmbCurrencyService();

  bool _isOtomatikGuncelleme = true;
  String _guncellemeAraligi = 'Her Saat';
  DateTime? _sonGuncelleme;
  final String _kaynak = 'TCMB (Türkiye Cumhuriyet Merkez Bankası)';
  String _statusMessage = 'Sistem aktif, bir sonraki güncelleme bekleniyor.';
  bool _isLoading = false;
  List<DovizKur> _kurlar = [];

  @override
  void initState() {
    super.initState();
    _kurlar = _currencyService.cachedRates.isNotEmpty
        ? _currencyService.cachedRates
        : _currencyService.getDefaultRates();
    _sonGuncelleme = _currencyService.lastFetchTime ?? DateTime.now().subtract(const Duration(minutes: 15));
    _loadRates(force: false);
  }

  Future<void> _loadRates({bool force = false}) async {
    setState(() {
      _isLoading = true;
      _statusMessage = 'Kurlar güncelleniyor...';
    });

    try {
      final rates = await _currencyService.fetchTcmbRates(forceRefresh: force);
      if (mounted) {
        setState(() {
          _kurlar = rates;
          _sonGuncelleme = DateTime.now();
          _statusMessage = 'Güncelleme başarıyla tamamlandı.';
          _isLoading = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _statusMessage = 'Hata: Kurlar yüklenemedi ($e)';
          _isLoading = false;
        });
      }
    }
  }

  void _ayarlariKaydet() {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Döviz otomasyon ayarları başarıyla kaydedildi.'),
        backgroundColor: Color(0xFF10B981),
      ),
    );
    setState(() {
      _statusMessage = 'Otomasyon ayarları güncellendi ve kaydedildi.';
    });
  }

  @override
  Widget build(BuildContext context) {
    final dateFormat = DateFormat('dd.MM.yyyy HH:mm');

    return Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header (DovizOtomasyonView.axaml Parity)
          Row(
            children: [
              Container(
                width: 50,
                height: 50,
                decoration: BoxDecoration(
                  color: const Color(0x26F59E0B),
                  borderRadius: BorderRadius.circular(15),
                ),
                child: const Icon(CupertinoIcons.money_dollar, color: Color(0xFFF59E0B), size: 28),
              ),
              const SizedBox(width: 15),
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: const [
                  Text(
                    'Döviz Kurları ve Otomasyon',
                    style: TextStyle(fontSize: 24, fontWeight: FontWeight.bold, color: Colors.white),
                  ),
                  SizedBox(height: 2),
                  Text(
                    'Canlı kurları takip edin ve otomatik güncelleme ayarlarını yönetin.',
                    style: TextStyle(fontSize: 13, color: Color(0xFF9CA3AF)),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 24),

          // Main 2-Column Grid
          Expanded(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Left Column: Settings (380px)
                Container(
                  width: 380,
                  padding: const EdgeInsets.all(24),
                  decoration: BoxDecoration(
                    color: const Color(0xFF161B22),
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: const Color(0xFF30363D)),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // Otomatik Güncelleme Switch
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: const [
                              Text(
                                'Otomatik Güncelleme',
                                style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: Colors.white),
                              ),
                              SizedBox(height: 4),
                              Text(
                                'Arka planda otomatik kur çekme.',
                                style: TextStyle(fontSize: 11, color: Color(0xFF9CA3AF)),
                              ),
                            ],
                          ),
                          Switch(
                            value: _isOtomatikGuncelleme,
                            activeColor: const Color(0xFF10B981),
                            onChanged: (val) => setState(() => _isOtomatikGuncelleme = val),
                          ),
                        ],
                      ),
                      const Divider(color: Color(0x22FFFFFF), height: 30),

                      // Ayarlar
                      const Text(
                        'Ayarlar',
                        style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: Colors.white),
                      ),
                      const SizedBox(height: 12),

                      const Text('Veri Kaynağı', style: TextStyle(color: Color(0xFF9CA3AF), fontSize: 11)),
                      const SizedBox(height: 4),
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                        decoration: BoxDecoration(
                          color: const Color(0xFF0D1117),
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: const Color(0xFF30363D)),
                        ),
                        child: Text(
                          _kaynak,
                          style: const TextStyle(color: Colors.white70, fontSize: 12),
                        ),
                      ),
                      const SizedBox(height: 14),

                      const Text('Güncelleme Aralığı', style: TextStyle(color: Color(0xFF9CA3AF), fontSize: 11)),
                      const SizedBox(height: 4),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 12),
                        decoration: BoxDecoration(
                          color: const Color(0xFF0D1117),
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: const Color(0xFF30363D)),
                        ),
                        child: DropdownButtonHideUnderline(
                          child: DropdownButton<String>(
                            value: _guncellemeAraligi,
                            dropdownColor: const Color(0xFF161B22),
                            isExpanded: true,
                            style: const TextStyle(color: Colors.white, fontSize: 12),
                            items: const [
                              DropdownMenuItem(value: 'Açılışta (Bir Kez)', child: Text('Açılışta (Bir Kez)')),
                              DropdownMenuItem(value: 'Her Saat', child: Text('Her Saat')),
                              DropdownMenuItem(value: "Günde 1 (15:30'da)", child: Text("Günde 1 (15:30'da)")),
                            ],
                            onChanged: (v) {
                              if (v != null) setState(() => _guncellemeAraligi = v);
                            },
                          ),
                        ),
                      ),

                      const Divider(color: Color(0x22FFFFFF), height: 30),

                      // Son Durum (Info Card)
                      const Text(
                        'Son Durum',
                        style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: Color(0xFF9CA3AF)),
                      ),
                      const SizedBox(height: 8),
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: const Color(0x1060A5FA),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: const Color(0x3060A5FA)),
                        ),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Icon(CupertinoIcons.info_circle_fill, color: Color(0xFF60A5FA), size: 20),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  RichText(
                                    text: TextSpan(
                                      text: 'Son Güncelleme: ',
                                      style: const TextStyle(color: Color(0xFF9CA3AF), fontSize: 12),
                                      children: [
                                        TextSpan(
                                          text: _sonGuncelleme != null ? dateFormat.format(_sonGuncelleme!) : '-',
                                          style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
                                        ),
                                      ],
                                    ),
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    _statusMessage,
                                    style: const TextStyle(fontSize: 11, color: Color(0xFF60A5FA)),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),

                      const Spacer(),

                      // Buttons
                      ElevatedButton(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: const Color(0xFF007AFF),
                          foregroundColor: Colors.white,
                          minimumSize: const Size(double.infinity, 45),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                        ),
                        onPressed: _isLoading ? null : () => _loadRates(force: true),
                        child: _isLoading
                            ? const SizedBox(
                                width: 20,
                                height: 20,
                                child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                              )
                            : const Text('ŞİMDİ GÜNCELLE', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
                      ),
                      const SizedBox(height: 10),
                      ElevatedButton(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: const Color(0xFF10B981),
                          foregroundColor: Colors.white,
                          minimumSize: const Size(double.infinity, 45),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                        ),
                        onPressed: _ayarlariKaydet,
                        child: const Text('AYARLARI KAYDET', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 20),

                // Right Column: Rates Table
                Expanded(
                  child: Container(
                    padding: const EdgeInsets.all(20),
                    decoration: BoxDecoration(
                      color: const Color(0xFF161B22),
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(color: const Color(0xFF30363D)),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: const [
                            Text(
                              'Canlı Döviz ve Efektif Kurları',
                              style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 16),
                            ),
                            Text(
                              'Birim: Türk Lirası (₺)',
                              style: TextStyle(color: Color(0xFF9CA3AF), fontSize: 12),
                            ),
                          ],
                        ),
                        const SizedBox(height: 16),
                        Expanded(
                          child: SingleChildScrollView(
                            child: DataTable(
                              headingRowColor: MaterialStateProperty.all(const Color(0xFF0D1117)),
                              columns: const [
                                DataColumn(label: Text('Kod', style: TextStyle(color: Colors.white70, fontWeight: FontWeight.bold))),
                                DataColumn(label: Text('Döviz Adı', style: TextStyle(color: Colors.white70, fontWeight: FontWeight.bold))),
                                DataColumn(label: Text('Alış', style: TextStyle(color: Colors.white70, fontWeight: FontWeight.bold))),
                                DataColumn(label: Text('Satış', style: TextStyle(color: Colors.white70, fontWeight: FontWeight.bold))),
                                DataColumn(label: Text('Ef. Alış', style: TextStyle(color: Colors.white70, fontWeight: FontWeight.bold))),
                                DataColumn(label: Text('Ef. Satış', style: TextStyle(color: Colors.white70, fontWeight: FontWeight.bold))),
                              ],
                              rows: _kurlar.map((k) {
                                return DataRow(cells: [
                                  DataCell(Text(k.kod, style: const TextStyle(color: Color(0xFF60A5FA), fontWeight: FontWeight.bold))),
                                  DataCell(Text(k.ad, style: const TextStyle(color: Colors.white))),
                                  DataCell(Text('${k.alis.toStringAsFixed(2)} ₺', style: const TextStyle(color: Color(0xFF10B981), fontWeight: FontWeight.bold))),
                                  DataCell(Text('${k.satis.toStringAsFixed(2)} ₺', style: const TextStyle(color: Color(0xFFEF4444), fontWeight: FontWeight.bold))),
                                  DataCell(Text('${(k.efektifAlis ?? (k.alis * 0.995)).toStringAsFixed(2)} ₺', style: const TextStyle(color: Colors.white70))),
                                  DataCell(Text('${(k.efektifSatis ?? (k.satis * 1.005)).toStringAsFixed(2)} ₺', style: const TextStyle(color: Colors.white70))),
                                ]);
                              }).toList(),
                            ),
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

