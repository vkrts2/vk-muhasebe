import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

/// Masaüstü ThemeService.cs ile birebir eşleşen 6 tema türü
enum AppThemeType {
  modernSaas,
  obsidianGlow,
  cupertinoGlass,
  ideProfessional,
  pane,
  rivet,
}

class AppThemePalette {
  final AppThemeType type;
  final String displayName;
  final String description;
  final Color primary;
  final Color background;
  final Color surface;
  final Color panelColor;
  final Color solidPanelColor;
  final Color sidebarColor;
  final Color text;
  final Color secondaryText;
  final Color borderColor;
  final List<Color> fluidGradient;
  final List<Color> wallpaperGradient;
  final double controlCorner;
  final double cardCorner;
  final double layoutPadding;
  final Color statusBarColor;
  final Color statusBarTextColor;

  const AppThemePalette({
    required this.type,
    required this.displayName,
    required this.description,
    required this.primary,
    required this.background,
    required this.surface,
    required this.panelColor,
    required this.solidPanelColor,
    required this.sidebarColor,
    required this.text,
    required this.secondaryText,
    required this.borderColor,
    required this.fluidGradient,
    required this.wallpaperGradient,
    required this.controlCorner,
    required this.cardCorner,
    required this.layoutPadding,
    required this.statusBarColor,
    required this.statusBarTextColor,
  });

  bool get isDarkPrimary => type == AppThemeType.rivet;
  Color get primaryForeground => isDarkPrimary ? const Color(0xFF050507) : Colors.white;
}

class AppThemeService {
  static final AppThemeService _instance = AppThemeService._internal();
  factory AppThemeService() => _instance;
  AppThemeService._internal();

  final ValueNotifier<AppThemeType> themeNotifier =
      ValueNotifier<AppThemeType>(AppThemeType.modernSaas);

  AppThemeType get currentType => themeNotifier.value;
  AppThemePalette get current => paletteFor(themeNotifier.value);

  bool get isStandardLayout =>
      currentType == AppThemeType.modernSaas ||
      currentType == AppThemeType.obsidianGlow ||
      currentType == AppThemeType.cupertinoGlass;

  bool get isIdeLayout => currentType == AppThemeType.ideProfessional;
  bool get isPaneLayout => currentType == AppThemeType.pane;
  bool get isRivetLayout => currentType == AppThemeType.rivet;

  void setTheme(AppThemeType type) {
    if (themeNotifier.value != type) {
      themeNotifier.value = type;
    }
  }

  void setThemeByDisplayName(String name) {
    for (final p in allPalettes) {
      if (p.displayName == name) {
        setTheme(p.type);
        return;
      }
    }
  }

  static const List<AppThemePalette> allPalettes = [
    AppThemePalette(
      type: AppThemeType.modernSaas,
      displayName: 'Standart (Orijinal)',
      description: 'Mevcut klasik tasarım ve nötr koyu mod.',
      primary: Color(0xFF0061FF),
      background: Color(0xFF0A0A0A),
      surface: Color(0xFF0A0A0A),
      panelColor: Color(0xFF161616),
      solidPanelColor: Color(0xFF0A0A0A),
      sidebarColor: Color(0xFF0F0F0F),
      text: Color(0xFFFFFFFF),
      secondaryText: Color(0xFFAAAAAA),
      borderColor: Color(0x1FFFFFFF),
      fluidGradient: [Color(0xFF0061FF), Color(0xFF60A5FA)],
      wallpaperGradient: [Color(0xFF0A0A0A), Color(0xFF0A0A0A)],
      controlCorner: 8,
      cardCorner: 16,
      layoutPadding: 16,
      statusBarColor: Color(0xFF007ACC),
      statusBarTextColor: Color(0xFFFFFFFF),
    ),
    AppThemePalette(
      type: AppThemeType.obsidianGlow,
      displayName: 'Obsidian Glow',
      description: 'Koyu obsidyen, neon turkuaz & çivit lüksü.',
      primary: Color(0xFF00E5FF),
      background: Color(0xFF07090E),
      surface: Color(0xFF0D1117),
      panelColor: Color(0xFF0E141E),
      solidPanelColor: Color(0xFF131926),
      sidebarColor: Color(0xFF05070B),
      text: Color(0xFFF0F6FC),
      secondaryText: Color(0xFF8B949E),
      borderColor: Color(0x5500E5FF),
      fluidGradient: [Color(0xFF00E5FF), Color(0xFF6366F1)],
      wallpaperGradient: [Color(0xFF07090E), Color(0xFF07090E)],
      controlCorner: 10,
      cardCorner: 18,
      layoutPadding: 16,
      statusBarColor: Color(0xFF0D1117),
      statusBarTextColor: Color(0xFF00E5FF),
    ),
    AppThemePalette(
      type: AppThemeType.cupertinoGlass,
      displayName: 'Cupertino Glass',
      description: 'Apple macOS buzlu akrilik cam & safir mavi.',
      primary: Color(0xFF0A84FF),
      background: Color(0xE60B1220),
      surface: Color(0x8C0F172A),
      panelColor: Color(0x731E293B),
      solidPanelColor: Color(0xB3131F33),
      sidebarColor: Color(0x990A101D),
      text: Color(0xFFF8FAFC),
      secondaryText: Color(0xFF94A3B8),
      borderColor: Color(0x4538BDF8),
      fluidGradient: [Color(0xFF0A84FF), Color(0xFF38BDF8)],
      wallpaperGradient: [Color(0xFF0B1220), Color(0xFF0F172A)],
      controlCorner: 14,
      cardCorner: 22,
      layoutPadding: 18,
      statusBarColor: Color(0x990A101D),
      statusBarTextColor: Color(0xFFF8FAFC),
    ),
    AppThemePalette(
      type: AppThemeType.ideProfessional,
      displayName: 'IDE Profesyonel',
      description: 'Teknik ve odaklanmış VS Code yapısı.',
      primary: Color(0xFF007ACC),
      background: Color(0xFF1E1E1E),
      surface: Color(0xFF252526),
      panelColor: Color(0xFF252526),
      solidPanelColor: Color(0xFF1E1E1E),
      sidebarColor: Color(0xFF333333),
      text: Color(0xFFFFFFFF),
      secondaryText: Color(0xFF858585),
      borderColor: Color(0x25FFFFFF),
      fluidGradient: [Color(0xFF007ACC), Color(0xFF0098FF)],
      wallpaperGradient: [Color(0xFF1E1E1E), Color(0xFF1E1E1E)],
      controlCorner: 0,
      cardCorner: 4,
      layoutPadding: 8,
      statusBarColor: Color(0xFF007ACC),
      statusBarTextColor: Color(0xFFFFFFFF),
    ),
    AppThemePalette(
      type: AppThemeType.pane,
      displayName: 'Pane (Liquid Glass)',
      description: 'Yarı saydam sıvı cam & ambient wallpaper.',
      primary: Color(0xFF3B82F6),
      background: Color(0xFF090B11),
      surface: Color(0xFF101522),
      panelColor: Color(0xFF141B2D),
      solidPanelColor: Color(0xFF192238),
      sidebarColor: Color(0xFF0C101A),
      text: Color(0xFFF8FAFC),
      secondaryText: Color(0xFF94A3B8),
      borderColor: Color(0x303B82F6),
      fluidGradient: [Color(0xFF3B82F6), Color(0xFF60A5FA), Color(0xFF38BDF8)],
      wallpaperGradient: [Color(0xFF070A12), Color(0xFF0B101C), Color(0xFF0E1424)],
      controlCorner: 12,
      cardCorner: 20,
      layoutPadding: 18,
      statusBarColor: Color(0xFF101522),
      statusBarTextColor: Color(0xFF94A3B8),
    ),
    AppThemePalette(
      type: AppThemeType.rivet,
      displayName: 'Rivet (Black & Neon)',
      description: 'Obsidyen siyah (#050507), neon lime fintech.',
      primary: Color(0xFFD4FF00),
      background: Color(0xFF050507),
      surface: Color(0xFF08090E),
      panelColor: Color(0xFF0E1017),
      solidPanelColor: Color(0xFF131620),
      sidebarColor: Color(0xFF07080C),
      text: Color(0xFFFFFFFF),
      secondaryText: Color(0xFF8E8E93),
      borderColor: Color(0x25FFFFFF),
      fluidGradient: [Color(0xFFD4FF00), Color(0xFFA3E635), Color(0xFF10B981)],
      wallpaperGradient: [Color(0xFF050507), Color(0xFF050507)],
      controlCorner: 8,
      cardCorner: 14,
      layoutPadding: 16,
      statusBarColor: Color(0xFF08090E),
      statusBarTextColor: Color(0xFFD4FF00),
    ),
  ];

  static AppThemePalette paletteFor(AppThemeType type) {
    return allPalettes.firstWhere(
      (p) => p.type == type,
      orElse: () => allPalettes.first,
    );
  }

  ThemeData toThemeData([AppThemeType? type]) {
    final p = paletteFor(type ?? currentType);
    final base = ThemeData.dark(useMaterial3: true);
    return base.copyWith(
      brightness: Brightness.dark,
      primaryColor: p.primary,
      scaffoldBackgroundColor: p.background,
      canvasColor: p.panelColor,
      cardColor: p.panelColor,
      dividerColor: p.borderColor,
      textTheme: GoogleFonts.interTextTheme(base.textTheme).apply(
        bodyColor: p.text,
        displayColor: p.text,
      ),
      colorScheme: ColorScheme.dark(
        primary: p.primary,
        onPrimary: p.primaryForeground,
        secondary: p.fluidGradient.last,
        surface: p.panelColor,
        onSurface: p.text,
        outline: p.borderColor,
      ),
      cardTheme: CardThemeData(
        color: p.panelColor,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(p.cardCorner),
          side: BorderSide(color: p.borderColor, width: 1),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: p.solidPanelColor,
        contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(p.controlCorner),
          borderSide: BorderSide(color: p.borderColor),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(p.controlCorner),
          borderSide: BorderSide(color: p.borderColor),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(p.controlCorner),
          borderSide: BorderSide(color: p.primary, width: 1.4),
        ),
      ),
    );
  }
}

