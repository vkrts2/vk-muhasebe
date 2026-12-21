using System;
using System.Collections.Generic;
using System.Globalization;
using System.Linq;
using System.Security;
using System.Text;
using System.Text.RegularExpressions;

namespace ErmayMuhasebe.Services;

public enum ReportPdfTheme
{
    SwissRed = 0,
    AuditNavy = 1
}

public sealed record ReportThemePalette(
    ReportPdfTheme Theme,
    string Name,
    string Accent,
    string AccentDark,
    string AccentSoft,
    string AccentFillLight,
    string Ink,
    string InkSecondary,
    string InkMuted,
    string Border,
    string RuleHeavy,
    string SurfaceTint,
    string Positive,
    string Negative,
    string NeutralBar,
    string[] DonutSlices)
{
    public static ReportThemePalette From(ReportPdfTheme theme) => theme switch
    {
        ReportPdfTheme.AuditNavy => new ReportThemePalette(
            Theme: ReportPdfTheme.AuditNavy,
            Name: "Denetim Lacivert & Antrasit",
            Accent: "#1E3A8A",
            AccentDark: "#172554",
            AccentSoft: "#DBEAFE",
            AccentFillLight: "#EFF6FF",
            Ink: "#0F172A",
            InkSecondary: "#334155",
            InkMuted: "#64748B",
            Border: "#CBD5E1",
            RuleHeavy: "#0F172A",
            SurfaceTint: "#F8FAFC",
            Positive: "#15803D",
            Negative: "#B91C1C",
            NeutralBar: "#94A3B8",
            DonutSlices: new[] { "#1E3A8A", "#0F172A", "#3B82F6", "#64748B", "#94A3B8", "#CBD5E1" }),

        _ => new ReportThemePalette(
            Theme: ReportPdfTheme.SwissRed,
            Name: "İsviçre Kırmızı & Siyah",
            Accent: "#DC2626",
            AccentDark: "#991B1B",
            AccentSoft: "#FEE2E2",
            AccentFillLight: "#FEF2F2",
            Ink: "#09090B",
            InkSecondary: "#27272A",
            InkMuted: "#71717A",
            Border: "#D4D4D8",
            RuleHeavy: "#09090B",
            SurfaceTint: "#FAFAFA",
            Positive: "#15803D",
            Negative: "#DC2626",
            NeutralBar: "#A1A1AA",
            DonutSlices: new[] { "#DC2626", "#09090B", "#52525B", "#A1A1AA", "#EF4444", "#D4D4D8" })
    };
}

/// <summary>
/// QuestPDF .Svg(...) uyumlu, sonsuz çözünürlüklü saf vektörel SVG grafik üreteci.
/// Onaylı 4 grafik tipi:
///  #1 Yumuşak Alan Eğrisi (Smooth Area Curve)
///  #2 Halka Grafik (Donut Ring)
///  #4 Şelale Grafik (Waterfall Flow)
///  #8 Yarı Daire İbre (Semi-Circle Gauge)
/// </summary>
public static class PdfSvgChartBuilder
{
    private static readonly CultureInfo Inv = CultureInfo.InvariantCulture;
    private static readonly CultureInfo Tr = CultureInfo.GetCultureInfo("tr-TR");

    private static string Esc(string? text)
        => SecurityElement.Escape(text ?? string.Empty) ?? string.Empty;

    private static string F(double value) => value.ToString("0.##", Inv);

    public static string FormatCompact(decimal value)
    {
        decimal abs = Math.Abs(value);
        string sign = value < 0 ? "-" : "";
        if (abs >= 1_000_000_000m) return $"{sign}{(abs / 1_000_000_000m).ToString("0.#", Tr)} Mr";
        if (abs >= 1_000_000m) return $"{sign}{(abs / 1_000_000m).ToString("0.#", Tr)} Mn";
        if (abs >= 1_000m) return $"{sign}{(abs / 1_000m).ToString("0.#", Tr)} B";
        return $"{sign}{abs.ToString("0", Tr)}";
    }

    private static readonly Regex DateRangeParenRegex = new(
        @"\s*\(\s*\d{2}\.\d{2}\.\d{4}\s*-\s*\d{2}\.\d{2}\.\d{4}\s*\)\s*",
        RegexOptions.Compiled);

    public static string StripDateParentheses(string? text)
    {
        if (string.IsNullOrWhiteSpace(text)) return "";
        return DateRangeParenRegex.Replace(text, " ").Trim();
    }

    private static string CleanLabel(string? text, int maxLen)
        => Truncate(StripDateParentheses(text), maxLen);

    private static string Truncate(string? text, int maxLen)
    {
        if (string.IsNullOrWhiteSpace(text)) return "";
        string t = text.Trim();
        return t.Length <= maxLen ? t : t[..(maxLen - 1)] + "…";
    }

    /// <summary>
    /// #1 Yumuşak Alan Eğrisi (Smooth Area Curve).
    /// Opsiyonel hedef (kesikli çizgi) serisini de destekler.
    /// </summary>
    public static string BuildSmoothAreaSvg(
        IReadOnlyList<(string Label, decimal Actual, decimal? Target)> points,
        ReportThemePalette palette,
        string actualLegend = "Gerçekleşen",
        string? targetLegend = null,
        int width = 460,
        int height = 185)
    {
        var list = points?.Where(p => !string.IsNullOrWhiteSpace(p.Label)).ToList()
            ?? new List<(string Label, decimal Actual, decimal? Target)>();

        if (list.Count == 0)
            return BuildEmptyPlaceholderSvg("Veri bulunamadı", palette, width, height);

        double padL = 48, padR = 16, padT = 22, padB = 34;
        double plotW = width - padL - padR;
        double plotH = height - padT - padB;

        bool hasTarget = list.Any(p => p.Target.HasValue && p.Target.Value > 0);
        decimal rawMax = list.Max(p => Math.Max(p.Actual, p.Target ?? 0m));
        decimal rawMin = Math.Min(0m, list.Min(p => Math.Min(p.Actual, p.Target ?? 0m)));
        if (rawMax <= rawMin) rawMax = rawMin + 100m;
        double maxVal = (double)rawMax * 1.12;
        double minVal = (double)rawMin;
        double span = Math.Max(1e-6, maxVal - minVal);

        double XAt(int i) => list.Count == 1
            ? padL + plotW / 2.0
            : padL + (plotW * i) / (list.Count - 1);

        double YAt(decimal v) => padT + plotH - (((double)v - minVal) / span) * plotH;

        var sb = new StringBuilder(2048);
        sb.Append($"<svg xmlns=\"http://www.w3.org/2000/svg\" viewBox=\"0 0 {width} {height}\" width=\"{width}\" height=\"{height}\">");
        sb.Append($"<rect x=\"0\" y=\"0\" width=\"{width}\" height=\"{height}\" fill=\"#FFFFFF\"/>");

        // Legend top-right
        double legX = width - padR;
        if (hasTarget && !string.IsNullOrWhiteSpace(targetLegend))
        {
            sb.Append($"<line x1=\"{F(legX - 150)}\" y1=\"10\" x2=\"{F(legX - 134)}\" y2=\"10\" stroke=\"{palette.InkMuted}\" stroke-width=\"1.5\" stroke-dasharray=\"3,2\"/>");
            sb.Append($"<text x=\"{F(legX - 130)}\" y=\"13\" font-family=\"Arial, Helvetica, sans-serif\" font-size=\"8.5\" fill=\"{palette.InkMuted}\">{Esc(targetLegend)}</text>");
        }
        sb.Append($"<line x1=\"{F(legX - 72)}\" y1=\"10\" x2=\"{F(legX - 56)}\" y2=\"10\" stroke=\"{palette.Accent}\" stroke-width=\"2.2\"/>");
        sb.Append($"<text x=\"{F(legX - 52)}\" y=\"13\" font-family=\"Arial, Helvetica, sans-serif\" font-size=\"8.5\" font-weight=\"bold\" fill=\"{palette.Ink}\">{Esc(actualLegend)}</text>");

        // Horizontal grid lines (4 ticks)
        const int ticks = 4;
        for (int t = 0; t <= ticks; t++)
        {
            double frac = (double)t / ticks;
            double y = padT + plotH - frac * plotH;
            decimal val = (decimal)(minVal + frac * span);
            string dash = t == 0 ? "" : " stroke-dasharray=\"2,3\"";
            string stroke = t == 0 ? palette.Ink : palette.Border;
            string sw = t == 0 ? "1" : "0.75";
            sb.Append($"<line x1=\"{F(padL)}\" y1=\"{F(y)}\" x2=\"{F(width - padR)}\" y2=\"{F(y)}\" stroke=\"{stroke}\" stroke-width=\"{sw}\"{dash}/>");
            sb.Append($"<text x=\"{F(padL - 6)}\" y=\"{F(y + 3)}\" text-anchor=\"end\" font-family=\"Arial, Helvetica, sans-serif\" font-size=\"8\" fill=\"{palette.InkMuted}\">{Esc(FormatCompact(val))}</text>");
        }

        // Build smooth cubic Bezier path for actual
        var pts = list.Select((p, idx) => (X: XAt(idx), Y: YAt(p.Actual))).ToList();
        double baseY = YAt(0m);
        baseY = Math.Clamp(baseY, padT, padT + plotH);

        if (pts.Count == 1)
        {
            double cx = pts[0].X;
            double cy = pts[0].Y;
            sb.Append($"<rect x=\"{F(cx - 18)}\" y=\"{F(cy)}\" width=\"36\" height=\"{F(Math.Max(2, baseY - cy))}\" fill=\"{palette.AccentSoft}\" stroke=\"{palette.Accent}\" stroke-width=\"1.5\"/>");
            sb.Append($"<circle cx=\"{F(cx)}\" cy=\"{F(cy)}\" r=\"3.5\" fill=\"{palette.Accent}\" stroke=\"#FFFFFF\" stroke-width=\"1.5\"/>");
        }
        else
        {
            string linePath = BuildSmoothBezierPath(pts, padT, padT + plotH);
            string areaPath = $"{linePath} L {F(pts[^1].X)} {F(baseY)} L {F(pts[0].X)} {F(baseY)} Z";

            sb.Append($"<path d=\"{areaPath}\" fill=\"{palette.AccentFillLight}\" fill-opacity=\"0.92\"/>");
            sb.Append($"<path d=\"{linePath}\" fill=\"none\" stroke=\"{palette.Accent}\" stroke-width=\"2.2\" stroke-linecap=\"round\" stroke-linejoin=\"round\"/>");

            // Optional target dashed line
            if (hasTarget)
            {
                var targetPts = list.Select((p, idx) => (X: XAt(idx), Y: YAt(p.Target ?? 0m))).ToList();
                string targetPath = BuildSmoothBezierPath(targetPts, padT, padT + plotH);
                sb.Append($"<path d=\"{targetPath}\" fill=\"none\" stroke=\"{palette.InkMuted}\" stroke-width=\"1.3\" stroke-dasharray=\"4,3\"/>");
            }

            // Data nodes + value callouts on peak/last
            int maxIdx = 0;
            for (int i = 1; i < list.Count; i++)
                if (list[i].Actual > list[maxIdx].Actual) maxIdx = i;

            for (int i = 0; i < pts.Count; i++)
            {
                bool emphasize = i == maxIdx || i == pts.Count - 1;
                double r = emphasize ? 3.4 : 2.3;
                sb.Append($"<circle cx=\"{F(pts[i].X)}\" cy=\"{F(pts[i].Y)}\" r=\"{F(r)}\" fill=\"{(emphasize ? palette.Accent : "#FFFFFF")}\" stroke=\"{palette.Accent}\" stroke-width=\"1.5\"/>");
                if (emphasize || pts.Count <= 6)
                {
                    double labelY = Math.Min(baseY - 9, Math.Max(padT + 8, pts[i].Y - 7));
                    sb.Append($"<text x=\"{F(pts[i].X)}\" y=\"{F(labelY)}\" text-anchor=\"middle\" font-family=\"Arial, Helvetica, sans-serif\" font-size=\"7.5\" font-weight=\"bold\" fill=\"{palette.Ink}\">{Esc(FormatCompact(list[i].Actual))}</text>");
                }
            }
        }

        // X-axis labels (skip if crowded)
        int step = list.Count > 9 ? (int)Math.Ceiling(list.Count / 8.0) : 1;
        int maxChars = list.Count <= 5 ? (width >= 600 ? 28 : 22) : (list.Count <= 8 ? 14 : 8);
        for (int i = 0; i < list.Count; i++)
        {
            if (i % step != 0 && i != list.Count - 1) continue;
            string lbl = CleanLabel(list[i].Label, maxChars);
            sb.Append($"<text x=\"{F(XAt(i))}\" y=\"{F(height - 10)}\" text-anchor=\"middle\" font-family=\"Arial, Helvetica, sans-serif\" font-size=\"8\" fill=\"{palette.InkSecondary}\">{Esc(lbl)}</text>");
        }

        sb.Append("</svg>");
        return sb.ToString();
    }

    private static string BuildSmoothBezierPath(IReadOnlyList<(double X, double Y)> pts, double minY, double maxY)
    {
        var sb = new StringBuilder();
        sb.Append($"M {F(pts[0].X)} {F(pts[0].Y)}");
        for (int i = 0; i < pts.Count - 1; i++)
        {
            var p0 = i > 0 ? pts[i - 1] : pts[i];
            var p1 = pts[i];
            var p2 = pts[i + 1];
            var p3 = i + 2 < pts.Count ? pts[i + 2] : p2;

            double cp1x = p1.X + (p2.X - p0.X) / 6.0;
            double cp1y = Math.Clamp(p1.Y + (p2.Y - p0.Y) / 6.0, minY, maxY);
            double cp2x = p2.X - (p3.X - p1.X) / 6.0;
            double cp2y = Math.Clamp(p2.Y - (p3.Y - p1.Y) / 6.0, minY, maxY);

            sb.Append($" C {F(cp1x)} {F(cp1y)}, {F(cp2x)} {F(cp2y)}, {F(p2.X)} {F(p2.Y)}");
        }
        return sb.ToString();
    }

    /// <summary>
    /// #2 Halka Grafik (Donut Ring) — Merkezde toplam veya lider oran + sağda düzenli lejant.
    /// </summary>
    public static string BuildDonutRingSvg(
        IReadOnlyList<(string Label, decimal Value)> slices,
        ReportThemePalette palette,
        string centerSubtitle = "TOPLAM",
        int width = 460,
        int height = 185)
    {
        var positive = (slices ?? Array.Empty<(string Label, decimal Value)>())
            .Where(s => s.Value > 0)
            .OrderByDescending(s => s.Value)
            .ToList();

        if (positive.Count == 0)
            return BuildEmptyPlaceholderSvg("Dağılım verisi yok", palette, width, height);

        // En fazla 5 ana dilim + "Diğer"
        if (positive.Count > 5)
        {
            var top5 = positive.Take(5).ToList();
            decimal rest = positive.Skip(5).Sum(x => x.Value);
            if (rest > 0) top5.Add(("Diğer", rest));
            positive = top5;
        }

        decimal total = positive.Sum(x => x.Value);
        if (total <= 0)
            return BuildEmptyPlaceholderSvg("Dağılım verisi yok", palette, width, height);

        bool isWideDonut = width >= 600;
        double cx = isWideDonut ? 148 : 96;
        double cy = height / 2.0;
        double outerR = isWideDonut ? Math.Min(70, height * 0.39) : Math.Min(68, height * 0.37);
        double innerR = isWideDonut ? outerR * 0.58 : outerR * 0.60;

        var sb = new StringBuilder(2048);
        sb.Append($"<svg xmlns=\"http://www.w3.org/2000/svg\" viewBox=\"0 0 {width} {height}\" width=\"{width}\" height=\"{height}\">");
        sb.Append($"<rect x=\"0\" y=\"0\" width=\"{width}\" height=\"{height}\" fill=\"#FFFFFF\"/>");

        double startAngle = -Math.PI / 2.0;
        for (int i = 0; i < positive.Count; i++)
        {
            double frac = (double)(positive[i].Value / total);
            double sweep = frac * 2.0 * Math.PI;
            string color = palette.DonutSlices[i % palette.DonutSlices.Length];

            if (positive.Count == 1 || frac >= 0.999)
            {
                sb.Append($"<circle cx=\"{F(cx)}\" cy=\"{F(cy)}\" r=\"{F((outerR + innerR) / 2.0)}\" fill=\"none\" stroke=\"{color}\" stroke-width=\"{F(outerR - innerR)}\"/>");
            }
            else
            {
                double endAngle = startAngle + sweep;
                int largeArc = sweep > Math.PI ? 1 : 0;

                double x1 = cx + outerR * Math.Cos(startAngle);
                double y1 = cy + outerR * Math.Sin(startAngle);
                double x2 = cx + outerR * Math.Cos(endAngle);
                double y2 = cy + outerR * Math.Sin(endAngle);

                double ix1 = cx + innerR * Math.Cos(endAngle);
                double iy1 = cy + innerR * Math.Sin(endAngle);
                double ix2 = cx + innerR * Math.Cos(startAngle);
                double iy2 = cy + innerR * Math.Sin(startAngle);

                string d = $"M {F(x1)} {F(y1)} A {F(outerR)} {F(outerR)} 0 {largeArc} 1 {F(x2)} {F(y2)} " +
                           $"L {F(ix1)} {F(iy1)} A {F(innerR)} {F(innerR)} 0 {largeArc} 0 {F(ix2)} {F(iy2)} Z";
                sb.Append($"<path d=\"{d}\" fill=\"{color}\" stroke=\"#FFFFFF\" stroke-width=\"1.6\"/>");
                startAngle = endAngle;
            }
        }

        // Center readout
        sb.Append($"<text x=\"{F(cx)}\" y=\"{F(cy - 3)}\" text-anchor=\"middle\" font-family=\"Arial, Helvetica, sans-serif\" font-size=\"13\" font-weight=\"bold\" fill=\"{palette.Ink}\">{Esc(FormatCompact(total))}</text>");
        sb.Append($"<text x=\"{F(cx)}\" y=\"{F(cy + 11)}\" text-anchor=\"middle\" font-family=\"Arial, Helvetica, sans-serif\" font-size=\"7.5\" font-weight=\"bold\" fill=\"{palette.InkMuted}\">{Esc(centerSubtitle.ToUpper(Tr))}</text>");

        // Right-side Swiss table legend
        double legX = isWideDonut ? 275 : 192;
        double legW = width - legX - 10;
        double rowH = 22;
        double startY = Math.Max(18, cy - (positive.Count * rowH) / 2.0 + 4);
        int donutMaxLabel = isWideDonut ? 34 : 22;

        for (int i = 0; i < positive.Count; i++)
        {
            double y = startY + i * rowH;
            string color = palette.DonutSlices[i % palette.DonutSlices.Length];
            decimal pct = (positive[i].Value / total) * 100m;

            sb.Append($"<rect x=\"{F(legX)}\" y=\"{F(y + 2)}\" width=\"8\" height=\"8\" fill=\"{color}\"/>");
            sb.Append($"<text x=\"{F(legX + 14)}\" y=\"{F(y + 9.5)}\" font-family=\"Arial, Helvetica, sans-serif\" font-size=\"8.5\" font-weight=\"bold\" fill=\"{palette.Ink}\">{Esc(CleanLabel(positive[i].Label, donutMaxLabel))}</text>");
            sb.Append($"<text x=\"{F(legX + legW - 44)}\" y=\"{F(y + 9.5)}\" text-anchor=\"end\" font-family=\"Arial, Helvetica, sans-serif\" font-size=\"8.5\" fill=\"{palette.InkSecondary}\">{Esc(FormatCompact(positive[i].Value))}</text>");
            sb.Append($"<text x=\"{F(legX + legW)}\" y=\"{F(y + 9.5)}\" text-anchor=\"end\" font-family=\"Arial, Helvetica, sans-serif\" font-size=\"8.5\" font-weight=\"bold\" fill=\"{palette.Accent}\">%{pct.ToString("0.0", Tr)}</text>");

            if (i < positive.Count - 1)
                sb.Append($"<line x1=\"{F(legX)}\" y1=\"{F(y + rowH - 4)}\" x2=\"{F(legX + legW)}\" y2=\"{F(y + rowH - 4)}\" stroke=\"{palette.Border}\" stroke-width=\"0.6\"/>");
        }

        sb.Append("</svg>");
        return sb.ToString();
    }

    /// <summary>
    /// #4 Şelale Grafik (Waterfall Profit-Loss Flow).
    /// Son eleman toplam/net sonuç olarak işaretlenebilir.
    /// </summary>
    public static string BuildWaterfallSvg(
        IReadOnlyList<(string Label, decimal Value, bool IsTotal)> steps,
        ReportThemePalette palette,
        int width = 460,
        int height = 185)
    {
        var list = steps?.Where(s => !string.IsNullOrWhiteSpace(s.Label)).Take(8).ToList()
            ?? new List<(string Label, decimal Value, bool IsTotal)>();

        if (list.Count == 0)
            return BuildEmptyPlaceholderSvg("Akış verisi yok", palette, width, height);

        // Compute running start/end for each bar
        var bars = new List<(string Label, decimal Start, decimal End, decimal Delta, bool IsTotal)>();
        decimal running = 0m;
        for (int i = 0; i < list.Count; i++)
        {
            var item = list[i];
            if (item.IsTotal)
            {
                decimal totalVal = item.Value != 0m ? item.Value : running;
                bars.Add((item.Label, 0m, totalVal, totalVal, true));
                running = totalVal;
            }
            else
            {
                decimal next = running + item.Value;
                bars.Add((item.Label, running, next, item.Value, false));
                running = next;
            }
        }

        decimal rawMax = Math.Max(0m, bars.Max(b => Math.Max(b.Start, b.End)));
        decimal rawMin = Math.Min(0m, bars.Min(b => Math.Min(b.Start, b.End)));
        if (rawMax <= rawMin) rawMax = rawMin + 100m;
        double maxVal = (double)rawMax * 1.15;
        double minVal = (double)rawMin * (rawMin < 0 ? 1.15 : 1.0);
        double span = Math.Max(1e-6, maxVal - minVal);

        double padL = 48, padR = 14, padT = 22, padB = 34;
        double plotW = width - padL - padR;
        double plotH = height - padT - padB;
        double YAt(decimal v) => padT + plotH - (((double)v - minVal) / span) * plotH;

        var sb = new StringBuilder(2048);
        sb.Append($"<svg xmlns=\"http://www.w3.org/2000/svg\" viewBox=\"0 0 {width} {height}\" width=\"{width}\" height=\"{height}\">");
        sb.Append($"<rect x=\"0\" y=\"0\" width=\"{width}\" height=\"{height}\" fill=\"#FFFFFF\"/>");

        // Grid
        for (int t = 0; t <= 4; t++)
        {
            double frac = t / 4.0;
            double y = padT + plotH - frac * plotH;
            decimal val = (decimal)(minVal + frac * span);
            sb.Append($"<line x1=\"{F(padL)}\" y1=\"{F(y)}\" x2=\"{F(width - padR)}\" y2=\"{F(y)}\" stroke=\"{palette.Border}\" stroke-width=\"0.7\" stroke-dasharray=\"2,3\"/>");
            sb.Append($"<text x=\"{F(padL - 6)}\" y=\"{F(y + 3)}\" text-anchor=\"end\" font-family=\"Arial, Helvetica, sans-serif\" font-size=\"8\" fill=\"{palette.InkMuted}\">{Esc(FormatCompact(val))}</text>");
        }

        // Zero baseline
        double zeroY = YAt(0m);
        sb.Append($"<line x1=\"{F(padL)}\" y1=\"{F(zeroY)}\" x2=\"{F(width - padR)}\" y2=\"{F(zeroY)}\" stroke=\"{palette.Ink}\" stroke-width=\"1\"/>");

        double slotW = plotW / bars.Count;
        double barW = Math.Min(width >= 600 ? 54 : 42, slotW * 0.52);
        int wfMaxLabel = list.Count <= 5 ? 20 : 12;

        for (int i = 0; i < bars.Count; i++)
        {
            var b = bars[i];
            double cx = padL + slotW * i + slotW / 2.0;
            double x = cx - barW / 2.0;
            double yTop = Math.Min(YAt(b.Start), YAt(b.End));
            double yBot = Math.Max(YAt(b.Start), YAt(b.End));
            double h = Math.Max(2.5, yBot - yTop);

            string fill = b.IsTotal
                ? palette.Ink
                : (b.Delta >= 0 ? palette.Accent : palette.Negative);
            if (!b.IsTotal && b.Delta >= 0 && palette.Theme == ReportPdfTheme.SwissRed)
                fill = palette.Positive;

            sb.Append($"<rect x=\"{F(x)}\" y=\"{F(yTop)}\" width=\"{F(barW)}\" height=\"{F(h)}\" fill=\"{fill}\"/>");

            // Connector line to next bar
            if (i < bars.Count - 1)
            {
                double nextCx = padL + slotW * (i + 1) + slotW / 2.0;
                double nextX = nextCx - barW / 2.0;
                double connY = YAt(b.End);
                sb.Append($"<line x1=\"{F(x + barW)}\" y1=\"{F(connY)}\" x2=\"{F(nextX)}\" y2=\"{F(connY)}\" stroke=\"{palette.InkMuted}\" stroke-width=\"0.8\" stroke-dasharray=\"2,2\"/>");
            }

            // Value label
            string prefix = (!b.IsTotal && b.Delta > 0) ? "+" : "";
            double lblY = b.Delta >= 0 || b.IsTotal
                ? Math.Min(zeroY - 8, Math.Max(padT + 8, yTop - 5))
                : Math.Min(padT + plotH - 2, yBot + 10);
            sb.Append($"<text x=\"{F(cx)}\" y=\"{F(lblY)}\" text-anchor=\"middle\" font-family=\"Arial, Helvetica, sans-serif\" font-size=\"7.5\" font-weight=\"bold\" fill=\"{palette.Ink}\">{Esc(prefix + FormatCompact(b.Delta))}</text>");

            // Category label
            sb.Append($"<text x=\"{F(cx)}\" y=\"{F(height - 10)}\" text-anchor=\"middle\" font-family=\"Arial, Helvetica, sans-serif\" font-size=\"7.8\" font-weight=\"{(b.IsTotal ? "bold" : "normal")}\" fill=\"{palette.InkSecondary}\">{Esc(CleanLabel(b.Label, wfMaxLabel))}</text>");
        }

        sb.Append("</svg>");
        return sb.ToString();
    }

    /// <summary>
    /// #8 Yarı Daire İbre (Semi-Circle Gauge) — Hedef gerçekleşme oranı veya performans göstergesi.
    /// </summary>
    public static string BuildSemiCircleGaugeSvg(
        decimal percentage,
        string metricLabel,
        string actualText,
        string targetText,
        ReportThemePalette palette,
        int width = 460,
        int height = 185)
    {
        double clampedPct = Math.Clamp((double)percentage, 0.0, 100.0);
        double cx = width / 2.0;
        double cy = 122;
        double r = 74;
        double strokeW = 16;

        // Semi-circle spans from PI (left, 180 deg) to 0 (right, 0 deg) along top
        double startRad = Math.PI;
        double endRad = 0.0;
        double valRad = Math.PI * (1.0 - clampedPct / 100.0);

        double sx = cx + r * Math.Cos(startRad);
        double sy = cy - r * Math.Sin(startRad);
        double ex = cx + r * Math.Cos(endRad);
        double ey = cy - r * Math.Sin(endRad);

        double vx = cx + r * Math.Cos(valRad);
        double vy = cy - r * Math.Sin(valRad);

        // Needle endpoint
        double needleLen = r - 12;
        double nx = cx + needleLen * Math.Cos(valRad);
        double ny = cy - needleLen * Math.Sin(valRad);

        var sb = new StringBuilder(1536);
        sb.Append($"<svg xmlns=\"http://www.w3.org/2000/svg\" viewBox=\"0 0 {width} {height}\" width=\"{width}\" height=\"{height}\">");
        sb.Append($"<rect x=\"0\" y=\"0\" width=\"{width}\" height=\"{height}\" fill=\"#FFFFFF\"/>");

        // Background track arc
        sb.Append($"<path d=\"M {F(sx)} {F(sy)} A {F(r)} {F(r)} 0 0 1 {F(ex)} {F(ey)}\" fill=\"none\" stroke=\"{palette.Border}\" stroke-width=\"{F(strokeW)}\" stroke-linecap=\"butt\"/>");

        // Active value arc
        if (clampedPct > 0.5)
        {
            string activeColor = percentage >= 100m ? palette.Positive : palette.Accent;
            sb.Append($"<path d=\"M {F(sx)} {F(sy)} A {F(r)} {F(r)} 0 0 1 {F(vx)} {F(vy)}\" fill=\"none\" stroke=\"{activeColor}\" stroke-width=\"{F(strokeW)}\" stroke-linecap=\"butt\"/>");
        }

        // Tick marks (0%, 50%, 100%)
        sb.Append($"<text x=\"{F(sx - 6)}\" y=\"{F(cy + 14)}\" text-anchor=\"middle\" font-family=\"Arial, Helvetica, sans-serif\" font-size=\"8\" fill=\"{palette.InkMuted}\">%0</text>");
        sb.Append($"<text x=\"{F(cx)}\" y=\"{F(cy - r - 14)}\" text-anchor=\"middle\" font-family=\"Arial, Helvetica, sans-serif\" font-size=\"8\" fill=\"{palette.InkMuted}\">%50</text>");
        sb.Append($"<text x=\"{F(ex + 6)}\" y=\"{F(cy + 14)}\" text-anchor=\"middle\" font-family=\"Arial, Helvetica, sans-serif\" font-size=\"8\" fill=\"{palette.InkMuted}\">%100</text>");

        // Needle
        sb.Append($"<line x1=\"{F(cx)}\" y1=\"{F(cy)}\" x2=\"{F(nx)}\" y2=\"{F(ny)}\" stroke=\"{palette.Ink}\" stroke-width=\"2.2\" stroke-linecap=\"round\"/>");
        sb.Append($"<circle cx=\"{F(cx)}\" cy=\"{F(cy)}\" r=\"4.5\" fill=\"{palette.Ink}\"/>");
        sb.Append($"<circle cx=\"{F(cx)}\" cy=\"{F(cy)}\" r=\"2\" fill=\"#FFFFFF\"/>");

        // Big percentage readout
        sb.Append($"<text x=\"{F(cx)}\" y=\"{F(cy - 18)}\" text-anchor=\"middle\" font-family=\"Arial, Helvetica, sans-serif\" font-size=\"22\" font-weight=\"bold\" fill=\"{palette.Ink}\">%{percentage.ToString("0.0", Tr)}</text>");
        sb.Append($"<text x=\"{F(cx)}\" y=\"{F(cy + 20)}\" text-anchor=\"middle\" font-family=\"Arial, Helvetica, sans-serif\" font-size=\"8.5\" font-weight=\"bold\" fill=\"{palette.InkMuted}\">{Esc(metricLabel.ToUpper(Tr))}</text>");

        // Bottom summary strip
        sb.Append($"<line x1=\"40\" y1=\"154\" x2=\"{width - 40}\" y2=\"154\" stroke=\"{palette.Border}\" stroke-width=\"0.8\"/>");
        sb.Append($"<text x=\"44\" y=\"170\" font-family=\"Arial, Helvetica, sans-serif\" font-size=\"8.5\" fill=\"{palette.InkMuted}\">Gerçekleşen: <tspan font-weight=\"bold\" fill=\"{palette.Ink}\">{Esc(actualText)}</tspan></text>");
        sb.Append($"<text x=\"{width - 44}\" y=\"170\" text-anchor=\"end\" font-family=\"Arial, Helvetica, sans-serif\" font-size=\"8.5\" fill=\"{palette.InkMuted}\">Hedef: <tspan font-weight=\"bold\" fill=\"{palette.Accent}\">{Esc(targetText)}</tspan></text>");

        sb.Append("</svg>");
        return sb.ToString();
    }

    private static string BuildEmptyPlaceholderSvg(string message, ReportThemePalette palette, int width, int height)
    {
        return $"<svg xmlns=\"http://www.w3.org/2000/svg\" viewBox=\"0 0 {width} {height}\" width=\"{width}\" height=\"{height}\">" +
               $"<rect x=\"1\" y=\"1\" width=\"{width - 2}\" height=\"{height - 2}\" fill=\"{palette.SurfaceTint}\" stroke=\"{palette.Border}\" stroke-width=\"1\" stroke-dasharray=\"3,3\"/>" +
               $"<text x=\"{width / 2}\" y=\"{height / 2 + 3}\" text-anchor=\"middle\" font-family=\"Arial, Helvetica, sans-serif\" font-size=\"9.5\" fill=\"{palette.InkMuted}\">{Esc(message)}</text>" +
               "</svg>";
    }
}
