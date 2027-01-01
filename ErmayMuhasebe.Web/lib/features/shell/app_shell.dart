import 'dart:async';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';

import '../../core/models/app_models.dart';
import '../../core/services/notification_rule_engine.dart';
import '../../core/services/supabase_service.dart';
import '../../core/services/tcmb_currency_service.dart';
import '../../core/theme/app_theme_service.dart';
import '../araclar/araclar_hub_screen.dart';
import '../auth/login_screen.dart';
import '../auth/year_selection_screen.dart';
import '../ayarlar/ayarlar_screen.dart';
import '../cariler/cariler_screen.dart';
import '../dashboard/dashboard_screen.dart';
import '../faturalar/faturalar_screen.dart';
import '../finans/finans_screen.dart';
import '../gorevler/gorevler_screen.dart';
import '../musteri_takip/musteri_takip_screen.dart';
import '../operasyon/vade_takip_screen.dart';
import '../raporlar/raporlar_screen.dart';
import '../siparis_teklif/siparis_teklif_screen.dart';
import '../stoklar/stoklar_screen.dart';

class AppShell extends StatefulWidget {
  const AppShell({super.key});

  @override
  State<AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<AppShell> {
  int _selectedIndex = 0;
  bool _isPaneOpen = true; // Masaüstü Avalonia SplitView durumu (Açık / Kapalı)
  Timer? _clockTimer;
  DateTime _currentTime = DateTime.now();
  String _usdRate = 'Yükleniyor...';
  String _eurRate = 'Yükleniyor...';

  void _togglePane() {
    setState(() => _isPaneOpen = !_isPaneOpen);
  }

  // Masaüstü Avalonia (MainView.axaml) Sol Menü Listesi (Sırasıyla Birebir)
  final List<_DesktopMenuItem> _menuItems = const [
    _DesktopMenuItem(title: 'Ana Menü', icon: CupertinoIcons.house_fill, index: 0),
    _DesktopMenuItem(title: 'Cari Hesaplar', icon: CupertinoIcons.person_2_fill, index: 1),
    _DesktopMenuItem(title: 'Stok Kartları', icon: CupertinoIcons.archivebox_fill, index: 2),
    _DesktopMenuItem(title: 'Faturalar', icon: CupertinoIcons.doc_text_fill, index: 3),
    _DesktopMenuItem(title: 'Finans', icon: CupertinoIcons.money_dollar_circle_fill, index: 4),
    _DesktopMenuItem(title: 'Vade Takip', icon: CupertinoIcons.calendar_today, index: 5),
    _DesktopMenuItem(title: 'Raporlar', icon: CupertinoIcons.chart_bar_alt_fill, index: 6),
    _DesktopMenuItem(title: 'Siparişler', icon: CupertinoIcons.cart_fill, index: 7),
    _DesktopMenuItem(title: 'Teklifler', icon: CupertinoIcons.tag_fill, index: 8),
    _DesktopMenuItem(title: 'Görev Panosu', icon: CupertinoIcons.square_split_2x1_fill, index: 9),
    _DesktopMenuItem(title: 'Hesap Makinesi', icon: CupertinoIcons.number_square_fill, index: 10),
    _DesktopMenuItem(title: 'Müşteri Takip', icon: CupertinoIcons.person_crop_circle_badge_checkmark, index: 11),
    _DesktopMenuItem(title: 'Araçlar', icon: CupertinoIcons.wrench_fill, index: 12),
    _DesktopMenuItem(title: 'Ayarlar', icon: CupertinoIcons.settings_solid, index: 13),
  ];

  @override
  void initState() {
    super.initState();
    NotificationRuleEngine().runAlertChecks();
    _clockTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) {
        setState(() => _currentTime = DateTime.now());
      }
    });
    TcmbCurrencyService().ratesNotifier.addListener(_onRatesUpdated);
    _loadRates();
  }

  void _onRatesUpdated() {
    final rates = TcmbCurrencyService().ratesNotifier.value;
    if (mounted && rates.isNotEmpty) {
      setState(() {
        final usd = rates.firstWhere((r) => r.kod == 'USD', orElse: () => rates.first);
        final eur = rates.firstWhere((r) => r.kod == 'EUR', orElse: () => rates.first);
        _usdRate = '${usd.alis.toStringAsFixed(2).replaceAll('.', ',')} ₺';
        _eurRate = '${eur.alis.toStringAsFixed(2).replaceAll('.', ',')} ₺';
      });
    }
  }

  @override
  void dispose() {
    TcmbCurrencyService().ratesNotifier.removeListener(_onRatesUpdated);
    _clockTimer?.cancel();
    super.dispose();
  }

  Future<void> _loadRates() async {
    try {
      final rates = await TcmbCurrencyService().fetchTcmbRates();
      if (mounted && rates.isNotEmpty) {
        setState(() {
          final usd = rates.firstWhere((r) => r.kod == 'USD', orElse: () => rates.first);
          final eur = rates.firstWhere((r) => r.kod == 'EUR', orElse: () => rates.first);
          _usdRate = '${usd.alis.toStringAsFixed(2).replaceAll('.', ',')} ₺';
          _eurRate = '${eur.alis.toStringAsFixed(2).replaceAll('.', ',')} ₺';
        });
      }
    } catch (_) {}
  }

  void _navigateTo(int idx, [String? title]) {
    setState(() => _selectedIndex = idx);
  }

  Widget _buildBody() {
    switch (_selectedIndex) {
      case 0:
        return DashboardScreen(onNavigate: _navigateTo);
      case 1:
        return const CarilerScreen();
      case 2:
        return const StoklarScreen();
      case 3:
        return const FaturalarScreen();
      case 4:
        return const FinansScreen();
      case 5:
        return const VadeTakipScreen();
      case 6:
        return const RaporlarScreen();
      case 7:
        return const SiparisTeklifScreen(initialTab: 0);
      case 8:
        return const SiparisTeklifScreen(initialTab: 1);
      case 9:
        return const GorevlerScreen();
      case 10:
        return const _HesapMakinesiScreen();
      case 11:
        return const MusteriTakipScreen();
      case 12:
        return const AraclarHubScreen();
      case 13:
        return const AyarlarScreen();
      default:
        return const DashboardScreen();
    }
  }

  String _currentMenuTitle() {
    final item = _menuItems.firstWhere((m) => m.index == _selectedIndex, orElse: () => _menuItems.first);
    return item.title;
  }

  void _showSpotlightSearch() {
    final p = AppThemeService().current;
    final queryCtrl = TextEditingController();
    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlgState) {
          final q = queryCtrl.text.trim().toLowerCase();
          final filtered = _menuItems
              .where((m) => q.isEmpty || m.title.toLowerCase().contains(q))
              .toList();
          return Dialog(
            backgroundColor: p.panelColor,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(p.cardCorner),
              side: BorderSide(color: p.primary.withValues(alpha: 0.45)),
            ),
            child: Container(
              width: 520,
              padding: const EdgeInsets.all(16),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextField(
                    controller: queryCtrl,
                    autofocus: true,
                    style: TextStyle(color: p.text, fontSize: 14),
                    onChanged: (_) => setDlgState(() {}),
                    onSubmitted: (_) {
                      if (filtered.isNotEmpty) {
                        Navigator.of(ctx).pop();
                        _navigateTo(filtered.first.index);
                      }
                    },
                    decoration: InputDecoration(
                      prefixIcon: Icon(CupertinoIcons.search, color: p.primary, size: 18),
                      hintText: 'Modül veya komut ara... (Örn: Faturalar, Cari, Ayarlar)',
                      hintStyle: TextStyle(color: p.secondaryText, fontSize: 13),
                      suffixText: 'ESC',
                      suffixStyle: TextStyle(color: p.secondaryText, fontSize: 11),
                    ),
                  ),
                  const SizedBox(height: 12),
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxHeight: 320),
                    child: ListView.builder(
                      shrinkWrap: true,
                      itemCount: filtered.length,
                      itemBuilder: (_, idx) {
                        final item = filtered[idx];
                        final isActive = _selectedIndex == item.index;
                        return ListTile(
                          dense: true,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(p.controlCorner),
                          ),
                          tileColor: isActive ? p.primary.withValues(alpha: 0.14) : null,
                          leading: Icon(
                            item.icon,
                            size: 18,
                            color: isActive ? p.primary : p.secondaryText,
                          ),
                          title: Text(
                            item.title,
                            style: TextStyle(
                              color: p.text,
                              fontSize: 13,
                              fontWeight: isActive ? FontWeight.w700 : FontWeight.w500,
                            ),
                          ),
                          trailing: Text(
                            'Modül #${item.index + 1}',
                            style: TextStyle(color: p.secondaryText, fontSize: 11),
                          ),
                          onTap: () {
                            Navigator.of(ctx).pop();
                            _navigateTo(item.index);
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
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<AppThemeType>(
      valueListenable: AppThemeService().themeNotifier,
      builder: (context, themeType, _) {
        final p = AppThemeService.paletteFor(themeType);
        return ValueListenableBuilder<int>(
          valueListenable: SupabaseService().fiscalYearNotifier,
          builder: (context, activeFiscalYear, _) {
            final timeStr = DateFormat('dd.MM.yyyy HH:mm:ss').format(_currentTime);
            return CallbackShortcuts(
              bindings: {
                const SingleActivator(LogicalKeyboardKey.keyK, control: true): _showSpotlightSearch,
                const SingleActivator(LogicalKeyboardKey.keyK, meta: true): _showSpotlightSearch,
                const SingleActivator(LogicalKeyboardKey.f3): _showSpotlightSearch,
                const SingleActivator(LogicalKeyboardKey.f1): () => _navigateTo(1, 'Cari Hesaplar'),
                const SingleActivator(LogicalKeyboardKey.f2): () => _navigateTo(2, 'Stok Kartları'),
                const SingleActivator(LogicalKeyboardKey.f4): () => _navigateTo(3, 'Faturalar'),
                const SingleActivator(LogicalKeyboardKey.f5): () => _navigateTo(4, 'Finans'),
                const SingleActivator(LogicalKeyboardKey.f6): () => _navigateTo(5, 'Vade Takip'),
                const SingleActivator(LogicalKeyboardKey.f7): () => _navigateTo(6, 'Raporlar'),
                const SingleActivator(LogicalKeyboardKey.f8): () => _navigateTo(7, 'Siparişler'),
                const SingleActivator(LogicalKeyboardKey.f9): () => _navigateTo(8, 'Teklifler'),
              },
              child: Focus(
                autofocus: true,
                child: Scaffold(
                  backgroundColor: p.background,
      body: Column(
        children: [
          // 1. MASAÜSTÜ ÜST TITLE BAR & BREADCRUMB
          LayoutBuilder(
            builder: (context, topBarConstraints) {
              final isNarrow = topBarConstraints.maxWidth < 750;
              return Container(
                height: 42,
                color: p.surface,
                padding: const EdgeInsets.symmetric(horizontal: 10),
                child: Row(
                  children: [
                    // Hamburger Toggle Button (SplitView aç/kapa)
                    InkWell(
                      onTap: _togglePane,
                      borderRadius: BorderRadius.circular(p.controlCorner),
                      child: Container(
                        padding: const EdgeInsets.all(6),
                        margin: const EdgeInsets.only(right: 8),
                        child: Icon(
                          _isPaneOpen ? CupertinoIcons.sidebar_left : CupertinoIcons.line_horizontal_3,
                          size: 18,
                          color: p.text,
                        ),
                      ),
                    ),
                    // VK Marka Rozeti
                    Container(
                      width: 26,
                      height: 26,
                      margin: const EdgeInsets.only(right: 8),
                      decoration: BoxDecoration(
                        color: p.primary.withValues(alpha: 0.2),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      alignment: Alignment.center,
                      child: Text(
                        'VK',
                        style: TextStyle(
                          color: p.primary,
                          fontSize: 12,
                          fontWeight: FontWeight.w900,
                          letterSpacing: 1,
                        ),
                      ),
                    ),
                    // Breadcrumb Text
                    Text(
                      isNarrow ? _currentMenuTitle() : 'VK  >  ${_currentMenuTitle()}',
                      style: TextStyle(
                        color: p.text.withValues(alpha: 0.85),
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const Spacer(),

                    // Sağ Üst Kontroller: Spotlight (Ctrl+K), Mali Yıl Değiştir, Bildirim Zili & Çıkış
                    InkWell(
                      onTap: _showSpotlightSearch,
                      borderRadius: BorderRadius.circular(p.controlCorner),
                      child: Container(
                        padding: EdgeInsets.symmetric(horizontal: isNarrow ? 7 : 10, vertical: 5),
                        decoration: BoxDecoration(
                          color: p.solidPanelColor,
                          borderRadius: BorderRadius.circular(p.controlCorner),
                          border: Border.all(color: p.borderColor),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(CupertinoIcons.search, size: 13, color: p.secondaryText),
                            if (!isNarrow) ...[
                              const SizedBox(width: 6),
                              Text(
                                'Hızlı Ara (Ctrl+K)',
                                style: TextStyle(color: p.secondaryText, fontSize: 11),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    InkWell(
                      onTap: () async {
                        final picked = await Navigator.of(context).push<int>(
                          MaterialPageRoute(
                            builder: (_) => const YearSelectionScreen(allowCancelToShell: true),
                          ),
                        );
                        if (picked != null && mounted) setState(() {});
                      },
                      borderRadius: BorderRadius.circular(p.controlCorner),
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                        decoration: BoxDecoration(
                          color: p.primary.withValues(alpha: 0.14),
                          borderRadius: BorderRadius.circular(p.controlCorner),
                          border: Border.all(color: p.primary.withValues(alpha: 0.45)),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(CupertinoIcons.calendar, size: 13, color: p.primary),
                            const SizedBox(width: 5),
                            Text(
                              '$activeFiscalYear',
                              style: TextStyle(
                                color: p.primary,
                                fontSize: 11.5,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(width: 6),
                    ValueListenableBuilder<List<SistemBildirim>>(
                      valueListenable: NotificationRuleEngine().notificationsNotifier,
                      builder: (context, notifs, _) {
                        final hasUnread = notifs.any((n) => !n.okunduMu);
                        return InkWell(
                          onTap: _showNotificationFlyout,
                          child: Container(
                            padding: const EdgeInsets.all(4),
                            margin: const EdgeInsets.only(right: 12),
                            child: Stack(
                              children: [
                                const Icon(CupertinoIcons.bell_fill, size: 16, color: Colors.white70),
                                if (hasUnread)
                                  Positioned(
                                    top: 0,
                                    right: 0,
                                    child: Container(
                                      width: 6,
                                      height: 6,
                                      decoration: const BoxDecoration(
                                        color: Color(0xFFEF4444),
                                        shape: BoxShape.circle,
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        );
                      },
                    ),
                    InkWell(
                      onTap: () {
                        SupabaseService().logout();
                        Navigator.of(context).pushReplacement(
                          MaterialPageRoute(builder: (_) => const LoginScreen()),
                        );
                      },
                      child: const Padding(
                        padding: EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                        child: Icon(CupertinoIcons.square_arrow_right, size: 15, color: Colors.white60),
                      ),
                    ),
                  ],
                ),
              );
            },
          ),

          // 2. ORTA GÖVDE: SOL İNCE FLUENT İKON MENÜSÜ + MODÜL İÇERİĞİ
          Expanded(
            child: Row(
              children: [
                // SOL MASAÜSTÜ GENİŞLEYEBİLEN MENÜ (SplitView)
                AnimatedContainer(
                  duration: const Duration(milliseconds: 220),
                  curve: Curves.easeOutCubic,
                  width: _isPaneOpen
                      ? (themeType == AppThemeType.pane ? 215 : 190)
                      : (themeType == AppThemeType.ideProfessional ? 48 : 56),
                  margin: themeType == AppThemeType.pane
                      ? const EdgeInsets.fromLTRB(8, 8, 0, 8)
                      : EdgeInsets.zero,
                  decoration: BoxDecoration(
                    color: p.sidebarColor,
                    borderRadius: themeType == AppThemeType.pane
                        ? BorderRadius.circular(p.cardCorner)
                        : BorderRadius.zero,
                    border: themeType == AppThemeType.pane
                        ? Border.all(color: p.borderColor, width: 1)
                        : Border(
                            right: BorderSide(color: p.borderColor, width: 1),
                          ),
                  ),
                  child: Column(
                    children: [
                      // Üst Marka Başlığı (Pane / Rivet açıkken)
                      if (_isPaneOpen && (themeType == AppThemeType.pane || themeType == AppThemeType.rivet))
                        Container(
                          padding: const EdgeInsets.fromLTRB(14, 14, 14, 10),
                          child: Row(
                            children: [
                              Container(
                                width: 30,
                                height: 30,
                                decoration: BoxDecoration(
                                  color: p.primary.withValues(alpha: 0.2),
                                  borderRadius: BorderRadius.circular(8),
                                  border: Border.all(color: p.primary.withValues(alpha: 0.4)),
                                ),
                                child: Icon(CupertinoIcons.square_grid_2x2_fill, size: 15, color: p.primary),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text('ERMAY', style: TextStyle(color: p.text, fontSize: 13, fontWeight: FontWeight.w900, letterSpacing: 1.5)),
                                    Text('VK ÖN MUHASEBE', style: TextStyle(color: p.primary, fontSize: 8.5, fontWeight: FontWeight.bold)),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                      Expanded(
                        child: ListView.builder(
                          padding: const EdgeInsets.symmetric(vertical: 4),
                          itemCount: _menuItems.length,
                          itemBuilder: (context, idx) {
                            final item = _menuItems[idx];
                            final isSelected = _selectedIndex == item.index;

                            return Tooltip(
                              message: _isPaneOpen ? '' : item.title,
                              preferBelow: false,
                              waitDuration: const Duration(milliseconds: 300),
                              child: InkWell(
                                onTap: () => _navigateTo(item.index, item.title),
                                child: Container(
                                  height: 42,
                                  padding: EdgeInsets.symmetric(horizontal: _isPaneOpen ? 12 : 0),
                                  decoration: BoxDecoration(
                                    color: isSelected
                                        ? p.primary.withValues(alpha: 0.18)
                                        : Colors.transparent,
                                    border: Border(
                                      left: BorderSide(
                                        color: isSelected ? p.primary : Colors.transparent,
                                        width: 3.5,
                                      ),
                                    ),
                                  ),
                                  child: Row(
                                    mainAxisAlignment: _isPaneOpen ? MainAxisAlignment.start : MainAxisAlignment.center,
                                    children: [
                                      SizedBox(
                                        width: 28,
                                        child: Icon(
                                          item.icon,
                                          size: 18,
                                          color: isSelected ? p.primary : p.text.withValues(alpha: 0.65),
                                        ),
                                      ),
                                      if (_isPaneOpen) ...[
                                        const SizedBox(width: 10),
                                        Expanded(
                                          child: Text(
                                            item.title,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: TextStyle(
                                              color: isSelected ? Colors.white : p.text.withValues(alpha: 0.85),
                                              fontSize: 12.5,
                                              fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
                                            ),
                                          ),
                                        ),
                                      ],
                                    ],
                                  ),
                                ),
                              ),
                            );
                          },
                        ),
                      ),
                      // Alt Kullanıcı / Çıkış Bölümü
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                        decoration: BoxDecoration(
                          border: Border(top: BorderSide(color: p.borderColor.withValues(alpha: 0.5))),
                        ),
                        child: _isPaneOpen
                            ? Row(
                                children: [
                                  CircleAvatar(
                                    radius: 13,
                                    backgroundColor: p.primary.withValues(alpha: 0.25),
                                    child: Text('VK', style: TextStyle(color: p.primary, fontSize: 10, fontWeight: FontWeight.bold)),
                                  ),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Text(
                                          SupabaseService().currentUsername.isNotEmpty
                                              ? SupabaseService().currentUsername
                                              : 'Yönetici',
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: TextStyle(color: p.text, fontSize: 11.5, fontWeight: FontWeight.w600),
                                        ),
                                        const Text('Online', style: TextStyle(color: Colors.greenAccent, fontSize: 9.5)),
                                      ],
                                    ),
                                  ),
                                  IconButton(
                                    icon: const Icon(CupertinoIcons.square_arrow_right, size: 16, color: Color(0xFFEF4444)),
                                    tooltip: 'Çıkış Yap',
                                    onPressed: () {
                                      SupabaseService().logout();
                                      Navigator.of(context).pushReplacement(
                                        MaterialPageRoute(builder: (_) => const LoginScreen()),
                                      );
                                    },
                                  ),
                                ],
                              )
                            : IconButton(
                                icon: const Icon(CupertinoIcons.square_arrow_right, size: 18, color: Color(0xFFEF4444)),
                                tooltip: 'Çıkış Yap',
                                onPressed: () {
                                  SupabaseService().logout();
                                  Navigator.of(context).pushReplacement(
                                    MaterialPageRoute(builder: (_) => const LoginScreen()),
                                  );
                                },
                              ),
                      ),
                    ],
                  ),
                ),

                // SAĞ TARAFTA MODÜLÜN KENDİSİ
                Expanded(
                  child: Container(
                    decoration: BoxDecoration(
                      gradient: p.wallpaperGradient.length > 1
                          ? LinearGradient(
                              begin: Alignment.topLeft,
                              end: Alignment.bottomRight,
                              colors: p.wallpaperGradient,
                            )
                          : null,
                      color: p.wallpaperGradient.length <= 1 ? p.background : null,
                    ),
                    child: _buildBody(),
                  ),
                ),
              ],
            ),
          ),

          // 3. MASAÜSTÜ EN ALT DURUM ÇUBUĞU (Masaüstü Avalonia IDE #007acc Mavi Bar 1:1)
          Container(
            height: 30,
            decoration: const BoxDecoration(
              color: Color(0xFF007ACC), // Masaüstü Avalonia IDE Mavi Bar (#007acc)
            ),
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Row(
              children: [
                // SOL: Döviz Kuru, Aktif Mali Yıl
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(CupertinoIcons.money_dollar, size: 14, color: Colors.white),
                    const SizedBox(width: 5),
                    Text(
                      'USD: $_usdRate | EUR: $_eurRate',
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(width: 14),
                    const Text('|', style: TextStyle(color: Colors.white60, fontSize: 11)),
                    const SizedBox(width: 14),
                    const Icon(CupertinoIcons.calendar, size: 13, color: Colors.white),
                    const SizedBox(width: 5),
                    Text(
                      'Çalışma Yılı: $activeFiscalYear',
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),

                const Spacer(),

                // ORTA: Canlı Tarih ve Saat
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(CupertinoIcons.time, size: 13, color: Colors.white),
                    const SizedBox(width: 5),
                    Text(
                      timeStr,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),

                const Spacer(),

                // SAĞ: Kullanıcı Adı, İnternet Durumu ve Bulut Eşitleme
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(CupertinoIcons.person_fill, size: 13, color: Colors.white),
                    const SizedBox(width: 5),
                    Text(
                      SupabaseService().currentUsername.isNotEmpty
                          ? SupabaseService().currentUsername
                          : 'admin',
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(width: 14),
                    const Text('|', style: TextStyle(color: Colors.white60, fontSize: 11)),
                    const SizedBox(width: 14),
                    Container(
                      width: 8,
                      height: 8,
                      decoration: const BoxDecoration(
                        color: Color(0xFF22C55E),
                        shape: BoxShape.circle,
                      ),
                    ),
                    const SizedBox(width: 5),
                    const Text(
                      'Çevrimiçi',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(width: 14),
                    const Text('|', style: TextStyle(color: Colors.white60, fontSize: 11)),
                    const SizedBox(width: 14),
                    const Icon(CupertinoIcons.cloud_fill, size: 13, color: Colors.white),
                    const SizedBox(width: 5),
                    const Text(
                      'Canlı (Bulut)',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 11,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
                ),
              ),
            );
          },
        );
      },
    );
  }

  void _showNotificationFlyout() {
    final engine = NotificationRuleEngine();
    showDialog(
      context: context,
      barrierColor: Colors.transparent,
      builder: (ctx) => Stack(
        children: [
          Positioned(
            top: 45,
            right: 20,
            child: Material(
              color: Colors.transparent,
              child: Container(
                width: 340,
                constraints: const BoxConstraints(maxHeight: 400),
                decoration: BoxDecoration(
                  color: const Color(0xFF161B22),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: Colors.white24, width: 1.5),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.7),
                      blurRadius: 25,
                      offset: const Offset(0, 10),
                    ),
                  ],
                ),
                padding: const EdgeInsets.all(15),
                child: ValueListenableBuilder<List<SistemBildirim>>(
                  valueListenable: engine.notificationsNotifier,
                  builder: (context, notifs, _) {
                    return Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            const Text(
                              'Bildirimler',
                              style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 14),
                            ),
                            Row(
                              children: [
                                IconButton(
                                  onPressed: () => engine.markAllAsRead(),
                                  icon: const Icon(CupertinoIcons.mail, size: 16, color: Color(0xFF6366F1)),
                                  tooltip: 'Tümünü Okundu İşaretle',
                                  constraints: const BoxConstraints(minWidth: 28, minHeight: 28),
                                  padding: EdgeInsets.zero,
                                ),
                                IconButton(
                                  onPressed: () => engine.clearNotifications(),
                                  icon: const Icon(CupertinoIcons.trash, size: 16, color: Color(0xFFEF4444)),
                                  tooltip: 'Tümünü Temizle',
                                  constraints: const BoxConstraints(minWidth: 28, minHeight: 28),
                                  padding: EdgeInsets.zero,
                                ),
                              ],
                            ),
                          ],
                        ),
                        const Divider(color: Colors.white24, height: 16),
                        if (notifs.isEmpty)
                          const Padding(
                            padding: EdgeInsets.symmetric(vertical: 30),
                            child: Text('Yeni bildirim bulunmuyor.', style: TextStyle(color: Colors.grey, fontSize: 12)),
                          )
                        else
                          Flexible(
                            child: ListView.separated(
                              shrinkWrap: true,
                              itemCount: notifs.length,
                              separatorBuilder: (_, __) => Divider(height: 1, color: Colors.white.withValues(alpha: 0.1)),
                              itemBuilder: (context, idx) {
                                final n = notifs[idx];
                                return InkWell(
                                  onTap: () {
                                    engine.markAsRead(n.id);
                                    Navigator.of(ctx).pop();
                                    setState(() => _selectedIndex = n.hedefSayfaIndex);
                                  },
                                  child: Padding(
                                    padding: const EdgeInsets.symmetric(vertical: 8),
                                    child: Row(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Container(
                                          margin: const EdgeInsets.only(top: 4),
                                          width: 8,
                                          height: 8,
                                          decoration: BoxDecoration(
                                            color: n.okunduMu ? Colors.transparent : const Color(0xFFF59E0B),
                                            shape: BoxShape.circle,
                                          ),
                                        ),
                                        const SizedBox(width: 10),
                                        Expanded(
                                          child: Column(
                                            crossAxisAlignment: CrossAxisAlignment.start,
                                            children: [
                                              Text(n.baslik, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 12)),
                                              const SizedBox(height: 2),
                                              Text(n.mesaj, style: const TextStyle(color: Colors.white70, fontSize: 11)),
                                            ],
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                );
                              },
                            ),
                          ),
                      ],
                    );
                  },
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _DesktopMenuItem {
  final String title;
  final IconData icon;
  final int index;
  const _DesktopMenuItem({required this.title, required this.icon, required this.index});
}

// MASAÜSTÜ BİREBİR KLONU: Maliyet Hesaplama / Hesap Makinesi Görünümü (MaliyetHesaplamaView.axaml)
class _HesapMakinesiScreen extends StatefulWidget {
  const _HesapMakinesiScreen();

  @override
  State<_HesapMakinesiScreen> createState() => _HesapMakinesiScreenState();
}

class _HesapMakinesiScreenState extends State<_HesapMakinesiScreen> {
  // 1. Bölüm: Toplam KG
  final _grCtrl = TextEditingController(text: '0');
  final _enCtrl = TextEditingController(text: '160');
  final _sarimCtrl = TextEditingController(text: '0');
  String _toplamKgSonuc = '0,00 KG';

  // 2. Bölüm: Top Fiyatı
  final _toplamKgCtrl = TextEditingController(text: '0');
  final _kgFiyatiCtrl = TextEditingController(text: '0');
  String _topFiyatiSonuc = '0,00 \$';

  // 3. Bölüm: Metrekare
  final _topBoyCtrl = TextEditingController(text: '0');
  String _metrekareSonuc = '0,00 m²';

  // 4. Bölüm: Birim Metrekare Maliyeti
  final _toplamM2Ctrl = TextEditingController(text: '0');
  final _topFiyatiInputCtrl = TextEditingController(text: '0');
  String _birimMaliyetSonuc = '0,00 \$';

  double _parse(String val) {
    if (val.trim().isEmpty) return 0;
    return double.tryParse(val.replaceAll(',', '.')) ?? 0;
  }

  void _hesaplaKg() {
    final g = _parse(_grCtrl.text);
    final e = _parse(_enCtrl.text);
    final s = _parse(_sarimCtrl.text);
    final sonuc = (g * e * s) / 100000.0;
    setState(() {
      _toplamKgSonuc = '${sonuc.toStringAsFixed(2).replaceAll('.', ',')} KG';
      _toplamKgCtrl.text = sonuc.toStringAsFixed(2);
      _topBoyCtrl.text = _sarimCtrl.text;
    });
  }

  void _hesaplaTopFiyati() {
    final kg = _parse(_toplamKgCtrl.text);
    final f = _parse(_kgFiyatiCtrl.text);
    final sonuc = kg * f;
    setState(() {
      _topFiyatiSonuc = '${sonuc.toStringAsFixed(2).replaceAll('.', ',')} \$';
      _topFiyatiInputCtrl.text = sonuc.toStringAsFixed(2);
    });
  }

  void _hesaplaMetrekare() {
    final boy = _parse(_topBoyCtrl.text);
    final sonuc = boy * 1.6;
    setState(() {
      _metrekareSonuc = '${sonuc.toStringAsFixed(2).replaceAll('.', ',')} m²';
      _toplamM2Ctrl.text = sonuc.toStringAsFixed(2);
    });
  }

  void _hesaplaBirimMaliyet() {
    final m2 = _parse(_toplamM2Ctrl.text);
    final f = _parse(_topFiyatiInputCtrl.text);
    if (m2 == 0) {
      setState(() => _birimMaliyetSonuc = '0,00 \$');
      return;
    }
    final sonuc = f / m2;
    setState(() {
      _birimMaliyetSonuc = '${sonuc.toStringAsFixed(2).replaceAll('.', ',')} \$';
    });
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      color: const Color(0xFF0D1117),
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 960),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Başlık
              const Text(
                'Maliyet Hesaplama',
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 20,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 16),

              // 2x2 Izgara (Masaüstü MaliyetHesaplamaView.axaml ile Birebir)
              Expanded(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Sol Kolon
                    Expanded(
                      child: Column(
                        children: [
                          // 1. Toplam KG Hesaplama
                          _buildCalcCard(
                            title: 'Toplam KG Hesaplama',
                            fields: [
                              _buildInputField('Gramaj (gr):', _grCtrl, 'Gramaj girin'),
                              _buildInputField('En (cm):', _enCtrl, 'En girin'),
                              _buildInputField('Sarım (metre):', _sarimCtrl, 'Sarım girin'),
                            ],
                            btnText: 'Hesapla',
                            onBtnTap: _hesaplaKg,
                            resultText: _toplamKgSonuc,
                          ),
                          const SizedBox(height: 14),

                          // 3. Metrekare Hesaplama (160cm en için)
                          _buildCalcCard(
                            title: 'Metrekare Hesaplama (160cm en için)',
                            fields: [
                              _buildInputField('Top Boy (metre):', _topBoyCtrl, 'Top boy girin'),
                            ],
                            btnText: 'Hesapla',
                            onBtnTap: _hesaplaMetrekare,
                            resultText: _metrekareSonuc,
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 14),

                    // Sağ Kolon
                    Expanded(
                      child: Column(
                        children: [
                          // 2. Top Fiyatı Hesaplama
                          _buildCalcCard(
                            title: 'Top Fiyatı Hesaplama',
                            fields: [
                              _buildInputField('Toplam KG:', _toplamKgCtrl, 'Toplam KG girin'),
                              _buildInputField('KG Fiyatı (\$):', _kgFiyatiCtrl, 'KG fiyatı girin'),
                            ],
                            btnText: 'Hesapla',
                            onBtnTap: _hesaplaTopFiyati,
                            resultText: _topFiyatiSonuc,
                          ),
                          const SizedBox(height: 14),

                          // 4. Birim Metrekare Maliyeti Hesaplama
                          _buildCalcCard(
                            title: 'Birim Metrekare Maliyeti Hesaplama',
                            fields: [
                              _buildInputField('Toplam Metrekare:', _toplamM2Ctrl, 'Toplam metrekare girin'),
                              _buildInputField('Top Fiyatı (\$):', _topFiyatiInputCtrl, 'Top fiyatı girin'),
                            ],
                            btnText: 'Hesapla',
                            onBtnTap: _hesaplaBirimMaliyet,
                            resultText: _birimMaliyetSonuc,
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildCalcCard({
    required String title,
    required List<Widget> fields,
    required String btnText,
    required VoidCallback onBtnTap,
    required String resultText,
  }) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: const Color(0xFF161B22),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFF30363D)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(title, style: const TextStyle(color: Colors.white, fontSize: 14, fontWeight: FontWeight.bold)),
          const SizedBox(height: 10),
          ...fields,
          const SizedBox(height: 10),
          ElevatedButton(
            onPressed: onBtnTap,
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFF007AFF),
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(vertical: 10),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
            ),
            child: Text(btnText, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12)),
          ),
          const SizedBox(height: 8),
          Text(
            resultText,
            textAlign: TextAlign.center,
            style: const TextStyle(color: Color(0xFF60A5FA), fontSize: 17, fontWeight: FontWeight.bold),
          ),
        ],
      ),
    );
  }

  Widget _buildInputField(String label, TextEditingController ctrl, String hint) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: const TextStyle(color: Colors.white60, fontSize: 10.5)),
          const SizedBox(height: 3),
          SizedBox(
            height: 32,
            child: TextField(
              controller: ctrl,
              style: const TextStyle(color: Colors.white, fontSize: 11.5),
              decoration: InputDecoration(
                hintText: hint,
                hintStyle: const TextStyle(color: Colors.white24, fontSize: 11),
                filled: true,
                fillColor: const Color(0xFF0D1117),
                isDense: true,
                contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(6),
                  borderSide: const BorderSide(color: Color(0xFF30363D)),
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(6),
                  borderSide: const BorderSide(color: Color(0xFF007AFF)),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
