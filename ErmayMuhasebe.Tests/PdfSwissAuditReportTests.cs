using System;
using System.Collections.Generic;
using System.Globalization;
using System.Text;
using System.Text.Json;
using System.Text.Json.Serialization;
using System.Threading.Tasks;
using ErmayMuhasebe.Models;
using ErmayMuhasebe.Repositories;
using ErmayMuhasebe.Services;
using ErmayMuhasebe.Shared.ViewModels;
using Moq;
using Xunit;

namespace ErmayMuhasebe.Tests;

public class PdfSwissAuditReportTests
{
    private sealed class TestRaporListViewModel : RaporListViewModel
    {
        public TestRaporListViewModel(IUnitOfWork uow, IPdfService pdfService, IYearContext? yearContext = null) : base(uow, pdfService, yearContext) { }
        protected override Task InvokeOnUIThreadAsync(Action action) { action(); return Task.CompletedTask; }
        protected override Task HandleFileOpenAsync(byte[] content, string fileName) => Task.CompletedTask;
        protected override Task HandleFilePrintAsync(byte[] content, string fileName) => Task.CompletedTask;
    }

    [Theory]
    [InlineData(ReportPdfTheme.SwissRed, "#DC2626")]
    [InlineData(ReportPdfTheme.AuditNavy, "#1E3A8A")]
    public void SvgChartBuilders_GenerateValidVectorSvg_ForBothThemes(ReportPdfTheme theme, string expectedAccent)
    {
        var palette = ReportThemePalette.From(theme);

        string area = PdfSvgChartBuilder.BuildSmoothAreaSvg(
            new[] { ("Oca", 120_000m, (decimal?)100_000m), ("Şub", 145_000m, (decimal?)130_000m), ("Mar", 180_000m, (decimal?)160_000m) },
            palette, "Gerçekleşen", "Hedef");

        string donut = PdfSvgChartBuilder.BuildDonutRingSvg(
            new[] { ("Nakit", 250_000m), ("Çek", 180_000m), ("Havale/EFT", 420_000m) },
            palette, "TOPLAM");

        string waterfall = PdfSvgChartBuilder.BuildWaterfallSvg(
            new[] { ("Brüt Satış", 500_000m, false), ("Maliyet", -280_000m, false), ("Gider", -70_000m, false), ("Net Kâr", 150_000m, true) },
            palette);

        string gauge = PdfSvgChartBuilder.BuildSemiCircleGaugeSvg(
            84.5m, "HEDEF GERÇEKLEŞME", "845 B ₺", "1 Mn ₺", palette);

        foreach (var svg in new[] { area, donut, waterfall, gauge })
        {
            Assert.StartsWith("<svg ", svg);
            Assert.EndsWith("</svg>", svg);
            Assert.Contains(expectedAccent, svg, StringComparison.OrdinalIgnoreCase);
        }
    }

    [Theory]
    [InlineData(ReportPdfTheme.SwissRed)]
    [InlineData(ReportPdfTheme.AuditNavy)]
    public void GenerateAllThreeReportPdfs_ProduceValidPdfBytes_ForBothThemes(ReportPdfTheme theme)
    {
        var pdfService = new PdfService
        {
            ActiveReportTheme = theme,
            ShowLogoRaporlar = false
        };

        // 1. Standart Tablo Raporu
        var tablePdf = pdfService.GenerateGenericTablePdf(
            "CARİ BAKİYE RAPORU",
            new[] { "Cari Ünvanı", "Tür", "Borç", "Alacak", "Bakiye" },
            new List<string[]>
            {
                new[] { "ABAYLI PERDE", "Müşteri", "250.000,00 ₺", "72.848,00 ₺", "177.152,00 ₺" },
                new[] { "ERMAY TEKNİK TEKSTİL", "Tedarikçi", "0,00 ₺", "135.776.820,00 ₺", "-135.776.820,00 ₺" },
                new[] { "GENEL TOPLAM", "", "250.000,00 ₺", "135.849.668,00 ₺", "-135.599.668,00 ₺" }
            },
            "2026 Yılı Dönem Sonu Mutabakatı");

        // 2. Konsolide Rapor (SVG grafikli)
        var consolidatedPdf = pdfService.GenerateConsolidatedReportPdf(
            "ERMAY MUHASEBE - GENEL RAPOR PAKETİ",
            new List<ReportSection>
            {
                new()
                {
                    Title = "GENEL MALİ ÖZET",
                    Headers = new[] { "Kalem", "Tutar" },
                    Rows = new List<string[]>
                    {
                        new[] { "Toplam Satış", "1.450.000,00 ₺" },
                        new[] { "Toplam Alış", "980.000,00 ₺" },
                        new[] { "GENEL TOPLAM", "470.000,00 ₺" }
                    },
                    KeyMetrics = new List<ChartDataItem>
                    {
                        new() { Label = "Satış", Actual = 1_450_000m, Target = 1_500_000m },
                        new() { Label = "Alış", Actual = 980_000m, Target = 1_000_000m },
                        new() { Label = "Net Kâr", Actual = 470_000m, Target = 500_000m }
                    },
                    SingleBarData = new List<(string, decimal)>
                    {
                        ("Satış", 1_450_000m),
                        ("Maliyet", -980_000m),
                        ("Net Kâr", 470_000m)
                    },
                    HorizontalBarData = new List<(string, decimal)>
                    {
                        ("Nakit", 350_000m),
                        ("Havale/EFT", 680_000m),
                        ("Çek", 420_000m)
                    }
                }
            });

        // 3. Bütçe & Hedef Raporu (Gauge + Waterfall + Smooth Area SVG grafikli)
        var budgetPdf = pdfService.GenerateBudgetReportPdf(
            "BÜTÇE VE HEDEF ANALİZ RAPORU",
            new List<ChartDataItem> { new() { Label = "2026", Target = 12_000_000m, Actual = 10_400_000m } },
            new List<ChartDataItem>
            {
                new() { Label = "Oca", Target = 1_000_000m, Actual = 950_000m },
                new() { Label = "Şub", Target = 1_000_000m, Actual = 1_120_000m },
                new() { Label = "Mar", Target = 1_200_000m, Actual = 1_180_000m }
            },
            new List<ChartDataItem>
            {
                new() { Label = "1. Hafta", Target = 300_000m, Actual = 285_000m },
                new() { Label = "2. Hafta", Target = 300_000m, Actual = 320_000m }
            });

        foreach (var bytes in new[] { tablePdf, consolidatedPdf, budgetPdf })
        {
            Assert.NotNull(bytes);
            Assert.True(bytes.Length > 1000, "Üretilen PDF dosyası beklenenden küçük.");
            Assert.Equal("%PDF-", Encoding.ASCII.GetString(bytes, 0, 5));
        }
    }

    [Fact]
    public void RaporListViewModel_SetReportTheme_SwitchesBetweenRedAndNavy()
    {
        var uow = new Mock<IUnitOfWork>();
        var pdfService = new PdfService();
        var vm = new TestRaporListViewModel(uow.Object, pdfService);

        vm.SetReportTheme("AuditNavy");
        Assert.Equal(ReportPdfTheme.AuditNavy, vm.SelectedReportTheme);
        Assert.True(vm.IsAuditNavyTheme);
        Assert.False(vm.IsSwissRedTheme);
        Assert.Equal(ReportPdfTheme.AuditNavy, pdfService.ActiveReportTheme);

        vm.SetReportTheme("SwissRed");
        Assert.Equal(ReportPdfTheme.SwissRed, vm.SelectedReportTheme);
        Assert.True(vm.IsSwissRedTheme);
        Assert.False(vm.IsAuditNavyTheme);
        Assert.Equal(ReportPdfTheme.SwissRed, pdfService.ActiveReportTheme);
    }

    [Fact]
    public void ActiveReportYear_ProducesValidPdfBytes_ForCustomWorkingYear()
    {
        var pdfService = new PdfService
        {
            ActiveReportTheme = ReportPdfTheme.SwissRed,
            ActiveReportYear = 2029,
            ShowLogoRaporlar = true
        };

        var tablePdf = pdfService.GenerateGenericTablePdf(
            "CARİ BAKİYE RAPORU",
            new[] { "Kalem", "Tutar" },
            new List<string[]>
            {
                new[] { "Toplam Alacaklar (01.01.2029 - 31.12.2029)", "262.512,00 ₺" },
                new[] { "Toplam Stok Miktarı", "111.110,00" },
                new[] { "GENEL TOPLAM", "262.512,00 ₺" }
            });

        var consolidatedPdf = pdfService.GenerateConsolidatedReportPdf(
            "ERMAY MUHASEBE - GENEL RAPOR PAKETİ",
            new List<ReportSection>
            {
                new()
                {
                    Title = "GENEL ÖZET (01.01.2029 - 31.12.2029)",
                    Headers = new[] { "RAPOR KALEMİ", "TUTAR" },
                    Rows = new List<string[]>
                    {
                        new[] { "Toplam Alacaklar (01.01.2029 - 31.12.2029)", "262.512,00 ₺" },
                        new[] { "Toplam Borçlar (01.01.2029 - 31.12.2029)", "135.862.180,00 ₺" },
                        new[] { "Kasa / Banka Mevcudu", "40.000,00 ₺" },
                        new[] { "Toplam Stok Miktarı", "111.110,00" }
                    },
                    KeyMetrics = new List<ChartDataItem>
                    {
                        new() { Label = "Toplam Alacaklar (01.01.2029 - 31.12.2029)", Actual = 262_512m },
                        new() { Label = "Toplam Stok Miktarı", Actual = 111_110m }
                    },
                    ChartData = new List<ChartDataItem>
                    {
                        new() { Label = "Toplam Alacaklar (01.01.2029 - 31.12.2029)", Actual = 262_512m },
                        new() { Label = "Toplam Borçlar (01.01.2029 - 31.12.2029)", Actual = 135_862_180m },
                        new() { Label = "Kasa / Banka Mevcudu", Actual = 40_000m }
                    }
                }
            });

        var budgetPdf = pdfService.GenerateBudgetReportPdf(
            "BÜTÇE VE HEDEF ANALİZ RAPORU",
            new List<ChartDataItem> { new() { Label = "2029", Target = 5_000_000m, Actual = 4_250_000m } },
            new List<ChartDataItem> { new() { Label = "Oca", Target = 450_000m, Actual = 480_000m } },
            new List<ChartDataItem> { new() { Label = "1. Hafta", Target = 100_000m, Actual = 95_000m } });

        foreach (var bytes in new[] { tablePdf, consolidatedPdf, budgetPdf })
        {
            Assert.NotNull(bytes);
            Assert.True(bytes.Length > 1000);
            Assert.Equal("%PDF-", Encoding.ASCII.GetString(bytes, 0, 5));
        }
    }

    [Fact]
    public void SvgSmoothArea_StripsDateParentheses_AndKeepsFullShortLabels()
    {
        var palette = ReportThemePalette.From(ReportPdfTheme.SwissRed);
        string svg = PdfSvgChartBuilder.BuildSmoothAreaSvg(
            new[]
            {
                ("Toplam Alacaklar (01.01.2026 - 31.12.2026)", 262_512m, (decimal?)null),
                ("Toplam Borçlar (01.01.2026 - 31.12.2026)", 135_862_180m, (decimal?)null),
                ("Kasa / Banka Mevcudu", 40_000m, (decimal?)null)
            },
            palette,
            width: 740,
            height: 175);

        Assert.DoesNotContain("(01.01.2026 - 31.12.2026)", svg);
        Assert.Contains("Toplam Alacaklar", svg);
        Assert.Contains("Toplam Borçlar", svg);
        Assert.Contains("Kasa / Banka Mevcudu", svg);
    }

    [Fact]
    public void RaporListViewModel_SyncsActiveReportYear_WithYearContextChanges()
    {
        var uow = new Mock<IUnitOfWork>();
        var pdfService = new PdfService();
        var yearContext = new YearContext { CurrentYear = 2028 };
        var vm = new TestRaporListViewModel(uow.Object, pdfService, yearContext);

        Assert.Equal(2028, pdfService.ActiveReportYear);

        yearContext.CurrentYear = 2029;
        Assert.Equal(2029, pdfService.ActiveReportYear);
    }

    [Theory]
    [InlineData(ReportPdfTheme.SwissRed)]
    [InlineData(ReportPdfTheme.AuditNavy)]
    public void GenerateMusteriTakipRaporuPdf_ProducesValidSwissAuditPdf_ForBothThemes(ReportPdfTheme theme)
    {
        var pdfService = new PdfService
        {
            ActiveReportTheme = theme,
            ActiveReportYear = 2026,
            ShowLogoRaporlar = false
        };

        var klasor = new MusteriTakipKlasor
        {
            Id = 10,
            CariId = 5,
            CariUnvan = "ZEYNEP ATALAY PEKEL",
            CariKod = "CR-005",
            Telefon = "0555 111 22 33",
            Yetkili = "Zeynep Pekel",
            Etiket = "Yeni İletişim",
            Aciklama = "Yıllık perde ve döşemelik kumaş tedarik görüşmeleri."
        };

        // 1x1 şeffaf PNG base64
        const string samplePngBase64 = "iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNk+A8AAQUBAScY42YAAAAASUVORK5CYII=";

        var detaylar = new List<MusteriTakipDetay>
        {
            new() { KlasorId = 10, Tip = "Gorusme", Baslik = "İlk Tanışma Toplantısı", Icerik = "Numune kartelaları paylaşıldı.", Tarih = new DateTime(2026, 12, 13, 14, 23, 0) },
            new() { KlasorId = 10, Tip = "Fiyat", Baslik = "Fon Kumaş Teklifi", FiyatBilgisi = 23.00m, ParaBirimi = "$", Icerik = "30 gün vadeli teslim", Tarih = new DateTime(2026, 12, 13) },
            new() { KlasorId = 10, Tip = "Not", Baslik = "Takip Hatırlatması", Icerik = "Haftaya tekrar aranacak.", Tarih = new DateTime(2026, 12, 13, 14, 24, 0) },
            new() { KlasorId = 10, Tip = "Gorsel", Baslik = "Logo Tasarımı.png", GorselBase64 = samplePngBase64, Tarih = new DateTime(2026, 12, 13, 14, 25, 0) }
        };

        var bytes = pdfService.GenerateMusteriTakipRaporuPdf(klasor, detaylar);
        Assert.NotNull(bytes);
        Assert.True(bytes.Length > 1000, "Müşteri Takip PDF dosyası beklenenden küçük.");
        Assert.Equal("%PDF-", Encoding.ASCII.GetString(bytes, 0, 5));

        var emptyBytes = pdfService.GenerateMusteriTakipRaporuPdf(klasor, new List<MusteriTakipDetay>());
        Assert.NotNull(emptyBytes);
        Assert.True(emptyBytes.Length > 800);
        Assert.Equal("%PDF-", Encoding.ASCII.GetString(emptyBytes, 0, 5));
    }

    [Fact]
    public async Task RaporListViewModel_SetDateFilter_UpdatesActiveFilterFlagsAndRangeText()
    {
        var uow = new Mock<IUnitOfWork>();
        var pdfService = new PdfService();
        var yearContext = new YearContext { CurrentYear = 2026 };
        var vm = new TestRaporListViewModel(uow.Object, pdfService, yearContext);

        Assert.True(vm.IsDateFilterYearly);
        Assert.False(vm.IsDateFilterAll);
        Assert.False(vm.IsDateFilterWeekly);
        Assert.False(vm.IsDateFilterMonthly);
        Assert.False(vm.IsDateFilterCustom);

        vm.SetDateFilter("All");
        Assert.True(vm.IsDateFilterAll);
        Assert.False(vm.IsDateFilterYearly);
        Assert.Equal("Tüm Zamanlar", vm.DateRangeText);

        vm.SetDateFilter("Weekly");
        Assert.True(vm.IsDateFilterWeekly);
        Assert.False(vm.IsDateFilterAll);
        Assert.Contains("(Haftalık)", vm.DateRangeText);

        vm.SetDateFilter("Monthly");
        Assert.True(vm.IsDateFilterMonthly);
        Assert.False(vm.IsDateFilterWeekly);
        Assert.Contains("(Aylık)", vm.DateRangeText);

        vm.SetDateFilter("Yearly");
        Assert.True(vm.IsDateFilterYearly);
        Assert.False(vm.IsDateFilterMonthly);
        Assert.Equal("2026 Yılı", vm.DateRangeText);

        vm.StartDate = new DateTime(2026, 3, 1);
        vm.EndDate = new DateTime(2026, 3, 15);
        await vm.SelectDateRangeAsync();
        Assert.True(vm.IsDateFilterCustom);
        Assert.False(vm.IsDateFilterYearly);
        Assert.Equal("01.03.2026 - 15.03.2026", vm.DateRangeText);
    }

    private static JsonSerializerOptions CreateFunctionsCompatiblePdfJsonOptions()
    {
        var options = new JsonSerializerOptions
        {
            MaxDepth = 256,
            PropertyNameCaseInsensitive = true,
            NumberHandling = JsonNumberHandling.AllowReadingFromString
        };
        options.Converters.Add(new TestByteArrayBase64Converter());
        options.Converters.Add(new TestLabelValueTupleConverter());
        return options;
    }

    private sealed class TestByteArrayBase64Converter : JsonConverter<byte[]>
    {
        public override byte[]? Read(ref Utf8JsonReader reader, Type typeToConvert, JsonSerializerOptions options)
        {
            if (reader.TokenType == JsonTokenType.Null)
                return null;

            if (reader.TokenType == JsonTokenType.String)
            {
                var str = reader.GetString();
                if (string.IsNullOrWhiteSpace(str))
                    return Array.Empty<byte>();

                var clean = str.Trim();
                var base64Idx = clean.IndexOf("base64,", StringComparison.OrdinalIgnoreCase);
                if (base64Idx >= 0)
                    clean = clean.Substring(base64Idx + 7);

                clean = clean.Replace(" ", "").Replace("\r", "").Replace("\n", "").Replace("\t", "");
                clean = clean.Replace('-', '+').Replace('_', '/');
                int mod4 = clean.Length % 4;
                if (mod4 > 0) clean += new string('=', 4 - mod4);
                return Convert.FromBase64String(clean);
            }

            if (reader.TokenType == JsonTokenType.StartArray)
            {
                var bytes = new List<byte>();
                while (reader.Read() && reader.TokenType != JsonTokenType.EndArray)
                {
                    if (reader.TokenType == JsonTokenType.Number && reader.TryGetByte(out var b))
                        bytes.Add(b);
                }
                return bytes.ToArray();
            }

            reader.Skip();
            return Array.Empty<byte>();
        }

        public override void Write(Utf8JsonWriter writer, byte[] value, JsonSerializerOptions options)
            => writer.WriteStringValue(Convert.ToBase64String(value));
    }

    private sealed class TestLabelValueTupleConverter : JsonConverter<(string Label, decimal Value)>
    {
        public override (string Label, decimal Value) Read(ref Utf8JsonReader reader, Type typeToConvert, JsonSerializerOptions options)
        {
            if (reader.TokenType != JsonTokenType.StartObject)
            {
                reader.Skip();
                return (string.Empty, 0m);
            }

            string label = string.Empty;
            decimal value = 0m;

            while (reader.Read())
            {
                if (reader.TokenType == JsonTokenType.EndObject)
                    return (label, value);

                if (reader.TokenType != JsonTokenType.PropertyName)
                {
                    reader.Skip();
                    continue;
                }

                var propName = reader.GetString() ?? string.Empty;
                if (!reader.Read()) break;

                if (propName.Equals("Label", StringComparison.OrdinalIgnoreCase) ||
                    propName.Equals("Item1", StringComparison.OrdinalIgnoreCase))
                {
                    label = reader.TokenType == JsonTokenType.String ? (reader.GetString() ?? string.Empty) : string.Empty;
                }
                else if (propName.Equals("Value", StringComparison.OrdinalIgnoreCase) ||
                         propName.Equals("Item2", StringComparison.OrdinalIgnoreCase))
                {
                    if (reader.TokenType == JsonTokenType.Number && reader.TryGetDecimal(out var dec))
                        value = dec;
                    else if (reader.TokenType == JsonTokenType.String &&
                             decimal.TryParse(reader.GetString(), NumberStyles.Any, CultureInfo.InvariantCulture, out var parsed))
                        value = parsed;
                    else
                        reader.Skip();
                }
                else
                {
                    reader.Skip();
                }
            }

            return (label, value);
        }

        public override void Write(Utf8JsonWriter writer, (string Label, decimal Value) value, JsonSerializerOptions options)
        {
            writer.WriteStartObject();
            writer.WriteString("Label", value.Label ?? string.Empty);
            writer.WriteNumber("Value", value.Value);
            writer.WriteEndObject();
        }
    }

    [Fact]
    public async Task MusteriTakipRaporRequest_JsonDeserialization_ProducesValidPdfBytes()
    {
        const string samplePngBase64 = "iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNk+A8AAQUBAScY42YAAAAASUVORK5CYII=";
        var payload = $$"""
        {
          "klasor": {
            "id": 42,
            "cariId": 7,
            "cariUnvan": "ATALAY TEKSTİL A.Ş.",
            "cariKod": "CR-007",
            "telefon": "0532 000 00 00",
            "yetkili": "Ahmet Bey",
            "etiket": "Önemli",
            "renk": "#3B82F6",
            "olusturmaTarihi": "2026-12-01T09:00:00",
            "sonIslemTarihi": "2026-12-27T14:30:00",
            "aciklama": "Yıllık sözleşme takibi"
          },
          "detaylar": [
            {
              "id": 101,
              "klasorId": 42,
              "cariId": 7,
              "tip": "Gorusme",
              "baslik": "Numune Onayı",
              "icerik": "Kumaş renk kartelası onaylandı.",
              "tarih": "2026-12-20T11:15:00"
            },
            {
              "id": 102,
              "klasorId": 42,
              "cariId": 7,
              "tip": "Fiyat",
              "baslik": "Birim Teklif",
              "fiyatBilgisi": 125.5,
              "paraBirimi": "₺",
              "icerik": "Peşin teslim",
              "tarih": "2026-12-22T16:00:00"
            },
            {
              "id": 103,
              "klasorId": 42,
              "cariId": 7,
              "tip": "Gorsel",
              "baslik": "numune.png",
              "gorselBase64": "{{samplePngBase64}}",
              "tarih": "2026-12-27T14:30:00"
            }
          ],
          "logoBytes": "data:image/png;base64,{{samplePngBase64}}",
          "showLogo": true,
          "themeColor": "AuditNavy",
          "activeReportYear": 2026
        }
        """;

        var options = CreateFunctionsCompatiblePdfJsonOptions();
        var request = JsonSerializer.Deserialize<MusteriTakipRaporRequest>(payload, options);

        Assert.NotNull(request);
        Assert.Equal("ATALAY TEKSTİL A.Ş.", request!.Klasor.CariUnvan);
        Assert.Equal(3, request.Detaylar.Count);
        Assert.NotNull(request.LogoBytes);
        Assert.True(request.LogoBytes!.Length > 0);
        Assert.Equal("AuditNavy", request.ThemeColor);
        Assert.Equal(2026, request.ActiveReportYear);

        IPdfService pdfService = new PdfService
        {
            LogoBytes = request.LogoBytes,
            ShowLogoRaporlar = request.ShowLogo,
            ActiveReportTheme = ReportPdfTheme.AuditNavy,
            ActiveReportYear = request.ActiveReportYear ?? 2026
        };

        var bytes = await pdfService.GenerateMusteriTakipRaporuPdfBytesAsync(request.Klasor, request.Detaylar);
        Assert.NotNull(bytes);
        Assert.True(bytes.Length > 1000);
        Assert.Equal("%PDF-", Encoding.ASCII.GetString(bytes, 0, 5));
    }

    [Fact]
    public async Task FaturaAndSiparisRequests_IosPayloadContract_ProducesValidPdfBytes()
    {
        var options = CreateFunctionsCompatiblePdfJsonOptions();

        var faturaJson = """
        {
          "Fatura": {
            "Id": 1000000001,
            "FaturaNo": "MBL-2026-001",
            "Tur": "Satış",
            "CariId": 12,
            "CariUnvan": "ERMAY MOBİL TEST CARİ",
            "Tarih": "2026-12-27T10:30:00",
            "VadeTarihi": "2027-01-27T10:30:00",
            "AraToplam": 1000.0,
            "ToplamKDV": 200.0,
            "IskontoToplam": 0.0,
            "GenelToplam": 1200.0,
            "Aciklama": "iOS sözleşme testi"
          },
          "Detaylar": [
            {
              "Id": 1,
              "FaturaId": 1000000001,
              "StokId": 5,
              "StokKodu": "STK-001",
              "StokAdi": "Fon Perde Kumaş",
              "Miktar": 10.0,
              "Birim": "Metre",
              "BirimFiyat": 100.0,
              "KDVOrani": 20,
              "IskontoOrani": 0.0,
              "IskontoTutari": 0.0,
              "ToplamTutar": 1200.0,
              "Aciklama": "Renk: Krem"
            }
          ],
          "ShowLogo": false,
          "Size": "A4",
          "Orientation": "Dikey"
        }
        """;

        var faturaReq = JsonSerializer.Deserialize<FaturaRequest>(faturaJson, options);
        Assert.NotNull(faturaReq);
        Assert.Equal("MBL-2026-001", faturaReq!.Fatura.FaturaNo);
        Assert.Single(faturaReq.Detaylar);
        Assert.Equal(20, faturaReq.Detaylar[0].KDVOrani);

        var siparisJson = """
        {
          "Siparis": {
            "Id": 1000000002,
            "SiparisNo": "SIP-2026-009",
            "CariId": 12,
            "CariUnvan": "ERMAY MOBİL TEST CARİ",
            "Tarih": "2026-12-27T11:00:00",
            "TeslimatTarihi": "2027-01-05T00:00:00",
            "GenelToplam": 2400.0,
            "Durum": "Beklemede",
            "OdemeBilgisi": "30 Gün Vade",
            "Aciklama": "Acil sevkiyat"
          },
          "Detaylar": [
            {
              "Id": 1,
              "SiparisId": 1000000002,
              "StokId": 5,
              "StokKodu": "STK-001",
              "StokAdi": "Fon Perde Kumaş",
              "Miktar": 20.0,
              "Birim": "Metre",
              "BirimFiyat": 100.0,
              "KdvOrani": 20,
              "Tutar": 2400.0,
              "MiktarAciklama": "2 Top x 10m",
              "Aciklama": "Paketli"
            }
          ],
          "Cari": {
            "Id": 12,
            "Kod": "CR-012",
            "Unvan": "ERMAY MOBİL TEST CARİ",
            "VergiDairesi": "Esenler",
            "VergiNo": "1234567890",
            "Adres": "İstanbul",
            "Telefon": "0212 000 00 00"
          },
          "ShowLogo": false,
          "Size": "A5",
          "Orientation": "Dikey"
        }
        """;

        var siparisReq = JsonSerializer.Deserialize<SiparisRequest>(siparisJson, options);
        Assert.NotNull(siparisReq);
        Assert.Equal(new DateTime(2027, 1, 5), siparisReq!.Siparis.TeslimatTarihi);
        Assert.Single(siparisReq.Detaylar);
        Assert.Equal("2 Top x 10m", siparisReq.Detaylar[0].MiktarAciklama);

        IPdfService pdfService = new PdfService
        {
            ShowLogoFatura = faturaReq.ShowLogo,
            ShowLogoSiparis = siparisReq.ShowLogo
        };

        var faturaBytes = await pdfService.GenerateFaturaPdfBytesAsync(faturaReq.Fatura, faturaReq.Detaylar);
        Assert.NotNull(faturaBytes);
        Assert.True(faturaBytes.Length > 1000);
        Assert.Equal("%PDF-", Encoding.ASCII.GetString(faturaBytes, 0, 5));

        var siparisBytes = await pdfService.GenerateSiparisPdfBytesAsync(siparisReq.Siparis, siparisReq.Detaylar, siparisReq.Cari);
        Assert.NotNull(siparisBytes);
        Assert.True(siparisBytes.Length > 1000);
        Assert.Equal("%PDF-", Encoding.ASCII.GetString(siparisBytes, 0, 5));
    }

    [Fact]
    public async Task VadeRaporuRequest_JsonDeserialization_ProducesValidPdfBytes()
    {
        var options = CreateFunctionsCompatiblePdfJsonOptions();
        var vadeJson = """
        {
          "items": [
            {
              "evrakNo": "FTR-2026-101",
              "tur": "Satış Faturası",
              "cariAdi": "KAYA TEKSTİL",
              "vadeTarihi": "2026-12-20T00:00:00",
              "tutar": 15000.50,
              "durum": "Vadesi Geçmiş",
              "sonOdemeText": "05.12.2026",
              "vadesiGecmisTutar": 15000.50,
              "altBilgi": "7 gün gecikme"
            },
            {
              "evrakNo": "CEK-2026-205",
              "tur": "Alınan Çek",
              "cariAdi": "YILDIZ PERDE",
              "vadeTarihi": "2027-01-15T00:00:00",
              "tutar": 25000.0,
              "durum": "Yaklaşıyor",
              "sonOdemeText": "—",
              "vadesiGecmisTutar": 0.0,
              "altBilgi": "Garanti BBVA"
            }
          ],
          "showLogo": false,
          "themeColor": "SwissRed",
          "activeReportYear": 2026
        }
        """;

        var vadeReq = JsonSerializer.Deserialize<VadeRaporuRequest>(vadeJson, options);
        Assert.NotNull(vadeReq);
        Assert.Equal(2, vadeReq!.Items.Count);
        Assert.Equal("FTR-2026-101", vadeReq.Items[0].EvrakNo);
        Assert.Equal(15000.50m, vadeReq.Items[0].VadesiGecmisTutar);

        IPdfService pdfService = new PdfService
        {
            ShowLogoRaporlar = vadeReq.ShowLogo,
            ActiveReportTheme = ReportPdfTheme.SwissRed,
            ActiveReportYear = vadeReq.ActiveReportYear ?? 2026
        };

        var vadeBytes = await pdfService.GenerateVadeRaporuPdfBytesAsync(vadeReq.Items);
        Assert.NotNull(vadeBytes);
        Assert.True(vadeBytes.Length > 1000);
        Assert.Equal("%PDF-", Encoding.ASCII.GetString(vadeBytes, 0, 5));
    }
}
