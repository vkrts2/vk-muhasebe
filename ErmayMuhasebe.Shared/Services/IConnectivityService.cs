using System;
using System.Threading.Tasks;

namespace ErmayMuhasebe.Services
{
    public interface IConnectivityService
    {
        bool IsOnline { get; }
        event Action<bool>? ConnectivityChanged;
        Task<bool> CheckConnectivityAsync(bool force = false);
        void StartMonitoring();
        void StopMonitoring();
    }
}
