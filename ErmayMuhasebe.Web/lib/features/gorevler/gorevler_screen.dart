import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../core/models/app_models.dart';
import '../../core/services/supabase_service.dart';
import '../../core/theme/apple_theme.dart';

class GorevlerScreen extends StatefulWidget {
  const GorevlerScreen({super.key});

  @override
  State<GorevlerScreen> createState() => _GorevlerScreenState();
}

class _GorevlerScreenState extends State<GorevlerScreen> {
  final dateFormat = DateFormat('dd.MM.yyyy');
  List<Gorev> _gorevler = [];
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _loadGorevler();
  }

  Future<void> _loadGorevler() async {
    setState(() => _isLoading = true);
    final list = await SupabaseService().fetchGorevler();
    if (mounted) {
      setState(() {
        _gorevler = list;
        _isLoading = false;
      });
    }
  }

  void _showAddGorevDialog() {
    final baslikCtrl = TextEditingController();
    final aciklamaCtrl = TextEditingController();
    String oncelik = 'Normal';
    DateTime? bitisTarihi = DateTime.now().add(const Duration(days: 3));

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setDlgState) => AlertDialog(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
          ),
          title: const Text(
            'Yeni Görev Ekle',
            style: TextStyle(fontWeight: FontWeight.w700, fontSize: 18),
          ),
          content: SizedBox(
            width: 440,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: baslikCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Görev Başlığı *',
                    prefixIcon: Icon(
                      CupertinoIcons.text_badge_checkmark,
                      size: 16,
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: aciklamaCtrl,
                  maxLines: 3,
                  decoration: const InputDecoration(
                    labelText: 'Açıklama / Notlar',
                    prefixIcon: Icon(CupertinoIcons.text_quote, size: 16),
                  ),
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  value: oncelik,
                  decoration: const InputDecoration(
                    labelText: 'Öncelik Seviyesi',
                  ),
                  items: const [
                    DropdownMenuItem(
                      value: 'Düşük',
                      child: Text('Düşük Öncelik'),
                    ),
                    DropdownMenuItem(
                      value: 'Normal',
                      child: Text('Normal Öncelik'),
                    ),
                    DropdownMenuItem(
                      value: 'Yüksek',
                      child: Text('Yüksek / Acil'),
                    ),
                  ],
                  onChanged: (val) =>
                      setDlgState(() => oncelik = val ?? 'Normal'),
                ),
                const SizedBox(height: 12),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(CupertinoIcons.calendar, size: 20),
                  title: const Text(
                    'Hedef Bitiş Tarihi',
                    style: TextStyle(fontSize: 12, color: Colors.grey),
                  ),
                  subtitle: Text(
                    bitisTarihi != null
                        ? dateFormat.format(bitisTarihi!)
                        : 'Belirtilmedi',
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                  onTap: () async {
                    final d = await showDatePicker(
                      context: context,
                      initialDate: bitisTarihi ?? DateTime.now(),
                      firstDate: DateTime.now(),
                      lastDate: DateTime(2030),
                    );
                    if (d != null) setDlgState(() => bitisTarihi = d);
                  },
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: const Text('İptal'),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: AppleTheme.appleBlue,
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
              onPressed: () async {
                if (baslikCtrl.text.trim().isEmpty) return;
                final newGorev = Gorev(
                  id: 'grv_${DateTime.now().millisecondsSinceEpoch}',
                  baslik: baslikCtrl.text.trim(),
                  aciklama: aciklamaCtrl.text.trim(),
                  durum: 'Bekliyor',
                  oncelik: oncelik,
                  bitisTarihi: bitisTarihi,
                );
                Navigator.of(ctx).pop();
                final ok = await SupabaseService().saveGorev(newGorev);
                if (ok) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text('${newGorev.baslik} panoya eklendi.'),
                    ),
                  );
                  _loadGorevler();
                }
              },
              child: const Text('Ekle'),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    final bekleyenler = _gorevler.where((g) => g.durum == 'Bekliyor').toList();
    final devamEdenler = _gorevler
        .where((g) => g.durum == 'DevamEdiyor' || g.durum == 'Devam Ediyor')
        .toList();
    final tamamlananlar = _gorevler
        .where((g) => g.durum == 'Tamamlandi' || g.durum == 'Tamamlandı')
        .toList();

    return Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Görev Panosu (Kanban)',
                    style: TextStyle(
                      fontSize: 22,
                      fontWeight: FontWeight.w700,
                      letterSpacing: -0.4,
                      color: isDark ? Colors.white : Colors.black87,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'İş akışları, hatırlatıcılar ve operasyonel görevlerin yönetimi.',
                    style: TextStyle(
                      fontSize: 12,
                      color: isDark
                          ? AppleTheme.darkTextSecondary
                          : AppleTheme.lightTextSecondary,
                    ),
                  ),
                ],
              ),
              Row(
                children: [
                  OutlinedButton.icon(
                    onPressed: _loadGorevler,
                    icon: const Icon(CupertinoIcons.refresh, size: 14),
                    label: const Text('Yenile'),
                    style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 12,
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  ElevatedButton.icon(
                    onPressed: _showAddGorevDialog,
                    icon: const Icon(CupertinoIcons.plus, size: 16),
                    label: const Text(
                      'Yeni Görev',
                      style: TextStyle(fontWeight: FontWeight.w600),
                    ),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppleTheme.appleBlue,
                      foregroundColor: Colors.white,
                      elevation: 0,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 18,
                        vertical: 14,
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 20),

          // Kanban 3 Columns
          Expanded(
            child: _isLoading
                ? const Center(
                    child: CircularProgressIndicator(
                      color: AppleTheme.appleBlue,
                    ),
                  )
                : Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Expanded(
                        child: _buildKanbanColumn(
                          'Bekleyenler',
                          bekleyenler,
                          AppleTheme.appleOrange,
                          isDark,
                          nextStatus: 'Devam Ediyor',
                        ),
                      ),
                      const SizedBox(width: 16),
                      Expanded(
                        child: _buildKanbanColumn(
                          'Devam Edenler',
                          devamEdenler,
                          AppleTheme.appleBlue,
                          isDark,
                          nextStatus: 'Tamamlandı',
                        ),
                      ),
                      const SizedBox(width: 16),
                      Expanded(
                        child: _buildKanbanColumn(
                          'Tamamlananlar',
                          tamamlananlar,
                          AppleTheme.appleGreen,
                          isDark,
                          nextStatus: null,
                        ),
                      ),
                    ],
                  ),
          ),
        ],
      ),
    );
  }

  Widget _buildKanbanColumn(
    String title,
    List<Gorev> items,
    Color accentColor,
    bool isDark, {
    String? nextStatus,
  }) {
    return Container(
      decoration: BoxDecoration(
        color: isDark
            ? AppleTheme.darkCard.withOpacity(0.6)
            : AppleTheme.lightCard.withOpacity(0.6),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: accentColor.withOpacity(0.2)),
      ),
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                children: [
                  Container(
                    width: 10,
                    height: 10,
                    decoration: BoxDecoration(
                      color: accentColor,
                      shape: BoxShape.circle,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    title,
                    style: const TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: 15,
                    ),
                  ),
                ],
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                decoration: BoxDecoration(
                  color: accentColor.withOpacity(0.15),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  '${items.length}',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: accentColor,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          const Divider(height: 1),
          const SizedBox(height: 12),

          Expanded(
            child: items.isEmpty
                ? Center(
                    child: Text(
                      'Görev yok',
                      style: TextStyle(
                        color: Colors.grey.withOpacity(0.6),
                        fontSize: 12,
                      ),
                    ),
                  )
                : ListView.separated(
                    itemCount: items.length,
                    separatorBuilder: (_, __) => const SizedBox(height: 10),
                    itemBuilder: (context, i) {
                      final g = items[i];
                      final isHigh =
                          g.oncelik == 'Yüksek' || g.oncelik == 'Acil';

                      return Container(
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: isDark
                              ? AppleTheme.darkCard
                              : AppleTheme.lightCard,
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(
                            color: isDark
                                ? AppleTheme.darkBorder
                                : AppleTheme.lightBorder,
                          ),
                          boxShadow: [
                            BoxShadow(
                              color: Colors.black.withOpacity(0.04),
                              blurRadius: 6,
                              offset: const Offset(0, 2),
                            ),
                          ],
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Expanded(
                                  child: Text(
                                    g.baslik,
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w700,
                                      fontSize: 13,
                                    ),
                                  ),
                                ),
                                if (isHigh)
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 6,
                                      vertical: 2,
                                    ),
                                    decoration: BoxDecoration(
                                      color: AppleTheme.appleRed.withOpacity(
                                        0.15,
                                      ),
                                      borderRadius: BorderRadius.circular(4),
                                    ),
                                    child: const Text(
                                      'ACİL',
                                      style: TextStyle(
                                        fontSize: 9,
                                        fontWeight: FontWeight.w700,
                                        color: AppleTheme.appleRed,
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                            if (g.aciklama.isNotEmpty) ...[
                              const SizedBox(height: 6),
                              Text(
                                g.aciklama,
                                style: const TextStyle(
                                  fontSize: 11,
                                  color: Colors.grey,
                                ),
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ],
                            const SizedBox(height: 10),
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                if (g.bitisTarihi != null)
                                  Row(
                                    children: [
                                      const Icon(
                                        CupertinoIcons.clock,
                                        size: 11,
                                        color: Colors.grey,
                                      ),
                                      const SizedBox(width: 4),
                                      Text(
                                        dateFormat.format(g.bitisTarihi!),
                                        style: const TextStyle(
                                          fontSize: 10,
                                          color: Colors.grey,
                                        ),
                                      ),
                                    ],
                                  )
                                else
                                  const SizedBox.shrink(),
                                Row(
                                  children: [
                                    if (nextStatus != null)
                                      IconButton(
                                        icon: const Icon(
                                          CupertinoIcons
                                              .arrow_right_circle_fill,
                                          size: 18,
                                          color: AppleTheme.appleBlue,
                                        ),
                                        tooltip: 'İlerlet: $nextStatus',
                                        padding: EdgeInsets.zero,
                                        constraints: const BoxConstraints(),
                                        onPressed: () async {
                                          await SupabaseService()
                                              .updateGorevDurum(
                                                g.id,
                                                nextStatus,
                                              );
                                          _loadGorevler();
                                        },
                                      ),
                                    const SizedBox(width: 8),
                                    IconButton(
                                      icon: const Icon(
                                        CupertinoIcons.trash,
                                        size: 14,
                                        color: Colors.grey,
                                      ),
                                      tooltip: 'Sil',
                                      padding: EdgeInsets.zero,
                                      constraints: const BoxConstraints(),
                                      onPressed: () async {
                                        await SupabaseService().deleteGorev(
                                          g.id,
                                        );
                                        _loadGorevler();
                                      },
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ],
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}
