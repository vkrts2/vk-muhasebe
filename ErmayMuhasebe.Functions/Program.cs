using System.Globalization;
using System.Text.Json;
using System.Text.Json.Serialization;
using ErmayMuhasebe.Models;
using ErmayMuhasebe.Services;
using Microsoft.AspNetCore.Mvc;
using QuestPDF.Infrastructure;

var builder = WebApplication.CreateBuilder(args);

// Set default culture to tr-TR for currency and date formats
var culture = new CultureInfo("tr-TR");
CultureInfo.DefaultThreadCurrentCulture = culture;
CultureInfo.DefaultThreadCurrentUICulture = culture;

// Set QuestPDF License and load bundled Roboto fonts once at startup
try
{
    QuestPDF.Settings.License = LicenseType.Community;
    Console.WriteLine("[SYSTEM] QuestPDF V2.0 (SwissAudit) lisansı aktif edildi.");
}
catch (Exception ex)
{
    Console.WriteLine("[SYSTEM] Lisans Hatası: " + ex.Message);
}

bool anyFontLoaded = false;
string baseDir = AppDomain.CurrentDomain.BaseDirectory;

try
{
    Console.WriteLine($"[FONT] Base Directory: {baseDir}");
    string[] fontPaths =
    {
        Path.Combine(baseDir, "wwwroot", "css", "fonts"),
        Path.Combine(Directory.GetCurrentDirectory(), "wwwroot", "css", "fonts"),
        Path.Combine(Directory.GetCurrentDirectory(), "..", "ErmayMuhasebe.Shared", "wwwroot", "css", "fonts")
    };

    foreach (var fontDir in fontPaths)
    {
        if (!Directory.Exists(fontDir)) continue;
        string reg = Path.Combine(fontDir, "Roboto-Regular.ttf");
        string bold = Path.Combine(fontDir, "Roboto-Bold.ttf");
        if (File.Exists(reg))
        {
            try
            {
                using var stream = File.OpenRead(reg);
                QuestPDF.Drawing.FontManager.RegisterFont(stream);
                Console.WriteLine($"[FONT] Roboto-Regular yüklendi: {reg}");
                anyFontLoaded = true;
            }
            catch (Exception ex)
            {
                Console.WriteLine($"[FONT] HATA (Regular): {ex.Message}");
            }
        }
        if (File.Exists(bold))
        {
            try
            {
                using var stream = File.OpenRead(bold);
                QuestPDF.Drawing.FontManager.RegisterFont(stream);
                Console.WriteLine($"[FONT] Roboto-Bold yüklendi: {bold}");
            }
            catch (Exception ex)
            {
                Console.WriteLine($"[FONT] HATA (Bold): {ex.Message}");
            }
        }
        if (anyFontLoaded) break;
    }
}
catch (Exception fontGlobalEx)
{
    Console.WriteLine("[FONT] Kritik Font Hatası: " + fontGlobalEx.Message);
}

// Register PdfService & IPdfService as Scoped so every HTTP request gets an isolated instance
// (ActiveReportTheme, ActiveReportYear, LogoBytes, ShowLogo* never leak across concurrent requests).
builder.Services.AddScoped<PdfService>(_ =>
{
    var service = new PdfService();
    if (anyFontLoaded)
    {
        service.DefaultFontFamily = "Roboto";
    }
    return service;
});
builder.Services.AddScoped<IPdfService>(sp => sp.GetRequiredService<PdfService>());

static void ConfigurePdfJsonOptions(JsonSerializerOptions options)
{
    options.MaxDepth = 256;
    options.PropertyNameCaseInsensitive = true;
    options.NumberHandling = JsonNumberHandling.AllowReadingFromString;
    options.Converters.Add(new ByteArrayBase64Converter());
    options.Converters.Add(new LabelValueTupleConverter());
}

builder.Services.ConfigureHttpJsonOptions(options => ConfigurePdfJsonOptions(options.SerializerOptions));
builder.Services.Configure<Microsoft.AspNetCore.Http.Json.JsonOptions>(options => ConfigurePdfJsonOptions(options.SerializerOptions));

// Explicitly set max request body size for Kestrel
builder.WebHost.ConfigureKestrel(serverOptions =>
{
    serverOptions.Limits.MaxRequestBodySize = 100 * 1024 * 1024; // 100MB
});

// 1. CORS Service Configuration
builder.Services.AddCors(options =>
{
    options.AddPolicy("AllowAll", policy =>
    {
        policy.AllowAnyOrigin()
              .AllowAnyMethod()
              .AllowAnyHeader();
    });
});

var app = builder.Build();

// 2. ULTRA-PERMISSIVE CORS & OPTIONAL API KEY MIDDLEWARE
app.Use(async (context, next) =>
{
    context.Response.Headers["Access-Control-Allow-Origin"] = "*";
    context.Response.Headers["Access-Control-Allow-Methods"] = "GET, POST, PUT, DELETE, OPTIONS";
    context.Response.Headers["Access-Control-Allow-Headers"] = "Content-Type, Authorization, Accept, X-Requested-With, X-API-Key";
    context.Response.Headers["Access-Control-Max-Age"] = "86400";

    if (context.Request.Method == "OPTIONS")
    {
        context.Response.StatusCode = 200;
        await context.Response.CompleteAsync();
        return;
    }

    var requiredApiKey = Environment.GetEnvironmentVariable("PDF_API_KEY");
    if (!string.IsNullOrEmpty(requiredApiKey) && context.Request.Path.StartsWithSegments("/generate"))
    {
        var providedKey = context.Request.Headers["X-API-Key"].FirstOrDefault();
        if (string.IsNullOrEmpty(providedKey) && context.Request.Headers.ContainsKey("Authorization"))
        {
            var authHeader = context.Request.Headers["Authorization"].ToString();
            if (authHeader.StartsWith("Bearer ", StringComparison.OrdinalIgnoreCase))
                providedKey = authHeader.Substring(7).Trim();
        }

        if (string.IsNullOrEmpty(providedKey) || !string.Equals(providedKey, requiredApiKey, StringComparison.Ordinal))
        {
            context.Response.StatusCode = 401;
            await context.Response.WriteAsJsonAsync(new { error = "Unauthorized: Invalid or missing API Key" });
            return;
        }
    }

    Console.WriteLine($"[API-LOG] Request: {context.Request.Method} {context.Request.Path}");
    await next();
});

// 3. Standard Routing & CORS
app.UseRouting();
app.UseCors("AllowAll");

// V2.0 SwissAudit Identity & Health Endpoints
app.MapGet("/", () => "Ermay Muhasebe PDF API V2.0 (SwissAudit) - Status: OK");
app.MapGet("/health", () => Results.Ok(new
{
    status = "ok",
    version = "2.0",
    engine = "QuestPDF",
    design = "SwissAudit",
    fontsLoaded = anyFontLoaded
}));

// Startup banner
var port = Environment.GetEnvironmentVariable("PORT") ?? "5244";
Console.WriteLine("\n" + new string('=', 48));
Console.WriteLine("ERMAY MUHASEBE PDF API V2.0 (SwissAudit) CALISIYOR");
Console.WriteLine("------------------------------------------------");
Console.WriteLine($"Port: {port} | FontsLoaded: {anyFontLoaded}");
Console.WriteLine(new string('=', 48) + "\n");

static ReportPdfTheme NormalizeReportTheme(string? themeColor)
{
    if (string.IsNullOrWhiteSpace(themeColor))
        return ReportPdfTheme.SwissRed;

    var normalized = themeColor.Trim().ToLower(CultureInfo.InvariantCulture);
    return normalized switch
    {
        "lacivert" or "navy" or "auditnavy" or "audit_navy" or "audit-navy" => ReportPdfTheme.AuditNavy,
        "kirmizi" or "kırmızı" or "red" or "swissred" or "swiss_red" or "swiss-red" => ReportPdfTheme.SwissRed,
        _ => ReportPdfTheme.SwissRed
    };
}

static void ApplyReportContext(IPdfService pdfService, byte[]? logoBytes, bool showLogo, string? themeColor = null, int? activeReportYear = null)
{
    pdfService.LogoBytes = (logoBytes != null && logoBytes.Length > 0) ? logoBytes : Array.Empty<byte>();
    pdfService.ShowLogoRaporlar = showLogo;
    pdfService.ActiveReportTheme = NormalizeReportTheme(themeColor);
    pdfService.ActiveReportYear = (activeReportYear is >= 2000 and <= 2100) ? activeReportYear.Value : DateTime.Now.Year;
}

static string SanitizeDownloadFileName(string? rawName, string fallback = "Rapor")
{
    var name = string.IsNullOrWhiteSpace(rawName) ? fallback : rawName.Trim();
    var invalid = Path.GetInvalidFileNameChars();
    var cleaned = new string(name.Select(c => invalid.Contains(c) ? '_' : c).ToArray()).Replace(" ", "_");
    return string.IsNullOrWhiteSpace(cleaned) ? fallback : cleaned;
}

static List<ReportSection> NormalizeSections(List<ReportSection>? sections)
{
    if (sections == null) return new List<ReportSection>();

    foreach (var sec in sections)
    {
        sec.Title ??= "";
        sec.Headers ??= Array.Empty<string>();
        sec.Rows ??= new List<string[]>();
        sec.LeftChartTitle ??= "PERFORMANS ANALİZİ";
        sec.RightChartTitle ??= "DAĞILIM ANALİZİ";
        sec.ActualLabel ??= "Gerçekleşen";
        sec.TargetLabel ??= "Hedef";
        sec.ExtraCharts ??= new List<ReportChart>();
        foreach (var chart in sec.ExtraCharts)
        {
            chart.Title ??= "";
            chart.ActualLabel ??= "Alınan";
            chart.TargetLabel ??= "Yönlendirilen";
        }
    }

    return sections;
}

// --- Document Endpoints ---

app.MapPost("/generate/fatura", async (IPdfService pdfService, [FromBody] FaturaRequest request) =>
{
    try
    {
        pdfService.LogoBytes = (request.LogoBytes != null && request.LogoBytes.Length > 0) ? request.LogoBytes : Array.Empty<byte>();
        pdfService.ShowLogoFatura = request.ShowLogo;
        if (!string.IsNullOrEmpty(request.Size)) pdfService.FaturaSize = request.Size;
        if (!string.IsNullOrEmpty(request.Orientation)) pdfService.FaturaOrientation = request.Orientation;
        pdfService.AktifFaturaTasarimi = request.Tasarim;
        var pdfBytes = await pdfService.GenerateFaturaPdfBytesAsync(request.Fatura, request.Detaylar ?? new List<FaturaDetay>());
        return Results.File(pdfBytes, "application/pdf", $"{SanitizeDownloadFileName($"Fatura_{request.Fatura?.FaturaNo}", "Fatura")}.pdf");
    }
    catch (Exception ex)
    {
        Console.WriteLine($"HATA (Fatura): {ex.Message}");
        return Results.Problem(ex.Message);
    }
});

app.MapPost("/generate/teklif", async (IPdfService pdfService, [FromBody] TeklifRequest request) =>
{
    try
    {
        pdfService.LogoBytes = (request.LogoBytes != null && request.LogoBytes.Length > 0) ? request.LogoBytes : Array.Empty<byte>();
        pdfService.ShowLogoTeklif = request.ShowLogo;
        if (!string.IsNullOrEmpty(request.Size)) pdfService.TeklifSize = request.Size;
        if (!string.IsNullOrEmpty(request.Orientation)) pdfService.TeklifOrientation = request.Orientation;
        var pdfBytes = await pdfService.GenerateTeklifPdfBytesAsync(request.Teklif, request.Detaylar ?? new List<TeklifDetay>(), request.Cari);
        return Results.File(pdfBytes, "application/pdf", $"{SanitizeDownloadFileName($"Teklif_{request.Teklif?.TeklifNo}", "Teklif")}.pdf");
    }
    catch (Exception ex)
    {
        Console.WriteLine($"HATA (Teklif): {ex.Message}");
        return Results.Problem(ex.Message);
    }
});

app.MapPost("/generate/siparis", async (IPdfService pdfService, [FromBody] SiparisRequest request) =>
{
    try
    {
        pdfService.LogoBytes = (request.LogoBytes != null && request.LogoBytes.Length > 0) ? request.LogoBytes : Array.Empty<byte>();
        pdfService.ShowLogoSiparis = request.ShowLogo;
        if (!string.IsNullOrEmpty(request.Size)) pdfService.SiparisSize = request.Size;
        if (!string.IsNullOrEmpty(request.Orientation)) pdfService.SiparisOrientation = request.Orientation;
        var pdfBytes = await pdfService.GenerateSiparisPdfBytesAsync(request.Siparis, request.Detaylar ?? new List<SiparisDetay>(), request.Cari);
        return Results.File(pdfBytes, "application/pdf", $"{SanitizeDownloadFileName($"Siparis_{request.Siparis?.SiparisNo}", "Siparis")}.pdf");
    }
    catch (Exception ex)
    {
        Console.WriteLine($"HATA (Siparis): {ex.Message}");
        return Results.Problem(ex.Message);
    }
});

// --- SwissAudit Report Endpoints (Canonical + Aliases) ---

async Task<IResult> HandleGenericReportAsync(IPdfService pdfService, GenericTableRequest request)
{
    try
    {
        ApplyReportContext(pdfService, request.LogoBytes, request.ShowLogo, request.ThemeColor, request.ActiveReportYear);
        var title = string.IsNullOrWhiteSpace(request.Title) ? "RAPOR" : request.Title;
        var pdfBytes = await pdfService.GenerateGenericTablePdfBytesAsync(
            title,
            request.Headers ?? Array.Empty<string>(),
            request.Rows ?? new List<string[]>(),
            request.Subtitle);
        return Results.File(pdfBytes, "application/pdf", $"{SanitizeDownloadFileName(title)}.pdf");
    }
    catch (Exception ex)
    {
        Console.WriteLine($"HATA (Generic PDF): {ex.Message}");
        return Results.Problem(ex.Message);
    }
}

app.MapPost("/generate/generic", HandleGenericReportAsync);
app.MapPost("/generate/generic-table", HandleGenericReportAsync);

async Task<IResult> HandleConsolidatedReportAsync(IPdfService pdfService, ConsolidatedReportRequest request)
{
    try
    {
        ApplyReportContext(pdfService, request.LogoBytes, request.ShowLogo, request.ThemeColor, request.ActiveReportYear);
        var title = string.IsNullOrWhiteSpace(request.Title) ? "GENEL RAPOR PAKETİ" : request.Title;
        var sections = NormalizeSections(request.Sections);
        Console.WriteLine($"[SwissAudit] Konsolide PDF Üretiliyor: {title} ({sections.Count} bölüm, Tema={pdfService.ActiveReportTheme}, Yıl={pdfService.ActiveReportYear})");
        var pdfBytes = await pdfService.GenerateConsolidatedReportPdfBytesAsync(title, sections);
        return Results.File(pdfBytes, "application/pdf", $"{SanitizeDownloadFileName(title)}.pdf");
    }
    catch (Exception ex)
    {
        Console.WriteLine($"HATA (Konsolide PDF): {ex.Message}");
        return Results.Problem(ex.Message);
    }
}

app.MapPost("/generate/consolidated", HandleConsolidatedReportAsync);
app.MapPost("/generate/consolidated-report", HandleConsolidatedReportAsync);

async Task<IResult> HandleBudgetReportAsync(IPdfService pdfService, BudgetReportRequest request)
{
    try
    {
        ApplyReportContext(pdfService, request.LogoBytes, request.ShowLogo, request.ThemeColor, request.ActiveReportYear);
        var title = string.IsNullOrWhiteSpace(request.Title) ? "BÜTÇE PERFORMANS RAPORU" : request.Title;
        var annual = (request.Annual ?? new List<ChartDataItem>()).Select(x => new ChartDataItem { Label = x.Label, Value = x.Value, Target = x.Target, Actual = x.Actual }).ToList();
        var monthly = (request.Monthly ?? new List<ChartDataItem>()).Select(x => new ChartDataItem { Label = x.Label, Value = x.Value, Target = x.Target, Actual = x.Actual }).ToList();
        var weekly = (request.Weekly ?? new List<ChartDataItem>()).Select(x => new ChartDataItem { Label = x.Label, Value = x.Value, Target = x.Target, Actual = x.Actual }).ToList();

        var pdfBytes = await pdfService.GenerateBudgetReportPdfBytesAsync(title, annual, monthly, weekly);
        return Results.File(pdfBytes, "application/pdf", $"{SanitizeDownloadFileName(title, "Butce_Raporu")}.pdf");
    }
    catch (Exception ex)
    {
        Console.WriteLine($"HATA (Budget PDF): {ex.Message}");
        return Results.Problem(ex.Message);
    }
}

app.MapPost("/generate/budget", HandleBudgetReportAsync);
app.MapPost("/generate/budget-report", HandleBudgetReportAsync);

// --- Receipts, Statements & List Endpoints ---

app.MapPost("/generate/makbuz", async (IPdfService pdfService, [FromBody] MakbuzRequest request) =>
{
    try
    {
        pdfService.LogoBytes = (request.LogoBytes != null && request.LogoBytes.Length > 0) ? request.LogoBytes : Array.Empty<byte>();
        if (pdfService is PdfService concrete)
        {
            concrete.ShowLogoTahsilat = request.ShowLogo;
            concrete.ShowLogoOdeme = request.ShowLogo;
            concrete.ShowLogoAcilisBakiye = request.ShowLogo;
        }
        pdfService.ShowLogoRaporlar = request.ShowLogo;
        var pdfBytes = await pdfService.GenerateMakbuzPdfBytesAsync(request.MakbuzTipi, request.CariUnvan, request.Tarih, request.Tutar, request.Aciklama);
        return Results.File(pdfBytes, "application/pdf", "Makbuz.pdf");
    }
    catch (Exception ex)
    {
        return Results.Problem(ex.Message);
    }
});

app.MapPost("/generate/makbuz-from-kasa", async (IPdfService pdfService, [FromBody] KasaMakbuzRequest request) =>
{
    try
    {
        pdfService.LogoBytes = (request.LogoBytes != null && request.LogoBytes.Length > 0) ? request.LogoBytes : Array.Empty<byte>();
        if (pdfService is PdfService concrete)
        {
            concrete.ShowLogoTahsilat = request.ShowLogo;
            concrete.ShowLogoOdeme = request.ShowLogo;
            concrete.ShowLogoAcilisBakiye = request.ShowLogo;
        }
        pdfService.ShowLogoRaporlar = request.ShowLogo;
        var pdfBytes = await pdfService.GenerateMakbuzFromKasaPdfBytesAsync(request.Hareket);
        return Results.File(pdfBytes, "application/pdf", "KasaMakbuz.pdf");
    }
    catch (Exception ex)
    {
        Console.WriteLine($"HATA (Kasa Makbuz PDF): {ex.Message}");
        return Results.Problem(ex.Message);
    }
});

app.MapPost("/generate/eft", async (IPdfService pdfService, [FromBody] EftRequest request) =>
{
    try
    {
        pdfService.LogoBytes = (request.LogoBytes != null && request.LogoBytes.Length > 0) ? request.LogoBytes : Array.Empty<byte>();
        if (pdfService is PdfService concrete) concrete.ShowLogoTahsilat = request.ShowLogo;
        var pdfBytes = await pdfService.GenerateEftSlipPdfBytesAsync(request.Islem);
        return Results.File(pdfBytes, "application/pdf", "EftSlip.pdf");
    }
    catch (Exception ex)
    {
        return Results.Problem(ex.Message);
    }
});

app.MapPost("/generate/kk", async (IPdfService pdfService, [FromBody] KkRequest request) =>
{
    try
    {
        pdfService.LogoBytes = (request.LogoBytes != null && request.LogoBytes.Length > 0) ? request.LogoBytes : Array.Empty<byte>();
        if (pdfService is PdfService concrete) concrete.ShowLogoTahsilat = request.ShowLogo;
        var pdfBytes = await pdfService.GenerateKrediKartiSlipPdfBytesAsync(request.Islem);
        return Results.File(pdfBytes, "application/pdf", "KkSlip.pdf");
    }
    catch (Exception ex)
    {
        return Results.Problem(ex.Message);
    }
});

app.MapPost("/generate/ekstre", async (IPdfService pdfService, [FromBody] EkstreRequest request) =>
{
    try
    {
        ApplyReportContext(pdfService, request.LogoBytes, request.ShowLogo, request.ThemeColor, request.ActiveReportYear);
        pdfService.ShowLogoEkstre = request.ShowLogo;
        var pdfBytes = await pdfService.GenerateCariEkstrePdfBytesAsync(request.Cari, request.Hareketler ?? new List<CariHareket>());
        return Results.File(pdfBytes, "application/pdf", $"{SanitizeDownloadFileName($"Ekstre_{request.Cari?.Unvan}_{DateTime.Now:ddMMyyyy}", "Ekstre")}.pdf");
    }
    catch (Exception ex)
    {
        Console.WriteLine($"HATA (Ekstre): {ex.Message}");
        return Results.Problem(ex.Message);
    }
});

app.MapPost("/generate/ekstre-detayli", async (IPdfService pdfService, [FromBody] DetayliEkstreRequest request) =>
{
    try
    {
        ApplyReportContext(pdfService, request.LogoBytes, request.ShowLogo, request.ThemeColor, request.ActiveReportYear);
        pdfService.ShowLogoEkstre = request.ShowLogo;
        var pdfBytes = await pdfService.GenerateDetayliCariEkstrePdfBytesAsync(request.Cari, request.Hareketler ?? new List<CariHareket>(), request.DetayDictionary ?? new Dictionary<int, List<FaturaDetay>>());
        return Results.File(pdfBytes, "application/pdf", $"{SanitizeDownloadFileName($"DetayliEkstre_{request.Cari?.Unvan}_{DateTime.Now:ddMMyyyy}", "DetayliEkstre")}.pdf");
    }
    catch (Exception ex)
    {
        Console.WriteLine($"HATA (Detaylı Ekstre): {ex.Message}");
        return Results.Problem(ex.Message);
    }
});

app.MapPost("/generate/fatura-batch", async (IPdfService pdfService, [FromBody] List<FaturaRequest> requests) =>
{
    try
    {
        if (requests == null || !requests.Any()) return Results.BadRequest("Hata: Fatura listesi boş.");

        var first = requests.First();
        pdfService.LogoBytes = (first.LogoBytes != null && first.LogoBytes.Length > 0) ? first.LogoBytes : Array.Empty<byte>();
        pdfService.ShowLogoFatura = first.ShowLogo;

        var pdfBytes = await pdfService.GenerateFaturaBatchPdfBytesAsync(requests.Select(r => (r.Fatura, r.Detaylar ?? new List<FaturaDetay>())).ToList());
        return Results.File(pdfBytes, "application/pdf", $"Toplu_Faturalar_{DateTime.Now:yyyyMMdd}.pdf");
    }
    catch (Exception ex)
    {
        Console.WriteLine($"HATA (Toplu Fatura): {ex.Message}");
        return Results.Problem(ex.Message);
    }
});

app.MapPost("/generate/stok-list", async (IPdfService pdfService, [FromBody] StokListReportRequest request) =>
{
    try
    {
        ApplyReportContext(pdfService, request.LogoBytes, request.ShowLogo, request.ThemeColor, request.ActiveReportYear);
        var pdfBytes = await pdfService.GenerateStokListPdfBytesAsync(request.Stoklar ?? new List<StokKart>());
        return Results.File(pdfBytes, "application/pdf", $"TopluStokRaporu_{DateTime.Now:ddMMyyyy}.pdf");
    }
    catch (Exception ex)
    {
        Console.WriteLine($"HATA (Stok Listesi PDF): {ex.Message}");
        return Results.Problem(ex.Message);
    }
});

app.MapPost("/generate/stok-hareket", async (IPdfService pdfService, [FromBody] StokHareketReportRequest request) =>
{
    try
    {
        ApplyReportContext(pdfService, request.LogoBytes, request.ShowLogo, request.ThemeColor, request.ActiveReportYear);
        var pdfBytes = await pdfService.GenerateStokHareketleriPdfBytesAsync(request.Stok ?? new StokKart(), request.Hareketler ?? new List<StokHareket>());
        return Results.File(pdfBytes, "application/pdf", $"{SanitizeDownloadFileName($"StokHareket_{request.Stok?.StokKodu ?? "rapor"}", "StokHareket")}.pdf");
    }
    catch (Exception ex)
    {
        Console.WriteLine($"HATA (Stok Hareket PDF): {ex.Message}");
        return Results.Problem(ex.Message);
    }
});

app.MapPost("/generate/kasa-ekstre", async (IPdfService pdfService, [FromBody] KasaEkstreRequest request) =>
{
    try
    {
        ApplyReportContext(pdfService, request.LogoBytes, request.ShowLogo, request.ThemeColor, request.ActiveReportYear);
        var pdfBytes = await pdfService.GenerateKasaEkstrePdfBytesAsync(request.Kasa ?? new BankaKart(), request.Hareketler ?? new List<KasaHareket>());
        return Results.File(pdfBytes, "application/pdf", $"{SanitizeDownloadFileName($"KasaEkstresi_{request.Kasa?.BankaAdi ?? "rapor"}", "KasaEkstresi")}.pdf");
    }
    catch (Exception ex)
    {
        Console.WriteLine($"HATA (Kasa Ekstresi PDF): {ex.Message}");
        return Results.Problem(ex.Message);
    }
});

app.MapPost("/generate/cek", async (IPdfService pdfService, [FromBody] CekRequest request) =>
{
    try
    {
        ApplyReportContext(pdfService, request.LogoBytes, request.ShowLogo);
        var pdfBytes = await pdfService.GenerateCekPdfBytesAsync(request.Cek ?? new Cek());
        return Results.File(pdfBytes, "application/pdf", $"{SanitizeDownloadFileName($"Cek_{request.Cek?.PortfoyNo ?? "form"}", "Cek")}.pdf");
    }
    catch (Exception ex)
    {
        Console.WriteLine($"HATA (Çek PDF): {ex.Message}");
        return Results.Problem(ex.Message);
    }
});

app.MapPost("/generate/cek-list", async (IPdfService pdfService, [FromBody] CekListRequest request) =>
{
    try
    {
        ApplyReportContext(pdfService, request.LogoBytes, request.ShowLogo, request.ThemeColor, request.ActiveReportYear);
        var pdfBytes = await pdfService.GenerateCekListPdfBytesAsync(request.Cekler ?? new List<Cek>());
        return Results.File(pdfBytes, "application/pdf", $"CekListesi_{DateTime.Now:ddMMyyyy}.pdf");
    }
    catch (Exception ex)
    {
        Console.WriteLine($"HATA (Çek Listesi PDF): {ex.Message}");
        return Results.Problem(ex.Message);
    }
});

app.MapPost("/generate/kk-list", async (IPdfService pdfService, [FromBody] KrediKartiListRequest request) =>
{
    try
    {
        ApplyReportContext(pdfService, request.LogoBytes, request.ShowLogo, request.ThemeColor, request.ActiveReportYear);
        var pdfBytes = await pdfService.GenerateKrediKartiListPdfBytesAsync(request.Islemler ?? new List<KrediKartiIslem>());
        return Results.File(pdfBytes, "application/pdf", $"KrediKartiIslemleri_{DateTime.Now:ddMMyyyy}.pdf");
    }
    catch (Exception ex)
    {
        Console.WriteLine($"HATA (KK Listesi PDF): {ex.Message}");
        return Results.Problem(ex.Message);
    }
});

app.MapPost("/generate/eft-list", async (IPdfService pdfService, [FromBody] EftListRequest request) =>
{
    try
    {
        ApplyReportContext(pdfService, request.LogoBytes, request.ShowLogo, request.ThemeColor, request.ActiveReportYear);
        var pdfBytes = await pdfService.GenerateEftListPdfBytesAsync(request.Islemler ?? new List<EftIslem>());
        return Results.File(pdfBytes, "application/pdf", $"EftIslemleri_{DateTime.Now:ddMMyyyy}.pdf");
    }
    catch (Exception ex)
    {
        Console.WriteLine($"HATA (EFT Listesi PDF): {ex.Message}");
        return Results.Problem(ex.Message);
    }
});

app.MapPost("/generate/kasa-list", async (IPdfService pdfService, [FromBody] KasaListRequest request) =>
{
    try
    {
        ApplyReportContext(pdfService, request.LogoBytes, request.ShowLogo, request.ThemeColor, request.ActiveReportYear);
        var pdfBytes = await pdfService.GenerateKasaListesiPdfBytesAsync(request.Kasalar ?? new List<BankaKart>());
        return Results.File(pdfBytes, "application/pdf", $"KasaListesi_{DateTime.Now:ddMMyyyy}.pdf");
    }
    catch (Exception ex)
    {
        Console.WriteLine($"HATA (Kasa Listesi PDF): {ex.Message}");
        return Results.Problem(ex.Message);
    }
});

app.MapPost("/generate/fatura-list", async (IPdfService pdfService, [FromBody] FaturaListRequest request) =>
{
    try
    {
        ApplyReportContext(pdfService, request.LogoBytes, request.ShowLogo, request.ThemeColor, request.ActiveReportYear);
        var pdfBytes = await pdfService.GenerateFaturaListPdfBytesAsync(request.Faturalar ?? new List<Fatura>(), request.StartDate, request.EndDate);
        return Results.File(pdfBytes, "application/pdf", $"FaturaListesi_{DateTime.Now:ddMMyyyy}.pdf");
    }
    catch (Exception ex)
    {
        Console.WriteLine($"HATA (Fatura Listesi PDF): {ex.Message}");
        return Results.Problem(ex.Message);
    }
});

async Task<IResult> HandleVadeRaporuAsync(IPdfService pdfService, VadeRaporuRequest request)
{
    try
    {
        ApplyReportContext(pdfService, request.LogoBytes, request.ShowLogo, request.ThemeColor, request.ActiveReportYear);
        var pdfBytes = await pdfService.GenerateVadeRaporuPdfBytesAsync(request.Items ?? new List<VadeReportItem>());
        return Results.File(pdfBytes, "application/pdf", $"VadeRaporu_{DateTime.Now:ddMMyyyy}.pdf");
    }
    catch (Exception ex)
    {
        Console.WriteLine($"HATA (Vade Raporu PDF): {ex.Message}");
        return Results.Problem(ex.Message);
    }
}

app.MapPost("/generate/vade", HandleVadeRaporuAsync);
app.MapPost("/generate/vade-rapor", HandleVadeRaporuAsync);

app.MapPost("/generate/adres-etiketi", async (IPdfService pdfService, [FromBody] AdresEtiketiRequest request) =>
{
    try
    {
        pdfService.LogoBytes = (request.LogoBytes != null && request.LogoBytes.Length > 0) ? request.LogoBytes : Array.Empty<byte>();
        var pdfBytes = await pdfService.GenerateAdresEtiketiPdfBytesAsync(request.Unvan, request.AdSoyad, request.Adres, request.IlIlce, request.PostaKodu, request.Telefon);
        return Results.File(pdfBytes, "application/pdf", "AdresEtiketi.pdf");
    }
    catch (Exception ex)
    {
        Console.WriteLine($"HATA (Adres Etiketi PDF): {ex.Message}");
        return Results.Problem(ex.Message);
    }
});

async Task<IResult> HandleFinansRaporAsync(IPdfService pdfService, FinansRaporRequest request)
{
    try
    {
        ApplyReportContext(pdfService, request.LogoBytes, request.ShowLogo, request.ThemeColor, request.ActiveReportYear);
        var title = string.IsNullOrWhiteSpace(request.Title) ? "FİNANS RAPORU" : request.Title;
        var pdfBytes = await pdfService.GenerateFinansRaporPdfBytesAsync(title, request.Data);
        return Results.File(pdfBytes, "application/pdf", $"{SanitizeDownloadFileName(title, "FinansRaporu")}_{DateTime.Now:ddMMyyyy}.pdf");
    }
    catch (Exception ex)
    {
        Console.WriteLine($"HATA (Finans Raporu PDF): {ex.Message}");
        return Results.Problem(ex.Message);
    }
}

app.MapPost("/generate/finans", HandleFinansRaporAsync);
app.MapPost("/generate/finans-rapor", HandleFinansRaporAsync);

async Task<IResult> HandleMusteriTakipRaporAsync(IPdfService pdfService, MusteriTakipRaporRequest request)
{
    try
    {
        ApplyReportContext(pdfService, request.LogoBytes, request.ShowLogo, request.ThemeColor, request.ActiveReportYear);
        var klasor = request.Klasor ?? new MusteriTakipKlasor();
        var detaylar = request.Detaylar ?? new List<MusteriTakipDetay>();
        var pdfBytes = await pdfService.GenerateMusteriTakipRaporuPdfBytesAsync(klasor, detaylar);
        return Results.File(pdfBytes, "application/pdf", $"{SanitizeDownloadFileName($"MusteriTakip_{klasor.CariUnvan}", "MusteriTakip")}.pdf");
    }
    catch (Exception ex)
    {
        Console.WriteLine($"HATA (Müşteri Takip PDF): {ex.Message}");
        return Results.Problem(ex.Message);
    }
}

app.MapPost("/generate/musteri-takip", HandleMusteriTakipRaporAsync);
app.MapPost("/generate/musteri-takip-rapor", HandleMusteriTakipRaporAsync);

app.Run($"http://0.0.0.0:{port}");

// Custom converter to handle clean Base64, Data-URI Base64 (data:image/...;base64,), and byte arrays
public class ByteArrayBase64Converter : JsonConverter<byte[]>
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
            {
                clean = clean.Substring(base64Idx + 7);
            }
            clean = clean.Replace(" ", "").Replace("\r", "").Replace("\n", "").Replace("\t", "");
            clean = clean.Replace('-', '+').Replace('_', '/');

            try
            {
                int mod4 = clean.Length % 4;
                if (mod4 > 0) clean += new string('=', 4 - mod4);
                return Convert.FromBase64String(clean);
            }
            catch (Exception ex)
            {
                Console.WriteLine($"[Base64] Logo conversion failed: {ex.Message}");
                return Array.Empty<byte>();
            }
        }

        if (reader.TokenType == JsonTokenType.StartArray)
        {
            var byteList = new List<byte>();
            while (reader.Read())
            {
                if (reader.TokenType == JsonTokenType.EndArray)
                    break;
                if (reader.TokenType == JsonTokenType.Number && reader.TryGetByte(out var b))
                    byteList.Add(b);
            }
            return byteList.ToArray();
        }

        reader.Skip();
        return Array.Empty<byte>();
    }

    public override void Write(Utf8JsonWriter writer, byte[] value, JsonSerializerOptions options)
    {
        if (value == null)
            writer.WriteNullValue();
        else
            writer.WriteStringValue(Convert.ToBase64String(value));
    }
}

// Custom converter for (string Label, decimal Value) tuples used by ReportSection.SingleBarData,
// ReportSection.HorizontalBarData, and ReportChart.SingleData.
// Supports {"Label": "...", "Value": ...}, {"label": "...", "value": ...}, and {"Item1": "...", "Item2": ...}.
public class LabelValueTupleConverter : JsonConverter<(string Label, decimal Value)>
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
            if (!reader.Read())
                break;

            if (propName.Equals("Label", StringComparison.OrdinalIgnoreCase) ||
                propName.Equals("Item1", StringComparison.OrdinalIgnoreCase))
            {
                label = reader.TokenType == JsonTokenType.String
                    ? (reader.GetString() ?? string.Empty)
                    : (reader.TokenType == JsonTokenType.Null ? string.Empty : ReadScalarAsString(ref reader));
            }
            else if (propName.Equals("Value", StringComparison.OrdinalIgnoreCase) ||
                     propName.Equals("Item2", StringComparison.OrdinalIgnoreCase))
            {
                value = ReadDecimalValue(ref reader);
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

    private static string ReadScalarAsString(ref Utf8JsonReader reader)
    {
        return reader.TokenType switch
        {
            JsonTokenType.Number => reader.TryGetDecimal(out var d) ? d.ToString(CultureInfo.InvariantCulture) : reader.GetDouble().ToString(CultureInfo.InvariantCulture),
            JsonTokenType.True => "true",
            JsonTokenType.False => "false",
            _ => SkipAndEmpty(ref reader)
        };
    }

    private static decimal ReadDecimalValue(ref Utf8JsonReader reader)
    {
        if (reader.TokenType == JsonTokenType.Number)
        {
            if (reader.TryGetDecimal(out var dec)) return dec;
            if (reader.TryGetDouble(out var dbl)) return Convert.ToDecimal(dbl);
            return 0m;
        }
        if (reader.TokenType == JsonTokenType.String)
        {
            var s = reader.GetString();
            if (decimal.TryParse(s, NumberStyles.Any, CultureInfo.InvariantCulture, out var parsed))
                return parsed;
            if (decimal.TryParse(s, NumberStyles.Any, CultureInfo.GetCultureInfo("tr-TR"), out var parsedTr))
                return parsedTr;
            return 0m;
        }
        reader.Skip();
        return 0m;
    }

    private static string SkipAndEmpty(ref Utf8JsonReader reader)
    {
        reader.Skip();
        return string.Empty;
    }
}
