using System;
using System.Globalization;
using System.IO;
using System.Linq;
using Avalonia;
using Avalonia.Headless.XUnit;
using Avalonia.Media;
using Avalonia.Styling;
using ErmayMuhasebe.Avalonia.Converters;
using ErmayMuhasebe.Avalonia.ViewModels;
using ErmayMuhasebe.Services;
using Microsoft.Extensions.DependencyInjection;
using Xunit;

namespace ErmayMuhasebe.Avalonia.Tests;

public class ThemeSuiteTests : HeadlessTestBase
{
    private static readonly ThemeService.AppTheme[] All10Themes =
    {
        ThemeService.AppTheme.IDEProfessional,
        ThemeService.AppTheme.WindowsFluentMica,
        ThemeService.AppTheme.TokyoMinimalIndigo,
        ThemeService.AppTheme.Rivet,
        ThemeService.AppTheme.NotionWorkspace,
        ThemeService.AppTheme.ClassicErpRibbon,
        ThemeService.AppTheme.VisionOsGlass,
        ThemeService.AppTheme.LinearGraphite,
        ThemeService.AppTheme.MacOsClearGlassDock,
        ThemeService.AppTheme.MacOsTahoeDark
    };

    private static string GetConfigPath() =>
        Path.Combine(
            Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData),
            "ErmayMuhasebe",
            "theme_settings.json");

    [AvaloniaFact]
    public void ThemeService_SupportsAll8Themes_AndLightVariantSync()
    {
        var themeService = _serviceProvider.GetRequiredService<ThemeService>();
        string configPath = GetConfigPath();
        string? backupJson = File.Exists(configPath) ? File.ReadAllText(configPath) : null;

        try
        {
            foreach (var theme in All10Themes)
            {
                themeService.SetTheme(theme);

                Assert.Equal(theme, themeService.CurrentTheme);
                bool expectedLight = theme is ThemeService.AppTheme.TokyoMinimalIndigo or ThemeService.AppTheme.ClassicErpRibbon;
                Assert.Equal(expectedLight, themeService.IsLightTheme);

                if (Application.Current != null)
                {
                    var expectedVariant = expectedLight ? ThemeVariant.Light : ThemeVariant.Dark;
                    Assert.Equal(expectedVariant, Application.Current.RequestedThemeVariant);
                    Assert.True(Application.Current.Resources.ContainsKey("ControlSurfaceBrush"));
                    Assert.True(Application.Current.Resources.ContainsKey("WindowControlFgBrush"));
                    Assert.True(Application.Current.Resources.ContainsKey("GridHeaderBgBrush"));
                    Assert.True(Application.Current.Resources.ContainsKey("ModalBgBrush"));
                }
            }
        }
        finally
        {
            if (backupJson != null) File.WriteAllText(configPath, backupJson);
            themeService.SetTheme(ThemeService.AppTheme.IDEProfessional);
        }
    }

    [AvaloniaFact]
    public void ThemeService_PersistsSelectedTheme_AcrossInstances()
    {
        var themeService = _serviceProvider.GetRequiredService<ThemeService>();
        string configPath = GetConfigPath();
        string? backupJson = File.Exists(configPath) ? File.ReadAllText(configPath) : null;

        try
        {
            themeService.SetTheme(ThemeService.AppTheme.TokyoMinimalIndigo);
            var reloaded = new ThemeService();
            Assert.Equal(ThemeService.AppTheme.TokyoMinimalIndigo, reloaded.CurrentTheme);
            Assert.True(reloaded.IsLightTheme);
        }
        finally
        {
            if (backupJson != null) File.WriteAllText(configPath, backupJson);
            themeService.SetTheme(ThemeService.AppTheme.IDEProfessional);
        }
    }

    [AvaloniaFact]
    public void MainAndDashboardViewModels_ActivateExactlyOneLayout_ForAll8Themes()
    {
        var themeService = _serviceProvider.GetRequiredService<ThemeService>();
        var mainVm = _serviceProvider.GetRequiredService<MainViewModel>();
        var dashVm = _serviceProvider.GetRequiredService<DashboardViewModel>();
        string configPath = GetConfigPath();
        string? backupJson = File.Exists(configPath) ? File.ReadAllText(configPath) : null;

        try
        {
            foreach (var theme in All10Themes)
            {
                themeService.SetTheme(theme);

                bool[] mainFlags =
                {
                    mainVm.IsIDELayout,
                    mainVm.IsFluentMicaLayout,
                    mainVm.IsTokyoLayout,
                    mainVm.IsRivetLayout,
                    mainVm.IsNotionLayout,
                    mainVm.IsClassicErpLayout,
                    mainVm.IsVisionOsLayout,
                    mainVm.IsLinearGraphiteLayout,
                    mainVm.IsMacOsClearGlassDockLayout,
                    mainVm.IsMacOsTahoeDarkLayout,
                    mainVm.IsPaneLayout,
                    mainVm.IsStandardLayout
                };
                Assert.Equal(1, mainFlags.Count(x => x));

                bool[] dashFlags =
                {
                    dashVm.IsModernSaaS,
                    dashVm.IsObsidianGlow,
                    dashVm.IsCupertinoGlass,
                    dashVm.IsEnterprise,
                    dashVm.IsWindowsFluent,
                    dashVm.IsPane,
                    dashVm.IsRivet,
                    dashVm.IsWindowsFluentMica,
                    dashVm.IsTokyoMinimalIndigo,
                    dashVm.IsNotionWorkspace,
                    dashVm.IsClassicErpRibbon,
                    dashVm.IsVisionOsGlass,
                    dashVm.IsLinearGraphite,
                    dashVm.IsMacOsClearGlassDock,
                    dashVm.IsMacOsTahoeDark
                };
                Assert.Equal(1, dashFlags.Count(x => x));
            }
        }
        finally
        {
            if (backupJson != null) File.WriteAllText(configPath, backupJson);
            themeService.SetTheme(ThemeService.AppTheme.IDEProfessional);
        }
    }

    [AvaloniaFact]
    public void SettingsViewModel_ThemeOptions_ContainsAll8Designs_AndSwitchesSelection()
    {
        var themeService = _serviceProvider.GetRequiredService<ThemeService>();
        var settingsVm = _serviceProvider.GetRequiredService<SettingsViewModel>();
        string configPath = GetConfigPath();
        string? backupJson = File.Exists(configPath) ? File.ReadAllText(configPath) : null;

        try
        {
            Assert.Equal(10, settingsVm.ThemeOptions.Count);
            Assert.Equal(10, settingsVm.ThemeOptions.Select(x => x.Key).Distinct().Count());

            settingsVm.SetThemeCommand.Execute("TokyoMinimalIndigo");
            Assert.Equal("TokyoMinimalIndigo", settingsVm.SelectedTheme);
            Assert.Equal(ThemeService.AppTheme.TokyoMinimalIndigo, themeService.CurrentTheme);
            Assert.Single(settingsVm.ThemeOptions, o => o.IsSelected);
            Assert.True(settingsVm.ThemeOptions.First(o => o.Key == "TokyoMinimalIndigo").IsSelected);

            settingsVm.SetThemeCommand.Execute("MacOsClearGlassDock");
            Assert.Equal(ThemeService.AppTheme.MacOsClearGlassDock, themeService.CurrentTheme);
            Assert.True(settingsVm.ThemeOptions.First(o => o.Key == "MacOsClearGlassDock").IsSelected);

            settingsVm.SetThemeCommand.Execute("MacOsTahoeDark");
            Assert.Equal(ThemeService.AppTheme.MacOsTahoeDark, themeService.CurrentTheme);
            Assert.True(settingsVm.ThemeOptions.First(o => o.Key == "MacOsTahoeDark").IsSelected);
        }
        finally
        {
            if (backupJson != null) File.WriteAllText(configPath, backupJson);
            themeService.SetTheme(ThemeService.AppTheme.IDEProfessional);
        }
    }

    [AvaloniaFact]
    public void ThemeService_PopulatesAllSemanticTextBrushes_AndKeepsBorderBrushCompatible()
    {
        var themeService = _serviceProvider.GetRequiredService<ThemeService>();
        string configPath = GetConfigPath();
        string? backupJson = File.Exists(configPath) ? File.ReadAllText(configPath) : null;

        try
        {
            string[] requiredKeys =
            {
                "BorderColor",
                "BorderBrush",
                "PositiveTextBrush",
                "NegativeTextBrush",
                "WarningTextBrush",
                "InfoTextBrush",
                "ErrorBannerBgBrush",
                "ErrorBannerFgBrush",
                "ErrorBannerBorderBrush",
                "WarningBannerBgBrush",
                "WarningBannerFgBrush",
                "RingTrackBrush"
            };

            foreach (var theme in All10Themes)
            {
                themeService.SetTheme(theme);

                if (Application.Current != null)
                {
                    foreach (string key in requiredKeys)
                    {
                        Assert.True(Application.Current.Resources.ContainsKey(key), $"Missing key {key} in {theme}");
                        Assert.IsAssignableFrom<IBrush>(Application.Current.Resources[key]);
                    }
                }
            }
        }
        finally
        {
            if (backupJson != null) File.WriteAllText(configPath, backupJson);
            themeService.SetTheme(ThemeService.AppTheme.IDEProfessional);
        }
    }

    [AvaloniaFact]
    public void Converters_RespectLightTheme_NoWhiteOnWhite()
    {
        var themeService = _serviceProvider.GetRequiredService<ThemeService>();
        string configPath = GetConfigPath();
        string? backupJson = File.Exists(configPath) ? File.ReadAllText(configPath) : null;

        try
        {
            themeService.SetTheme(ThemeService.AppTheme.TokyoMinimalIndigo);

            var bakiyeConv = new BakiyeToColorConverter();
            var bakiyeBrush = Assert.IsAssignableFrom<ISolidColorBrush>(
                bakiyeConv.Convert(0m, typeof(IBrush), null, CultureInfo.InvariantCulture));
            Assert.NotEqual(Colors.White, bakiyeBrush.Color);
            Assert.Equal(Color.Parse("#334155"), bakiyeBrush.Color);

            var boolBrush = Assert.IsAssignableFrom<ISolidColorBrush>(
                BoolToColorConverter.Instance.Convert(true, typeof(IBrush), "Foreground", CultureInfo.InvariantCulture));
            Assert.NotEqual(Colors.White, boolBrush.Color);
            Assert.Equal(Color.Parse("#0F172A"), boolBrush.Color);

            var tabBrush = Assert.IsAssignableFrom<ISolidColorBrush>(
                ActiveTabBrushConverter.Instance.Convert("Ozet", typeof(IBrush), "Ozet", CultureInfo.InvariantCulture));
            Assert.NotEqual(Color.Parse("#22242A"), tabBrush.Color);
            Assert.Equal(Color.Parse("#E2E8F0"), tabBrush.Color);

            var vadeConv = new VadeBadgeBrushConverter();
            var vadeBrush = Assert.IsAssignableFrom<ISolidColorBrush>(
                vadeConv.Convert("Other", typeof(IBrush), "fg", CultureInfo.InvariantCulture));
            Assert.NotEqual(Colors.White, vadeBrush.Color);

            var txConv = new TransactionTypeToBrushConverter();
            var txLightBrush = Assert.IsAssignableFrom<ISolidColorBrush>(
                txConv.Convert("In", typeof(IBrush), null, CultureInfo.InvariantCulture));
            Assert.Equal(Color.Parse("#047857"), txLightBrush.Color);

            themeService.SetTheme(ThemeService.AppTheme.IDEProfessional);
            var txDarkBrush = Assert.IsAssignableFrom<ISolidColorBrush>(
                txConv.Convert("In", typeof(IBrush), null, CultureInfo.InvariantCulture));
            Assert.Equal(Color.Parse("#34D399"), txDarkBrush.Color);
        }
        finally
        {
            if (backupJson != null) File.WriteAllText(configPath, backupJson);
            themeService.SetTheme(ThemeService.AppTheme.IDEProfessional);
        }
    }

    [Fact]
    public void XamlStaticAudit_GlobalMinHeight_CariDataGrid_And45pxTopbars()
    {
        string? dir = AppContext.BaseDirectory;
        string? repoRoot = null;
        while (!string.IsNullOrEmpty(dir))
        {
            string probe = Path.Combine(dir, "ErmayMuhasebe.Avalonia", "ErmayMuhasebe.Avalonia", "App.axaml");
            if (File.Exists(probe))
            {
                repoRoot = dir;
                break;
            }
            dir = Path.GetDirectoryName(dir);
        }

        Assert.NotNull(repoRoot);
        string appDir = Path.Combine(repoRoot!, "ErmayMuhasebe.Avalonia", "ErmayMuhasebe.Avalonia");

        string appAxaml = File.ReadAllText(Path.Combine(appDir, "App.axaml"));
        Assert.Contains("<Setter Property=\"MinHeight\" Value=\"0\"/>", appAxaml);

        string cariList = File.ReadAllText(Path.Combine(appDir, "Views", "CariListView.axaml"));
        Assert.DoesNotContain("<Setter Property=\"Foreground\" Value=\"White\"/>", cariList);

        string finansDash = File.ReadAllText(Path.Combine(appDir, "Views", "FinansDashboardView.axaml"));
        var cariAdiLine = finansDash.Split('\n').FirstOrDefault(l => l.Contains("Text=\"{Binding CariAdi}\""));
        Assert.NotNull(cariAdiLine);
        Assert.DoesNotContain("Foreground=\"White\"", cariAdiLine!);

        string moduleWin = File.ReadAllText(Path.Combine(appDir, "Views", "ModuleWindow.axaml"));
        Assert.Contains("<Style Selector=\"Button.WindowControl ic|SymbolIcon\">", moduleWin);

        string mainView = File.ReadAllText(Path.Combine(appDir, "Views", "MainView.axaml"));
        int rivetIdx = mainView.IndexOf("IsVisible=\"{Binding IsRivetLayout}\"", StringComparison.Ordinal);
        int overlayIdx = mainView.IndexOf("IsVisible=\"{Binding IsQuickSearchOpen}\"", StringComparison.Ordinal);
        Assert.True(rivetIdx >= 0 && overlayIdx > rivetIdx);
        string sevenShellsBlock = mainView.Substring(rivetIdx, overlayIdx - rivetIdx);

        Assert.Equal(9, CountOccurrences(sevenShellsBlock, "<Border Grid.Row=\"0\" Height=\"45\""));
        // Daha doğrudan kontrol: 7 kabuk içinde hiçbir Grid.Row="0" üst bar 38/42/44/46/48/52 olmamalı
        Assert.DoesNotContain("<Border Grid.Row=\"0\" Height=\"38\"", sevenShellsBlock);
        Assert.DoesNotContain("<Border Grid.Row=\"0\" Height=\"42\"", sevenShellsBlock);
        Assert.DoesNotContain("<Border Grid.Row=\"0\" Height=\"44\"", sevenShellsBlock);
        Assert.DoesNotContain("<Border Grid.Row=\"0\" Height=\"46\"", sevenShellsBlock);
        Assert.DoesNotContain("<Border Grid.Row=\"0\" Height=\"48\" Background=\"#08090E\"", sevenShellsBlock);
        Assert.DoesNotContain("<Border Grid.Row=\"0\" Height=\"52\"", sevenShellsBlock);
    }

    [Fact]
    public void SidebarHoverAutoExpand_Animations_AndCenteredCollapsedGeometry_AreWiredAcrossAllThemes()
    {
        string? dir = AppContext.BaseDirectory;
        string? repoRoot = null;
        while (!string.IsNullOrEmpty(dir))
        {
            string probe = Path.Combine(dir, "ErmayMuhasebe.Avalonia", "ErmayMuhasebe.Avalonia", "App.axaml");
            if (File.Exists(probe))
            {
                repoRoot = dir;
                break;
            }
            dir = Path.GetDirectoryName(dir);
        }

        Assert.NotNull(repoRoot);
        string appDir = Path.Combine(repoRoot!, "ErmayMuhasebe.Avalonia", "ErmayMuhasebe.Avalonia");

        string appAxaml = File.ReadAllText(Path.Combine(appDir, "App.axaml"));
        Assert.Contains("Button.QuickActionBtn", appAxaml);

        string mainCs = File.ReadAllText(Path.Combine(appDir, "Views", "MainView.axaml.cs"));
        Assert.Contains("SidebarPane_PointerEntered", mainCs);
        Assert.Contains("SidebarPane_PointerExited", mainCs);
        Assert.Contains("vm.IsPaneOpen = true;", mainCs);
        Assert.Contains("vm.IsPaneOpen = false;", mainCs);

        string mainView = File.ReadAllText(Path.Combine(appDir, "Views", "MainView.axaml"));
        Assert.Contains("NavSidebarList", mainView);
        Assert.Contains("NavDockList", mainView);
        Assert.Contains("NavBottomDock", mainView);
        Assert.Contains("NavTopTabs", mainView);
        Assert.Contains("TransformOperationsTransition", mainView);
        Assert.True(CountOccurrences(mainView, "SidebarPane_PointerEntered") >= 8);
        Assert.True(CountOccurrences(mainView, "SidebarPane_PointerExited") >= 8);
        Assert.Contains("CompactPaneLength=\"74\"", mainView);
        Assert.Contains("ColumnDefinitions=\"52, *\"", mainView);
        Assert.Contains("CompactPaneLength=\"68\"", mainView);
        Assert.Contains("ColumnDefinitions=\"44, *\"", mainView);
        Assert.Contains("QuickSearchBackdrop_PointerPressed", mainView);
        Assert.Contains("QuickSearchTextBox_KeyDown", mainView);
        Assert.Contains("UpdateDialogBackdrop_PointerPressed", mainView);
        Assert.Contains("QuickSearchBackdrop_PointerPressed", mainCs);
        Assert.Contains("QuickSearchTextBox_KeyDown", mainCs);
    }

    private static int CountOccurrences(string source, string term)
    {
        int count = 0;
        int idx = 0;
        while ((idx = source.IndexOf(term, idx, StringComparison.Ordinal)) >= 0)
        {
            count++;
            idx += term.Length;
        }
        return count;
    }
}
