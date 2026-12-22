using System;
using System.Threading.Tasks;

namespace ErmayMuhasebe.Services
{
    /// <summary>
    /// Bridges IConnectivityService directly to ISupabaseDataClient health and Realtime status.
    /// </summary>
    public sealed class SupabaseConnectivityServiceAdapter : IConnectivityService, IDisposable
    {
        private readonly ISupabaseDataClient _supabase;
        private bool _disposed;

        public SupabaseConnectivityServiceAdapter(ISupabaseDataClient supabase)
        {
            _supabase = supabase ?? throw new ArgumentNullException(nameof(supabase));
            _supabase.OnConnectivityChanged += HandleConnectivityChanged;
        }

        public bool IsOnline => _supabase.IsOnline;

        public event Action<bool>? ConnectivityChanged;

        public Task<bool> CheckConnectivityAsync(bool force = false)
        {
            return _supabase.PingAsync();
        }

        public void StartMonitoring()
        {
            _ = _supabase.StartRealtimeAsync();
        }

        public void StopMonitoring()
        {
            _ = _supabase.StopRealtimeAsync();
        }

        private void HandleConnectivityChanged(bool isOnline)
        {
            ConnectivityChanged?.Invoke(isOnline);
        }

        public void Dispose()
        {
            if (_disposed) return;
            _disposed = true;
            _supabase.OnConnectivityChanged -= HandleConnectivityChanged;
        }
    }
}
