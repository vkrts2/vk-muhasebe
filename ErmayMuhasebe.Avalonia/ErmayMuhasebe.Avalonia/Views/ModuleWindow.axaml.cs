using Avalonia;
using Avalonia.Controls;
using Avalonia.Markup.Xaml;
using FluentIcons.Avalonia.Fluent;
using FluentIcons.Common;
using System;

namespace ErmayMuhasebe.Avalonia.Views;

public partial class ModuleWindow : Window
{
    private ErmayMuhasebe.Shared.ViewModels.ViewModelBase? _subscribedVm;

    public ModuleWindow()
    {
        InitializeComponent();
        this.DataContextChanged += OnWindowDataContextChanged;
    }

    private void OnWindowDataContextChanged(object? sender, EventArgs e)
    {
        if (_subscribedVm != null)
        {
            _subscribedVm.RequestClose -= HandleRequestClose;
            _subscribedVm = null;
        }
        if (DataContext is ErmayMuhasebe.Shared.ViewModels.ViewModelBase vm)
        {
            _subscribedVm = vm;
            _subscribedVm.RequestClose += HandleRequestClose;
        }
    }

    private void HandleRequestClose()
    {
        TryCloseWithUnsavedCheck();
    }

    private bool HasUnsavedChangesInActiveVm(object? activeVm)
    {
        if (activeVm is ErmayMuhasebe.Shared.ViewModels.FaturaDetayViewModel fvm)
        {
            return fvm.HasUnsavedChanges;
        }
        if (activeVm is ErmayMuhasebe.Shared.ViewModels.SiparisDetayViewModel svm)
        {
            return svm.Items.Count > 0 && !svm.IsSaving;
        }
        if (activeVm is ErmayMuhasebe.Shared.ViewModels.TeklifDetayViewModel tvm)
        {
            return tvm.Items.Count > 0 && !tvm.IsSaving;
        }
        return false;
    }

    private bool TryCloseInnerModal(object? activeVm)
    {
        if (activeVm is ViewModels.FaturaDetayViewModel faturaVm)
        {
            return faturaVm.HandleBack();
        }
        if (activeVm is ErmayMuhasebe.Shared.ViewModels.FaturaDetayViewModel sharedFaturaVm)
        {
            if (sharedFaturaVm.IsQuantityDialogVisible) { sharedFaturaVm.CloseQuantityDialog(); return true; }
            if (sharedFaturaVm.IsStokSecimVisible) { sharedFaturaVm.IsStokSecimVisible = false; return true; }
            if (sharedFaturaVm.IsCariSecimVisible) { sharedFaturaVm.IsCariSecimVisible = false; return true; }
            return false;
        }
        if (activeVm is ErmayMuhasebe.Shared.ViewModels.SiparisDetayViewModel siparisVm)
        {
            if (siparisVm.IsStokSecimVisible) { siparisVm.IsStokSecimVisible = false; return true; }
            if (siparisVm.IsCariSecimVisible) { siparisVm.IsCariSecimVisible = false; return true; }
            return false;
        }
        if (activeVm is ErmayMuhasebe.Shared.ViewModels.TeklifDetayViewModel teklifVm)
        {
            if (teklifVm.IsStokSecimVisible) { teklifVm.IsStokSecimVisible = false; return true; }
            if (teklifVm.IsCariSecimVisible) { teklifVm.IsCariSecimVisible = false; return true; }
            return false;
        }
        return false;
    }

    private object? GetActiveViewModel()
    {
        var contentControl = this.FindControl<ContentControl>("ModuleContent");
        if (contentControl?.Content is Control c && c.DataContext != null)
        {
            return c.DataContext;
        }
        return DataContext ?? contentControl?.Content;
    }

    private void TryCloseWithUnsavedCheck()
    {
        var overlay = this.FindControl<Grid>("UnsavedExitOverlay");
        if (overlay != null && overlay.IsVisible)
        {
            overlay.IsVisible = false;
            return;
        }

        var activeVm = GetActiveViewModel();

        if (TryCloseInnerModal(activeVm))
        {
            return;
        }

        if (HasUnsavedChangesInActiveVm(activeVm) && overlay != null)
        {
            overlay.IsVisible = true;
            return;
        }

        Close();
    }

    private void StayInWindowButton_Click(object? sender, global::Avalonia.Interactivity.RoutedEventArgs e)
    {
        var overlay = this.FindControl<Grid>("UnsavedExitOverlay");
        if (overlay != null) overlay.IsVisible = false;
    }

    private void ConfirmExitWithoutSavingButton_Click(object? sender, global::Avalonia.Interactivity.RoutedEventArgs e)
    {
        var overlay = this.FindControl<Grid>("UnsavedExitOverlay");
        if (overlay != null) overlay.IsVisible = false;
        Close();
    }

    protected override void OnClosed(EventArgs e)
    {
        if (_subscribedVm != null)
        {
            _subscribedVm.RequestClose -= HandleRequestClose;
            _subscribedVm = null;
        }
        this.DataContextChanged -= OnWindowDataContextChanged;
        base.OnClosed(e);
    }

    private void InitializeComponent()
    {
        AvaloniaXamlLoader.Load(this);
    }

    public void SetModuleInfo(string title, Symbol icon)
    {
        this.Title = string.IsNullOrWhiteSpace(title) ? "VK Muhasebe" : title;

        var titleBlock = this.FindControl<TextBlock>("ModuleTitle");
        if (titleBlock != null) titleBlock.Text = title;

        var iconSymbol = this.FindControl<SymbolIcon>("ModuleIcon");
        if (iconSymbol != null) iconSymbol.Symbol = icon;
    }

    public void SetContent(object content)
    {
        var contentControl = this.FindControl<ContentControl>("ModuleContent");
        if (contentControl != null) contentControl.Content = content;
    }

    protected override void OnPointerPressed(global::Avalonia.Input.PointerPressedEventArgs e)
    {
        base.OnPointerPressed(e);
        var point = e.GetCurrentPoint(this);
        if (point.Properties.IsLeftButtonPressed && point.Position.Y <= 50)
        {
            BeginMoveDrag(e);
        }
    }

    protected override void OnKeyDown(global::Avalonia.Input.KeyEventArgs e)
    {
        var activeVm = GetActiveViewModel();

        if (activeVm is ViewModels.FaturaDetayViewModel faturaVm)
        {
            if (e.Key == global::Avalonia.Input.Key.F2)
            {
                _ = faturaVm.OpenStokSecim();
                e.Handled = true;
                return;
            }
            if (e.Key == global::Avalonia.Input.Key.F3)
            {
                _ = faturaVm.OpenEditItemAsync();
                e.Handled = true;
                return;
            }
            if (e.Key == global::Avalonia.Input.Key.F7)
            {
                _ = faturaVm.OpenCariSecim();
                e.Handled = true;
                return;
            }
            if (e.Key == global::Avalonia.Input.Key.F4)
            {
                _ = faturaVm.SaveFaturaAsync();
                e.Handled = true;
                return;
            }
            if (e.Key == global::Avalonia.Input.Key.F10)
            {
                faturaVm.OpenQuantityEdit();
                e.Handled = true;
                return;
            }
        }
        else if (activeVm is ErmayMuhasebe.Shared.ViewModels.FaturaDetayViewModel sharedFaturaVm)
        {
            if (e.Key == global::Avalonia.Input.Key.F3)
            {
                _ = sharedFaturaVm.OpenEditItemAsync();
                e.Handled = true;
                return;
            }
            if (e.Key == global::Avalonia.Input.Key.F4)
            {
                _ = sharedFaturaVm.SaveFaturaAsync();
                e.Handled = true;
                return;
            }
            if (e.Key == global::Avalonia.Input.Key.F10)
            {
                sharedFaturaVm.OpenQuantityEdit();
                e.Handled = true;
                return;
            }
        }
        else if (activeVm is ErmayMuhasebe.Shared.ViewModels.SiparisDetayViewModel siparisVm)
        {
            if (e.Key == global::Avalonia.Input.Key.F4)
            {
                _ = siparisVm.SaveSiparisCommand.ExecuteAsync(null);
                e.Handled = true;
                return;
            }
        }
        else if (activeVm is ErmayMuhasebe.Shared.ViewModels.TeklifDetayViewModel teklifVm)
        {
            if (e.Key == global::Avalonia.Input.Key.F4)
            {
                _ = teklifVm.SaveTeklifCommand.ExecuteAsync(null);
                e.Handled = true;
                return;
            }
        }

        if (e.Key == global::Avalonia.Input.Key.Escape)
        {
            TryCloseWithUnsavedCheck();
            e.Handled = true;
            return;
        }
        base.OnKeyDown(e);
    }

    private void MinimizeButton_Click(object sender, global::Avalonia.Interactivity.RoutedEventArgs e)
    {
        WindowState = WindowState.Minimized;
    }

    private void MaximizeButton_Click(object sender, global::Avalonia.Interactivity.RoutedEventArgs e)
    {
        WindowState = WindowState == WindowState.Maximized ? WindowState.Normal : WindowState.Maximized;
    }

    private void CloseButton_Click(object sender, global::Avalonia.Interactivity.RoutedEventArgs e)
    {
        TryCloseWithUnsavedCheck();
    }
}
