using System.Threading.Tasks;

namespace ErmayMuhasebe.Services
{
    /// <summary>
    /// Stores device-local configuration, OS paths, and non-accounting UI preferences
    /// in %LocalAppData%\ErmayMuhasebe without SQLite.
    /// </summary>
    public interface ILocalSettingsService
    {
        string AppDataDirectory { get; }
        string CompanyLogoPath { get; }

        CloudConfig GetCloudConfig();
        void SaveCloudConfig(CloudConfig config);

        string GetTenantId();
        void SaveTenantId(string tenantId);

        int GetActiveFiscalYear();
        void SaveActiveFiscalYear(int year);

        string GetDeviceRole();
        void SaveDeviceRole(string role);

        string? GetSetting(string key);
        void SaveSetting(string key, string? value);

        Task SaveCompanyLogoAsync(byte[] bytes);
        Task<byte[]?> LoadCompanyLogoAsync();
    }
}
