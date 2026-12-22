using System;
using System.Collections.Generic;
using System.Globalization;
using Avalonia;
using Avalonia.Controls;
using Avalonia.Input;
using Avalonia.Media;
using Avalonia.Media.Immutable;
using Avalonia.Styling;

namespace ErmayMuhasebe.Avalonia.Controls;

public sealed record GoalCapsuleItem(string Label, decimal Target, decimal Actual)
{
    public decimal Variance => Actual - Target;
    public int CompletionPercent => Target > 0m
        ? (int)Math.Min(999, Math.Round((Actual / Target) * 100m))
        : (Actual > 0m ? 100 : 0);
    public bool IsTargetMet => Target > 0m && Actual >= Target;
}

/// <summary>
/// #4 Termometre / İç İçe Kapsül Barlar —
/// Buzlu cam hedef kapsülü, üst amber hedef çizgisi, iç gerçekleşen kapsülü, yuvarlak ölçek ve kapsülü kapatmayan tooltip.
/// </summary>
public sealed class ThermometerCapsuleChart : Control
{
    private static readonly CultureInfo TrCulture = CultureInfo.GetCultureInfo("tr-TR");
    private static readonly Typeface SemiBoldTypeface = new(FontFamily.Default, FontStyle.Normal, FontWeight.SemiBold);
    private static readonly Typeface BoldTypeface = new(FontFamily.Default, FontStyle.Normal, FontWeight.Bold);

    private static readonly IImmutableBrush GridTextBrush = new ImmutableSolidColorBrush(Color.Parse("#64748B"));
    private static readonly IImmutableBrush AxisLabelBrush = new ImmutableSolidColorBrush(Color.Parse("#94A3B8"));
    private static readonly IImmutableBrush AxisLabelHoverBrush = new ImmutableSolidColorBrush(Color.Parse("#F8FAFC"));
    private static readonly IImmutableBrush PctNeutralBrush = new ImmutableSolidColorBrush(Color.Parse("#E2E8F0"));
    private static readonly IImmutableBrush PctMutedBrush = new ImmutableSolidColorBrush(Color.Parse("#64748B"));
    private static readonly IImmutableBrush PctCyanBrush = new ImmutableSolidColorBrush(Color.Parse("#38BDF8"));
    private static readonly IImmutableBrush PositiveBrush = new ImmutableSolidColorBrush(Color.Parse("#34D399"));
    private static readonly IImmutableBrush NegativeBrush = new ImmutableSolidColorBrush(Color.Parse("#F87171"));
    private static readonly IImmutableBrush WhiteBrush = new ImmutableSolidColorBrush(Colors.White);

    private static readonly IImmutableBrush TargetCapsuleFill = new ImmutableSolidColorBrush(Color.Parse("#14FFFFFF"));
    private static readonly IImmutableBrush TargetCapsuleHoverFill = new ImmutableSolidColorBrush(Color.Parse("#1FFFFFFF"));
    private static readonly IImmutableBrush EmptySlotFill = new ImmutableSolidColorBrush(Color.Parse("#2B3445"));
    private static readonly IImmutableBrush TooltipBgBrush = new ImmutableSolidColorBrush(Color.Parse("#0B0E14"));
    private static readonly IImmutableBrush TooltipBadgeBgBrush = new ImmutableSolidColorBrush(Color.Parse("#1E293B"));

    private static readonly IImmutableBrush ActualBlueGradient = new ImmutableLinearGradientBrush(
        new[]
        {
            new ImmutableGradientStop(0, Color.Parse("#38BDF8")),
            new ImmutableGradientStop(1, Color.Parse("#2563EB"))
        },
        startPoint: new RelativePoint(0.5, 0, RelativeUnit.Relative),
        endPoint: new RelativePoint(0.5, 1, RelativeUnit.Relative));

    private static readonly IImmutableBrush ActualBeatGradient = new ImmutableLinearGradientBrush(
        new[]
        {
            new ImmutableGradientStop(0, Color.Parse("#34D399")),
            new ImmutableGradientStop(1, Color.Parse("#059669"))
        },
        startPoint: new RelativePoint(0.5, 0, RelativeUnit.Relative),
        endPoint: new RelativePoint(0.5, 1, RelativeUnit.Relative));

    private static readonly ImmutableDashStyle DashedStyle = new(new[] { 3.0, 3.0 }, 0);
    private static readonly ImmutablePen BaseAxisPen = new(new ImmutableSolidColorBrush(Color.Parse("#334155")), 1.0);
    private static readonly ImmutablePen GridDashedPen = new(new ImmutableSolidColorBrush(Color.Parse("#263042")), 1.0, DashedStyle);
    private static readonly ImmutablePen HoverGuidePen = new(new ImmutableSolidColorBrush(Color.Parse("#28FFFFFF")), 1.0, DashedStyle);

    private static readonly ImmutablePen TargetCapsuleBorderPen = new(new ImmutableSolidColorBrush(Color.Parse("#475569")), 1.2);
    private static readonly ImmutablePen TargetCapsuleHoverPen = new(new ImmutableSolidColorBrush(Color.Parse("#60A5FA")), 1.5);
    private static readonly ImmutablePen TargetCapLinePen = new(new ImmutableSolidColorBrush(Color.Parse("#F59E0B")), 2.0, lineCap: PenLineCap.Round);
    private static readonly ImmutablePen TooltipBorderPen = new(new ImmutableSolidColorBrush(Color.Parse("#334155")), 1.2);

    // Light Theme Palette
    private static readonly IImmutableBrush LightGridTextBrush = new ImmutableSolidColorBrush(Color.Parse("#64748B"));
    private static readonly IImmutableBrush LightAxisLabelBrush = new ImmutableSolidColorBrush(Color.Parse("#475569"));
    private static readonly IImmutableBrush LightAxisLabelHoverBrush = new ImmutableSolidColorBrush(Color.Parse("#0F172A"));
    private static readonly IImmutableBrush LightPctNeutralBrush = new ImmutableSolidColorBrush(Color.Parse("#1E293B"));
    private static readonly IImmutableBrush LightPctCyanBrush = new ImmutableSolidColorBrush(Color.Parse("#0284C7"));
    private static readonly IImmutableBrush LightPositiveBrush = new ImmutableSolidColorBrush(Color.Parse("#059669"));
    private static readonly IImmutableBrush LightNegativeBrush = new ImmutableSolidColorBrush(Color.Parse("#DC2626"));
    private static readonly IImmutableBrush LightTitleBrush = new ImmutableSolidColorBrush(Color.Parse("#0F172A"));
    private static readonly IImmutableBrush LightTargetCapsuleFill = new ImmutableSolidColorBrush(Color.Parse("#0D0F172A"));
    private static readonly IImmutableBrush LightTargetCapsuleHoverFill = new ImmutableSolidColorBrush(Color.Parse("#1A0F172A"));
    private static readonly IImmutableBrush LightEmptySlotFill = new ImmutableSolidColorBrush(Color.Parse("#CBD5E1"));
    private static readonly IImmutableBrush LightTooltipBgBrush = new ImmutableSolidColorBrush(Colors.White);
    private static readonly IImmutableBrush LightTooltipBadgeBgBrush = new ImmutableSolidColorBrush(Color.Parse("#F1F5F9"));
    private static readonly ImmutablePen LightBaseAxisPen = new(new ImmutableSolidColorBrush(Color.Parse("#CBD5E1")), 1.0);
    private static readonly ImmutablePen LightGridDashedPen = new(new ImmutableSolidColorBrush(Color.Parse("#E2E8F0")), 1.0, DashedStyle);
    private static readonly ImmutablePen LightHoverGuidePen = new(new ImmutableSolidColorBrush(Color.Parse("#330F172A")), 1.0, DashedStyle);
    private static readonly ImmutablePen LightTargetCapsuleBorderPen = new(new ImmutableSolidColorBrush(Color.Parse("#94A3B8")), 1.2);
    private static readonly ImmutablePen LightTargetCapsuleHoverPen = new(new ImmutableSolidColorBrush(Color.Parse("#2563EB")), 1.5);
    private static readonly ImmutablePen LightTooltipBorderPen = new(new ImmutableSolidColorBrush(Color.Parse("#CBD5E1")), 1.2);

    public static readonly StyledProperty<IReadOnlyList<GoalCapsuleItem>?> ItemsProperty =
        AvaloniaProperty.Register<ThermometerCapsuleChart, IReadOnlyList<GoalCapsuleItem>?>(nameof(Items));

    public static readonly StyledProperty<IBrush?> ActualBarBrushProperty =
        AvaloniaProperty.Register<ThermometerCapsuleChart, IBrush?>(nameof(ActualBarBrush));

    public static readonly StyledProperty<IBrush?> MetBarBrushProperty =
        AvaloniaProperty.Register<ThermometerCapsuleChart, IBrush?>(nameof(MetBarBrush));

    public static readonly StyledProperty<IBrush?> TargetLineBrushProperty =
        AvaloniaProperty.Register<ThermometerCapsuleChart, IBrush?>(nameof(TargetLineBrush));

    public IReadOnlyList<GoalCapsuleItem>? Items
    {
        get => GetValue(ItemsProperty);
        set => SetValue(ItemsProperty, value);
    }

    public IBrush? ActualBarBrush
    {
        get => GetValue(ActualBarBrushProperty);
        set => SetValue(ActualBarBrushProperty, value);
    }

    public IBrush? MetBarBrush
    {
        get => GetValue(MetBarBrushProperty);
        set => SetValue(MetBarBrushProperty, value);
    }

    public IBrush? TargetLineBrush
    {
        get => GetValue(TargetLineBrushProperty);
        set => SetValue(TargetLineBrushProperty, value);
    }

    private int _hoveredIndex = -1;
    private double _pointerY;
    private double _plotLeft;
    private double _slotWidth;
    private int _itemCount;

    static ThermometerCapsuleChart()
    {
        AffectsRender<ThermometerCapsuleChart>(ItemsProperty, ActualBarBrushProperty, MetBarBrushProperty, TargetLineBrushProperty);
    }

    public ThermometerCapsuleChart()
    {
        ClipToBounds = true;
        ActualThemeVariantChanged += (_, _) => InvalidateVisual();
    }

    private bool IsLightMode()
    {
        if (ActualThemeVariant == ThemeVariant.Light) return true;
        return Application.Current?.ActualThemeVariant == ThemeVariant.Light ||
               Application.Current?.RequestedThemeVariant == ThemeVariant.Light;
    }

    public static decimal ComputeNiceCeiling(decimal rawMax)
    {
        if (rawMax <= 0m) return 100m;

        decimal padded = rawMax * 1.08m;
        double val = (double)padded;
        double mag = Math.Pow(10, Math.Floor(Math.Log10(val)));
        double norm = val / mag;

        double[] steps = { 1.0, 1.2, 1.5, 2.0, 2.5, 3.0, 4.0, 5.0, 6.0, 8.0, 10.0 };
        double niceNorm = 10.0;
        foreach (double s in steps)
        {
            if (norm <= s)
            {
                niceNorm = s;
                break;
            }
        }

        decimal result = (decimal)(niceNorm * mag);
        return Math.Max(100m, Math.Ceiling(result));
    }

    protected override void OnPointerMoved(PointerEventArgs e)
    {
        base.OnPointerMoved(e);
        if (_itemCount <= 0 || _slotWidth <= 0)
        {
            if (_hoveredIndex != -1)
            {
                _hoveredIndex = -1;
                InvalidateVisual();
            }
            return;
        }

        var pos = e.GetPosition(this);
        _pointerY = pos.Y;
        int idx = (int)Math.Floor((pos.X - _plotLeft) / _slotWidth);
        if (pos.X < _plotLeft || idx < 0 || idx >= _itemCount)
        {
            idx = -1;
        }

        if (idx != _hoveredIndex)
        {
            _hoveredIndex = idx;
            InvalidateVisual();
        }
        else if (_hoveredIndex != -1)
        {
            InvalidateVisual();
        }
    }

    protected override void OnPointerExited(PointerEventArgs e)
    {
        base.OnPointerExited(e);
        if (_hoveredIndex != -1)
        {
            _hoveredIndex = -1;
            InvalidateVisual();
        }
    }

    public override void Render(DrawingContext context)
    {
        base.Render(context);

        double w = Bounds.Width;
        double h = Bounds.Height;
        if (w <= 40 || h <= 40) return;

        var items = Items;
        int count = items?.Count ?? 0;
        _itemCount = count;
        bool isLight = IsLightMode();

        var gridTextBrush = isLight ? LightGridTextBrush : GridTextBrush;
        var axisLabelBrush = isLight ? LightAxisLabelBrush : AxisLabelBrush;
        var axisLabelHoverBrush = isLight ? LightAxisLabelHoverBrush : AxisLabelHoverBrush;
        var pctNeutralBrush = isLight ? LightPctNeutralBrush : PctNeutralBrush;
        var pctCyanBrush = ActualBarBrush ?? (isLight ? LightPctCyanBrush : PctCyanBrush);
        var positiveBrush = isLight ? LightPositiveBrush : PositiveBrush;
        var capFill = isLight ? LightTargetCapsuleFill : TargetCapsuleFill;
        var capHoverFill = isLight ? LightTargetCapsuleHoverFill : TargetCapsuleHoverFill;
        var emptySlotFill = isLight ? LightEmptySlotFill : EmptySlotFill;

        var baseAxisPen = isLight ? LightBaseAxisPen : BaseAxisPen;
        var gridDashedPen = isLight ? LightGridDashedPen : GridDashedPen;
        var hoverGuidePen = isLight ? LightHoverGuidePen : HoverGuidePen;
        var capBorderPen = isLight ? LightTargetCapsuleBorderPen : TargetCapsuleBorderPen;
        var capHoverPen = isLight ? LightTargetCapsuleHoverPen : TargetCapsuleHoverPen;
        IPen capLinePen = TargetLineBrush != null
            ? new Pen(TargetLineBrush, 2.0, lineCap: PenLineCap.Round)
            : TargetCapLinePen;

        var actualFill = ActualBarBrush ?? ActualBlueGradient;
        var metFill = MetBarBrush ?? ActualBeatGradient;

        const double padLeft = 58;
        const double padRight = 16;
        const double padTop = 26;
        const double padBottom = 30;

        double plotW = Math.Max(10, w - padLeft - padRight);
        double plotH = Math.Max(10, h - padTop - padBottom);
        double plotBottom = padTop + plotH;

        _plotLeft = padLeft;

        decimal rawMax = 0m;
        if (items != null)
        {
            for (int i = 0; i < count; i++)
            {
                var item = items[i];
                if (item.Target > rawMax) rawMax = item.Target;
                if (item.Actual > rawMax) rawMax = item.Actual;
            }
        }
        decimal maxVal = ComputeNiceCeiling(rawMax);

        // 5 Yatay Izgara ve Temiz Y Ekseni Etiketleri
        double[] ticks = { 0.0, 0.25, 0.5, 0.75, 1.0 };
        foreach (double t in ticks)
        {
            double y = plotBottom - plotH * t;
            context.DrawLine(t == 0.0 ? baseAxisPen : gridDashedPen, new Point(padLeft, y), new Point(w - padRight, y));

            decimal tickVal = maxVal * (decimal)t;
            var ft = CreateText(FormatShortMoney(tickVal), 10, gridTextBrush, SemiBoldTypeface);
            context.DrawText(ft, new Point(Math.Max(0, padLeft - ft.Width - 9), y - ft.Height / 2));
        }

        if (items == null || count == 0)
        {
            _slotWidth = 0;
            var emptyText = CreateText("Görüntülenecek hedef verisi bulunmuyor.", 11.5, axisLabelBrush, SemiBoldTypeface);
            context.DrawText(emptyText, new Point(padLeft + (plotW - emptyText.Width) / 2, padTop + (plotH - emptyText.Height) / 2));
            return;
        }

        double slotW = plotW / count;
        _slotWidth = slotW;
        double capW = Math.Clamp(slotW * 0.42, 18, 28);
        double innerW = Math.Max(10, capW - 6);

        for (int i = 0; i < count; i++)
        {
            var item = items[i];
            double cx = padLeft + i * slotW + slotW / 2.0;
            double x = cx - capW / 2.0;
            bool isHovered = i == _hoveredIndex;

            if (isHovered)
            {
                context.DrawLine(hoverGuidePen, new Point(cx, padTop), new Point(cx, plotBottom));
            }

            double hT = item.Target > 0m
                ? Math.Max(Math.Min(16.0, plotH), (double)(item.Target / maxVal) * plotH)
                : 0.0;
            double yT = plotBottom - hT;

            double hA = item.Actual > 0m
                ? Math.Max(10.0, (double)(item.Actual / maxVal) * plotH)
                : 0.0;
            double yA = plotBottom - hA;

            // 1) Dış Buzlu Cam Hedef Kapsülü veya Boş Dönem Taban İz
            if (item.Target > 0m)
            {
                double outerR = Math.Min(8.0, Math.Min(capW / 2.0, hT / 2.0));
                context.DrawRectangle(
                    isHovered ? capHoverFill : capFill,
                    isHovered ? capHoverPen : capBorderPen,
                    new RoundedRect(new Rect(x, yT, capW, hT), outerR));
            }
            else if (item.Actual == 0m)
            {
                context.DrawRectangle(
                    emptySlotFill,
                    null,
                    new RoundedRect(new Rect(x, plotBottom - 3, capW, 3), 1.5));
            }

            // 2) İç Gerçekleşen Kapsül
            if (item.Actual > 0m)
            {
                double innerHeight = item.Target > 0m ? Math.Max(6.0, hA - 6.0) : hA;
                double innerY = item.Target > 0m ? (plotBottom - innerHeight - 3.0) : (plotBottom - hA);
                double innerR = Math.Min(5.5, Math.Min(innerW / 2.0, innerHeight / 2.0));
                var fill = item.IsTargetMet ? metFill : actualFill;
                context.DrawRectangle(
                    fill,
                    null,
                    new RoundedRect(new Rect(cx - innerW / 2.0, innerY, innerW, innerHeight), innerR));
            }

            // 3) Üst Hedef Çizgisi
            if (item.Target > 0m)
            {
                context.DrawLine(
                    capLinePen,
                    new Point(x - 2.5, yT),
                    new Point(x + capW + 2.5, yT));
            }

            // 4) Üst Yüzde / Tutar Rozet Metni
            if (item.Target > 0m || item.Actual > 0m)
            {
                double topY = Math.Min(item.Target > 0m ? yT : plotBottom, item.Actual > 0m ? yA : plotBottom);
                string topLabel = item.Target > 0m
                    ? $"%{item.CompletionPercent}"
                    : FormatCompactNumber(item.Actual);

                IBrush topBrush = item.Target > 0m
                    ? (item.IsTargetMet ? positiveBrush : (item.Actual == 0m ? PctMutedBrush : pctNeutralBrush))
                    : pctCyanBrush;

                var topFt = CreateText(topLabel, 9.5, topBrush, BoldTypeface);
                double textY = Math.Max(2, topY - topFt.Height - 5);
                context.DrawText(topFt, new Point(cx - topFt.Width / 2.0, textY));
            }

            // 5) X Ekseni Etiketi (Ay / Hafta)
            var xFt = CreateText(item.Label, 10.5, isHovered ? axisLabelHoverBrush : axisLabelBrush, isHovered ? BoldTypeface : SemiBoldTypeface);
            context.DrawText(xFt, new Point(cx - xFt.Width / 2.0, plotBottom + 8));
        }

        // 6) Kapsülü Kapatmayan Akıllı Hover Tooltip
        if (_hoveredIndex >= 0 && _hoveredIndex < count)
        {
            DrawTooltip(context, items[_hoveredIndex], _hoveredIndex, count, padLeft, padTop, plotBottom, slotW, capW, w, isLight, pctCyanBrush);
        }
    }

    private void DrawTooltip(
        DrawingContext context,
        GoalCapsuleItem item,
        int index,
        int count,
        double padLeft,
        double padTop,
        double plotBottom,
        double slotW,
        double capW,
        double totalWidth,
        bool isLight,
        IBrush actualAccentBrush)
    {
        const double boxW = 204;
        const double boxH = 84;

        var ttBg = isLight ? LightTooltipBgBrush : TooltipBgBrush;
        var ttBorder = isLight ? LightTooltipBorderPen : TooltipBorderPen;
        var ttBadgeBg = isLight ? LightTooltipBadgeBgBrush : TooltipBadgeBgBrush;
        var ttTitleBrush = isLight ? LightTitleBrush : WhiteBrush;
        var ttLabelBrush = isLight ? LightAxisLabelBrush : AxisLabelBrush;
        var ttPosBrush = isLight ? LightPositiveBrush : PositiveBrush;
        var ttNegBrush = isLight ? LightNegativeBrush : NegativeBrush;

        double cx = padLeft + index * slotW + slotW / 2.0;
        double offset = capW / 2.0 + 14.0;
        bool placeLeft = index >= count / 2;
        double boxX = placeLeft ? (cx - offset - boxW) : (cx + offset);

        if (boxX < padLeft) boxX = cx + offset;
        if (boxX + boxW > totalWidth - 8) boxX = Math.Max(8, cx - offset - boxW);
        boxX = Math.Clamp(boxX, 8, Math.Max(8, totalWidth - boxW - 8));

        double rawY = _pointerY > 0 ? (_pointerY - boxH / 2.0) : (padTop + 6);
        double boxY = Math.Clamp(rawY, padTop, Math.Max(padTop, plotBottom - boxH));

        context.DrawRectangle(
            ttBg,
            ttBorder,
            new RoundedRect(new Rect(boxX, boxY, boxW, boxH), 9));

        var titleFt = CreateText(item.Label, 11.5, ttTitleBrush, BoldTypeface);
        context.DrawText(titleFt, new Point(boxX + 10, boxY + 8));

        string pctStr = item.Target > 0m
            ? (item.IsTargetMet ? $"%{item.CompletionPercent} ✓" : $"%{item.CompletionPercent}")
            : "Hedef Yok";
        IBrush pctBrush = item.Target > 0m
            ? (item.IsTargetMet ? ttPosBrush : actualAccentBrush)
            : ttLabelBrush;

        var pctFt = CreateText(pctStr, 10, pctBrush, BoldTypeface);
        double badgeW = pctFt.Width + 12;
        context.DrawRectangle(
            ttBadgeBg,
            null,
            new RoundedRect(new Rect(boxX + boxW - badgeW - 9, boxY + 7, badgeW, 17), 5));
        context.DrawText(pctFt, new Point(boxX + boxW - pctFt.Width - 15, boxY + 9));

        DrawTooltipRow(context, boxX + 10, boxX + boxW - 10, boxY + 30, "Hedef:", $"₺ {item.Target:N0}", ttLabelBrush, ttTitleBrush);
        DrawTooltipRow(context, boxX + 10, boxX + boxW - 10, boxY + 46, "Gerçekleşen:", $"₺ {item.Actual:N0}", ttLabelBrush, actualAccentBrush);

        decimal diff = item.Variance;
        string diffText = diff >= 0m ? (diff == 0m ? "₺ 0" : $"+₺ {diff:N0}") : $"-₺ {Math.Abs(diff):N0}";
        DrawTooltipRow(context, boxX + 10, boxX + boxW - 10, boxY + 62, "Fark:", diffText, ttLabelBrush, diff >= 0m ? ttPosBrush : ttNegBrush);
    }

    private static void DrawTooltipRow(
        DrawingContext context,
        double leftX,
        double rightX,
        double y,
        string label,
        string value,
        IBrush labelBrush,
        IBrush valueBrush)
    {
        var lFt = CreateText(label, 10, labelBrush, SemiBoldTypeface);
        var vFt = CreateText(value, 10, valueBrush, BoldTypeface);
        context.DrawText(lFt, new Point(leftX, y));
        context.DrawText(vFt, new Point(rightX - vFt.Width, y));
    }

    private static FormattedText CreateText(string text, double fontSize, IBrush brush, Typeface typeface)
        => new(text, TrCulture, FlowDirection.LeftToRight, typeface, fontSize, brush);

    private static string FormatShortMoney(decimal val)
    {
        if (val >= 1_000_000m) return $"{(val / 1_000_000m).ToString("0.#", TrCulture)}M ₺";
        if (val >= 1_000m) return $"{(val / 1_000m).ToString("0.#", TrCulture)}K ₺";
        return $"{val.ToString("0", TrCulture)} ₺";
    }

    private static string FormatCompactNumber(decimal val)
    {
        if (val >= 1_000_000m) return $"{(val / 1_000_000m).ToString("0.#", TrCulture)}M";
        if (val >= 1_000m) return $"{(val / 1_000m).ToString("0", TrCulture)}K";
        return val.ToString("0", TrCulture);
    }
}
