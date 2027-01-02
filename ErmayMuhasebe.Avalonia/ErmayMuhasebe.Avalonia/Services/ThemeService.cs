using Avalonia;
using Avalonia.Controls;
using Avalonia.Media;
using System;
using System.Collections.Generic;

namespace ErmayMuhasebe.Services
{
    public class ThemeService
    {
        public enum AppTheme
        {
            ModernSaaS,         // Standart / Eski Tasarım (Geriye dönük uyumluluk)
            ObsidianGlow,       // Eski Konsept: Obsidian Glow
            CupertinoGlass,     // Eski Konsept: Cupertino Frosted Glass
            IDEProfessional,    // Mevcut Varsayılan: IDE Profesyonel (VS Code Stili)
            Pane,               // Eski Konsept: Pane Liquid Glass
            Rivet,              // Seçenek #03: Rivet Fintech Acid (Pitch Black #050507, Neon Lime #D4FF00)
            WindowsFluentMica,  // Seçenek #01: Windows 11 Fluent Mica (Koyu Mica, #60CDFF)
            TokyoMinimalIndigo, // Seçenek #02: Tokyo Minimal Indigo (Açık Tema, #F8F9FB, #E11D48)
            NotionWorkspace,    // Seçenek #04: Notion Workspace Canvas (Sıcak Antrasit #191919)
            ClassicErpRibbon,   // Seçenek #05: Classic Kurumsal ERP Ribbon (Açık Tema, #E8EDF3, #1E3A8A)
            VisionOsGlass,      // Seçenek #06: VisionOS Spatial Glass (Gece Mavisi Cam & Alt Dock)
            LinearGraphite,     // Seçenek #07: Linear Graphite (Saf Grafit #0B0C0E & 1px Hairline)
            MacOsClearGlassDock,// Seçenek #08: macOS Clear Glass & Sol Yüzen Liquid Glass Dock
            MacOsTahoeDark,     // Seçenek #09: macOS Tahoe 26 Liquid Glass Dark (Yüzen Cam + Koyu Mat HIG Kartlar)
            MacOsSequoiaLiquidGlass, // Yarı Mat Buzlu Cam (macOS Sequoia)
            CupertinoAuroraGlass,    // Yarı Mat Kuzey Işığı Cam
            ObsidianOnyxAcrylic,     // Yarı Mat Siyah Oniks Akrilik
            FinderTranslucentPro,    // Yarı Mat Açık Klasik Mac Finder
            ArcticIceMinimal         // Yarı Mat Açık Buzul Cam
        }

        public AppTheme CurrentTheme { get; private set; } = AppTheme.IDEProfessional;
        public bool IsLightTheme => IsThemeLight(CurrentTheme);

        public static bool IsThemeLight(AppTheme theme) =>
            theme == AppTheme.TokyoMinimalIndigo ||
            theme == AppTheme.ClassicErpRibbon ||
            theme == AppTheme.FinderTranslucentPro ||
            theme == AppTheme.ArcticIceMinimal;

        public static bool IsCurrentThemeLight() =>
            Application.Current?.RequestedThemeVariant == global::Avalonia.Styling.ThemeVariant.Light;

        private readonly string _configPath;

        public ThemeService()
        {
            string appDir = System.IO.Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData), "ErmayMuhasebe");
            if (!System.IO.Directory.Exists(appDir))
            {
                try { System.IO.Directory.CreateDirectory(appDir); } catch { }
            }
            _configPath = System.IO.Path.Combine(appDir, "theme_settings.json");

            LoadSettings();
        }

        public event Action<AppTheme>? ThemeChanged;

        private void SaveSettings()
        {
            try
            {
                var json = System.Text.Json.JsonSerializer.Serialize(new { Theme = CurrentTheme.ToString() });
                System.IO.File.WriteAllText(_configPath, json);
            }
            catch { }
        }

        private void LoadSettings()
        {
            try
            {
                if (System.IO.File.Exists(_configPath))
                {
                    string raw = System.IO.File.ReadAllText(_configPath);
                    using var doc = System.Text.Json.JsonDocument.Parse(raw);
                    if (doc.RootElement.TryGetProperty("Theme", out var themeProp))
                    {
                        string? themeStr = themeProp.GetString();
                        if (!string.IsNullOrWhiteSpace(themeStr) &&
                            Enum.TryParse<AppTheme>(themeStr, true, out var parsed) &&
                            Enum.IsDefined(typeof(AppTheme), parsed))
                        {
                            CurrentTheme = parsed;
                            return;
                        }
                    }
                }
            }
            catch { }

            CurrentTheme = AppTheme.IDEProfessional;
            SaveSettings();
        }

        public void SetTheme(AppTheme theme)
        {
            CurrentTheme = theme;
            SaveSettings();
            var app = Application.Current;
            if (app == null)
            {
                ThemeChanged?.Invoke(theme);
                return;
            }

            bool isLight = IsThemeLight(theme);
            app.RequestedThemeVariant = isLight
                ? global::Avalonia.Styling.ThemeVariant.Light
                : global::Avalonia.Styling.ThemeVariant.Dark;

            // Define Theme Variables
            Color primary, background, surface, panelColor, solidPanelColor, sidebarColor, text, secondaryText, borderColor;
            Color accentContrast = Colors.White;
            Color statusBarBg = Color.Parse("#007acc");
            Color statusBarFg = Colors.White;
            LinearGradientBrush fluidGradient;
            IBrush wallpaperBrush;
            double controlCorner, cardCorner, layoutPadding;

            switch (theme)
            {
                case AppTheme.Pane:
                    // Pane Liquid Glass (demo.codeandchill.store/pane - Sıvı Akrilik Cam, Electric Blue, Ambient Wallpaper)
                    primary = Color.Parse("#3B82F6");           // Pane Electric Blue
                    background = Color.Parse("#090B11");        // Tinted Glass Base
                    surface = Color.Parse("#101522");           // Frosted Surface Bar
                    panelColor = Color.Parse("#141B2D");        // Frosted Glass Panel
                    solidPanelColor = Color.Parse("#192238");   // Floating Glass Card
                    sidebarColor = Color.Parse("#0C101A");      // Glass Capsule Sidebar
                    text = Color.Parse("#F8FAFC");              // Crisp Ice White
                    secondaryText = Color.Parse("#94A3B8");     // Muted Blue-Gray
                    borderColor = Color.Parse("#303B82F6");     // Translucent Sapphire Border

                    fluidGradient = new LinearGradientBrush
                    {
                        StartPoint = new RelativePoint(0, 0, RelativeUnit.Relative),
                        EndPoint = new RelativePoint(1, 1, RelativeUnit.Relative),
                        GradientStops = new GradientStops
                        {
                            new GradientStop(Color.Parse("#3B82F6"), 0),
                            new GradientStop(Color.Parse("#60A5FA"), 0.5),
                            new GradientStop(Color.Parse("#38BDF8"), 1)
                        }
                    };
                    wallpaperBrush = new LinearGradientBrush
                    {
                        StartPoint = new RelativePoint(0, 0, RelativeUnit.Relative),
                        EndPoint = new RelativePoint(1, 1, RelativeUnit.Relative),
                        GradientStops = new GradientStops
                        {
                            new GradientStop(Color.Parse("#070A12"), 0.0),
                            new GradientStop(Color.Parse("#0B101C"), 0.45),
                            new GradientStop(Color.Parse("#0E1424"), 1.0)
                        }
                    };
                    controlCorner = 12;
                    cardCorner = 20;
                    layoutPadding = 18;
                    break;

                case AppTheme.Rivet:
                    // Rivet Fintech Acid (Pitch Black #050507, Neon Lime #D4FF00)
                    primary = Color.Parse("#D4FF00");
                    background = Color.Parse("#050507");
                    surface = Color.Parse("#08090E");
                    panelColor = Color.Parse("#0C0D12");
                    solidPanelColor = Color.Parse("#12141C");
                    sidebarColor = Color.Parse("#0C0D12");
                    text = Color.Parse("#FFFFFF");
                    secondaryText = Color.Parse("#8E8E93");
                    borderColor = Color.Parse("#222530");
                    accentContrast = Color.Parse("#050507");
                    statusBarBg = Color.Parse("#07080C");
                    statusBarFg = Color.Parse("#E2E8F0");

                    fluidGradient = new LinearGradientBrush
                    {
                        StartPoint = new RelativePoint(0, 0, RelativeUnit.Relative),
                        EndPoint = new RelativePoint(1, 1, RelativeUnit.Relative),
                        GradientStops = new GradientStops
                        {
                            new GradientStop(Color.Parse("#D4FF00"), 0),
                            new GradientStop(Color.Parse("#A3E635"), 0.6),
                            new GradientStop(Color.Parse("#10B981"), 1)
                        }
                    };
                    wallpaperBrush = new SolidColorBrush(Color.Parse("#050507"));
                    controlCorner = 8;
                    cardCorner = 14;
                    layoutPadding = 16;
                    break;

                case AppTheme.WindowsFluentMica:
                    // Windows 11 Fluent Mica
                    primary = Color.Parse("#60CDFF");
                    background = Color.Parse("#1C1D20");
                    surface = Color.Parse("#202124");
                    panelColor = Color.Parse("#27282C");
                    solidPanelColor = Color.Parse("#202124");
                    sidebarColor = Color.Parse("#23252A");
                    text = Color.Parse("#F3F3F3");
                    secondaryText = Color.Parse("#A1A1AA");
                    borderColor = Color.Parse("#383A40");
                    accentContrast = Color.Parse("#111111");
                    statusBarBg = Color.Parse("#202124");
                    statusBarFg = Color.Parse("#D4D4D8");

                    fluidGradient = new LinearGradientBrush
                    {
                        StartPoint = new RelativePoint(0, 0, RelativeUnit.Relative),
                        EndPoint = new RelativePoint(1, 1, RelativeUnit.Relative),
                        GradientStops = new GradientStops
                        {
                            new GradientStop(Color.Parse("#60CDFF"), 0),
                            new GradientStop(Color.Parse("#2563EB"), 1)
                        }
                    };
                    wallpaperBrush = new SolidColorBrush(background);
                    controlCorner = 6;
                    cardCorner = 10;
                    layoutPadding = 14;
                    break;

                case AppTheme.TokyoMinimalIndigo:
                    // Tokyo Minimal Indigo (Açık Tema - Light)
                    primary = Color.Parse("#E11D48");
                    background = Color.Parse("#F8F9FB");
                    surface = Color.Parse("#FFFFFF");
                    panelColor = Color.Parse("#FFFFFF");
                    solidPanelColor = Color.Parse("#F1F5F9");
                    sidebarColor = Color.Parse("#FFFFFF");
                    text = Color.Parse("#0F172A");
                    secondaryText = Color.Parse("#475569");
                    borderColor = Color.Parse("#CBD5E1");
                    accentContrast = Colors.White;
                    statusBarBg = Color.Parse("#FFFFFF");
                    statusBarFg = Color.Parse("#334155");

                    fluidGradient = new LinearGradientBrush
                    {
                        StartPoint = new RelativePoint(0, 0, RelativeUnit.Relative),
                        EndPoint = new RelativePoint(1, 1, RelativeUnit.Relative),
                        GradientStops = new GradientStops
                        {
                            new GradientStop(Color.Parse("#1E293B"), 0),
                            new GradientStop(Color.Parse("#E11D48"), 1)
                        }
                    };
                    wallpaperBrush = new SolidColorBrush(background);
                    controlCorner = 6;
                    cardCorner = 8;
                    layoutPadding = 16;
                    break;

                case AppTheme.NotionWorkspace:
                    // Notion Workspace Canvas (Sıcak Antrasit)
                    primary = Color.Parse("#60A5FA");
                    background = Color.Parse("#191919");
                    surface = Color.Parse("#202020");
                    panelColor = Color.Parse("#232323");
                    solidPanelColor = Color.Parse("#1E1E1E");
                    sidebarColor = Color.Parse("#202020");
                    text = Color.Parse("#E7E5E4");
                    secondaryText = Color.Parse("#A8A29E");
                    borderColor = Color.Parse("#2F2F2F");
                    accentContrast = Color.Parse("#111827");
                    statusBarBg = Color.Parse("#1E1E1E");
                    statusBarFg = Color.Parse("#A8A29E");

                    fluidGradient = new LinearGradientBrush
                    {
                        StartPoint = new RelativePoint(0, 0, RelativeUnit.Relative),
                        EndPoint = new RelativePoint(1, 1, RelativeUnit.Relative),
                        GradientStops = new GradientStops
                        {
                            new GradientStop(Color.Parse("#3B82F6"), 0),
                            new GradientStop(Color.Parse("#60A5FA"), 1)
                        }
                    };
                    wallpaperBrush = new SolidColorBrush(background);
                    controlCorner = 6;
                    cardCorner = 8;
                    layoutPadding = 16;
                    break;

                case AppTheme.ClassicErpRibbon:
                    // Classic Kurumsal ERP Ribbon (Yarı Saydam Buzlu Cam + Kalın Yazı)
                    primary = Color.Parse("#1E3A8A");
                    background = Color.Parse("#5E9FB4CC");
                    surface = Color.Parse("#7AE2E8F0");
                    panelColor = Color.Parse("#8CEEF2F7");
                    solidPanelColor = Color.Parse("#D8E2E8F0");
                    sidebarColor = Color.Parse("#7ADCE4EE");
                    text = Color.Parse("#090D16");
                    secondaryText = Color.Parse("#1E293B");
                    borderColor = Color.Parse("#4D1E3A8A");
                    accentContrast = Colors.White;
                    statusBarBg = Color.Parse("#CC1E3A8A");
                    statusBarFg = Colors.White;

                    fluidGradient = new LinearGradientBrush
                    {
                        StartPoint = new RelativePoint(0, 0, RelativeUnit.Relative),
                        EndPoint = new RelativePoint(1, 1, RelativeUnit.Relative),
                        GradientStops = new GradientStops
                        {
                            new GradientStop(Color.Parse("#1E3A8A"), 0),
                            new GradientStop(Color.Parse("#2563EB"), 1)
                        }
                    };
                    wallpaperBrush = new LinearGradientBrush
                    {
                        StartPoint = new RelativePoint(0, 0, RelativeUnit.Relative),
                        EndPoint = new RelativePoint(1, 1, RelativeUnit.Relative),
                        GradientStops = new GradientStops
                        {
                            new GradientStop(Color.Parse("#85C8D6E6"), 0.0),
                            new GradientStop(Color.Parse("#94DCE6F2"), 1.0)
                        }
                    };
                    controlCorner = 5;
                    cardCorner = 6;
                    layoutPadding = 12;
                    break;

                case AppTheme.VisionOsGlass:
                    // VisionOS Spatial Glass (Gece Mavisi Cam & Alt Dock)
                    primary = Color.Parse("#38BDF8");
                    background = Color.Parse("#090E1C");
                    surface = Color.Parse("#B30F172A");
                    panelColor = Color.Parse("#A616223A");
                    solidPanelColor = Color.Parse("#CC111A2E");
                    sidebarColor = Color.Parse("#B30D1426");
                    text = Color.Parse("#F8FAFC");
                    secondaryText = Color.Parse("#94A3B8");
                    borderColor = Color.Parse("#3B60A5FA");
                    accentContrast = Color.Parse("#082F49");
                    statusBarBg = Color.Parse("#800B1222");
                    statusBarFg = Color.Parse("#E2E8F0");

                    fluidGradient = new LinearGradientBrush
                    {
                        StartPoint = new RelativePoint(0, 0, RelativeUnit.Relative),
                        EndPoint = new RelativePoint(1, 1, RelativeUnit.Relative),
                        GradientStops = new GradientStops
                        {
                            new GradientStop(Color.Parse("#38BDF8"), 0),
                            new GradientStop(Color.Parse("#818CF8"), 1)
                        }
                    };
                    wallpaperBrush = new LinearGradientBrush
                    {
                        StartPoint = new RelativePoint(0, 0, RelativeUnit.Relative),
                        EndPoint = new RelativePoint(1, 1, RelativeUnit.Relative),
                        GradientStops = new GradientStops
                        {
                            new GradientStop(Color.Parse("#070B16"), 0.0),
                            new GradientStop(Color.Parse("#132347"), 0.5),
                            new GradientStop(Color.Parse("#090D1A"), 1.0)
                        }
                    };
                    controlCorner = 12;
                    cardCorner = 18;
                    layoutPadding = 16;
                    break;

                case AppTheme.LinearGraphite:
                    // Linear Graphite (Saf Grafit #0B0C0E & 1px Hairline)
                    primary = Color.Parse("#3B82F6");
                    background = Color.Parse("#0B0C0E");
                    surface = Color.Parse("#0D0E11");
                    panelColor = Color.Parse("#0F1116");
                    solidPanelColor = Color.Parse("#13161D");
                    sidebarColor = Color.Parse("#0E1013");
                    text = Color.Parse("#F1F5F9");
                    secondaryText = Color.Parse("#8C95A4");
                    borderColor = Color.Parse("#1F2430");
                    accentContrast = Colors.White;
                    statusBarBg = Color.Parse("#0B0C0E");
                    statusBarFg = Color.Parse("#94A3B8");

                    fluidGradient = new LinearGradientBrush
                    {
                        StartPoint = new RelativePoint(0, 0, RelativeUnit.Relative),
                        EndPoint = new RelativePoint(1, 1, RelativeUnit.Relative),
                        GradientStops = new GradientStops
                        {
                            new GradientStop(Color.Parse("#3B82F6"), 0),
                            new GradientStop(Color.Parse("#60A5FA"), 1)
                        }
                    };
                    wallpaperBrush = new SolidColorBrush(background);
                    controlCorner = 7;
                    cardCorner = 10;
                    layoutPadding = 14;
                    break;

                case AppTheme.MacOsClearGlassDock:
                    // macOS Clear Glass & Sol Yüzen Liquid Glass Dock (Yarı Mat AcrylicBlur)
                    primary = Color.Parse("#0A84FF");
                    background = Color.Parse("#7808101E");
                    surface = Color.Parse("#5E0C1322");
                    panelColor = Color.Parse("#52111C30");
                    solidPanelColor = Color.Parse("#B80F1829");
                    sidebarColor = Color.Parse("#660C1526");
                    text = Color.Parse("#F8FAFC");
                    secondaryText = Color.Parse("#9FB0C7");
                    borderColor = Color.Parse("#387DD3FC");
                    accentContrast = Colors.White;
                    statusBarBg = Color.Parse("#8C0C1322");
                    statusBarFg = Color.Parse("#DBE6F5");

                    fluidGradient = new LinearGradientBrush
                    {
                        StartPoint = new RelativePoint(0, 0, RelativeUnit.Relative),
                        EndPoint = new RelativePoint(1, 1, RelativeUnit.Relative),
                        GradientStops = new GradientStops
                        {
                            new GradientStop(Color.Parse("#0EA5E9"), 0),
                            new GradientStop(Color.Parse("#0A84FF"), 0.55),
                            new GradientStop(Color.Parse("#5E5CE6"), 1)
                        }
                    };
                    wallpaperBrush = new LinearGradientBrush
                    {
                        StartPoint = new RelativePoint(0, 0, RelativeUnit.Relative),
                        EndPoint = new RelativePoint(1, 1, RelativeUnit.Relative),
                        GradientStops = new GradientStops
                        {
                            new GradientStop(Color.Parse("#9E08101E"), 0.0),
                            new GradientStop(Color.Parse("#A80F1E36"), 0.48),
                            new GradientStop(Color.Parse("#9E0B1B2B"), 0.78),
                            new GradientStop(Color.Parse("#A8090F1C"), 1.0)
                        }
                    };
                    controlCorner = 12;
                    cardCorner = 20;
                    layoutPadding = 16;
                    break;

                case AppTheme.MacOsSequoiaLiquidGlass:
                    // macOS Sequoia Liquid Glass (Yarı Mat Gece Mavisi Cam)
                    primary = Color.Parse("#0A84FF");
                    background = Color.Parse("#7A0F172A");
                    surface = Color.Parse("#5E0F172A");
                    panelColor = Color.Parse("#541E293B");
                    solidPanelColor = Color.Parse("#B80F172A");
                    sidebarColor = Color.Parse("#660B1220");
                    text = Color.Parse("#F8FAFC");
                    secondaryText = Color.Parse("#94A3B8");
                    borderColor = Color.Parse("#38FFFFFF");
                    accentContrast = Colors.White;
                    statusBarBg = Color.Parse("#8C0B1220");
                    statusBarFg = Color.Parse("#E2E8F0");

                    fluidGradient = new LinearGradientBrush
                    {
                        StartPoint = new RelativePoint(0, 0, RelativeUnit.Relative),
                        EndPoint = new RelativePoint(1, 1, RelativeUnit.Relative),
                        GradientStops = new GradientStops
                        {
                            new GradientStop(Color.Parse("#0A84FF"), 0),
                            new GradientStop(Color.Parse("#38BDF8"), 1)
                        }
                    };
                    wallpaperBrush = new LinearGradientBrush
                    {
                        StartPoint = new RelativePoint(0, 0, RelativeUnit.Relative),
                        EndPoint = new RelativePoint(1, 1, RelativeUnit.Relative),
                        GradientStops = new GradientStops
                        {
                            new GradientStop(Color.Parse("#9E091122"), 0.0),
                            new GradientStop(Color.Parse("#AD132347"), 0.5),
                            new GradientStop(Color.Parse("#9E070D19"), 1.0)
                        }
                    };
                    controlCorner = 12;
                    cardCorner = 18;
                    layoutPadding = 16;
                    break;

                case AppTheme.CupertinoAuroraGlass:
                    // Cupertino Aurora Glass (Yarı Mat Turkuaz-Mor Kuzey Işığı Cam)
                    primary = Color.Parse("#2DD4BF");
                    background = Color.Parse("#780B1622");
                    surface = Color.Parse("#5E0F172A");
                    panelColor = Color.Parse("#54142638");
                    solidPanelColor = Color.Parse("#B80F1B2B");
                    sidebarColor = Color.Parse("#660B1520");
                    text = Color.Parse("#F8FAFC");
                    secondaryText = Color.Parse("#94A3B8");
                    borderColor = Color.Parse("#3B2DD4BF");
                    accentContrast = Color.Parse("#042F2E");
                    statusBarBg = Color.Parse("#8C0B1520");
                    statusBarFg = Color.Parse("#CCFBF1");

                    fluidGradient = new LinearGradientBrush
                    {
                        StartPoint = new RelativePoint(0, 0, RelativeUnit.Relative),
                        EndPoint = new RelativePoint(1, 1, RelativeUnit.Relative),
                        GradientStops = new GradientStops
                        {
                            new GradientStop(Color.Parse("#2DD4BF"), 0),
                            new GradientStop(Color.Parse("#818CF8"), 1)
                        }
                    };
                    wallpaperBrush = new LinearGradientBrush
                    {
                        StartPoint = new RelativePoint(0, 0, RelativeUnit.Relative),
                        EndPoint = new RelativePoint(1, 1, RelativeUnit.Relative),
                        GradientStops = new GradientStops
                        {
                            new GradientStop(Color.Parse("#9E08222B"), 0.0),
                            new GradientStop(Color.Parse("#A6132136"), 0.5),
                            new GradientStop(Color.Parse("#9E1E1B4B"), 1.0)
                        }
                    };
                    controlCorner = 12;
                    cardCorner = 18;
                    layoutPadding = 16;
                    break;

                case AppTheme.ObsidianOnyxAcrylic:
                    // Obsidian Onyx Acrylic (Yarı Mat Siyah Oniks Akrilik)
                    primary = Color.Parse("#3B82F6");
                    background = Color.Parse("#8209090B");
                    surface = Color.Parse("#66121215");
                    panelColor = Color.Parse("#5C18181B");
                    solidPanelColor = Color.Parse("#C0111114");
                    sidebarColor = Color.Parse("#6609090B");
                    text = Color.Parse("#FAFAFA");
                    secondaryText = Color.Parse("#A1A1AA");
                    borderColor = Color.Parse("#28FFFFFF");
                    accentContrast = Colors.White;
                    statusBarBg = Color.Parse("#9409090B");
                    statusBarFg = Color.Parse("#D4D4D8");

                    fluidGradient = new LinearGradientBrush
                    {
                        StartPoint = new RelativePoint(0, 0, RelativeUnit.Relative),
                        EndPoint = new RelativePoint(1, 1, RelativeUnit.Relative),
                        GradientStops = new GradientStops
                        {
                            new GradientStop(Color.Parse("#3B82F6"), 0),
                            new GradientStop(Color.Parse("#60A5FA"), 1)
                        }
                    };
                    wallpaperBrush = new LinearGradientBrush
                    {
                        StartPoint = new RelativePoint(0, 0, RelativeUnit.Relative),
                        EndPoint = new RelativePoint(1, 1, RelativeUnit.Relative),
                        GradientStops = new GradientStops
                        {
                            new GradientStop(Color.Parse("#AB09090B"), 0.0),
                            new GradientStop(Color.Parse("#B8141418"), 1.0)
                        }
                    };
                    controlCorner = 10;
                    cardCorner = 16;
                    layoutPadding = 16;
                    break;

                case AppTheme.FinderTranslucentPro:
                    // Finder Translucent Pro (Açık Yarı Mat Klasik Mac Finder)
                    primary = Color.Parse("#1D4ED8");
                    background = Color.Parse("#99EEF2F7");
                    surface = Color.Parse("#8CFFFFFF");
                    panelColor = Color.Parse("#96FFFFFF");
                    solidPanelColor = Color.Parse("#DCFFFFFF");
                    sidebarColor = Color.Parse("#85E2E8F0");
                    text = Color.Parse("#090D16");
                    secondaryText = Color.Parse("#1E293B");
                    borderColor = Color.Parse("#3D0F172A");
                    accentContrast = Colors.White;
                    statusBarBg = Color.Parse("#96FFFFFF");
                    statusBarFg = Color.Parse("#0F172A");

                    fluidGradient = new LinearGradientBrush
                    {
                        StartPoint = new RelativePoint(0, 0, RelativeUnit.Relative),
                        EndPoint = new RelativePoint(1, 1, RelativeUnit.Relative),
                        GradientStops = new GradientStops
                        {
                            new GradientStop(Color.Parse("#2563EB"), 0),
                            new GradientStop(Color.Parse("#3B82F6"), 1)
                        }
                    };
                    wallpaperBrush = new LinearGradientBrush
                    {
                        StartPoint = new RelativePoint(0, 0, RelativeUnit.Relative),
                        EndPoint = new RelativePoint(1, 1, RelativeUnit.Relative),
                        GradientStops = new GradientStops
                        {
                            new GradientStop(Color.Parse("#B0E2E8F0"), 0.0),
                            new GradientStop(Color.Parse("#C2F8FAFC"), 1.0)
                        }
                    };
                    controlCorner = 10;
                    cardCorner = 14;
                    layoutPadding = 16;
                    break;

                case AppTheme.ArcticIceMinimal:
                    // Arctic Ice Minimal (Açık Yarı Mat Buzul Cam)
                    primary = Color.Parse("#0369A1");
                    background = Color.Parse("#99E4F2FC");
                    surface = Color.Parse("#8CF0F9FF");
                    panelColor = Color.Parse("#96FFFFFF");
                    solidPanelColor = Color.Parse("#DCFFFFFF");
                    sidebarColor = Color.Parse("#85E0F2FE");
                    text = Color.Parse("#082F49");
                    secondaryText = Color.Parse("#0F3B5C");
                    borderColor = Color.Parse("#C4FFFFFF");
                    accentContrast = Colors.White;
                    statusBarBg = Color.Parse("#96F0F9FF");
                    statusBarFg = Color.Parse("#082F49");

                    fluidGradient = new LinearGradientBrush
                    {
                        StartPoint = new RelativePoint(0, 0, RelativeUnit.Relative),
                        EndPoint = new RelativePoint(1, 1, RelativeUnit.Relative),
                        GradientStops = new GradientStops
                        {
                            new GradientStop(Color.Parse("#0284C7"), 0),
                            new GradientStop(Color.Parse("#38BDF8"), 1)
                        }
                    };
                    wallpaperBrush = new LinearGradientBrush
                    {
                        StartPoint = new RelativePoint(0, 0, RelativeUnit.Relative),
                        EndPoint = new RelativePoint(1, 1, RelativeUnit.Relative),
                        GradientStops = new GradientStops
                        {
                            new GradientStop(Color.Parse("#ADE0F2FE"), 0.0),
                            new GradientStop(Color.Parse("#C0F0F9FF"), 1.0)
                        }
                    };
                    controlCorner = 10;
                    cardCorner = 14;
                    layoutPadding = 16;
                    break;

                case AppTheme.MacOsTahoeDark:
                    // macOS Tahoe 26 Liquid Glass Dark (Yüzen Cam + Koyu Mat HIG Kartlar)
                    primary = Color.Parse("#0A84FF");
                    background = Color.Parse("#0B0E14");
                    surface = Color.Parse("#B81E2330");
                    panelColor = Color.Parse("#1B1E26");
                    solidPanelColor = Color.Parse("#14171F");
                    sidebarColor = Color.Parse("#B31C202C");
                    text = Color.Parse("#F5F7FA");
                    secondaryText = Color.Parse("#9AA6B8");
                    borderColor = Color.Parse("#29FFFFFF");
                    accentContrast = Colors.White;
                    statusBarBg = Color.Parse("#B81E2330");
                    statusBarFg = Color.Parse("#CBD5E1");

                    fluidGradient = new LinearGradientBrush
                    {
                        StartPoint = new RelativePoint(0, 0, RelativeUnit.Relative),
                        EndPoint = new RelativePoint(1, 1, RelativeUnit.Relative),
                        GradientStops = new GradientStops
                        {
                            new GradientStop(Color.Parse("#0A84FF"), 0),
                            new GradientStop(Color.Parse("#5E5CE6"), 1)
                        }
                    };
                    wallpaperBrush = new LinearGradientBrush
                    {
                        StartPoint = new RelativePoint(0, 0, RelativeUnit.Relative),
                        EndPoint = new RelativePoint(1, 1, RelativeUnit.Relative),
                        GradientStops = new GradientStops
                        {
                            new GradientStop(Color.Parse("#0A0E17"), 0.0),
                            new GradientStop(Color.Parse("#111829"), 0.5),
                            new GradientStop(Color.Parse("#0B0F18"), 1.0)
                        }
                    };
                    controlCorner = 11;
                    cardCorner = 18;
                    layoutPadding = 14;
                    break;

                case AppTheme.ObsidianGlow:
                    // 1. Konsept: Obsidian Glow (Ultra Modern Koyu Lüks, Neon Turkuaz & Çivit Mavi)
                    primary = Color.Parse("#00E5FF");           // Neon Turkuaz
                    background = Color.Parse("#07090E");        // Derin Obsidyen Siyahı
                    surface = Color.Parse("#0D1117");           // Obsidyen Üst Bar
                    panelColor = Color.Parse("#0E141E");        // Koyu Lüks Panel
                    solidPanelColor = Color.Parse("#131926");   // Yükseltilmiş Lüks Kart
                    sidebarColor = Color.Parse("#05070B");      // Derin Menü Dock
                    text = Color.Parse("#F0F6FC");              // Berrak Beyaz
                    secondaryText = Color.Parse("#8B949E");
                    borderColor = Color.Parse("#5500E5FF");     // Işıltılı Neon Turkuaz Kenarlık

                    fluidGradient = new LinearGradientBrush
                    {
                        StartPoint = new RelativePoint(0, 0, RelativeUnit.Relative),
                        EndPoint = new RelativePoint(1, 1, RelativeUnit.Relative),
                        GradientStops = new GradientStops
                        {
                            new GradientStop(Color.Parse("#00E5FF"), 0),
                            new GradientStop(Color.Parse("#6366F1"), 1)
                        }
                    };
                    wallpaperBrush = new SolidColorBrush(background);
                    controlCorner = 10;
                    cardCorner = 18;
                    layoutPadding = 16;
                    break;

                case AppTheme.CupertinoGlass:
                    // 2. Konsept: Cupertino Frosted Glass (Apple macOS Gerçek Akrilik Buzlu Cam & Safir Mavi)
                    primary = Color.Parse("#0A84FF");           // Apple System Mavi
                    background = Color.Parse("#E60B1220");      // Yarı Saydam Gece Mavisi Akrilik Zemin (Mica & Blur Geçirgen)
                    surface = Color.Parse("#8C0F172A");         // %55 Saydam Buzlu Cam Başlık
                    panelColor = Color.Parse("#731E293B");      // %45 Saydam Akrilik Buzlu Cam Panel (Gerçek Glassmorphism!)
                    solidPanelColor = Color.Parse("#B3131F33"); // %70 Saydam Yükseltilmiş Cam Kart
                    sidebarColor = Color.Parse("#990A101D");    // %60 Saydam Buzlu Cam Yan Menü
                    text = Color.Parse("#F8FAFC");              // Parlak Beyaz
                    secondaryText = Color.Parse("#94A3B8");
                    borderColor = Color.Parse("#4538BDF8");     // Buzlu Cam Işıltılı Kenarlık (Translucent Icy Blue)

                    fluidGradient = new LinearGradientBrush
                    {
                        StartPoint = new RelativePoint(0, 0, RelativeUnit.Relative),
                        EndPoint = new RelativePoint(1, 1, RelativeUnit.Relative),
                        GradientStops = new GradientStops
                        {
                            new GradientStop(Color.Parse("#0A84FF"), 0),
                            new GradientStop(Color.Parse("#38BDF8"), 1)
                        }
                    };
                    wallpaperBrush = new LinearGradientBrush
                    {
                        StartPoint = new RelativePoint(0, 0, RelativeUnit.Relative),
                        EndPoint = new RelativePoint(1, 1, RelativeUnit.Relative),
                        GradientStops = new GradientStops
                        {
                            new GradientStop(Color.Parse("#0B1220"), 0.0),
                            new GradientStop(Color.Parse("#0F172A"), 1.0)
                        }
                    };
                    controlCorner = 14;
                    cardCorner = 22;
                    layoutPadding = 18;
                    break;

                case AppTheme.IDEProfessional:
                    // VS Code Style (Pixel-Perfect Parity)
                    primary = Color.Parse("#007acc");           // VS Code Blue
                    background = Color.Parse("#1e1e1e");        // Editor Background
                    surface = Color.Parse("#252526");           // Side Bar/Panel
                    panelColor = Color.Parse("#252526");
                    solidPanelColor = Color.Parse("#1e1e1e");
                    sidebarColor = Color.Parse("#333333");
                    text = Color.Parse("#FFFFFF");              // White Text
                    secondaryText = Color.Parse("#858585");
                    borderColor = Color.Parse("#25FFFFFF");

                    fluidGradient = new LinearGradientBrush
                    {
                        StartPoint = new RelativePoint(0, 0, RelativeUnit.Relative),
                        EndPoint = new RelativePoint(1, 1, RelativeUnit.Relative),
                        GradientStops = new GradientStops
                        {
                            new GradientStop(Color.Parse("#007acc"), 0),
                            new GradientStop(Color.Parse("#0098ff"), 1)
                        }
                    };
                    wallpaperBrush = new SolidColorBrush(background);
                    controlCorner = 6;
                    cardCorner = 4;
                    layoutPadding = 8;
                    break;

                case AppTheme.ModernSaaS:
                default:
                    // Standart / Orijinal Tasarım (Mevcut yapı %100 korunur)
                    primary = Color.Parse("#0061FF");           
                    background = Color.Parse("#0A0A0A");        
                    surface = Color.Parse("#0A0A0A");           
                    panelColor = Color.Parse("#161616");
                    solidPanelColor = Color.Parse("#0A0A0A");
                    sidebarColor = Color.Parse("#0F0F0F");      
                    text = Color.Parse("#FFFFFF");              
                    secondaryText = Color.Parse("#AAAAAA");
                    borderColor = Color.Parse("#1FFFFFFF");

                    fluidGradient = new LinearGradientBrush
                    {
                        StartPoint = new RelativePoint(0, 0, RelativeUnit.Relative),
                        EndPoint = new RelativePoint(1, 1, RelativeUnit.Relative),
                        GradientStops = new GradientStops
                        {
                            new GradientStop(Color.Parse("#0061FF"), 0),
                            new GradientStop(Color.Parse("#60A5FA"), 1)
                        }
                    };
                    wallpaperBrush = new SolidColorBrush(background);
                    controlCorner = 8;
                    cardCorner = 16;
                    layoutPadding = 16;
                    break;
            }

            // Update Resources dynamically across all views
            var res = app.Resources;

            bool useDwmGlass =
                theme == AppTheme.MacOsSequoiaLiquidGlass ||
                theme == AppTheme.CupertinoAuroraGlass ||
                theme == AppTheme.ObsidianOnyxAcrylic ||
                theme == AppTheme.FinderTranslucentPro ||
                theme == AppTheme.ArcticIceMinimal ||
                theme == AppTheme.MacOsClearGlassDock ||
                theme == AppTheme.MacOsTahoeDark ||
                theme == AppTheme.VisionOsGlass ||
                theme == AppTheme.CupertinoGlass ||
                theme == AppTheme.ClassicErpRibbon;

            bool isClassicErp = theme == AppTheme.ClassicErpRibbon;
            UpdateResource(res, "IsGlassBackdropVisible", useDwmGlass);
            UpdateResource(res, "IsOpaqueBackdropVisible", !useDwmGlass);
            UpdateResource(res, "GlassTintColor", Color.FromRgb(background.R, background.G, background.B));
            UpdateResource(res, "GlassTintOpacity", isClassicErp ? 0.46 : (isLight ? 0.72 : 0.56));
            UpdateResource(res, "GlassMaterialOpacity", isClassicErp ? 0.40 : (isLight ? 0.62 : 0.44));
            UpdateResource(res, "GlobalFontWeight", isClassicErp ? FontWeight.SemiBold : (isLight ? FontWeight.Medium : FontWeight.Normal));

            UpdateResource(res, "PrimaryColor", primary);
            UpdateResource(res, "PrimaryBrush", new SolidColorBrush(primary));
            
            UpdateResource(res, "BackgroundColor", background);
            UpdateResource(res, "BackgroundBrush", new SolidColorBrush(background));
            
            UpdateResource(res, "SurfaceColor", surface);
            UpdateResource(res, "SurfaceBrush", new SolidColorBrush(surface));

            UpdateResource(res, "PanelColor", panelColor);
            UpdateResource(res, "PanelBrush", new SolidColorBrush(panelColor));

            UpdateResource(res, "SolidPanelColor", solidPanelColor);
            UpdateResource(res, "SolidPanelBrush", new SolidColorBrush(solidPanelColor));

            UpdateResource(res, "SidebarColor", sidebarColor);
            UpdateResource(res, "SidebarBackground", sidebarColor);
            UpdateResource(res, "SidebarBrush", new SolidColorBrush(sidebarColor));

            UpdateResource(res, "BorderColor", new SolidColorBrush(borderColor));
            UpdateResource(res, "BorderBrush", new SolidColorBrush(borderColor));
            
            UpdateResource(res, "TextColor", text);
            UpdateResource(res, "TextBrush", new SolidColorBrush(text));

            UpdateResource(res, "SecondaryTextBrush", new SolidColorBrush(secondaryText));
            UpdateResource(res, "FluidBlueGradient", fluidGradient);
            UpdateResource(res, "WallpaperBrush", wallpaperBrush);
            UpdateResource(res, "AccentColor", primary);
            UpdateResource(res, "AccentBrush", new SolidColorBrush(primary));

            // Update Structure
            UpdateResource(res, "ControlCornerRadius", new CornerRadius(controlCorner));
            UpdateResource(res, "ControlCornerValue", controlCorner);
            UpdateResource(res, "CardCornerValue", cardCorner);
            UpdateResource(res, "LayoutPaddingValue", layoutPadding);

            // Global Semantic Surface & Contrast Tokens (Light & Dark Tema Uyumlu)
            UpdateResource(res, "AccentContrastBrush", new SolidColorBrush(accentContrast));
            UpdateResource(res, "StatusBarBgBrush", new SolidColorBrush(statusBarBg));
            UpdateResource(res, "StatusBarFgBrush", new SolidColorBrush(statusBarFg));

            if (isLight)
            {
                bool isClassic = theme == AppTheme.ClassicErpRibbon;
                UpdateResource(res, "ControlSurfaceBrush", new SolidColorBrush(Color.Parse(isClassic ? "#8CEEF2F7" : "#FFFFFF")));
                UpdateResource(res, "ControlHoverBrush", new SolidColorBrush(Color.Parse("#180F172A")));
                UpdateResource(res, "ControlPressedBrush", new SolidColorBrush(Color.Parse("#260F172A")));
                UpdateResource(res, "ControlBorderBrush", new SolidColorBrush(Color.Parse(isClassic ? "#4D1E3A8A" : "#CBD5E1")));

                UpdateResource(res, "InputBgBrush", new SolidColorBrush(Color.Parse(isClassic ? "#99F1F5F9" : "#FFFFFF")));
                UpdateResource(res, "InputBorderBrush", new SolidColorBrush(Color.Parse(isClassic ? "#591E3A8A" : "#CBD5E1")));

                UpdateResource(res, "SectionHeaderBrush", new SolidColorBrush(Color.Parse(isClassic ? "#99CBD5E1" : "#F1F5F9")));
                UpdateResource(res, "SubtleSurfaceBrush", new SolidColorBrush(Color.Parse("#120F172A")));

                UpdateResource(res, "GridHeaderBgBrush", new SolidColorBrush(Color.Parse(isClassic ? "#99CBD5E1" : "#F1F5F9")));
                UpdateResource(res, "GridHeaderFgBrush", new SolidColorBrush(Color.Parse("#090D16")));
                UpdateResource(res, "GridLineBrush", new SolidColorBrush(Color.Parse(isClassic ? "#3D1E3A8A" : "#CBD5E1")));
                UpdateResource(res, "GridRowHoverBrush", new SolidColorBrush(Color.Parse("#1A2563EB")));

                UpdateResource(res, "ModalBgBrush", new SolidColorBrush(Color.Parse(isClassic ? "#DCEEF2F7" : "#FFFFFF")));
                UpdateResource(res, "ModalHeaderBgBrush", new SolidColorBrush(Color.Parse(isClassic ? "#B8DCE4EE" : "#F8FAFC")));
                UpdateResource(res, "ModalOverlayBrush", new SolidColorBrush(Color.Parse("#800F172A")));

                UpdateResource(res, "SecondaryBtnBgBrush", new SolidColorBrush(Color.Parse(isClassic ? "#99CBD5E1" : "#E2E8F0")));
                UpdateResource(res, "SecondaryBtnHoverBrush", new SolidColorBrush(Color.Parse(isClassic ? "#B894A3B8" : "#CBD5E1")));

                UpdateResource(res, "CalendarBgBrush", new SolidColorBrush(Color.Parse(isClassic ? "#DCEEF2F7" : "#FFFFFF")));
                UpdateResource(res, "CalendarHoverBrush", new SolidColorBrush(Color.Parse("#E2E8F0")));

                UpdateResource(res, "MutedTextBrush", new SolidColorBrush(Color.Parse(isClassic ? "#1E293B" : "#334155")));
                UpdateResource(res, "DisabledTextBrush", new SolidColorBrush(Color.Parse(isClassic ? "#475569" : "#64748B")));
                UpdateResource(res, "WindowControlFgBrush", new SolidColorBrush(isClassic ? Colors.White : Color.Parse("#0F172A")));
                UpdateResource(res, "WindowControlHoverBrush", new SolidColorBrush(isClassic ? Color.Parse("#1FFFFFFF") : Color.Parse("#140F172A")));

                UpdateResource(res, "PositiveTextBrush", new SolidColorBrush(Color.Parse("#047857")));
                UpdateResource(res, "NegativeTextBrush", new SolidColorBrush(Color.Parse("#DC2626")));
                UpdateResource(res, "WarningTextBrush", new SolidColorBrush(Color.Parse("#B45309")));
                UpdateResource(res, "InfoTextBrush", new SolidColorBrush(Color.Parse("#1D4ED8")));
                UpdateResource(res, "ErrorBannerBgBrush", new SolidColorBrush(Color.Parse("#FEE2E2")));
                UpdateResource(res, "ErrorBannerFgBrush", new SolidColorBrush(Color.Parse("#991B1B")));
                UpdateResource(res, "ErrorBannerBorderBrush", new SolidColorBrush(Color.Parse("#F87171")));
                UpdateResource(res, "WarningBannerBgBrush", new SolidColorBrush(Color.Parse("#FEF3C7")));
                UpdateResource(res, "WarningBannerFgBrush", new SolidColorBrush(Color.Parse("#92400E")));
                UpdateResource(res, "RingTrackBrush", new SolidColorBrush(Color.Parse("#1F0F172A")));
            }
            else
            {
                UpdateResource(res, "ControlSurfaceBrush", new SolidColorBrush(theme switch
                {
                    AppTheme.LinearGraphite => Color.Parse("#14171D"),
                    AppTheme.WindowsFluentMica => Color.Parse("#2D2F36"),
                    AppTheme.NotionWorkspace => Color.Parse("#262626"),
                    AppTheme.Rivet => Color.Parse("#14161F"),
                    AppTheme.VisionOsGlass => Color.Parse("#33FFFFFF"),
                    AppTheme.MacOsClearGlassDock => Color.Parse("#1EFFFFFF"),
                    AppTheme.MacOsTahoeDark => Color.Parse("#232733"),
                    AppTheme.MacOsSequoiaLiquidGlass => Color.Parse("#24FFFFFF"),
                    AppTheme.CupertinoAuroraGlass => Color.Parse("#22FFFFFF"),
                    AppTheme.ObsidianOnyxAcrylic => Color.Parse("#1AFFFFFF"),
                    _ => Color.Parse("#141824")
                }));
                UpdateResource(res, "ControlHoverBrush", new SolidColorBrush(Color.Parse("#18FFFFFF")));
                UpdateResource(res, "ControlPressedBrush", new SolidColorBrush(Color.Parse("#25FFFFFF")));
                UpdateResource(res, "ControlBorderBrush", new SolidColorBrush(Color.Parse("#26FFFFFF")));

                UpdateResource(res, "InputBgBrush", new SolidColorBrush(theme switch
                {
                    AppTheme.LinearGraphite => Color.Parse("#13161D"),
                    AppTheme.WindowsFluentMica => Color.Parse("#2B2D33"),
                    AppTheme.NotionWorkspace => Color.Parse("#252525"),
                    AppTheme.Rivet => Color.Parse("#10121A"),
                    AppTheme.VisionOsGlass => Color.Parse("#26FFFFFF"),
                    AppTheme.MacOsClearGlassDock => Color.Parse("#18FFFFFF"),
                    AppTheme.MacOsTahoeDark => Color.Parse("#14171F"),
                    AppTheme.MacOsSequoiaLiquidGlass => Color.Parse("#1CFFFFFF"),
                    AppTheme.CupertinoAuroraGlass => Color.Parse("#18FFFFFF"),
                    AppTheme.ObsidianOnyxAcrylic => Color.Parse("#14FFFFFF"),
                    _ => Color.Parse("#141822")
                }));
                UpdateResource(res, "InputBorderBrush", new SolidColorBrush(borderColor));

                UpdateResource(res, "SectionHeaderBrush", new SolidColorBrush(Color.Parse("#14FFFFFF")));
                UpdateResource(res, "SubtleSurfaceBrush", new SolidColorBrush(Color.Parse("#0FFFFFFF")));

                UpdateResource(res, "GridHeaderBgBrush", new SolidColorBrush(theme switch
                {
                    AppTheme.LinearGraphite => Color.Parse("#0F1116"),
                    AppTheme.NotionWorkspace => Color.Parse("#202020"),
                    AppTheme.WindowsFluentMica => Color.Parse("#22242A"),
                    AppTheme.Rivet => Color.Parse("#08090E"),
                    AppTheme.VisionOsGlass => Color.Parse("#2216223A"),
                    AppTheme.MacOsClearGlassDock => Color.Parse("#CC0E182B"),
                    AppTheme.MacOsTahoeDark => Color.Parse("#151820"),
                    AppTheme.MacOsSequoiaLiquidGlass => Color.Parse("#990F172A"),
                    AppTheme.CupertinoAuroraGlass => Color.Parse("#990B1520"),
                    AppTheme.ObsidianOnyxAcrylic => Color.Parse("#A609090B"),
                    _ => Color.Parse("#080A0C")
                }));
                UpdateResource(res, "GridHeaderFgBrush", new SolidColorBrush(Color.Parse("#94A3B8")));
                UpdateResource(res, "GridLineBrush", new SolidColorBrush(Color.Parse("#12FFFFFF")));
                UpdateResource(res, "GridRowHoverBrush", new SolidColorBrush(Color.Parse("#10FFFFFF")));

                UpdateResource(res, "ModalBgBrush", new SolidColorBrush(solidPanelColor));
                UpdateResource(res, "ModalHeaderBgBrush", new SolidColorBrush(surface));
                UpdateResource(res, "ModalOverlayBrush", new SolidColorBrush(Color.Parse("#AA000000")));

                UpdateResource(res, "SecondaryBtnBgBrush", new SolidColorBrush(Color.Parse("#1F2937")));
                UpdateResource(res, "SecondaryBtnHoverBrush", new SolidColorBrush(Color.Parse("#374151")));

                UpdateResource(res, "CalendarBgBrush", new SolidColorBrush(Color.Parse("#0D1117")));
                UpdateResource(res, "CalendarHoverBrush", new SolidColorBrush(Color.Parse("#2C2C2E")));

                UpdateResource(res, "MutedTextBrush", new SolidColorBrush(Color.Parse("#94A3B8")));
                UpdateResource(res, "DisabledTextBrush", new SolidColorBrush(Color.Parse("#66FFFFFF")));
                UpdateResource(res, "WindowControlFgBrush", new SolidColorBrush(Colors.White));
                UpdateResource(res, "WindowControlHoverBrush", new SolidColorBrush(Color.Parse("#1FFFFFFF")));

                UpdateResource(res, "PositiveTextBrush", new SolidColorBrush(Color.Parse("#34D399")));
                UpdateResource(res, "NegativeTextBrush", new SolidColorBrush(Color.Parse("#F87171")));
                UpdateResource(res, "WarningTextBrush", new SolidColorBrush(Color.Parse("#FBBF24")));
                UpdateResource(res, "InfoTextBrush", new SolidColorBrush(Color.Parse("#60A5FA")));
                UpdateResource(res, "ErrorBannerBgBrush", new SolidColorBrush(Color.Parse("#38EF4444")));
                UpdateResource(res, "ErrorBannerFgBrush", new SolidColorBrush(Color.Parse("#FEE2E2")));
                UpdateResource(res, "ErrorBannerBorderBrush", new SolidColorBrush(Color.Parse("#EF4444")));
                UpdateResource(res, "WarningBannerBgBrush", new SolidColorBrush(Color.Parse("#24F59E0B")));
                UpdateResource(res, "WarningBannerFgBrush", new SolidColorBrush(Color.Parse("#FDE68A")));
                UpdateResource(res, "RingTrackBrush", new SolidColorBrush(Color.Parse("#22FFFFFF")));
            }
            
            // Notify subscribers
            ThemeChanged?.Invoke(theme);
            

        }

        private void UpdateResource(IResourceDictionary resources, object key, object value)
        {
            if (resources.ContainsKey(key))
            {
                resources[key] = value;
            }
            else
            {
                resources.Add(key, value);
            }
        }
    }
}
