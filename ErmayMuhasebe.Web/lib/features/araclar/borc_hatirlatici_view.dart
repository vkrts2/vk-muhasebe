import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/models/app_models.dart';
import '../../core/services/supabase_service.dart';

// MASAÜSTÜ BİREBİR: BorcHatirlaticiView.axaml & BorcHatirlaticiViewModel.cs
class BorcHatirlatmaItem {
  final String cariId;
  final String cariUnvan;
  final double tutar;
  final DateTime vade;
  final int gecikmeGunu;
  final String telefon;
  final String email;

  const BorcHatirlatmaItem({
    required this.cariId,
    required this.cariUnvan,
    required this.tutar,
    required this.vade,
    required this.gecikmeGunu,
    required this.telefon,
    required this.email,
  });
}

class BorcHatirlaticiView extends StatefulWidget {
  final List<Fatura>? faturalar;
  final List<CariKart>? cariler;
  final CariKart? initialCari;

  const BorcHatirlaticiView({
    super.key,
    this.faturalar,
    this.cariler,
    this.initialCari,
  });

  @override
  State<BorcHatirlaticiView> createState() => _BorcHatirlaticiViewState();
}

class _BorcHatirlaticiViewState extends State<BorcHatirlaticiView> {
  final currencyFormat = NumberFormat.currency(locale: 'tr_TR', symbol: 'TL', decimalDigits: 2);
  final dateFormat = DateFormat('dd.MM.yyyy');

  bool _isLoading = true;
  List<BorcHatirlatmaItem> _hatirlatmalar = [];

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  Future<void> _loadData() async {
    setState(() => _isLoading = true);
    try {
      final service = SupabaseService();
      final cariler = await service.fetchCariler();
      final faturalar = await service.fetchFaturalar();

      final list = <BorcHatirlatmaItem>[];
      final now = DateTime.now();

      // Borçlu carileri ve vadesi geçen faturaları listele
      for (final c in cariler) {
        if (c.bakiye > 0) {
          // Cari için en eski vadesi geçmiş faturayı bul
          final cariFaturalar = faturalar.where((f) => f.cariId == c.id && f.vadeTarihi != null).toList();
          DateTime vadeDate = now.subtract(const Duration(days: 15));
          if (cariFaturalar.isNotEmpty) {
            cariFaturalar.sort((a, b) => a.vadeTarihi!.compareTo(b.vadeTarihi!));
            vadeDate = cariFaturalar.first.vadeTarihi!;
          }

          final diff = now.difference(vadeDate).inDays;
          final gecikme = diff > 0 ? diff : 15;

          list.add(
            BorcHatirlatmaItem(
              cariId: c.id,
              cariUnvan: c.unvan,
              tutar: c.bakiye,
              vade: vadeDate,
              gecikmeGunu: gecikme,
              telefon: c.cepTelefon.isNotEmpty ? c.cepTelefon : c.telefon,
              email: c.eposta,
            ),
          );
        }
      }

      list.sort((a, b) => b.gecikmeGunu.compareTo(a.gecikmeGunu));

      if (mounted) {
        setState(() {
          _hatirlatmalar = list;
          _isLoading = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _smsGonder(BorcHatirlatmaItem item) async {
    final msg = 'Sayın ${item.cariUnvan} yetkilisi, vadesi ${item.gecikmeGunu} gün geçmiş ${currencyFormat.format(item.tutar)} tutarındaki borcunuzu ödemenizi rica ederiz. - Ermay Ticaret';
    final cleanPhone = item.telefon.replaceAll(RegExp(r'\D'), '');
    final uri = Uri.parse('sms:$cleanPhone?body=${Uri.encodeComponent(msg)}');
    try {
      await launchUrl(uri);
    } catch (_) {
      await Clipboard.setData(ClipboardData(text: msg));
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('SMS metni panoya kopyalandı.')),
        );
      }
    }
  }

  Future<void> _emailGonder(BorcHatirlatmaItem item) async {
    final msg = 'Sayın ${item.cariUnvan},\n\nŞirketimiz cari hesaplarında vadesi ${dateFormat.format(item.vade)} tarihinde dolmuş ve ${item.gecikmeGunu} gün gecikmiş ${currencyFormat.format(item.tutar)} tutarında açık hesap bakiyeniz bulunmaktadır.\n\nÖdeme dekontunuzu iletmenizi rica ederiz.\n\nSaygılarımızla,\nErmay Ticaret';
    final uri = Uri.parse('mailto:${item.email}?subject=${Uri.encodeComponent("Vadesi Geçmiş Bakiye Hatırlatması")}&body=${Uri.encodeComponent(msg)}');
    try {
      await launchUrl(uri);
    } catch (_) {
      await Clipboard.setData(ClipboardData(text: msg));
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('E-Posta metni panoya kopyalandı.')),
        );
      }
    }
  }

  Future<void> _whatsappGonder(BorcHatirlatmaItem item) async {
    final msg = 'Sayın ${item.cariUnvan} yetkilisi, vadesi ${item.gecikmeGunu} gün geçmiş ${currencyFormat.format(item.tutar)} tutarındaki açık hesap bakiyenizi bilgilerinize sunar, ödemenizi rica ederiz. - Ermay Ticaret';
    var phone = item.telefon.replaceAll(RegExp(r'\D'), '');
    if (phone.length == 10 && phone.startsWith('5')) phone = '90$phone';
    if (phone.length == 11 && phone.startsWith('0')) phone = '9${phone.substring(1)}';

    final uri = Uri.parse('https://wa.me/$phone?text=${Uri.encodeComponent(msg)}');
    try {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    } catch (_) {
      await Clipboard.setData(ClipboardData(text: msg));
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('WhatsApp mesajı panoya kopyalandı.')),
        );
      }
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
          // Header (BorcHatirlaticiView.axaml Row 0)
          Row(
            children: [
              Container(
                width: 50,
                height: 50,
                decoration: BoxDecoration(
                  color: const Color(0x26EF4444),
                  borderRadius: BorderRadius.circular(15),
                ),
                child: const Icon(CupertinoIcons.bell_fill, color: Color(0xFFEF4444), size: 26),
              ),
              const SizedBox(width: 15),
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: const [
                  Text(
                    'Akıllı Borç ve Tahsilat Hatırlatıcı',
                    style: TextStyle(color: Colors.white, fontSize: 28, fontWeight: FontWeight.bold),
                  ),
                  SizedBox(height: 2),
                  Text(
                    'Vadesi geçen ödemeleri takip edin ve müşterilerinize tek tıkla hatırlatma gönderin.',
                    style: TextStyle(color: Color(0xFF9CA3AF), fontSize: 15),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 25),

          // Top Summary Bar (BorcHatirlaticiView.axaml Grid.Row 0)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 18),
            decoration: BoxDecoration(
              color: const Color(0x1A1F2937),
              borderRadius: BorderRadius.circular(15),
              border: Border.all(color: const Color(0x20FFFFFF)),
            ),
            child: Row(
              children: [
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('Gecikmedeki Kayıtlar', style: TextStyle(color: Color(0xFF9CA3AF), fontSize: 12)),
                    const SizedBox(height: 4),
                    Text(
                      '${_hatirlatmalar.length}',
                      style: const TextStyle(color: Color(0xFFEF4444), fontSize: 26, fontWeight: FontWeight.bold),
                    ),
                  ],
                ),
                const SizedBox(width: 40),
                Container(width: 1, height: 40, color: const Color(0x15FFFFFF)),
                const SizedBox(width: 40),
                Row(
                  children: const [
                    Icon(CupertinoIcons.checkmark_circle_fill, color: Color(0xFF10B981), size: 18),
                    SizedBox(width: 8),
                    Text(
                      'Otomatik Hatırlatma Sistemi Aktif',
                      style: TextStyle(color: Color(0xFF10B981), fontWeight: FontWeight.bold, fontSize: 14),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),

          // Main DataGrid (BorcHatirlaticiView.axaml Grid.Row 1)
          Expanded(
            child: Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: const Color(0xFF161B22), // PanelBrush
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: const Color(0x22FFFFFF)),
              ),
              child: _isLoading
                  ? const Center(child: CircularProgressIndicator(color: Color(0xFFEF4444)))
                  : _hatirlatmalar.isEmpty
                      ? const Center(
                          child: Text(
                            'Vadesi geçmiş borç kaydı bulunamadı. Tüm ödemeler güncel!',
                            style: TextStyle(color: Color(0xFF10B981), fontSize: 15, fontWeight: FontWeight.bold),
                          ),
                        )
                      : ClipRRect(
                          borderRadius: BorderRadius.circular(12),
                          child: SingleChildScrollView(
                            child: DataTable(
                              headingRowHeight: 48,
                              dataRowMaxHeight: 56,
                              dataRowMinHeight: 56,
                              headingRowColor: MaterialStateProperty.all(const Color(0xFF0D1117)),
                              columns: const [
                                DataColumn(label: Text('Borçlu Müşteri', style: TextStyle(color: Color(0xFF9CA3AF), fontWeight: FontWeight.bold))),
                                DataColumn(label: Text('Tutar', style: TextStyle(color: Color(0xFF9CA3AF), fontWeight: FontWeight.bold))),
                                DataColumn(label: Text('Vade Tarihi', style: TextStyle(color: Color(0xFF9CA3AF), fontWeight: FontWeight.bold))),
                                DataColumn(label: Text('Gecikme', style: TextStyle(color: Color(0xFF9CA3AF), fontWeight: FontWeight.bold))),
                                DataColumn(label: Text('Hatırlat', style: TextStyle(color: Color(0xFF9CA3AF), fontWeight: FontWeight.bold))),
                              ],
                              rows: _hatirlatmalar.map((item) {
                                return DataRow(
                                  cells: [
                                    // Borçlu Müşteri
                                    DataCell(
                                      Text(item.cariUnvan, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 13.5)),
                                    ),
                                    // Tutar
                                    DataCell(
                                      Text(currencyFormat.format(item.tutar), style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w600, fontSize: 13)),
                                    ),
                                    // Vade Tarihi
                                    DataCell(
                                      Text(dateFormat.format(item.vade), style: const TextStyle(color: Color(0xFF9CA3AF), fontSize: 12.5)),
                                    ),
                                    // Gecikme
                                    DataCell(
                                      Text('${item.gecikmeGunu} GÜN', style: const TextStyle(color: Color(0xFFEF4444), fontWeight: FontWeight.bold, fontSize: 13)),
                                    ),
                                    // Hatırlat Butonları: SMS / EMAIL / WHATSAPP
                                    DataCell(
                                      Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          ElevatedButton.icon(
                                            onPressed: () => _smsGonder(item),
                                            style: ElevatedButton.styleFrom(
                                              backgroundColor: const Color(0xFF3B82F6),
                                              foregroundColor: Colors.white,
                                              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
                                            ),
                                            icon: const Icon(CupertinoIcons.chat_bubble_fill, size: 13),
                                            label: const Text('SMS', style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.bold)),
                                          ),
                                          const SizedBox(width: 8),
                                          ElevatedButton.icon(
                                            onPressed: () => _emailGonder(item),
                                            style: ElevatedButton.styleFrom(
                                              backgroundColor: const Color(0xFF8B5CF6),
                                              foregroundColor: Colors.white,
                                              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
                                            ),
                                            icon: const Icon(CupertinoIcons.mail_solid, size: 13),
                                            label: const Text('EMAIL', style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.bold)),
                                          ),
                                          const SizedBox(width: 8),
                                          ElevatedButton.icon(
                                            onPressed: () => _whatsappGonder(item),
                                            style: ElevatedButton.styleFrom(
                                              backgroundColor: const Color(0xFF22C55E),
                                              foregroundColor: Colors.white,
                                              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
                                            ),
                                            icon: const Icon(CupertinoIcons.phone_fill, size: 13),
                                            label: const Text('WHATSAPP', style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.bold)),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ],
                                );
                              }).toList(),
                            ),
                          ),
                        ),
            ),
          ),
        ],
      ),
    );
  }
}
