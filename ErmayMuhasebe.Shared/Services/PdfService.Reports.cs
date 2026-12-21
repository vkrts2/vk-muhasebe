using System;
using System.Collections.Generic;
using System.Globalization;
using System.IO;
using System.Linq;
using ErmayMuhasebe.Models;
using QuestPDF.Fluent;
using QuestPDF.Helpers;
using QuestPDF.Infrastructure;

namespace ErmayMuhasebe.Services;

public partial class PdfService
{
    private static readonly CultureInfo TrCulture = CultureInfo.GetCultureInfo("tr-TR");

    private static string GetReportThemePrefPath()
    {
        string dir = Path.Combine(
            Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData),
            "ErmayMuhasebe");
        return Path.Combine(dir, "report_pdf_theme.txt");
    }

    public static ReportPdfTheme LoadSavedReportThemePreference()
    {
        try
        {
            string path = GetReportThemePrefPath();
            if (File.Exists(path))
            {
                string raw = File.ReadAllText(path).Trim();
                if (Enum.TryParse<ReportPdfTheme>(raw, true, out var parsed))
                    return parsed;
            }
        }
        catch { }

        return ReportPdfTheme.SwissRed;
    }

    public static void SaveReportThemePreference(ReportPdfTheme theme)
    {
        try
        {
            string path = GetReportThemePrefPath();
            string? dir = Path.GetDirectoryName(path);
            if (!string.IsNullOrEmpty(dir) && !Directory.Exists(dir))
                Directory.CreateDirectory(dir);
            File.WriteAllText(path, theme.ToString());
        }
        catch { }
    }

    private int GetEffectiveReportYear()
        => (ActiveReportYear is >= 2000 and <= 2100) ? ActiveReportYear : DateTime.Now.Year;

    private static string CleanReportTitle(string? title)
    {
        if (string.IsNullOrWhiteSpace(title)) return "MALİ RAPOR";
        string t = title.Trim();
        string[] prefixes =
        {
            "ERMAY MUHASEBE - ",
            "ERMAY MUHASEBE — ",
            "ERMAY MUHASEBE – ",
            "ERMAY MUHASEBE: ",
            "ERMAY MUHASEBE-",
            "ERMAY MUHASEBE "
        };
        foreach (var prefix in prefixes)
        {
            if (t.StartsWith(prefix, StringComparison.OrdinalIgnoreCase))
            {
                t = t[prefix.Length..].Trim();
                break;
            }
        }
        return string.IsNullOrWhiteSpace(t) ? "MALİ RAPOR" : t;
    }

    private string BuildAuditDocumentCode(string title)
    {
        int hash = 17;
        foreach (char c in (title ?? "RPR"))
            hash = unchecked(hash * 31 + c);
        int code = Math.Abs(hash % 9000) + 1000;
        int yr = GetEffectiveReportYear();
        return $"AUD-{yr}{DateTime.Now:MMdd}-{code}";
    }

    private void ComposeSwissAuditHeader(
        IContainer container,
        string title,
        string? subtitle,
        string docCode,
        string metaLine,
        ReportThemePalette palette)
    {
        string yearStr = GetEffectiveReportYear().ToString("0000");
        string topDigits = yearStr[..2];
        string botDigits = yearStr[2..];
        string cleanTitle = CleanReportTitle(title).ToUpper(TrCulture);

        container.Column(col =>
        {
            col.Item().Row(row =>
            {
                // Sol & Orta: 2x2 çalışma yılı + logo + sade rapor başlığı (2. görsel formatı)
                row.RelativeItem(3).Row(leftRow =>
                {
                    leftRow.ConstantItem(48).BorderRight(1.6f).BorderColor(palette.Accent).PaddingRight(8).AlignMiddle().Column(yrCol =>
                    {
                        yrCol.Item().AlignCenter().Text(topDigits)
                            .FontSize(22).ExtraBold().FontColor(palette.Accent).LineHeight(0.86f);
                        yrCol.Item().AlignCenter().Text(botDigits)
                            .FontSize(22).ExtraBold().FontColor(palette.Accent).LineHeight(0.86f);
                    });

                    leftRow.RelativeItem().PaddingLeft(12).AlignMiddle().Column(titleCol =>
                    {
                        titleCol.Item().Row(headRow =>
                        {
                            if (ShowLogoRaporlar)
                            {
                                var logo = LoadLogoBytes();
                                if (logo != null && logo.Length > 0)
                                {
                                    headRow.ConstantItem(96).Height(34).AlignMiddle().Image(logo).FitArea();
                                    headRow.ConstantItem(10);
                                }
                            }

                            headRow.RelativeItem().AlignMiddle()
                                .Text(cleanTitle)
                                .FontSize(16).ExtraBold().FontColor(palette.Ink).LineHeight(1.08f);
                        });

                        if (!string.IsNullOrWhiteSpace(subtitle))
                        {
                            titleCol.Item().PaddingTop(4)
                                .Text(subtitle)
                                .FontSize(8.2f).FontColor(palette.InkSecondary);
                        }
                    });
                });

                // Sağ: Big-4 resmi belge künyesi
                row.ConstantItem(170).AlignRight().AlignMiddle().Column(metaCol =>
                {
                    metaCol.Item().AlignRight().Background(palette.AccentSoft)
                        .PaddingVertical(2).PaddingHorizontal(6)
                        .Text($"BELGE NO: {docCode}")
                        .FontSize(7).Bold().FontColor(palette.AccentDark);

                    metaCol.Item().PaddingTop(4).AlignRight()
                        .Text($"Düzenleme: {DateTime.Now:dd.MM.yyyy HH:mm}")
                        .FontSize(7.5f).FontColor(palette.InkSecondary);

                    if (!string.IsNullOrWhiteSpace(metaLine))
                    {
                        metaCol.Item().PaddingTop(1).AlignRight()
                            .Text(metaLine)
                            .FontSize(7.5f).Bold().FontColor(palette.Ink);
                    }
                });
            });

            // İsviçre kalın ana çizgi + ince vurgu çizgisi
            col.Item().PaddingTop(8).LineHorizontal(2.2f).LineColor(palette.RuleHeavy);
            col.Item().PaddingTop(1.5f).LineHorizontal(0.8f).LineColor(palette.Accent);
        });
    }

    private static void ComposeAuditSectionHeader(
        ColumnDescriptor col,
        string sectionNumber,
        string sectionTitle,
        string? description,
        ReportThemePalette palette)
    {
        col.Item().Column(hCol =>
        {
            hCol.Item().Row(r =>
            {
                r.ConstantItem(28).Text(sectionNumber)
                    .FontSize(10.5f).ExtraBold().FontColor(palette.Accent);
                r.RelativeItem().Text((sectionTitle ?? "").ToUpper(TrCulture))
                    .FontSize(10.5f).ExtraBold().FontColor(palette.Ink).LetterSpacing(0.03f);
            });
            hCol.Item().PaddingTop(3).LineHorizontal(1.0f).LineColor(palette.RuleHeavy);
            if (!string.IsNullOrWhiteSpace(description))
            {
                hCol.Item().PaddingTop(3).Text(description).FontSize(7.8f).FontColor(palette.InkMuted);
            }
        });
    }

    private static void ComposeAuditKpiStrip(
        ColumnDescriptor col,
        IReadOnlyList<(string Label, string Value, string? Subtext, bool HighlightPositive, bool HighlightNegative)> items,
        ReportThemePalette palette)
    {
        if (items.Count == 0) return;
        var visible = items.Take(4).ToList();

        col.Item().BorderTop(1.2f).BorderBottom(0.8f).BorderColor(palette.Border)
            .Background(palette.SurfaceTint)
            .Row(row =>
            {
                for (int i = 0; i < visible.Count; i++)
                {
                    var item = visible[i];
                    var cell = row.RelativeItem().PaddingVertical(8).PaddingHorizontal(10);
                    if (i < visible.Count - 1)
                        cell = cell.BorderRight(0.7f).BorderColor(palette.Border);

                    cell.Column(kCol =>
                    {
                        kCol.Item().Text(item.Label.ToUpper(TrCulture))
                            .FontSize(6.8f).Bold().FontColor(palette.InkMuted).LetterSpacing(0.05f);

                        string valColor = item.HighlightNegative
                            ? palette.Negative
                            : (item.HighlightPositive ? palette.Positive : palette.Ink);

                        kCol.Item().PaddingTop(3).Text(item.Value)
                            .FontSize(12.5f).ExtraBold().FontColor(valColor);

                        if (!string.IsNullOrWhiteSpace(item.Subtext))
                        {
                            kCol.Item().PaddingTop(2).Text(item.Subtext)
                                .FontSize(7).Bold().FontColor(palette.Accent);
                        }
                    });
                }
            });
    }

    private static bool IsNumericColumnHeader(string headerLower)
        => headerLower.Contains("borç") || headerLower.Contains("borc") ||
           headerLower.Contains("alacak") || headerLower.Contains("bakiye") ||
           headerLower.Contains("tutar") || headerLower.Contains("fiyat") ||
           headerLower.Contains("ortalama") || headerLower.Contains("toplam") ||
           headerLower.Contains("miktar") || headerLower.Contains("adet") ||
           headerLower.Contains("sayı") || headerLower.Contains("sayisi") ||
           headerLower.Contains("sayısı") || headerLower.Contains("hedef") ||
           headerLower.Contains("gerçekleşen") || headerLower.Contains("gerceklesen") ||
           headerLower.Contains("fark") || headerLower.Contains("kâr") ||
           headerLower.Contains("kar") || headerLower.Contains("maliyet") ||
           headerLower.Contains("ciro") || headerLower.Contains("gelir") ||
           headerLower.Contains("gider") || headerLower.Contains("oran") ||
           headerLower.Contains("%");

    private static bool IsCenterColumnHeader(string headerLower)
        => headerLower == "no" || headerLower == "no." || headerLower == "sıra" ||
           headerLower == "sira" || headerLower == "sıra no" || headerLower == "sira no" ||
           headerLower == "#" || headerLower.Contains("tarih") || headerLower.Contains("vade") ||
           headerLower == "durum" || headerLower == "sınıf" || headerLower == "sinif";

    private static bool IsSummaryTotalRow(string[] rowData)
    {
        if (rowData == null || rowData.Length == 0) return false;
        string firstNonEmpty = "";
        foreach (var cell in rowData)
        {
            var t = (cell ?? "").Trim();
            if (!string.IsNullOrEmpty(t))
            {
                firstNonEmpty = t;
                break;
            }
        }
        if (string.IsNullOrEmpty(firstNonEmpty)) return false;
        string up = firstNonEmpty.TrimEnd(':').Trim().ToUpper(TrCulture);
        return up == "TOPLAM"
            || up == "GENEL TOPLAM"
            || up == "ARA TOPLAM"
            || up == "NET TOPLAM"
            || up == "DÖNEM TOPLAMI"
            || up.StartsWith("GENEL TOPLAM ", StringComparison.Ordinal)
            || up.StartsWith("ARA TOPLAM ", StringComparison.Ordinal);
    }

    private static string FormatKpiValue(string label, decimal actual)
    {
        string l = (label ?? "").ToLower(TrCulture);
        if (l.Contains("miktar") || l.Contains("adet") || l.Contains("sayı") || l.Contains("sayisi") || l.Contains("sayısı") || l.Contains("kayıt") || l.Contains("kayit") || l.Contains("gün") || l.Contains("gun"))
            return string.Format(TrCulture, "{0:N0}", actual);
        if (l.Contains("oran") || l.Contains("%") || l.Contains("yüzde") || l.Contains("marj"))
            return string.Format(TrCulture, "%{0:N1}", actual);
        return string.Format(TrCulture, "₺{0:N0}", actual);
    }

    private static void ComposeAuditTable(
        IContainer container,
        string[] headers,
        List<string[]> rows,
        ReportThemePalette palette,
        bool compactDateColumn = false)
    {
        int colCount = headers?.Length ?? 0;
        if (colCount == 0) return;

        container.Table(table =>
        {
            table.ColumnsDefinition(columns =>
            {
                for (int i = 0; i < colCount; i++)
                {
                    string h = (headers![i] ?? "").Trim().ToLower(TrCulture);
                    if (h == "no" || h == "no." || h == "sıra" || h == "sira" || h == "sıra no" || h == "sira no" || h == "#")
                        columns.RelativeColumn(1.2f);
                    else if (h.Contains("tarih") || h.Contains("vade"))
                    {
                        if (compactDateColumn) columns.ConstantColumn(64);
                        else columns.RelativeColumn(3.4f);
                    }
                    else if (h.Contains("durum") || h.Contains("tür") || h.Contains("tur") || h.Contains("tip"))
                        columns.RelativeColumn(3.8f);
                    else if (h.Contains("no"))
                        columns.RelativeColumn(4.5f);
                    else if (IsNumericColumnHeader(h))
                        columns.RelativeColumn(4.4f);
                    else if (h.Contains("şehir") || h.Contains("sehir") || h.Contains("il") || h.Contains("ilçe") || h.Contains("ilce"))
                        columns.RelativeColumn(3.8f);
                    else
                        columns.RelativeColumn(7.8f);
                }
            });

            table.Header(header =>
            {
                for (int i = 0; i < colCount; i++)
                {
                    var h = headers![i] ?? "";
                    string hLower = h.ToLower(TrCulture);
                    bool isRight = IsNumericColumnHeader(hLower);
                    bool isCenter = !isRight && IsCenterColumnHeader(hLower);

                    var cell = header.Cell()
                        .Background(palette.Ink)
                        .BorderBottom(1.8f).BorderColor(palette.Accent)
                        .PaddingVertical(6).PaddingHorizontal(6);

                    if (isRight)
                        cell.AlignRight().Text(h.ToUpper(TrCulture)).FontSize(7.5f).Bold().FontColor("#FFFFFF");
                    else if (isCenter)
                        cell.AlignCenter().Text(h.ToUpper(TrCulture)).FontSize(7.5f).Bold().FontColor("#FFFFFF");
                    else
                        cell.AlignLeft().Text(h.ToUpper(TrCulture)).FontSize(7.5f).Bold().FontColor("#FFFFFF");
                }
            });

            int rowIndex = 0;
            foreach (var rowData in rows ?? Enumerable.Empty<string[]>())
            {
                if (rowData.Length > 0 && (rowData[0] ?? "").Trim().StartsWith("---"))
                {
                    string groupTitle = (rowData[0] ?? "").Replace("---", "").Trim();
                    table.Cell().ColumnSpan((uint)colCount)
                        .Background(palette.AccentFillLight)
                        .BorderTop(0.8f).BorderBottom(0.8f).BorderColor(palette.Accent)
                        .PaddingVertical(4.5f).PaddingHorizontal(6)
                        .Text(groupTitle.ToUpper(TrCulture)).FontSize(7.8f).ExtraBold().FontColor(palette.AccentDark);
                    continue;
                }

                bool isTotalRow = IsSummaryTotalRow(rowData);

                string bgColor = isTotalRow
                    ? palette.SurfaceTint
                    : (rowIndex % 2 == 0 ? "#FFFFFF" : palette.SurfaceTint);
                rowIndex++;

                for (int j = 0; j < colCount; j++)
                {
                    string cellData = j < rowData.Length ? (rowData[j] ?? "") : "";
                    string hLower = (headers![j] ?? "").ToLower(TrCulture);
                    bool isRight = IsNumericColumnHeader(hLower);
                    bool isCenter = !isRight && IsCenterColumnHeader(hLower);

                    IContainer cell = table.Cell().Background(bgColor);
                    if (isTotalRow)
                    {
                        // Big-4 çift alt çizgi muhasebe toplam stili
                        cell = cell
                            .BorderTop(1.0f).BorderColor(palette.RuleHeavy)
                            .BorderBottom(2.0f).BorderColor(palette.RuleHeavy)
                            .PaddingVertical(5.5f).PaddingHorizontal(6);
                    }
                    else
                    {
                        cell = cell
                            .BorderBottom(0.45f).BorderColor(palette.Border)
                            .PaddingVertical(4.5f).PaddingHorizontal(6);
                    }

                    string textColor = isTotalRow ? palette.Ink : palette.InkSecondary;
                    if (isRight && cellData.TrimStart().StartsWith("-"))
                        textColor = palette.Negative;

                    TextSpanDescriptor txt;
                    if (isRight)
                        txt = cell.AlignRight().Text(cellData).FontSize(7.8f).FontColor(textColor);
                    else if (isCenter)
                        txt = cell.AlignCenter().Text(cellData).FontSize(7.8f).FontColor(textColor);
                    else
                        txt = cell.AlignLeft().Text(cellData).FontSize(7.8f).FontColor(textColor);

                    if (isTotalRow) txt.ExtraBold();
                }
            }
        });
    }

    public byte[] GenerateGenericTablePdf(string title, string[] headers, List<string[]> rows, string? subtitle = null)
    {
        var palette = ReportThemePalette.From(ActiveReportTheme);
        var safeHeaders = headers ?? Array.Empty<string>();
        var safeRows = rows ?? new List<string[]>();
        string docCode = BuildAuditDocumentCode(title);

        // Toplam satırından veya satır sayısından otomatik özet KPI şeridi çıkar
        var kpis = new List<(string Label, string Value, string? Subtext, bool HighlightPositive, bool HighlightNegative)>
        {
            ("Toplam Kayıt", $"{safeRows.Count:N0}", "Satır Dökümü", false, false)
        };

        var totalRow = safeRows.LastOrDefault(IsSummaryTotalRow);
        if (totalRow != null)
        {
            for (int i = 0; i < Math.Min(safeHeaders.Length, totalRow.Length) && kpis.Count < 4; i++)
            {
                string val = (totalRow[i] ?? "").Trim();
                if (string.IsNullOrEmpty(val) || val.Contains("TOPLAM", StringComparison.OrdinalIgnoreCase)) continue;
                if (IsNumericColumnHeader(safeHeaders[i].ToLower(TrCulture)))
                {
                    bool isNeg = val.StartsWith("-");
                    kpis.Add((safeHeaders[i], val, "Dönem Toplamı", false, isNeg));
                }
            }
        }

        var document = Document.Create(container =>
        {
            container.Page(page =>
            {
                page.Size(GetPageSize(RaporSize, GetReportOrientation(title, safeHeaders)));
                page.Margin(1.1f, Unit.Centimetre);
                page.PageColor(Colors.White);
                page.DefaultTextStyle(x => x.FontSize(8).FontFamily(DefaultFontFamily).FontColor(palette.Ink));

                page.Header().PaddingBottom(10).Element(c =>
                    ComposeSwissAuditHeader(c, title, subtitle, docCode, $"Kayıt Sayısı: {safeRows.Count:N0} Satır", palette));

                page.Content().Column(col =>
                {
                    col.Spacing(10);

                    if (kpis.Count > 1)
                    {
                        ComposeAuditSectionHeader(col, "1.0", "Özet Göstergeler", null, palette);
                        ComposeAuditKpiStrip(col, kpis, palette);
                        ComposeAuditSectionHeader(col, "2.0", "Detaylı Mali Mutabakat Tablosu", null, palette);
                    }
                    else
                    {
                        ComposeAuditSectionHeader(col, "1.0", "Detaylı Kayıt Dökümü", null, palette);
                    }

                    col.Item().Element(c => ComposeAuditTable(c, safeHeaders, safeRows, palette));
                });
            });
        });

        try
        {
            return document.GeneratePdf();
        }
        catch (Exception ex)
        {
            int firstRowLen = safeRows.Count > 0 ? safeRows[0].Length : 0;
            throw new Exception($"PDF Generation Failed (Table): Headers={safeHeaders.Length}, Rows={safeRows.Count}, FirstRowLen={firstRowLen}: {ex.Message}", ex);
        }
    }

    public byte[] GenerateConsolidatedReportPdf(string title, List<ReportSection> sections)
    {
        var palette = ReportThemePalette.From(ActiveReportTheme);
        var safeSections = sections ?? new List<ReportSection>();
        string docCode = BuildAuditDocumentCode(title);

        var document = Document.Create(container =>
        {
            container.Page(page =>
            {
                page.Size(GetPageSize(RaporSize, GetReportOrientation(title, safeSections)));
                page.Margin(1.1f, Unit.Centimetre);
                page.PageColor(Colors.White);
                page.DefaultTextStyle(x => x.FontSize(8.5f).FontFamily(DefaultFontFamily).FontColor(palette.Ink));

                page.Header().PaddingBottom(10).Element(c =>
                    ComposeSwissAuditHeader(
                        c,
                        title,
                        "Konsolide Mali Durum, Performans ve Bağımsız Denetim Özeti",
                        docCode,
                        $"Bölüm Sayısı: {safeSections.Count}",
                        palette));

                page.Content().Column(col =>
                {
                    col.Spacing(14);

                    int secIndex = 0;
                    foreach (var section in safeSections)
                    {
                        secIndex++;
                        if (section.NewPage && secIndex > 1) col.Item().PageBreak();

                        col.Item().Column(secCol =>
                        {
                            secCol.Spacing(9);

                            ComposeAuditSectionHeader(
                                secCol,
                                $"{secIndex}.0",
                                section.Title,
                                "Kurumsal performans göstergeleri, vektörel grafik analizleri ve mali mutabakat tablosu.",
                                palette);

                            // 1) KPI Şeridi
                            var metricsToDraw = section.KeyMetrics ?? (section.ChartData?.Count <= 4 ? section.ChartData : null);
                            if (metricsToDraw != null && metricsToDraw.Any())
                            {
                                var kpiItems = metricsToDraw.Take(4).Select(m =>
                                {
                                    string cleanLabel = PdfSvgChartBuilder.StripDateParentheses(m.Label);
                                    string? sub = m.Target > 0
                                        ? $"%{(m.Actual / m.Target * 100m):N0} Hedef"
                                        : null;
                                    bool pos = m.Target > 0 && m.Actual >= m.Target;
                                    bool neg = m.Actual < 0;
                                    return (cleanLabel, FormatKpiValue(cleanLabel, m.Actual), sub, pos, neg);
                                }).ToList();

                                ComposeAuditKpiStrip(secCol, kpiItems, palette);
                            }

                            // 2) Saf Vektörel SVG Grafikler (#1 Smooth Area, #2 Donut, #4 Waterfall, #8 Gauge)
                            bool hasBar = section.ChartData != null && section.ChartData.Any();
                            bool hasSingle = section.SingleBarData != null && section.SingleBarData.Any();
                            bool hasHoriz = section.HorizontalBarData != null && section.HorizontalBarData.Any();
                            bool hasGaugeTarget = !hasHoriz && hasBar && section.ChartData != null && section.ChartData.Any(x => x.Target > 0);
                            bool hasLeftChart = hasBar || hasSingle;
                            bool hasRightChart = (hasHoriz && section.HorizontalBarData != null) || hasGaugeTarget;
                            bool isSingleFullWidth = hasLeftChart != hasRightChart;
                            int svgWidth = isSingleFullWidth ? 740 : 440;
                            int svgHeight = isSingleFullWidth ? 175 : 185;

                            if (section.ExtraCharts.Any())
                            {
                                secCol.Item().Table(chartTable =>
                                {
                                    chartTable.ColumnsDefinition(c =>
                                    {
                                        c.RelativeColumn();
                                        c.RelativeColumn();
                                    });

                                    int chartSubIdx = 0;
                                    foreach (var chart in section.ExtraCharts)
                                    {
                                        chartSubIdx++;
                                        string svg = BuildSectionExtraChartSvg(chart, chartSubIdx, palette);
                                        chartTable.Cell()
                                            .PaddingRight(chartSubIdx % 2 == 1 ? 8 : 0)
                                            .PaddingBottom(10)
                                            .Border(0.6f).BorderColor(palette.Border)
                                            .Padding(8)
                                            .Column(c =>
                                            {
                                                c.Item().PaddingBottom(4).Row(r =>
                                                {
                                                    r.ConstantItem(24).Text($"{secIndex}.{chartSubIdx}").FontSize(7.5f).ExtraBold().FontColor(palette.Accent);
                                                    r.RelativeItem().Text(chart.Title.ToUpper(TrCulture)).FontSize(7.5f).Bold().FontColor(palette.Ink);
                                                });
                                                c.Item().Height(150).Svg(svg).FitArea();
                                            });
                                    }
                                });
                            }
                            else if (hasLeftChart || hasRightChart)
                            {
                                secCol.Item().Row(chartRow =>
                                {
                                    chartRow.Spacing(12);

                                    if (hasLeftChart)
                                    {
                                        string leftSvg = BuildLeftSectionSvg(section, palette, svgWidth, svgHeight);
                                        chartRow.RelativeItem()
                                            .Border(0.6f).BorderColor(palette.Border)
                                            .Padding(8)
                                            .Column(c =>
                                            {
                                                c.Item().PaddingBottom(4).Row(r =>
                                                {
                                                    r.ConstantItem(22).Text($"{secIndex}.1").FontSize(7.5f).ExtraBold().FontColor(palette.Accent);
                                                    r.RelativeItem().Text(section.LeftChartTitle.ToUpper(TrCulture)).FontSize(7.5f).Bold().FontColor(palette.Ink);
                                                });
                                                c.Item().Height(isSingleFullWidth ? 165 : 155).Svg(leftSvg).FitArea();
                                            });
                                    }

                                    if (hasHoriz && section.HorizontalBarData != null)
                                    {
                                        string rightSvg = PdfSvgChartBuilder.BuildDonutRingSvg(
                                            section.HorizontalBarData,
                                            palette,
                                            "TOPLAM",
                                            svgWidth,
                                            svgHeight);

                                        chartRow.RelativeItem()
                                            .Border(0.6f).BorderColor(palette.Border)
                                            .Padding(8)
                                            .Column(c =>
                                            {
                                                c.Item().PaddingBottom(4).Row(r =>
                                                {
                                                    r.ConstantItem(22).Text($"{secIndex}.{(hasLeftChart ? 2 : 1)}").FontSize(7.5f).ExtraBold().FontColor(palette.Accent);
                                                    r.RelativeItem().Text(section.RightChartTitle.ToUpper(TrCulture)).FontSize(7.5f).Bold().FontColor(palette.Ink);
                                                });
                                                c.Item().Height(isSingleFullWidth ? 165 : 155).Svg(rightSvg).FitArea();
                                            });
                                    }
                                    else if (hasGaugeTarget && section.ChartData != null)
                                    {
                                        // Hedef verisi varsa sağ tarafa otomatik #8 Yarı Daire İbre (Gauge) ekle
                                        decimal totalActual = section.ChartData.Sum(x => x.Actual);
                                        decimal totalTarget = section.ChartData.Sum(x => x.Target);
                                        decimal pct = totalTarget > 0 ? (totalActual / totalTarget) * 100m : 0m;
                                        string gaugeSvg = PdfSvgChartBuilder.BuildSemiCircleGaugeSvg(
                                            pct,
                                            "HEDEF GERÇEKLEŞME",
                                            PdfSvgChartBuilder.FormatCompact(totalActual) + " ₺",
                                            PdfSvgChartBuilder.FormatCompact(totalTarget) + " ₺",
                                            palette,
                                            svgWidth,
                                            svgHeight);

                                        chartRow.RelativeItem()
                                            .Border(0.6f).BorderColor(palette.Border)
                                            .Padding(8)
                                            .Column(c =>
                                            {
                                                c.Item().PaddingBottom(4).Row(r =>
                                                {
                                                    r.ConstantItem(22).Text($"{secIndex}.2").FontSize(7.5f).ExtraBold().FontColor(palette.Accent);
                                                    r.RelativeItem().Text("HEDEF GERÇEKLEŞME İBRESİ").FontSize(7.5f).Bold().FontColor(palette.Ink);
                                                });
                                                c.Item().Height(155).Svg(gaugeSvg).FitArea();
                                            });
                                    }
                                });
                            }

                            // 3) Mali Mutabakat Tablosu
                            if (section.Headers.Any())
                            {
                                secCol.Item().Element(c => ComposeAuditTable(c, section.Headers, section.Rows, palette, compactDateColumn: true));
                            }

                            // 4) Bölüm Dipnotu
                            if (!string.IsNullOrWhiteSpace(section.FooterNote))
                            {
                                secCol.Item()
                                    .BorderLeft(2f).BorderColor(palette.Accent)
                                    .PaddingLeft(7).PaddingVertical(2)
                                    .Text(section.FooterNote).FontSize(7.5f).Italic().FontColor(palette.InkSecondary);
                            }
                        });
                    }
                });
            });
        });

        return document.GeneratePdf();
    }

    private static string BuildLeftSectionSvg(ReportSection section, ReportThemePalette palette, int width, int height)
    {
        if (section.SingleBarData != null && section.SingleBarData.Any())
        {
            var data = section.SingleBarData;
            // Pozitif ve negatif değerler birlikteyse veya 5 veya daha az kalem varsa #4 Şelale (Waterfall), aksi halde #1 Yumuşak Alan Eğrisi
            bool hasNegative = data.Any(d => d.Value < 0);
            if (hasNegative || data.Count <= 5)
            {
                var steps = data.Select((d, idx) => (
                    d.Label,
                    d.Value,
                    IsTotal: idx == data.Count - 1 && (d.Label.Contains("Net", StringComparison.OrdinalIgnoreCase) || d.Label.Contains("Toplam", StringComparison.OrdinalIgnoreCase))
                )).ToList();
                return PdfSvgChartBuilder.BuildWaterfallSvg(steps, palette, width, height);
            }

            var pts = data.Select(d => (d.Label, d.Value, (decimal?)null)).ToList();
            return PdfSvgChartBuilder.BuildSmoothAreaSvg(pts, palette, section.ActualLabel, null, width, height);
        }

        if (section.ChartData != null && section.ChartData.Any())
        {
            bool hasTargets = section.ChartData.Any(x => x.Target > 0);
            if (!hasTargets && section.ChartData.Count <= 5)
            {
                if (section.ChartData.Any(x => x.Actual < 0))
                {
                    var steps = section.ChartData.Select(d => (d.Label, d.Actual, false)).ToList();
                    return PdfSvgChartBuilder.BuildWaterfallSvg(steps, palette, width, height);
                }

                var slices = section.ChartData.Select(d => (d.Label, d.Actual)).ToList();
                return PdfSvgChartBuilder.BuildDonutRingSvg(slices, palette, "TOPLAM", width, height);
            }

            var pts = section.ChartData
                .Select(d => (d.Label, d.Actual, d.Target > 0 ? (decimal?)d.Target : null))
                .ToList();
            return PdfSvgChartBuilder.BuildSmoothAreaSvg(pts, palette, section.ActualLabel, section.TargetLabel, width, height);
        }

        return PdfSvgChartBuilder.BuildSmoothAreaSvg(Array.Empty<(string, decimal, decimal?)>(), palette, "Gerçekleşen", null, width, height);
    }

    private static string BuildSectionExtraChartSvg(ReportChart chart, int index, ReportThemePalette palette)
    {
        if (chart.SingleData != null && chart.SingleData.Any())
        {
            var data = chart.SingleData;
            if (data.Any(d => d.Value < 0))
            {
                var steps = data.Select(d => (d.Label, d.Value, false)).ToList();
                return PdfSvgChartBuilder.BuildWaterfallSvg(steps, palette);
            }
            if (index % 2 == 0 && data.Count <= 6)
            {
                return PdfSvgChartBuilder.BuildDonutRingSvg(data, palette, "TOPLAM");
            }
            var pts = data.Select(d => (d.Label, d.Value, (decimal?)null)).ToList();
            return PdfSvgChartBuilder.BuildSmoothAreaSvg(pts, palette, chart.ActualLabel);
        }

        if (chart.BarData != null && chart.BarData.Any())
        {
            var pts = chart.BarData
                .Select(d => (d.Label, d.Actual, d.Target > 0 ? (decimal?)d.Target : null))
                .ToList();
            return PdfSvgChartBuilder.BuildSmoothAreaSvg(pts, palette, chart.ActualLabel, chart.TargetLabel);
        }

        return PdfSvgChartBuilder.BuildSmoothAreaSvg(Array.Empty<(string, decimal, decimal?)>(), palette);
    }

    public byte[] GenerateBudgetReportPdf(
        string title,
        List<ChartDataItem> annualData,
        List<ChartDataItem> monthlyData,
        List<ChartDataItem> weeklyData)
    {
        var palette = ReportThemePalette.From(ActiveReportTheme);
        var annual = annualData ?? new List<ChartDataItem>();
        var monthly = monthlyData ?? new List<ChartDataItem>();
        var weekly = weeklyData ?? new List<ChartDataItem>();
        string docCode = BuildAuditDocumentCode(title);

        int reportYear = GetEffectiveReportYear();
        var primarySeries = monthly.Any() ? monthly : (annual.Any() ? annual : weekly);
        decimal totalTarget = primarySeries.Sum(x => x.Target);
        decimal totalActual = primarySeries.Sum(x => x.Actual);
        decimal totalDiff = totalActual - totalTarget;
        decimal overallPct = totalTarget > 0 ? (totalActual / totalTarget) * 100m : 0m;

        var document = Document.Create(container =>
        {
            container.Page(page =>
            {
                page.Size(GetPageSize(RaporSize, GetReportOrientation(title, new[] { "Dönem", "Hedef", "Gerçekleşen", "Fark", "%" })));
                page.Margin(1.1f, Unit.Centimetre);
                page.PageColor(Colors.White);
                page.DefaultTextStyle(x => x.FontSize(8.5f).FontFamily(DefaultFontFamily).FontColor(palette.Ink));

                page.Header().PaddingBottom(10).Element(c =>
                    ComposeSwissAuditHeader(
                        c,
                        title,
                        $"Yıllık, Aylık ve Haftalık Hedef Gerçekleşme Denetim Raporu ({reportYear})",
                        docCode,
                        $"Genel Gerçekleşme: %{overallPct:N1}",
                        palette));

                page.Content().Column(col =>
                {
                    col.Spacing(14);

                    // 1.0 Özet KPI + #8 Yarı Daire İbre + #4 Şelale Sapma Analizi
                    ComposeAuditSectionHeader(col, "1.0", "Genel Bütçe Gerçekleşme Özeti", null, palette);
                    ComposeAuditKpiStrip(col, new[]
                    {
                        ("Toplam Hedef", string.Format(TrCulture, "₺{0:N0}", totalTarget), (string?)"Planlanan Bütçe", false, false),
                        ("Gerçekleşen", string.Format(TrCulture, "₺{0:N0}", totalActual), $"%{overallPct:N1} Oran", overallPct >= 100m, false),
                        ("Net Sapma", string.Format(TrCulture, "₺{0:N0}", totalDiff), totalDiff >= 0 ? "Hedef Üstü" : "Hedef Altı", totalDiff >= 0, totalDiff < 0),
                        ("Analiz Dönemi", $"{primarySeries.Count} Periyot", reportYear.ToString(), false, false)
                    }, palette);

                    col.Item().Row(topCharts =>
                    {
                        topCharts.Spacing(12);

                        string gaugeSvg = PdfSvgChartBuilder.BuildSemiCircleGaugeSvg(
                            overallPct,
                            "GENEL HEDEF GERÇEKLEŞME",
                            PdfSvgChartBuilder.FormatCompact(totalActual) + " ₺",
                            PdfSvgChartBuilder.FormatCompact(totalTarget) + " ₺",
                            palette);

                        topCharts.RelativeItem().Border(0.6f).BorderColor(palette.Border).Padding(8).Column(c =>
                        {
                            c.Item().PaddingBottom(4).Row(r =>
                            {
                                r.ConstantItem(22).Text("1.1").FontSize(7.5f).ExtraBold().FontColor(palette.Accent);
                                r.RelativeItem().Text("HEDEF GERÇEKLEŞME İBRESİ").FontSize(7.5f).Bold().FontColor(palette.Ink);
                            });
                            c.Item().Height(150).Svg(gaugeSvg).FitArea();
                        });

                        var wfSteps = primarySeries.Take(6).Select(d => (d.Label, d.Actual - d.Target, false)).ToList();
                        if (wfSteps.Any()) wfSteps.Add(("Net Fark", totalDiff, true));
                        string wfSvg = PdfSvgChartBuilder.BuildWaterfallSvg(wfSteps, palette);

                        topCharts.RelativeItem().Border(0.6f).BorderColor(palette.Border).Padding(8).Column(c =>
                        {
                            c.Item().PaddingBottom(4).Row(r =>
                            {
                                r.ConstantItem(22).Text("1.2").FontSize(7.5f).ExtraBold().FontColor(palette.Accent);
                                r.RelativeItem().Text("HEDEF SAPMA ŞELALESİ (FARK AKIŞI)").FontSize(7.5f).Bold().FontColor(palette.Ink);
                            });
                            c.Item().Height(150).Svg(wfSvg).FitArea();
                        });
                    });

                    int secNo = 2;

                    // 2.0 Yıllık Performans
                    if (annual.Any())
                    {
                        ComposeBudgetPeriodSection(col, $"{secNo}.0", "Yıllık Performans Analizi", "Yıl", annual, palette);
                        secNo++;
                    }

                    // 3.0 Aylık Detay
                    if (monthly.Any())
                    {
                        col.Item().PageBreak();
                        ComposeBudgetPeriodSection(col, $"{secNo}.0", $"Aylık Performans Detayı ({reportYear})", "Ay", monthly, palette);
                        secNo++;
                    }

                    // 4.0 Haftalık Detay
                    if (weekly.Any())
                    {
                        col.Item().PageBreak();
                        string monthName = TrCulture.DateTimeFormat.GetMonthName(DateTime.Now.Month);
                        ComposeBudgetPeriodSection(col, $"{secNo}.0", $"Haftalık Performans Detayı ({monthName})", "Hafta", weekly, palette);
                    }
                });
            });
        });

        return document.GeneratePdf();
    }

    private static void ComposeBudgetPeriodSection(
        ColumnDescriptor col,
        string sectionNumber,
        string sectionTitle,
        string labelHeader,
        List<ChartDataItem> data,
        ReportThemePalette palette)
    {
        ComposeAuditSectionHeader(col, sectionNumber, sectionTitle, "Kesikli çizgi planlanan hedefi, dolgulu eğri gerçekleşen performansı gösterir.", palette);

        var pts = data.Select(d => (d.Label, d.Actual, d.Target > 0 ? (decimal?)d.Target : null)).ToList();
        string areaSvg = PdfSvgChartBuilder.BuildSmoothAreaSvg(pts, palette, "Gerçekleşen", "Hedef", width: 740, height: 175);

        col.Item().Border(0.6f).BorderColor(palette.Border).Padding(8).Height(165).Svg(areaSvg).FitArea();

        var headers = new[] { labelHeader, "Hedef", "Gerçekleşen", "Fark", "Gerçekleşme %" };
        var rows = new List<string[]>();
        foreach (var d in data)
        {
            decimal diff = d.Actual - d.Target;
            decimal pct = d.Target > 0 ? (d.Actual / d.Target * 100m) : 0m;
            rows.Add(new[]
            {
                d.Label,
                string.Format(TrCulture, "₺{0:N0}", d.Target),
                string.Format(TrCulture, "₺{0:N0}", d.Actual),
                string.Format(TrCulture, "₺{0:N0}", diff),
                $"%{pct:N1}"
            });
        }

        decimal sumTarget = data.Sum(x => x.Target);
        decimal sumActual = data.Sum(x => x.Actual);
        decimal sumDiff = sumActual - sumTarget;
        decimal sumPct = sumTarget > 0 ? (sumActual / sumTarget * 100m) : 0m;
        rows.Add(new[]
        {
            "GENEL TOPLAM",
            string.Format(TrCulture, "₺{0:N0}", sumTarget),
            string.Format(TrCulture, "₺{0:N0}", sumActual),
            string.Format(TrCulture, "₺{0:N0}", sumDiff),
            $"%{sumPct:N1}"
        });

        col.Item().Element(c => ComposeAuditTable(c, headers, rows, palette));
    }

    private static void ComposeAuditEmptyState(ColumnDescriptor col, string message, ReportThemePalette palette)
    {
        col.Item().Border(0.6f).BorderColor(palette.Border)
            .Background(palette.SurfaceTint)
            .PaddingVertical(8).PaddingHorizontal(10)
            .Text(message).FontSize(8).Italic().FontColor(palette.InkMuted);
    }

    public byte[] GenerateMusteriTakipRaporuPdf(MusteriTakipKlasor klasor, List<MusteriTakipDetay> detaylar)
    {
        var palette = ReportThemePalette.From(ActiveReportTheme);
        var safeKlasor = klasor ?? new MusteriTakipKlasor();
        var safeDetaylar = detaylar ?? new List<MusteriTakipDetay>();

        var gorusmeler = safeDetaylar.Where(x => x.Tip == "Gorusme").OrderByDescending(x => x.Tarih).ToList();
        var fiyatlar = safeDetaylar.Where(x => x.Tip == "Fiyat").OrderByDescending(x => x.Tarih).ToList();
        var notlar = safeDetaylar.Where(x => x.Tip == "Not").OrderByDescending(x => x.Tarih).ToList();
        var gorseller = safeDetaylar.Where(x => x.Tip == "Gorsel").OrderByDescending(x => x.Tarih).ToList();

        string docCode = BuildAuditDocumentCode($"MT-{safeKlasor.CariUnvan}");

        var subtitleParts = new List<string>();
        if (!string.IsNullOrWhiteSpace(safeKlasor.CariUnvan))
            subtitleParts.Add($"Müşteri: {safeKlasor.CariUnvan.Trim()}");
        if (!string.IsNullOrWhiteSpace(safeKlasor.CariKod))
            subtitleParts.Add($"Kod: {safeKlasor.CariKod.Trim()}");
        if (!string.IsNullOrWhiteSpace(safeKlasor.Yetkili) &&
            !string.Equals(safeKlasor.Yetkili.Trim(), safeKlasor.CariUnvan?.Trim(), StringComparison.OrdinalIgnoreCase))
            subtitleParts.Add($"Yetkili: {safeKlasor.Yetkili.Trim()}");
        if (!string.IsNullOrWhiteSpace(safeKlasor.Telefon))
            subtitleParts.Add($"Tel: {safeKlasor.Telefon.Trim()}");

        string subtitle = subtitleParts.Count > 0
            ? string.Join("  •  ", subtitleParts)
            : "Müşteri Görüşme, Fiyat Teklifi ve Evrak Takip Raporu";
        string statusMeta = $"Durum: {(string.IsNullOrWhiteSpace(safeKlasor.Etiket) ? "Yeni İletişim" : safeKlasor.Etiket)}";

        var kpis = new List<(string Label, string Value, string? Subtext, bool HighlightPositive, bool HighlightNegative)>
        {
            ("Görüşme Kaydı", $"{gorusmeler.Count:N0} Adet", "Toplantı & İletişim", gorusmeler.Count > 0, false),
            ("Fiyat Teklifi", $"{fiyatlar.Count:N0} Adet", "Verilen Teklifler", fiyatlar.Count > 0, false),
            ("Özel Notlar", $"{notlar.Count:N0} Adet", "Hatırlatma & Kayıt", false, false),
            ("Görsel & Evrak", $"{gorseller.Count:N0} Adet", "Ekli Dokümanlar", false, false)
        };

        var document = Document.Create(container =>
        {
            container.Page(page =>
            {
                page.Size(PageSizes.A4.Portrait());
                page.Margin(1.1f, Unit.Centimetre);
                page.PageColor(Colors.White);
                page.DefaultTextStyle(x => x.FontSize(8).FontFamily(DefaultFontFamily).FontColor(palette.Ink));

                page.Header().PaddingBottom(10).Element(c =>
                    ComposeSwissAuditHeader(
                        c,
                        "MÜŞTERİ TAKİP & GÖRÜŞME RAPORU",
                        subtitle,
                        docCode,
                        statusMeta,
                        palette));

                page.Content().Column(col =>
                {
                    col.Spacing(10);

                    ComposeAuditKpiStrip(col, kpis, palette);

                    if (!string.IsNullOrWhiteSpace(safeKlasor.Aciklama))
                    {
                        col.Item().BorderLeft(2.5f).BorderColor(palette.Accent)
                            .Background(palette.SurfaceTint)
                            .PaddingVertical(6).PaddingHorizontal(10)
                            .Column(desc =>
                            {
                                desc.Item().Text("KLASÖR ÖZETİ / AÇIKLAMA")
                                    .FontSize(6.8f).Bold().FontColor(palette.AccentDark).LetterSpacing(0.05f);
                                desc.Item().PaddingTop(2).Text(safeKlasor.Aciklama.Trim())
                                    .FontSize(8).FontColor(palette.InkSecondary);
                            });
                    }

                    // 1.0 GÖRÜŞME VE TOPLANTI NOTLARI
                    ComposeAuditSectionHeader(col, "1.0", "Görüşme ve Toplantı Notları", null, palette);
                    if (gorusmeler.Count == 0)
                    {
                        ComposeAuditEmptyState(col, "Kayıtlı görüşme bulunmamaktadır.", palette);
                    }
                    else
                    {
                        var gHeaders = new[] { "Tarih", "Görüşme Konusu", "Detay ve Anlaşmalar" };
                        var gRows = gorusmeler.Select(g => new[]
                        {
                            g.Tarih.ToString("dd.MM.yyyy HH:mm"),
                            string.IsNullOrWhiteSpace(g.Baslik) ? "-" : g.Baslik.Trim(),
                            string.IsNullOrWhiteSpace(g.Icerik) ? "-" : g.Icerik.Trim()
                        }).ToList();
                        col.Item().Element(c => ComposeAuditTable(c, gHeaders, gRows, palette));
                    }

                    // 2.0 VERİLEN FİYAT TEKLİFLERİ
                    ComposeAuditSectionHeader(col, "2.0", "Verilen Fiyat Teklifleri", null, palette);
                    if (fiyatlar.Count == 0)
                    {
                        ComposeAuditEmptyState(col, "Kayıtlı fiyat teklifi bulunmamaktadır.", palette);
                    }
                    else
                    {
                        var fHeaders = new[] { "Tarih", "Teklif / Ürün", "Fiyat", "Açıklama / Şartlar" };
                        var fRows = fiyatlar.Select(f => new[]
                        {
                            f.Tarih.ToString("dd.MM.yyyy"),
                            string.IsNullOrWhiteSpace(f.Baslik) ? "-" : f.Baslik.Trim(),
                            string.Format(TrCulture, "{0:N2} {1}", f.FiyatBilgisi ?? 0m, string.IsNullOrWhiteSpace(f.ParaBirimi) ? "₺" : f.ParaBirimi),
                            string.IsNullOrWhiteSpace(f.Icerik) ? "-" : f.Icerik.Trim()
                        }).ToList();
                        col.Item().Element(c => ComposeAuditTable(c, fHeaders, fRows, palette, compactDateColumn: true));
                    }

                    // 3.0 ÖZEL NOTLAR & HATIRLATMALAR
                    ComposeAuditSectionHeader(col, "3.0", "Özel Notlar & Hatırlatmalar", null, palette);
                    if (notlar.Count == 0)
                    {
                        ComposeAuditEmptyState(col, "Kayıtlı not bulunmamaktadır.", palette);
                    }
                    else
                    {
                        foreach (var n in notlar)
                        {
                            col.Item().EnsureSpace(55)
                                .Border(0.6f).BorderColor(palette.Border)
                                .BorderLeft(2.5f).BorderColor(palette.Accent)
                                .Background(palette.SurfaceTint)
                                .PaddingVertical(6).PaddingHorizontal(9)
                                .Column(nc =>
                                {
                                    nc.Item().Row(nr =>
                                    {
                                        nr.RelativeItem().Text(string.IsNullOrWhiteSpace(n.Baslik) ? "Not" : n.Baslik.Trim())
                                            .Bold().FontSize(8.5f).FontColor(palette.Ink);
                                        nr.ConstantItem(95).AlignRight().Text(n.Tarih.ToString("dd.MM.yyyy HH:mm"))
                                            .FontSize(7.5f).FontColor(palette.InkMuted);
                                    });
                                    if (!string.IsNullOrWhiteSpace(n.Icerik))
                                    {
                                        nc.Item().PaddingTop(3).Text(n.Icerik.Trim())
                                            .FontSize(8).FontColor(palette.InkSecondary);
                                    }
                                });
                        }
                    }

                    // 4.0 GÖRSELLER & EVRAKLAR
                    ComposeAuditSectionHeader(col, "4.0", $"Görseller & Evraklar ({gorseller.Count} Adet)", null, palette);
                    if (gorseller.Count == 0)
                    {
                        ComposeAuditEmptyState(col, "Kayıtlı görsel veya evrak bulunmamaktadır.", palette);
                    }
                    else
                    {
                        foreach (var img in gorseller)
                        {
                            byte[]? imgBytes = null;
                            try
                            {
                                if (!string.IsNullOrEmpty(img.GorselBase64))
                                    imgBytes = Convert.FromBase64String(img.GorselBase64);
                                else if (!string.IsNullOrEmpty(img.DosyaYolu) && File.Exists(img.DosyaYolu))
                                    imgBytes = File.ReadAllBytes(img.DosyaYolu);
                            }
                            catch { }

                            col.Item().EnsureSpace(imgBytes != null && imgBytes.Length > 0 ? 150 : 48)
                                .Border(0.7f).BorderColor(palette.Border)
                                .Background(Colors.White)
                                .Column(ic =>
                                {
                                    ic.Item().Background(palette.SurfaceTint)
                                        .BorderBottom(0.6f).BorderColor(palette.Border)
                                        .PaddingVertical(5).PaddingHorizontal(8)
                                        .Row(ir =>
                                        {
                                            ir.RelativeItem().Text(string.IsNullOrWhiteSpace(img.Baslik) ? "Evrak / Görsel" : img.Baslik.Trim())
                                                .Bold().FontSize(8.3f).FontColor(palette.Ink);
                                            ir.ConstantItem(95).AlignRight().Text(img.Tarih.ToString("dd.MM.yyyy HH:mm"))
                                                .FontSize(7.3f).FontColor(palette.InkMuted);
                                        });

                                    if (imgBytes != null && imgBytes.Length > 0)
                                    {
                                        try
                                        {
                                            ic.Item().Padding(8).MaxHeight(220).AlignCenter().Image(imgBytes, ImageScaling.FitArea);
                                        }
                                        catch
                                        {
                                            ic.Item().Padding(8).Text($"[Belge Dosyası: {Path.GetFileName(img.DosyaYolu ?? "Belge")}]")
                                                .Italic().FontSize(7.8f).FontColor(palette.InkMuted);
                                        }
                                    }
                                    else if (!string.IsNullOrWhiteSpace(img.DosyaYolu))
                                    {
                                        ic.Item().Padding(8).Text($"[Dosya Yolu: {img.DosyaYolu}]")
                                            .Italic().FontSize(7.8f).FontColor(palette.InkMuted);
                                    }
                                });
                        }
                    }
                });
            });
        });

        return document.GeneratePdf();
    }
}
