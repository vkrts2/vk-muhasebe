import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

import '../../core/services/supabase_service.dart';
import '../../core/theme/app_theme_service.dart';
import '../shell/app_shell.dart';
import 'login_screen.dart';

/// Masaüstü YearSelectionView.axaml + YearSelectionViewModel.cs ile birebir uyumlu
/// Mali Yıl Seçim ve Yeni Yıl Açılış Ekranı.
class YearSelectionScreen extends StatefulWidget {
  final bool allowCancelToShell;

  const YearSelectionScreen({
    super.key,
    this.allowCancelToShell = false,
  });

  @override
  State<YearSelectionScreen> createState() => _YearSelectionScreenState();
}

class _YearSelectionScreenState extends State<YearSelectionScreen> {
  List<int> _years = [];
  int _selectedYear = SupabaseService().currentFiscalYear;
  bool _isLoading = true;
  String? _statusMessage;

  @override
  void initState() {
    super.initState();
    _loadYears();
  }

  Future<void> _loadYears() async {
    setState(() => _isLoading = true);
    final list = await SupabaseService().fetchMaliYillar();
    if (!mounted) return;
    setState(() {
      _years = list;
      if (_years.isNotEmpty) {
        if (!_years.contains(_selectedYear)) {
          _selectedYear = _years.first;
        }
      }
      _isLoading = false;
    });
  }

  void _selectAndContinue(int year) {
    SupabaseService().setFiscalYear(year);
    if (widget.allowCancelToShell && Navigator.of(context).canPop()) {
      Navigator.of(context).pop(year);
      return;
    }
    Navigator.of(context).pushReplacement(
      PageRouteBuilder(
        pageBuilder: (_, __, ___) => const AppShell(),
        transitionsBuilder: (_, animation, __, child) =>
            FadeTransition(opacity: animation, child: child),
        transitionDuration: const Duration(milliseconds: 220),
      ),
    );
  }

  Future<void> _showAddYearDialog() async {
    final p = AppThemeService().current;
    final nextYear = (_years.isEmpty ? DateTime.now().year : _years.first) + 1;
    final yearCtrl = TextEditingController(text: nextYear.toString());
    int? sourceYear = _years.isNotEmpty ? _years.first : null;
    bool copyOpeningBalances = true;

    await showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlgState) => AlertDialog(
          backgroundColor: p.panelColor,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(p.cardCorner),
            side: BorderSide(color: p.borderColor),
          ),
          title: Row(
            children: [
              Icon(CupertinoIcons.calendar_badge_plus, color: p.primary, size: 22),
              const SizedBox(width: 10),
              Text(
                'Yeni Mali Yıl Oluştur',
                style: TextStyle(
                  color: p.text,
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
          content: SizedBox(
            width: 380,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'Yeni çalışma yılı için parametreleri belirleyin:',
                  style: TextStyle(color: p.secondaryText, fontSize: 12),
                ),
                const SizedBox(height: 14),
                TextField(
                  controller: yearCtrl,
                  keyboardType: TextInputType.number,
                  style: TextStyle(color: p.text, fontWeight: FontWeight.w600),
                  decoration: const InputDecoration(
                    labelText: 'Hedef Mali Yıl',
                    hintText: 'Örn: 2027',
                  ),
                ),
                if (_years.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  DropdownButtonFormField<int>(
                    value: sourceYear,
                    dropdownColor: p.solidPanelColor,
                    style: TextStyle(color: p.text, fontSize: 13),
                    decoration: const InputDecoration(
                      labelText: 'Kaynak (Devir Alınacak) Yıl',
                    ),
                    items: _years
                        .map((y) => DropdownMenuItem(value: y, child: Text('$y Mali Yılı')))
                        .toList(),
                    onChanged: (v) => setDlgState(() => sourceYear = v),
                  ),
                  const SizedBox(height: 8),
                  CheckboxListTile(
                    contentPadding: EdgeInsets.zero,
                    value: copyOpeningBalances,
                    activeColor: p.primary,
                    title: Text(
                      'Cari ve Kasa/Banka açılış bakiyelerini devret',
                      style: TextStyle(color: p.text, fontSize: 12),
                    ),
                    onChanged: (v) =>
                        setDlgState(() => copyOpeningBalances = v ?? true),
                  ),
                ],
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: Text('İptal', style: TextStyle(color: p.secondaryText)),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: p.primary,
                foregroundColor: p.primaryForeground,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(p.controlCorner),
                ),
              ),
              onPressed: () async {
                final parsed = int.tryParse(yearCtrl.text.trim());
                if (parsed == null || parsed < 2000 || parsed > 2100) return;

                // Veritabanına kalıcı olarak kaydet
                await SupabaseService().saveMaliYil(parsed);

                if (copyOpeningBalances && sourceYear != null && sourceYear != parsed) {
                  await SupabaseService().executeYearRollover(
                    sourceYear: sourceYear!,
                    targetYear: parsed,
                    transferCariler: true,
                    transferStoklar: true,
                    transferKasaBanka: true,
                    transferCekSenet: true,
                  );
                }

                setState(() {
                  if (!_years.contains(parsed)) {
                    _years.insert(0, parsed);
                    _years.sort((a, b) => b.compareTo(a));
                  }
                  _selectedYear = parsed;
                  _statusMessage =
                      '$parsed mali yılı oluşturuldu${copyOpeningBalances && sourceYear != null ? " ($sourceYear devri tamamlandı)" : ""}.';
                });
                Navigator.of(ctx).pop();
              },
              child: const Text('Oluştur ve Seç', style: TextStyle(fontWeight: FontWeight.w700)),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = AppThemeService().current;
    final username = SupabaseService().currentUsername.isNotEmpty
        ? SupabaseService().currentUsername
        : 'Kullanıcı';

    return Scaffold(
      backgroundColor: p.background,
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Container(
            width: 560,
            padding: const EdgeInsets.all(32),
            decoration: BoxDecoration(
              color: p.panelColor,
              borderRadius: BorderRadius.circular(p.cardCorner),
              border: Border.all(color: p.borderColor, width: 1.2),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.45),
                  blurRadius: 28,
                  offset: const Offset(0, 14),
                ),
              ],
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // Header
                Row(
                  children: [
                    Container(
                      width: 44,
                      height: 44,
                      decoration: BoxDecoration(
                        gradient: LinearGradient(colors: p.fluidGradient),
                        borderRadius: BorderRadius.circular(p.controlCorner),
                      ),
                      child: Icon(
                        CupertinoIcons.calendar,
                        color: p.primaryForeground,
                        size: 22,
                      ),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Çalışma Yılı Seçimi',
                            style: TextStyle(
                              color: p.text,
                              fontSize: 20,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            'Aktif Kullanıcı: $username • İşlem yapacağınız mali yılı seçin',
                            style: TextStyle(color: p.secondaryText, fontSize: 12),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      tooltip: 'Yılları Yenile',
                      onPressed: _loadYears,
                      icon: Icon(CupertinoIcons.refresh, color: p.secondaryText, size: 18),
                    ),
                  ],
                ),
                const SizedBox(height: 20),

                if (_statusMessage != null) ...[
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                    margin: const EdgeInsets.only(bottom: 14),
                    decoration: BoxDecoration(
                      color: const Color(0xFF10B981).withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(p.controlCorner),
                      border: Border.all(color: const Color(0xFF10B981).withValues(alpha: 0.4)),
                    ),
                    child: Text(
                      _statusMessage!,
                      style: const TextStyle(color: Color(0xFF34D399), fontSize: 12),
                    ),
                  ),
                ],

                // Year Grid
                if (_isLoading)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 40),
                    child: Center(child: CircularProgressIndicator(strokeWidth: 2)),
                  )
                else if (_years.isEmpty)
                  Container(
                    padding: const EdgeInsets.all(28),
                    decoration: BoxDecoration(
                      color: p.solidPanelColor,
                      borderRadius: BorderRadius.circular(p.cardCorner),
                      border: Border.all(color: p.borderColor),
                    ),
                    child: Column(
                      children: [
                        Icon(CupertinoIcons.calendar_badge_plus, color: p.primary, size: 42),
                        const SizedBox(height: 12),
                        Text(
                          'Tanımlı Mali Yıl Bulunmuyor',
                          style: TextStyle(color: p.text, fontSize: 16, fontWeight: FontWeight.bold),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          'Sistemi kullanmaya başlamak için lütfen ilk çalışma yılınızı oluşturun.',
                          textAlign: TextAlign.center,
                          style: TextStyle(color: p.secondaryText, fontSize: 12),
                        ),
                        const SizedBox(height: 18),
                        ElevatedButton.icon(
                          onPressed: _showAddYearDialog,
                          icon: const Icon(CupertinoIcons.add, size: 16),
                          label: const Text('İlk Mali Yılımı Belirle'),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: p.primary,
                            foregroundColor: p.primaryForeground,
                            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
                          ),
                        ),
                      ],
                    ),
                  )
                else
                  Wrap(
                    spacing: 12,
                    runSpacing: 12,
                    children: _years.map((year) {
                      final isSelected = year == _selectedYear;
                      final isCurrentCalendar = year == DateTime.now().year;
                      return InkWell(
                        onTap: () => setState(() => _selectedYear = year),
                        onDoubleTap: () => _selectAndContinue(year),
                        borderRadius: BorderRadius.circular(p.controlCorner),
                        child: Container(
                          width: 156,
                          padding: const EdgeInsets.all(14),
                          decoration: BoxDecoration(
                            color: isSelected
                                ? p.primary.withValues(alpha: 0.14)
                                : p.solidPanelColor,
                            borderRadius: BorderRadius.circular(p.controlCorner),
                            border: Border.all(
                              color: isSelected ? p.primary : p.borderColor,
                              width: isSelected ? 1.8 : 1,
                            ),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                children: [
                                  Text(
                                    '$year',
                                    style: TextStyle(
                                      color: isSelected ? p.primary : p.text,
                                      fontSize: 20,
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                  if (isSelected)
                                    Icon(
                                      CupertinoIcons.checkmark_circle_fill,
                                      color: p.primary,
                                      size: 18,
                                    ),
                                ],
                              ),
                              const SizedBox(height: 4),
                              Text(
                                isCurrentCalendar ? 'Güncel Mali Yıl' : 'Arşiv / Dönem',
                                style: TextStyle(
                                  color: p.secondaryText,
                                  fontSize: 11,
                                ),
                              ),
                            ],
                          ),
                        ),
                      );
                    }).toList(),
                  ),

                const SizedBox(height: 22),

                // Footer Actions
                Row(
                  children: [
                    if (_years.isNotEmpty) ...[
                      OutlinedButton.icon(
                        onPressed: _showAddYearDialog,
                        icon: const Icon(CupertinoIcons.add, size: 15),
                        label: const Text('Yeni Mali Yıl'),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: p.text,
                          side: BorderSide(color: p.borderColor),
                          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(p.controlCorner),
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                    ],
                    TextButton.icon(
                      onPressed: () {
                        if (widget.allowCancelToShell && Navigator.of(context).canPop()) {
                          Navigator.of(context).pop();
                          return;
                        }
                        Navigator.of(context).pushReplacement(
                          MaterialPageRoute(builder: (_) => const LoginScreen()),
                        );
                      },
                      icon: Icon(
                        widget.allowCancelToShell
                            ? CupertinoIcons.xmark
                            : CupertinoIcons.arrow_left_square,
                        size: 15,
                      ),
                      label: Text(
                        widget.allowCancelToShell ? 'Vazgeç' : 'Kullanıcı Değiştir',
                      ),
                      style: TextButton.styleFrom(foregroundColor: p.secondaryText),
                    ),
                    const Spacer(),
                    if (_years.isNotEmpty)
                      ElevatedButton.icon(
                        onPressed: _isLoading ? null : () => _selectAndContinue(_selectedYear),
                        icon: const Icon(CupertinoIcons.arrow_right_circle_fill, size: 16),
                        label: Text('$_selectedYear Yılı İle Devam Et'),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: p.primary,
                          foregroundColor: p.primaryForeground,
                          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 13),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(p.controlCorner),
                          ),
                        ),
                      ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

