import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../../core/models/app_models.dart';
import '../../core/services/supabase_service.dart';

class LimitItemModel {
  final CariKart cari;
  double krediLimiti;
  final TextEditingController controller;

  LimitItemModel({
    required this.cari,
    required this.krediLimiti,
  }) : controller = TextEditingController(text: krediLimiti.toStringAsFixed(0));

  double get mevcutRisk => cari.borc - cari.alacak;
  double get dolulukOrani => krediLimiti > 0 ? (mevcutRisk / krediLimiti * 100) : 0;
  Color get renk => dolulukOrani > 90
      ? const Color(0xFFEF4444)
      : (dolulukOrani > 70 ? const Color(0xFFF59E0B) : const Color(0xFF10B981));
}

class MusteriLimitleriView extends StatefulWidget {
  final List<CariKart>? cariler;

  const MusteriLimitleriView({super.key, this.cariler});

  @override
  State<MusteriLimitleriView> createState() => _MusteriLimitleriViewState();
}

class _MusteriLimitleriViewState extends State<MusteriLimitleriView> {
  final SupabaseService _db = SupabaseService();
  final NumberFormat _currFormat = NumberFormat.currency(locale: 'tr_TR', symbol: 'TL');

  List<LimitItemModel> _items = [];
  bool _isLoading = true;
  String _filterText = '';

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  Future<void> _loadData() async {
    setState(() => _isLoading = true);

    try {
      List<CariKart> cariler = widget.cariler ?? [];
      if (cariler.isEmpty) {
        cariler = await _db.fetchCariler();
      }

      final list = cariler.map((c) {
        final limit = (c.riskLimiti != null && c.riskLimiti! > 0)
            ? c.riskLimiti!
            : 100000.0;
        return LimitItemModel(cari: c, krediLimiti: limit);
      }).toList();

      list.sort((a, b) => b.dolulukOrani.compareTo(a.dolulukOrani));

      if (mounted) {
        setState(() {
          _items = list;
          _isLoading = false;
        });
      }
    } catch (e) {
      debugPrint('[MusteriLimitleriView] Load error: $e');
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _kaydetLimit(LimitItemModel item) async {
    final newLimit = double.tryParse(item.controller.text.replaceAll(',', '.').trim()) ?? item.krediLimiti;
    item.krediLimiti = newLimit;

    final cariId = item.cari.id ?? item.cari.uuid;
    if (cariId != null && cariId.isNotEmpty) {
      final success = await _db.updateCariRiskLimit(cariId, newLimit);
      if (mounted) {
        if (success) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('${item.cari.unvan} için kredi limiti ${_currFormat.format(newLimit)} olarak güncellendi.'),
              backgroundColor: const Color(0xFF10B981),
            ),
          );
          setState(() {});
        } else {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Limit güncellenirken hata oluştu.'), backgroundColor: Colors.red),
          );
        }
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final filtered = _items.where((i) {
      if (_filterText.isEmpty) return true;
      final q = _filterText.toLowerCase();
      return i.cari.unvan.toLowerCase().contains(q) ||
          i.cari.cariKod.toLowerCase().contains(q);
    }).toList();

    return Padding(
      padding: const EdgeInsets.all(30),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header (MusteriLimitView.axaml Parity)
          Row(
            children: [
              Container(
                width: 50,
                height: 50,
                decoration: BoxDecoration(
                  color: const Color(0x268B5CF6),
                  borderRadius: BorderRadius.circular(15),
                ),
                child: const Icon(CupertinoIcons.shield_lefthalf_fill, color: Color(0xFF8B5CF6), size: 26),
              ),
              const SizedBox(width: 15),
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: const [
                  Text(
                    'Müşteri Kredi ve Risk Limit Yönetimi',
                    style: TextStyle(color: Colors.white, fontSize: 26, fontWeight: FontWeight.bold),
                  ),
                  SizedBox(height: 2),
                  Text(
                    'Açık hesap çalışan müşterilerinize özel limitler tanımlayın ve risklerini anlık izleyin.',
                    style: TextStyle(color: Color(0xFF9CA3AF), fontSize: 13),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 25),

          // Search Toolbar
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: const Color(0xFF161B22),
              borderRadius: BorderRadius.circular(15),
              border: Border.all(color: const Color(0xFF30363D)),
            ),
            child: SizedBox(
              width: 380,
              height: 38,
              child: TextField(
                style: const TextStyle(color: Colors.white, fontSize: 13),
                decoration: InputDecoration(
                  hintText: 'Müşteri adında ara...',
                  hintStyle: const TextStyle(color: Colors.white30, fontSize: 12),
                  prefixIcon: const Icon(CupertinoIcons.search, color: Colors.white30, size: 16),
                  contentPadding: const EdgeInsets.symmetric(vertical: 8),
                  filled: true,
                  fillColor: const Color(0xFF0D1117),
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(8), borderSide: const BorderSide(color: Color(0xFF30363D))),
                ),
                onChanged: (v) => setState(() => _filterText = v.trim()),
              ),
            ),
          ),
          const SizedBox(height: 15),

          // Limit List Table (MusteriLimitView.axaml Parity)
          Expanded(
            child: Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: const Color(0xFF161B22),
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: const Color(0xFF30363D)),
              ),
              child: _isLoading
                  ? const Center(child: CircularProgressIndicator())
                  : filtered.isEmpty
                      ? const Center(
                          child: Text('Kayıt bulunamadı.', style: TextStyle(color: Color(0xFF9CA3AF))),
                        )
                      : SingleChildScrollView(
                          child: DataTable(
                            headingRowColor: MaterialStateProperty.all(const Color(0xFF0D1117)),
                            dataRowHeight: 52,
                            columns: const [
                              DataColumn(label: Text('Müşteri Ünvan', style: TextStyle(color: Colors.white70, fontWeight: FontWeight.bold))),
                              DataColumn(label: Text('Kredi Limiti', style: TextStyle(color: Colors.white70, fontWeight: FontWeight.bold))),
                              DataColumn(label: Text('Anlık Risk', style: TextStyle(color: Colors.white70, fontWeight: FontWeight.bold))),
                              DataColumn(label: Text('Limit Doluluk', style: TextStyle(color: Colors.white70, fontWeight: FontWeight.bold))),
                              DataColumn(label: Text('İşlem', style: TextStyle(color: Colors.white70, fontWeight: FontWeight.bold))),
                            ],
                            rows: filtered.map((item) {
                              return DataRow(
                                cells: [
                                  DataCell(
                                    Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      mainAxisAlignment: MainAxisAlignment.center,
                                      children: [
                                        Text(item.cari.unvan, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 13)),
                                        Text(item.cari.cariKod, style: const TextStyle(color: Colors.white38, fontSize: 10)),
                                      ],
                                    ),
                                  ),
                                  DataCell(
                                    SizedBox(
                                      width: 140,
                                      height: 34,
                                      child: TextField(
                                        controller: item.controller,
                                        keyboardType: TextInputType.number,
                                        style: const TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.bold),
                                        decoration: InputDecoration(
                                          contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                                          filled: true,
                                          fillColor: const Color(0xFF0D1117),
                                          border: OutlineInputBorder(borderRadius: BorderRadius.circular(6), borderSide: const BorderSide(color: Color(0xFF30363D))),
                                        ),
                                      ),
                                    ),
                                  ),
                                  DataCell(
                                    Text(
                                      _currFormat.format(item.mevcutRisk),
                                      style: TextStyle(
                                        color: item.mevcutRisk > 0 ? const Color(0xFFEF4444) : const Color(0xFF10B981),
                                        fontWeight: FontWeight.bold,
                                        fontSize: 13,
                                      ),
                                    ),
                                  ),
                                  DataCell(
                                    SizedBox(
                                      width: 180,
                                      child: Row(
                                        children: [
                                          Expanded(
                                            child: ClipRRect(
                                              borderRadius: BorderRadius.circular(4),
                                              child: LinearProgressIndicator(
                                                value: (item.dolulukOrani / 100).clamp(0.0, 1.0),
                                                minHeight: 6,
                                                backgroundColor: const Color(0x20FFFFFF),
                                                valueColor: AlwaysStoppedAnimation<Color>(item.renk),
                                              ),
                                            ),
                                          ),
                                          const SizedBox(width: 10),
                                          Text(
                                            '%${item.dolulukOrani.toStringAsFixed(1)}',
                                            style: TextStyle(color: item.renk, fontSize: 11, fontWeight: FontWeight.bold),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                  DataCell(
                                    ElevatedButton(
                                      style: ElevatedButton.styleFrom(
                                        backgroundColor: const Color(0xFF8B5CF6),
                                        foregroundColor: Colors.white,
                                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
                                      ),
                                      onPressed: () => _kaydetLimit(item),
                                      child: const Text('KAYDET', style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold)),
                                    ),
                                  ),
                                ],
                              );
                            }).toList(),
                          ),
                        ),
            ),
          ),
        ],
      ),
    );
  }
}
