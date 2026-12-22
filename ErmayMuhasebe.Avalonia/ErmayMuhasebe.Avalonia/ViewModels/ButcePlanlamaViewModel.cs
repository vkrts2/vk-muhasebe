using Avalonia.Threading;
using CommunityToolkit.Mvvm.ComponentModel;
using CommunityToolkit.Mvvm.Messaging;
using ErmayMuhasebe.Avalonia.Messages;
using ErmayMuhasebe.Repositories;
using ErmayMuhasebe.Services;
using LiveChartsCore;
using LiveChartsCore.SkiaSharpView;
using LiveChartsCore.SkiaSharpView.Painting;
using SkiaSharp;
using System;
using System.Collections.Generic;
using System.ComponentModel;
using System.Threading.Tasks;
using SVM = ErmayMuhasebe.Shared.ViewModels;

namespace ErmayMuhasebe.Avalonia.ViewModels;

public partial class ButcePlanlamaViewModel : SVM.ButcePlanlamaViewModel
{
    private static readonly SKColor TargetColor = new(96, 165, 250);   // #60A5FA
    private static readonly SKColor ActualColor = new(16, 185, 129);   // #10B981
    private static readonly SKColor LabelColor = new(148, 163, 184);   // #94A3B8
    private static readonly SKColor SeparatorColor = new(255, 255, 255, 12);

    [ObservableProperty] private ISeries[] _trendSeries = Array.Empty<ISeries>();
    [ObservableProperty] private Axis[] _trendXAxis = Array.Empty<Axis>();
    [ObservableProperty] private Axis[] _trendYAxis = Array.Empty<Axis>();

    public ButcePlanlamaViewModel(IUnitOfWork uow, IYearContext yearContext) : base(uow, yearContext)
    {
        UpdateTrendChart();
    }

    protected override void OnBudgetSaved()
    {
        WeakReferenceMessenger.Default.Send(new FinancialDataChangedMessage(this));
    }

    protected override async Task InvokeOnUIThreadAsync(Action action)
    {
        if (Dispatcher.UIThread.CheckAccess())
        {
            action();
            return;
        }
        await Dispatcher.UIThread.InvokeAsync(action);
    }

    protected override void OnPropertyChanged(PropertyChangedEventArgs e)
    {
        base.OnPropertyChanged(e);

        if (e.PropertyName is nameof(TrendValuesA) or nameof(TrendValuesB) or nameof(TrendLabels))
        {
            UpdateTrendChart();
        }
    }

    private void UpdateTrendChart()
    {
        var targets = TrendValuesA ?? new List<double>();
        var actuals = TrendValuesB ?? new List<double>();
        var labels = TrendLabels ?? new List<string>();

        TrendSeries = new ISeries[]
        {
            new LineSeries<double>
            {
                Name = "Hedef",
                Values = targets,
                Stroke = new SolidColorPaint(TargetColor, 3),
                Fill = new LinearGradientPaint(
                    new[] { TargetColor.WithAlpha(60), TargetColor.WithAlpha(0) },
                    new SKPoint(0.5f, 0), new SKPoint(0.5f, 1)),
                GeometrySize = 7,
                GeometryFill = new SolidColorPaint(SKColors.White),
                GeometryStroke = new SolidColorPaint(TargetColor, 2.5f),
                LineSmoothness = 0.5
            },
            new LineSeries<double>
            {
                Name = "Gerçekleşen",
                Values = actuals,
                Stroke = new SolidColorPaint(ActualColor, 3),
                Fill = new LinearGradientPaint(
                    new[] { ActualColor.WithAlpha(60), ActualColor.WithAlpha(0) },
                    new SKPoint(0.5f, 0), new SKPoint(0.5f, 1)),
                GeometrySize = 7,
                GeometryFill = new SolidColorPaint(SKColors.White),
                GeometryStroke = new SolidColorPaint(ActualColor, 2.5f),
                LineSmoothness = 0.5
            }
        };

        TrendXAxis = new Axis[]
        {
            new Axis
            {
                Labels = labels,
                LabelsPaint = new SolidColorPaint(LabelColor),
                TextSize = 12,
                SeparatorsPaint = new SolidColorPaint(SeparatorColor)
            }
        };

        TrendYAxis = new Axis[]
        {
            new Axis
            {
                Labeler = value => value.ToString("N0") + " ₺",
                LabelsPaint = new SolidColorPaint(LabelColor),
                TextSize = 12,
                SeparatorsPaint = new SolidColorPaint(SeparatorColor)
            }
        };
    }
}
