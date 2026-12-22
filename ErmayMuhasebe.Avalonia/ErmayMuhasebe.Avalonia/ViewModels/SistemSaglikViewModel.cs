using CommunityToolkit.Mvvm.ComponentModel;
using CommunityToolkit.Mvvm.Input;
using System;
using System.Diagnostics;
using System.Threading;
using System.Threading.Tasks;

namespace ErmayMuhasebe.Avalonia.ViewModels;

public partial class SistemSaglikViewModel : ViewModelBase, IDisposable
{
    [ObservableProperty] private double _cpuUsage;
    [ObservableProperty] private double _ramUsage;
    [ObservableProperty] private string _uptime = "00:00:00";
    [ObservableProperty] private int _activeUsers = 1;

    private readonly DateTime _startTime = DateTime.Now;
    private readonly CancellationTokenSource _cts = new();
    private bool _disposed;

    public SistemSaglikViewModel()
    {
        _ = UpdateStatsAsync(_cts.Token);
    }

    private async Task UpdateStatsAsync(CancellationToken token)
    {
        try
        {
            using var proc = Process.GetCurrentProcess();
            TimeSpan lastCpuTime = proc.TotalProcessorTime;
            DateTime lastSampleTime = DateTime.UtcNow;
            int coreCount = Math.Max(1, Environment.ProcessorCount);

            while (!token.IsCancellationRequested)
            {
                proc.Refresh();
                DateTime now = DateTime.UtcNow;
                TimeSpan currentCpuTime = proc.TotalProcessorTime;

                double elapsedMs = Math.Max(1.0, (now - lastSampleTime).TotalMilliseconds);
                double cpuMs = (currentCpuTime - lastCpuTime).TotalMilliseconds;
                double cpuPercent = Math.Clamp((cpuMs / (elapsedMs * coreCount)) * 100.0, 0.5, 100.0);

                lastCpuTime = currentCpuTime;
                lastSampleTime = now;

                CpuUsage = Math.Round(cpuPercent, 1);
                RamUsage = Math.Round(proc.WorkingSet64 / (1024.0 * 1024.0), 1);
                Uptime = (DateTime.Now - _startTime).ToString(@"hh\:mm\:ss");

                await Task.Delay(2500, token);
            }
        }
        catch (OperationCanceledException)
        {
        }
        catch (Exception ex)
        {
            Debug.WriteLine($"[SistemSaglikViewModel] Metric error: {ex.Message}");
        }
    }

    public void Dispose()
    {
        if (_disposed) return;
        _disposed = true;
        _cts.Cancel();
        _cts.Dispose();
    }
}
