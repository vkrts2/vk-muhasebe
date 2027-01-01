import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

// MASAÜSTÜ BİREBİR: OptimalFiyatView.axaml & OptimalFiyatViewModel.cs
class OptimalFiyatView extends StatefulWidget {
  const OptimalFiyatView({super.key});

  @override
  State<OptimalFiyatView> createState() => _OptimalFiyatViewState();
}

class _OptimalFiyatViewState extends State<OptimalFiyatView> {
  final currencyFormat = NumberFormat.currency(locale: 'tr_TR', symbol: 'TL', decimalDigits: 2);

  double _alisFiyati = 100;
  double _hedefKarOrani = 25; // %
  double _kdvOrani = 20; // %
  double _ekMaliyet = 0;

  double _onerilenSatisFiyati = 150.0;
  double _netKar = 25.0;
  double _kdvTutari = 25.0;

  late TextEditingController _alisFiyatiCtrl;
  late TextEditingController _ekMaliyetCtrl;
  late TextEditingController _hedefKarOraniCtrl;
  late TextEditingController _kdvOraniCtrl;

  @override
  void initState() {
    super.initState();
    _alisFiyatiCtrl = TextEditingController(text: '100');
    _ekMaliyetCtrl = TextEditingController(text: '0');
    _hedefKarOraniCtrl = TextEditingController(text: '25');
    _kdvOraniCtrl = TextEditingController(text: '20');
    _hesapla();
  }

  @override
  void dispose() {
    _alisFiyatiCtrl.dispose();
    _ekMaliyetCtrl.dispose();
    _hedefKarOraniCtrl.dispose();
    _kdvOraniCtrl.dispose();
    super.dispose();
  }

  void _hesapla() {
    // OptimalFiyatViewModel.cs logic:
    // decimal toplamMaliyet = AlisFiyati + EkMaliyet;
    // decimal karTutari = toplamMaliyet * (HedefKarOrani / 100);
    // decimal satisKdvHaric = toplamMaliyet + karTutari;
    // KdvTutari = satisKdvHaric * (KdvOrani / 100);
    // OnerilenSatisFiyati = satisKdvHaric + KdvTutari;
    // NetKar = karTutari;
    final toplamMaliyet = _alisFiyati + _ekMaliyet;
    final karTutari = toplamMaliyet * (_hedefKarOrani / 100);
    final satisKdvHaric = toplamMaliyet + karTutari;
    final kdv = satisKdvHaric * (_kdvOrani / 100);

    setState(() {
      _kdvTutari = kdv;
      _onerilenSatisFiyati = satisKdvHaric + kdv;
      _netKar = karTutari;
    });
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      color: const Color(0xFF0D1117), // DynamicResource BackgroundBrush
      padding: const EdgeInsets.all(30),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Header (OptimalFiyatView.axaml Row 0)
          Row(
            children: [
              Container(
                width: 50,
                height: 50,
                decoration: BoxDecoration(
                  color: const Color(0x2614B8A6),
                  borderRadius: BorderRadius.circular(15),
                ),
                child: const Icon(CupertinoIcons.number_square_fill, color: Color(0xFF14B8A6), size: 26),
              ),
              const SizedBox(width: 15),
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: const [
                  Text(
                    'Optimal Fiyat Hesaplayıcı',
                    style: TextStyle(color: Colors.white, fontSize: 28, fontWeight: FontWeight.bold),
                  ),
                  SizedBox(height: 2),
                  Text(
                    'Maliyet, vergi ve hedef kar oranına göre en ideal satış fiyatını belirleyin.',
                    style: TextStyle(color: Color(0xFF9CA3AF), fontSize: 15),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 25),

          // Content Grid (400, *)
          Expanded(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Sol Kolon: Calculator (400px)
                Container(
                  width: 400,
                  padding: const EdgeInsets.all(30),
                  decoration: BoxDecoration(
                    color: const Color(0xFF161B22),
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: const Color(0x22FFFFFF)),
                  ),
                  child: SingleChildScrollView(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        // Alış Fiyatı (Birim)
                        const Text('Alış Fiyatı (Birim)', style: TextStyle(color: Color(0xFF9CA3AF), fontSize: 13)),
                        const SizedBox(height: 8),
                        TextField(
                          controller: _alisFiyatiCtrl,
                          keyboardType: TextInputType.number,
                          style: const TextStyle(color: Colors.white, fontSize: 15, fontWeight: FontWeight.bold),
                          decoration: InputDecoration(
                            filled: true,
                            fillColor: const Color(0xFF0D1117),
                            border: OutlineInputBorder(borderRadius: BorderRadius.circular(8), borderSide: const BorderSide(color: Color(0xFF30363D))),
                            contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                            suffixText: 'TL',
                            suffixStyle: const TextStyle(color: Colors.white60),
                          ),
                          onChanged: (val) {
                            final v = double.tryParse(val.replaceAll('.', '').replaceAll(',', '.'));
                            if (v != null) {
                              _alisFiyati = v;
                              _hesapla();
                            }
                          },
                        ),
                        const SizedBox(height: 20),

                        // Ek Maliyetler
                        const Text('Ek Maliyetler (Lojistik vb.)', style: TextStyle(color: Color(0xFF9CA3AF), fontSize: 13)),
                        const SizedBox(height: 8),
                        TextField(
                          controller: _ekMaliyetCtrl,
                          keyboardType: TextInputType.number,
                          style: const TextStyle(color: Colors.white, fontSize: 15, fontWeight: FontWeight.bold),
                          decoration: InputDecoration(
                            filled: true,
                            fillColor: const Color(0xFF0D1117),
                            border: OutlineInputBorder(borderRadius: BorderRadius.circular(8), borderSide: const BorderSide(color: Color(0xFF30363D))),
                            contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                            suffixText: 'TL',
                            suffixStyle: const TextStyle(color: Colors.white60),
                          ),
                          onChanged: (val) {
                            final v = double.tryParse(val.replaceAll('.', '').replaceAll(',', '.'));
                            if (v != null) {
                              _ekMaliyet = v;
                              _hesapla();
                            }
                          },
                        ),
                        const SizedBox(height: 20),

                        Container(height: 1, color: const Color(0x15FFFFFF)),
                        const SizedBox(height: 20),

                        // Hedef Kar Oranı (%)
                        const Text('Hedef Kar Oranı (%)', style: TextStyle(color: Color(0xFF9CA3AF), fontSize: 13)),
                        const SizedBox(height: 8),
                        TextField(
                          controller: _hedefKarOraniCtrl,
                          keyboardType: TextInputType.number,
                          style: const TextStyle(color: Colors.white, fontSize: 15, fontWeight: FontWeight.bold),
                          decoration: InputDecoration(
                            filled: true,
                            fillColor: const Color(0xFF0D1117),
                            border: OutlineInputBorder(borderRadius: BorderRadius.circular(8), borderSide: const BorderSide(color: Color(0xFF30363D))),
                            contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                            prefixText: '% ',
                            prefixStyle: const TextStyle(color: Colors.white60),
                          ),
                          onChanged: (val) {
                            final v = double.tryParse(val.replaceAll(',', '.'));
                            if (v != null) {
                              _hedefKarOrani = v;
                              _hesapla();
                            }
                          },
                        ),
                        const SizedBox(height: 20),

                        // KDV Oranı (%)
                        const Text('KDV Oranı (%)', style: TextStyle(color: Color(0xFF9CA3AF), fontSize: 13)),
                        const SizedBox(height: 8),
                        TextField(
                          controller: _kdvOraniCtrl,
                          keyboardType: TextInputType.number,
                          style: const TextStyle(color: Colors.white, fontSize: 15, fontWeight: FontWeight.bold),
                          decoration: InputDecoration(
                            filled: true,
                            fillColor: const Color(0xFF0D1117),
                            border: OutlineInputBorder(borderRadius: BorderRadius.circular(8), borderSide: const BorderSide(color: Color(0xFF30363D))),
                            contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                            prefixText: '% ',
                            prefixStyle: const TextStyle(color: Colors.white60),
                          ),
                          onChanged: (val) {
                            final v = double.tryParse(val.replaceAll(',', '.'));
                            if (v != null) {
                              _kdvOrani = v;
                              _hesapla();
                            }
                          },
                        ),
                        const SizedBox(height: 25),

                        // YENİDEN HESAPLA Butonu
                        SizedBox(
                          height: 50,
                          child: ElevatedButton(
                            onPressed: _hesapla,
                            style: ElevatedButton.styleFrom(
                              backgroundColor: const Color(0xFF14B8A6),
                              foregroundColor: Colors.white,
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                              elevation: 0,
                            ),
                            child: const Text('YENİDEN HESAPLA', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14, letterSpacing: 0.5)),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(width: 25),

                // Sağ Kolon: Results Panel (OptimalFiyatView.axaml Column 1)
                Expanded(
                  child: Container(
                    padding: const EdgeInsets.all(40),
                    decoration: BoxDecoration(
                      color: const Color(0xFF161B22),
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(color: const Color(0x22FFFFFF)),
                    ),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        const Text(
                          'ÖNERİLEN SATIŞ FİYATI',
                          style: TextStyle(color: Color(0xFF9CA3AF), fontSize: 16, letterSpacing: 0.5),
                        ),
                        const SizedBox(height: 12),
                        Text(
                          '${currencyFormat.format(_onerilenSatisFiyati)}',
                          style: const TextStyle(color: Colors.white, fontSize: 58, fontWeight: FontWeight.w900),
                        ),
                        const SizedBox(height: 35),

                        // 3 Kolon: Net Kar / KDV Tutarı / Toplam Vergi
                        Container(
                          constraints: const BoxConstraints(maxWidth: 520),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                            children: [
                              Column(
                                children: [
                                  const Text('NET KAR', style: TextStyle(color: Color(0xFF9CA3AF), fontSize: 13, fontWeight: FontWeight.bold)),
                                  const SizedBox(height: 6),
                                  Text(
                                    '${currencyFormat.format(_netKar)}',
                                    style: const TextStyle(color: Color(0xFF10B981), fontSize: 20, fontWeight: FontWeight.bold),
                                  ),
                                ],
                              ),
                              Container(height: 35, width: 1, color: const Color(0x15FFFFFF)),
                              Column(
                                children: [
                                  const Text('KDV TUTARI', style: TextStyle(color: Color(0xFF9CA3AF), fontSize: 13, fontWeight: FontWeight.bold)),
                                  const SizedBox(height: 6),
                                  Text(
                                    '${currencyFormat.format(_kdvTutari)}',
                                    style: const TextStyle(color: Color(0xFFF59E0B), fontSize: 20, fontWeight: FontWeight.bold),
                                  ),
                                ],
                              ),
                              Container(height: 35, width: 1, color: const Color(0x15FFFFFF)),
                              Column(
                                children: [
                                  const Text('TOPLAM VERGİ', style: TextStyle(color: Color(0xFF9CA3AF), fontSize: 13, fontWeight: FontWeight.bold)),
                                  const SizedBox(height: 6),
                                  Text(
                                    '${currencyFormat.format(_kdvTutari)}',
                                    style: const TextStyle(color: Color(0xFFEF4444), fontSize: 20, fontWeight: FontWeight.bold),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 40),

                        // Analiz Özeti Kutusu
                        Container(
                          constraints: const BoxConstraints(maxWidth: 460),
                          padding: const EdgeInsets.all(22),
                          decoration: BoxDecoration(
                            color: const Color(0x1014B8A6),
                            borderRadius: BorderRadius.circular(15),
                            border: Border.all(color: const Color(0x2014B8A6)),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.center,
                            children: const [
                              Text(
                                'Analiz Özeti',
                                style: TextStyle(color: Color(0xFF14B8A6), fontWeight: FontWeight.bold, fontSize: 14),
                              ),
                              SizedBox(height: 8),
                              Text(
                                'Seçilen marjlara göre ürünün karlılığı sürdürülebilir seviyededir. Pazar fiyatlarını da göz önünde bulundurarak nihai kararı verebilirsiniz.',
                                style: TextStyle(color: Color(0xFF9CA3AF), fontSize: 13),
                                textAlign: TextAlign.center,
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
          ),
        ],
      ),
    );
  }
}

