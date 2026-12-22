using System;
using System.Collections.Generic;
using System.IO;
using System.Linq;
using System.Text.RegularExpressions;
using System.Threading.Tasks;
using System.Xml.Linq;
using Avalonia;
using Avalonia.Controls;
using Avalonia.Headless.XUnit;
using Avalonia.LogicalTree;
using Avalonia.Media;
using Avalonia.Threading;
using ErmayMuhasebe.Avalonia.Views;
using ErmayMuhasebe.Models;
using ErmayMuhasebe.Services;
using Microsoft.Extensions.DependencyInjection;
using Xunit;
using AVM = ErmayMuhasebe.Avalonia.ViewModels;

namespace ErmayMuhasebe.Avalonia.Tests;

public class MainViewLayoutSanityTests : HeadlessTestBase
{
    private static readonly string[] RedDotHexes = { "#FF5F57" };
    private static readonly string[] YellowDotHexes = { "#FEBC2E", "#FFBD2E" };
    private static readonly string[] GreenDotHexes = { "#28C840", "#27C93F" };

    private static string FindRepositoryRoot()
    {
        var dir = new DirectoryInfo(AppContext.BaseDirectory);
        while (dir != null)
        {
            if (File.Exists(Path.Combine(dir.FullName, "Ermay.sln")) &&
                Directory.Exists(Path.Combine(dir.FullName, "ErmayMuhasebe.Avalonia")))
            {
                return dir.FullName;
            }
            dir = dir.Parent;
        }

        throw new DirectoryNotFoundException("Repository root containing Ermay.sln and ErmayMuhasebe.Avalonia was not found.");
    }

    private static bool ContainsAnyHex(string text, IEnumerable<string> hexes) =>
        hexes.Any(h => text.Contains(h, StringComparison.OrdinalIgnoreCase));

    [Fact]
    public void All_Axaml_Views_Contain_Zero_MacOs_TrafficLight_Button_Clusters()
    {
        var repoRoot = FindRepositoryRoot();
        var avaloniaDir = Path.Combine(repoRoot, "ErmayMuhasebe.Avalonia");
        var axamlFiles = Directory.EnumerateFiles(avaloniaDir, "*.axaml", SearchOption.AllDirectories)
            .Where(p => !p.Contains($"{Path.DirectorySeparatorChar}bin{Path.DirectorySeparatorChar}", StringComparison.OrdinalIgnoreCase) &&
                        !p.Contains($"{Path.DirectorySeparatorChar}obj{Path.DirectorySeparatorChar}", StringComparison.OrdinalIgnoreCase))
            .ToList();

        Assert.NotEmpty(axamlFiles);

        var violations = new List<string>();

        foreach (var file in axamlFiles)
        {
            var content = File.ReadAllText(file);
            var doc = XDocument.Parse(content, LoadOptions.SetLineInfo);

            // Check any container element that holds all 3 macOS traffic-light colors together
            foreach (var element in doc.Descendants())
            {
                var subTreeText = element.ToString();
                if (ContainsAnyHex(subTreeText, RedDotHexes) &&
                    ContainsAnyHex(subTreeText, YellowDotHexes) &&
                    ContainsAnyHex(subTreeText, GreenDotHexes))
                {
                    // Flag leaf-most containers (e.g., StackPanel/Grid) holding the 3-dot cluster
                    bool childAlsoMatches = element.Elements().Any(child =>
                    {
                        var childText = child.ToString();
                        return ContainsAnyHex(childText, RedDotHexes) &&
                               ContainsAnyHex(childText, YellowDotHexes) &&
                               ContainsAnyHex(childText, GreenDotHexes);
                    });

                    if (!childAlsoMatches)
                    {
                        var relPath = Path.GetRelativePath(repoRoot, file);
                        violations.Add($"{relPath} (<{element.Name.LocalName}>)");
                    }
                }
            }

            // Secondary proximity check in raw text in case colors span adjacent sibling tags
            foreach (Match redMatch in Regex.Matches(content, "#FF5F57", RegexOptions.IgnoreCase))
            {
                int start = Math.Max(0, redMatch.Index - 200);
                int length = Math.Min(content.Length - start, 600);
                var window = content.Substring(start, length);
                if (ContainsAnyHex(window, YellowDotHexes) && ContainsAnyHex(window, GreenDotHexes))
                {
                    var relPath = Path.GetRelativePath(repoRoot, file);
                    if (!violations.Any(v => v.StartsWith(relPath, StringComparison.Ordinal)))
                        violations.Add($"{relPath} (raw proximity match)");
                }
            }
        }

        Assert.True(violations.Count == 0,
            $"macOS 3-dot traffic-light cluster found in AXAML: {string.Join(", ", violations)}");
    }

    [AvaloniaFact]
    public async Task MainView_Renders_Cleanly_In_Headless_Across_Layouts_Without_TrafficLight_Dots()
    {
        var mainVm = _serviceProvider.GetRequiredService<AVM.MainViewModel>();
        await LoginAsAdminAsync(mainVm);
        Assert.True(mainVm.IsAuthenticated);

        var view = new MainView { DataContext = mainVm };
        var window = new Window
        {
            Width = 1280,
            Height = 800,
            Content = view
        };

        var themes = new[] { "IDEProfessional", "MacOsClearGlassDock", "MacOsTahoeDark" };
        foreach (var theme in themes)
        {
            mainVm.CurrentTheme = theme;
            Dispatcher.UIThread.RunJobs();

            view.Measure(new Size(1280, 800));
            view.Arrange(new Rect(0, 0, 1280, 800));
            Dispatcher.UIThread.RunJobs();

            Assert.NotNull(mainVm.CurrentPage);

            // Verify no small circular red/yellow/green macOS window dot borders exist as siblings
            var smallDots = view.GetLogicalDescendants()
                .OfType<Border>()
                .Where(b => b.Width is > 0 and <= 14 && b.Height is > 0 and <= 14 && b.Background is ISolidColorBrush)
                .Select(b => new
                {
                    Border = b,
                    Parent = b.Parent,
                    Color = ((ISolidColorBrush)b.Background!).Color.ToString().ToUpperInvariant()
                })
                .GroupBy(x => x.Parent)
                .Where(g => g.Key != null &&
                            g.Any(x => RedDotHexes.Any(h => x.Color.EndsWith(h.TrimStart('#'), StringComparison.OrdinalIgnoreCase))) &&
                            g.Any(x => YellowDotHexes.Any(h => x.Color.EndsWith(h.TrimStart('#'), StringComparison.OrdinalIgnoreCase))) &&
                            g.Any(x => GreenDotHexes.Any(h => x.Color.EndsWith(h.TrimStart('#'), StringComparison.OrdinalIgnoreCase))))
                .ToList();

            Assert.Empty(smallDots);
        }

        window.Content = null;
    }

    [AvaloniaFact]
    public async Task Desktop_SettingsView_Retains_RecycleBin_Command_And_Panel()
    {
        var repoRoot = FindRepositoryRoot();
        var settingsAxamlPath = Path.Combine(
            repoRoot,
            "ErmayMuhasebe.Avalonia",
            "ErmayMuhasebe.Avalonia",
            "Views",
            "SettingsView.axaml");

        var settingsAxaml = File.ReadAllText(settingsAxamlPath);
        Assert.Contains("OpenRecycleBinCommand", settingsAxaml);
        Assert.Contains("RestoreDeletedItemsCommand", settingsAxaml);
        Assert.Contains("ShowRecycleBin", settingsAxaml);
        Assert.Contains("Silinmiş Kayıtlar Yöneticisi", settingsAxaml);

        var vm = _serviceProvider.GetRequiredService<AVM.SettingsViewModel>();
        vm.CurrentCategory = vm.Categories.First(c => c.Id == "advanced");

        var view = new SettingsView { DataContext = vm };
        _ = new Window { Content = view };
        Dispatcher.UIThread.RunJobs();

        var recycleButton = view.GetLogicalDescendants()
            .OfType<Button>()
            .FirstOrDefault(b => ReferenceEquals(b.Command, vm.OpenRecycleBinCommand));
        Assert.NotNull(recycleButton);

        Assert.False(vm.ShowRecycleBin);
        await vm.OpenRecycleBinCommand.ExecuteAsync(null);
        Assert.True(vm.ShowRecycleBin);
        await vm.OpenRecycleBinCommand.ExecuteAsync(null);
        Assert.False(vm.ShowRecycleBin);
    }

    [Fact]
    public void RaporListViewModel_Contains_All_31_Reports_Across_7_Expected_Categories()
    {
        var themePrefPath = Path.Combine(
            Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData),
            "ErmayMuhasebe",
            "report_pdf_theme.txt");
        string? originalThemePref = File.Exists(themePrefPath) ? File.ReadAllText(themePrefPath) : null;

        try
        {
            var vm = _serviceProvider.GetRequiredService<AVM.RaporListViewModel>();
            var reports = vm.Reports.ToList();

            Assert.Equal(31, reports.Count);
            Assert.Equal(31, reports.Select(r => r.Title).Distinct(StringComparer.Ordinal).Count());

            var expectedCategoryCounts = new Dictionary<string, int>(StringComparer.Ordinal)
            {
                ["Genel Durum"] = 1,
                ["Finans"] = 7,
                ["Cari Hesap"] = 5,
                ["Stok"] = 5,
                ["Satış"] = 2,
                ["Karlılık"] = 3,
                ["Stratejik"] = 8
            };

            var actualCounts = reports
                .GroupBy(r => r.Category)
                .ToDictionary(g => g.Key, g => g.Count(), StringComparer.Ordinal);

            Assert.Equal(expectedCategoryCounts.Count, actualCounts.Count);
            foreach (var (category, expectedCount) in expectedCategoryCounts)
            {
                Assert.True(actualCounts.TryGetValue(category, out int actualCount), $"Missing report category: {category}");
                Assert.Equal(expectedCount, actualCount);
            }

            Assert.Equal("Yearly", vm.SelectedDateFilter);

            vm.SetReportThemeCommand.Execute("AuditNavy");
            Assert.Equal(ReportPdfTheme.AuditNavy, vm.SelectedReportTheme);
            Assert.Equal(ReportPdfTheme.AuditNavy, _pdfService.ActiveReportTheme);

            vm.SetReportThemeCommand.Execute("SwissRed");
            Assert.Equal(ReportPdfTheme.SwissRed, vm.SelectedReportTheme);
            Assert.Equal(ReportPdfTheme.SwissRed, _pdfService.ActiveReportTheme);
        }
        finally
        {
            if (originalThemePref != null)
            {
                var dir = Path.GetDirectoryName(themePrefPath);
                if (!string.IsNullOrEmpty(dir)) Directory.CreateDirectory(dir);
                File.WriteAllText(themePrefPath, originalThemePref);
            }
            else if (File.Exists(themePrefPath))
            {
                File.Delete(themePrefPath);
            }
        }
    }

    public static IEnumerable<object[]> VadeDurumCases()
    {
        yield return new object[] { "Müşteri", "Alıcı", 1_000m, 0m, -12, "12 GÜN GERİDE", "Overdue", true, false, "Müşteri Alacağı" };
        yield return new object[] { "Müşteri", "Alıcı", 1_000m, 0m, 0, "VADESİ BUGÜN", "Today", false, false, "Müşteri Alacağı" };
        yield return new object[] { "Müşteri", "Alıcı", 1_000m, 0m, 9, "9 Gün Var", "Upcoming", false, false, "Müşteri Alacağı" };
        yield return new object[] { "Müşteri", "Alıcı", 0m, 500m, 0, "Avans (Bugün)", "Reverse", false, true, "Müşteri Avansı" };
        yield return new object[] { "Tedarikçi", "Satıcı", 500m, 0m, -5, "Avans (5 Gün)", "Reverse", false, true, "Önden Ödeme" };
    }

    [Theory]
    [MemberData(nameof(VadeDurumCases))]
    public void CariVadeAgingCalculator_Produces_Expected_DurumText_And_Avans_Invariants(
        string grup,
        string tur,
        decimal borc,
        decimal alacak,
        int dueOffsetDays,
        string expectedDurumText,
        string expectedStatusKind,
        bool expectedIsOverdue,
        bool expectedIsReverse,
        string expectedTurLabel)
    {
        var today = new DateTime(2026, 6, 15);
        var cari = new CariKart { Id = 10, CariKod = "C-010", Unvan = "TEST CARİ", Grup = grup, Tur = tur };
        var hareket = new CariHareket
        {
            Id = 101,
            CariId = 10,
            IslemTuru = borc > 0 ? "Satış Faturası" : "Tahsilat",
            EvrakNo = "EVR-101",
            Tarih = today.AddDays(-10),
            Vade = today.AddDays(dueOffsetDays),
            Borc = borc,
            Alacak = alacak
        };

        var result = CariVadeAgingCalculator.Calculate(
            new[] { cari },
            new[] { hareket },
            Array.Empty<Fatura>(),
            today);

        var summary = Assert.Single(result);
        Assert.Equal(expectedTurLabel, summary.Tur);
        Assert.Equal(expectedDurumText, summary.DurumText);
        Assert.Equal(expectedStatusKind, summary.StatusKind);
        Assert.Equal(expectedIsOverdue, summary.IsOverdue);
        Assert.Equal(expectedIsReverse, summary.IsReverseBalance);
        Assert.Single(summary.AcikKalemler);
        Assert.Equal(expectedDurumText, summary.AcikKalemler[0].DurumText);
    }

    [Fact]
    public void CariVadeAgingCalculator_Prevents_IsDevir_DoubleCounting_And_Ignores_Cancelled_Fatura()
    {
        var today = new DateTime(2026, 6, 15);
        var cari = new CariKart
        {
            Id = 20,
            CariKod = "C-020",
            Unvan = "DEVİR TEST CARİ",
            Grup = "Müşteri",
            Tur = "Alıcı",
            DevirBorc = 5_000m
        };

        var devirMove = new CariHareket
        {
            Id = 201,
            CariId = 20,
            IslemTuru = "Açılış / Devir",
            EvrakNo = "DEVIR-2026",
            Tarih = new DateTime(2026, 1, 1),
            Vade = today.AddDays(-7),
            Borc = 5_000m
        };

        var cancelledFatura = new Fatura
        {
            Id = 999,
            FaturaNo = "DEVIR-2026",
            CariId = 20,
            IptalMi = true,
            VadeTarihi = today.AddDays(30)
        };

        var result = CariVadeAgingCalculator.Calculate(
            new[] { cari },
            new[] { devirMove },
            new[] { cancelledFatura },
            today);

        var summary = Assert.Single(result);
        Assert.Equal(5_000m, summary.ToplamOlusanTutar);
        Assert.Equal(5_000m, summary.AcikBakiye);
        Assert.Equal(7, summary.GecikmeGunu);
        Assert.Equal("7 GÜN GERİDE", summary.DurumText);
    }
}
