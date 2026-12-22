using Avalonia;
using Avalonia.Controls;
using Avalonia.Input;
using Avalonia.Interactivity;
using Avalonia.Media;
using Avalonia.VisualTree;
using ErmayMuhasebe.Avalonia.ViewModels;
using ErmayMuhasebe.Services;
using Microsoft.Extensions.DependencyInjection;
using System.Linq;

namespace ErmayMuhasebe.Avalonia.Views;

public partial class MainView : UserControl
{
    public MainView()
    {
        InitializeComponent();
        // Ctrl+MouseWheel zoom support
        PointerWheelChanged += OnPointerWheelChanged;
        
        // Elastic UI: Listen for window resize to adjust scaling automatically
        this.SizeChanged += (s, e) => 
        {
            if (Application.Current is App app && app.Services != null)
            {
                var displayService = app.Services.GetService<DisplayService>();
                if (displayService != null && displayService.IsAutoScalingEnabled)
                {
                    displayService.AutoDetectScaling(true);
                }
            }
        };

        InitializeSidebarClickSupport();
        InitializeMobileSwipeBackSupport();
    }

    private Point _swipeStartPoint;
    private bool _isSwiping;

    private void InitializeMobileSwipeBackSupport()
    {
        // Mobile/Tablet için Swipe to Back Desteği
        if (global::Avalonia.Application.Current?.ApplicationLifetime is global::Avalonia.Controls.ApplicationLifetimes.ISingleViewApplicationLifetime)
        {
            this.AddHandler(PointerPressedEvent, (s, e) =>
            {
                _swipeStartPoint = e.GetPosition(this);
                _isSwiping = true;
            }, RoutingStrategies.Tunnel);

            this.AddHandler(PointerMovedEvent, (s, e) =>
            {
                if (_isSwiping)
                {
                    var currentPoint = e.GetPosition(this);
                    var deltaX = currentPoint.X - _swipeStartPoint.X;
                    var deltaY = System.Math.Abs(currentPoint.Y - _swipeStartPoint.Y);

                    // Sağa doğru en az 80 piksel kaydırılmışsa ve dikeyde fazla sapmamışsa geri dön
                    if (deltaX > 80 && deltaY < 60)
                    {
                        _isSwiping = false; // Tetiklenmeyi durdur
                        if (DataContext is MainViewModel vm && vm.GoBackCommand.CanExecute(null))
                        {
                            vm.GoBackCommand.Execute(null);
                            e.Handled = true;
                        }
                    }
                }
            }, RoutingStrategies.Tunnel);
            
            this.AddHandler(PointerReleasedEvent, (s, e) =>
            {
                _isSwiping = false;
            }, RoutingStrategies.Tunnel);
        }
    }

    private void InitializeSidebarClickSupport()
    {
        // Sol menüdeki tıklamaları (özellikle ikonlara tıklamayı) garantilemek için Tunneling kullanıyoruz.
        // Bu sayede ListBoxItem olayı yutsa veya zaten seçili olan "Ana Menü" öğesine tekrar tıklansa bile anında ilgili sayfayı açabiliyoruz.
        this.AddHandler(PointerPressedEvent, (s, e) => {
            if (DataContext is MainViewModel vm)
            {
                var visual = e.Source as Visual;
                bool isSidebarClick = false;
                MenuItemViewModel? clickedMenuItem = null;

                while (visual != null)
                {
                    if (clickedMenuItem == null && visual.DataContext is MenuItemViewModel mItem)
                    {
                        clickedMenuItem = mItem;
                    }
                    if (visual is ListBox lb &&
                        (lb.Name == "SidebarListBox" ||
                         lb.Name == "IDESidebarListBox" ||
                         lb.Name == "PaneSidebarListBox" ||
                         lb.Name == "RivetSidebarListBox" ||
                         lb.Classes.Contains("NavSidebarList") ||
                         lb.Classes.Contains("NavDockList") ||
                         lb.Classes.Contains("NavBottomDock") ||
                         lb.Classes.Contains("NavTopTabs")))
                    {
                        bool isHorizontalBar = lb.Classes.Contains("NavBottomDock") || lb.Classes.Contains("NavTopTabs");
                        isSidebarClick = true;
                        if (!isHorizontalBar)
                        {
                            vm.IsPaneOpen = true;
                        }
                        break;
                    }
                    visual = visual.GetVisualParent() as Visual;
                }

                if (isSidebarClick && clickedMenuItem != null)
                {
                    vm.HandleMenuItemClicked(clickedMenuItem);
                }
            }
        }, RoutingStrategies.Tunnel);
    }



    private void OnPointerWheelChanged(object? sender, PointerWheelEventArgs e)
    {
        // Only zoom when Ctrl is held
        if (e.KeyModifiers.HasFlag(KeyModifiers.Control))
        {
            if (Application.Current is App app && app.Services != null)
            {
                var displayService = app.Services.GetService<DisplayService>();
                if (displayService != null)
                {
                    double delta = e.Delta.Y > 0 ? 0.05 : -0.05;
                    double newScale = displayService.Scaling + delta;
                    displayService.SetScaling(newScale);
                    e.Handled = true;
                }
            }
        }
    }

    private void TogglePaneButton_Click(object? sender, RoutedEventArgs e)
    {
        _openPaneCts?.Cancel();
        _closePaneCts?.Cancel();
        if (DataContext is MainViewModel vm)
        {
            vm.IsPaneOpen = !vm.IsPaneOpen;
        }
    }

    private void MinimizeButton_Click(object? sender, RoutedEventArgs e)
    {
        var window = (Window)VisualRoot!;
        window.WindowState = WindowState.Minimized;
    }

    private void MaximizeButton_Click(object? sender, RoutedEventArgs e)
    {
        var window = (Window)VisualRoot!;
        window.WindowState = window.WindowState == WindowState.Maximized ? WindowState.Normal : WindowState.Maximized;
    }

    private void CloseButton_Click(object? sender, RoutedEventArgs e)
    {
        var window = (Window)VisualRoot!;
        window.Close();
    }

    private System.Threading.CancellationTokenSource? _openPaneCts;
    private System.Threading.CancellationTokenSource? _closePaneCts;

    private async void SidebarPane_PointerEntered(object? sender, PointerEventArgs e)
    {
        _closePaneCts?.Cancel();
        if (DataContext is MainViewModel vm && !vm.IsPaneOpen)
        {
            _openPaneCts?.Cancel();
            _openPaneCts = new System.Threading.CancellationTokenSource();
            var token = _openPaneCts.Token;

            try
            {
                await System.Threading.Tasks.Task.Delay(80, token);
                if (!token.IsCancellationRequested)
                {
                    vm.IsPaneOpen = true;
                }
            }
            catch (System.Exception)
            {
                // Ignored
            }
        }
    }

    private async void SidebarPane_PointerExited(object? sender, PointerEventArgs e)
    {
        _openPaneCts?.Cancel();
        if (DataContext is MainViewModel vm && vm.IsPaneOpen)
        {
            _closePaneCts?.Cancel();
            _closePaneCts = new System.Threading.CancellationTokenSource();
            var token = _closePaneCts.Token;

            try
            {
                await System.Threading.Tasks.Task.Delay(280, token);
                if (!token.IsCancellationRequested)
                {
                    vm.IsPaneOpen = false;
                }
            }
            catch (System.Exception)
            {
                // Ignored
            }
        }
    }

    private void IDESideBar_PointerEntered(object? sender, PointerEventArgs e) =>
        SidebarPane_PointerEntered(sender, e);

    private void IDESideBar_PointerPressed(object? sender, PointerPressedEventArgs e)
    {
        _openPaneCts?.Cancel();
        _closePaneCts?.Cancel();
        if (DataContext is MainViewModel vm)
        {
            vm.IsPaneOpen = true;
        }
    }

    private void IDESideBar_PointerExited(object? sender, PointerEventArgs e) =>
        SidebarPane_PointerExited(sender, e);

    private void QuickSearchBackdrop_PointerPressed(object? sender, PointerPressedEventArgs e)
    {
        if (DataContext is MainViewModel vm && vm.IsQuickSearchOpen)
        {
            vm.CloseQuickSearchCommand.Execute(null);
            e.Handled = true;
        }
    }

    private void QuickSearchTextBox_KeyDown(object? sender, KeyEventArgs e)
    {
        if (e.Key == Key.Escape && DataContext is MainViewModel vm && vm.IsQuickSearchOpen)
        {
            vm.CloseQuickSearchCommand.Execute(null);
            e.Handled = true;
        }
    }

    private void UpdateDialogBackdrop_PointerPressed(object? sender, PointerPressedEventArgs e)
    {
        if (DataContext is MainViewModel vm && vm.IsUpdateDialogOpen && vm.CanDismissUpdateDialog)
        {
            vm.CloseUpdateDialogCommand.Execute(null);
            e.Handled = true;
        }
    }
}
