import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

// MASAÜSTÜ BİREBİR: GecikmeFaiziView.axaml & GecikmeFaiziViewModel.cs
class GecikmeFaiziView extends StatefulWidget {
  const GecikmeFaiziView({super.key});

  @override
  State<GecikmeFaiziView> createState() => _GecikmeFaiziViewState();
}

class _GecikmeFaiziViewState extends State<GecikmeFaiziView> {
  final currencyFormat = NumberFormat.currency(locale: 'tr_TR', symbol: 'TL', decimalDigits: 2);

  double _anaPara = 100000;
  double _faizOrani = 24;
  int _seciliFaizIndex = 0; // 0: Yasal (%24), 1: Ticari (%48), 2: TCMB (%50), 3: Özel
  int _gecikmeGunu = 30;

  double _toplamTutar = 101972.60;
  double _faizTutari = 1972.60;

  late TextEditingController _anaParaCtrl;
  late TextEditingController _faizOraniCtrl;
  late TextEditingController _gecikmeGunuCtrl;

  @override
  void initState() {
    super.initState();
    _anaParaCtrl = TextEditingController(text: '100000');
    _faizOraniCtrl = TextEditingController(text: '24');
    _gecikmeGunuCtrl = TextEditingController(text: '30');
    _hesapla();
  }

  @override
  void dispose() {
    _anaParaCtrl.dispose();
    _faizOraniCtrl.dispose();
    _gecikmeGunuCtrl.dispose();
    super.dispose();
  }

  void _hesapla() {
    // Hesaplama: AnaPara * Oran * Gün / (365 * 100)
    final faiz = (_anaPara * _faizOrani * _gecikmeGunu) / (365 * 100);
    setState(() {
      _faizTutari = faiz;
      _toplamTutar = _anaPara + faiz;
    });
  }

  void _onFaizIndexChanged(int index) {
    setState(() {
      _seciliFaizIndex = index;
      if (index == 0) {
        _faizOrani = 24;
        _faizOraniCtrl.text = '24';
      } else if (index == 1) {
        _faizOrani = 48;
        _faizOraniCtrl.text = '48';
      } else if (index == 2) {
        _faizOrani = 50;
        _faizOraniCtrl.text = '50';
      }
    });
    _hesapla();
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      color: const Color(0xFF0D1117), // DynamicResource BackgroundBrush
      padding: const EdgeInsets.all(30),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Header (GecikmeFaiziView.axaml Row 0)
          Row(
            children: [
              Container(
                width: 50,
                height: 50,
                decoration: BoxDecoration(
                  color: const Color(0x26EF4444),
                  borderRadius: BorderRadius.circular(15),
                ),
                child: const Icon(CupertinoIcons.doc_plaintext, color: Color(0xFFEF4444), size: 26),
              ),
              const SizedBox(width: 15),
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: const [
                  Text(
                    'Gecikme Faizi Hesaplayıcı',
                    style: TextStyle(color: Colors.white, fontSize: 28, fontWeight: FontWeight.bold),
                  ),
                  SizedBox(height: 2),
                  Text(
                    'Vadesi geçmiş borçlar için yasal veya akdi gecikme faizi hesaplaması yapın.',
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
                // Sol Kolon: Calculator Panel (400px)
                Container(
                  width: 400,
                  padding: const EdgeInsets.all(30),
                  decoration: BoxDecoration(
                    color: const Color(0xFF161B22), // PanelBrush
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: const Color(0x22FFFFFF)),
                  ),
                  child: SingleChildScrollView(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        // Ana Para Tutarı
                        const Text('Ana Para Tutarı', style: TextStyle(color: Color(0xFF9CA3AF), fontSize: 13)),
                        const SizedBox(height: 8),
                        TextField(
                          controller: _anaParaCtrl,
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
                              _anaPara = v;
                              _hesapla();
                            }
                          },
                        ),
                        const SizedBox(height: 25),

                        // Yıllık Faiz Oranı (%)
                        const Text('Yıllık Faiz Oranı (%)', style: TextStyle(color: Color(0xFF9CA3AF), fontSize: 13)),
                        const SizedBox(height: 8),
                        Row(
                          children: [
                            Expanded(
                              flex: 1,
                              child: TextField(
                                controller: _faizOraniCtrl,
                                keyboardType: TextInputType.number,
                                style: const TextStyle(color: Colors.white, fontSize: 15, fontWeight: FontWeight.bold),
                                decoration: InputDecoration(
                                  filled: true,
                                  fillColor: const Color(0xFF0D1117),
                                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(8), borderSide: const BorderSide(color: Color(0xFF30363D))),
                                  contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
                                  prefixText: '% ',
                                  prefixStyle: const TextStyle(color: Colors.white60),
                                ),
                                onChanged: (val) {
                                  final v = double.tryParse(val.replaceAll(',', '.'));
                                  if (v != null) {
                                    _faizOrani = v;
                                    _seciliFaizIndex = 3; // Özel
                                    _hesapla();
                                  }
                                },
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              flex: 2,
                              child: Container(
                                height: 48,
                                padding: const EdgeInsets.symmetric(horizontal: 12),
                                decoration: BoxDecoration(
                                  color: const Color(0xFF0D1117),
                                  borderRadius: BorderRadius.circular(8),
                                  border: Border.all(color: const Color(0xFF30363D)),
                                ),
                                child: DropdownButtonHideUnderline(
                                  child: DropdownButton<int>(
                                    value: _seciliFaizIndex,
                                    dropdownColor: const Color(0xFF161B22),
                                    style: const TextStyle(color: Colors.white, fontSize: 12.5),
                                    items: const [
                                      DropdownMenuItem(value: 0, child: Text('Yasal (%24)')),
                                      DropdownMenuItem(value: 1, child: Text('Ticari (%48)')),
                                      DropdownMenuItem(value: 2, child: Text('TCMB (%50)')),
                                      DropdownMenuItem(value: 3, child: Text('Özel')),
                                    ],
                                    onChanged: (val) {
                                      if (val != null) _onFaizIndexChanged(val);
                                    },
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 25),

                        // Gecikme Günü
                        const Text('Gecikme Günü', style: TextStyle(color: Color(0xFF9CA3AF), fontSize: 13)),
                        const SizedBox(height: 8),
                        TextField(
                          controller: _gecikmeGunuCtrl,
                          keyboardType: TextInputType.number,
                          style: const TextStyle(color: Colors.white, fontSize: 15, fontWeight: FontWeight.bold),
                          decoration: InputDecoration(
                            filled: true,
                            fillColor: const Color(0xFF0D1117),
                            border: OutlineInputBorder(borderRadius: BorderRadius.circular(8), borderSide: const BorderSide(color: Color(0xFF30363D))),
                            contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                            suffixText: 'GÜN',
                            suffixStyle: const TextStyle(color: Colors.white60),
                          ),
                          onChanged: (val) {
                            final v = int.tryParse(val);
                            if (v != null) {
                              _gecikmeGunu = v;
                              _hesapla();
                            }
                          },
                        ),
                        const SizedBox(height: 30),

                        // HESAPLA Butonu
                        SizedBox(
                          height: 50,
                          child: ElevatedButton(
                            onPressed: _hesapla,
                            style: ElevatedButton.styleFrom(
                              backgroundColor: const Color(0xFFEF4444),
                              foregroundColor: Colors.white,
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                              elevation: 0,
                            ),
                            child: const Text('HESAPLA', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14, letterSpacing: 0.5)),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(width: 25),

                // Sağ Kolon: Results Panel (GecikmeFaiziView.axaml Column 1)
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
                          'FAİZ DAHİL TOPLAM TUTAR',
                          style: TextStyle(color: Color(0xFF9CA3AF), fontSize: 16, letterSpacing: 0.5),
                        ),
                        const SizedBox(height: 10),
                        Text(
                          '${currencyFormat.format(_toplamTutar)}',
                          style: const TextStyle(color: Colors.white, fontSize: 50, fontWeight: FontWeight.w900),
                        ),
                        const SizedBox(height: 30),
                        Container(
                          width: 300,
                          height: 1,
                          color: const Color(0x15FFFFFF),
                        ),
                        const SizedBox(height: 30),
                        const Text(
                          'SADECE FAİZ TUTARI',
                          style: TextStyle(color: Color(0xFF9CA3AF), fontSize: 15),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          '${currencyFormat.format(_faizTutari)}',
                          style: const TextStyle(color: Color(0xFFEF4444), fontSize: 32, fontWeight: FontWeight.bold),
                        ),
                        const SizedBox(height: 35),
                        Container(
                          constraints: const BoxConstraints(maxWidth: 450),
                          padding: const EdgeInsets.all(22),
                          decoration: BoxDecoration(
                            color: const Color(0x10EF4444),
                            borderRadius: BorderRadius.circular(15),
                            border: Border.all(color: const Color(0x20EF4444)),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.center,
                            children: const [
                              Text(
                                'Faiz Detayı',
                                style: TextStyle(color: Color(0xFFEF4444), fontWeight: FontWeight.bold, fontSize: 14),
                              ),
                              SizedBox(height: 8),
                              Text(
                                'Hesaplama yıllık basit faiz formülü (AnaPara * Oran * Gün / 365) kullanılarak yapılmıştır.',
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

