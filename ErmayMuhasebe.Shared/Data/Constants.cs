namespace ErmayMuhasebe.Data;

public static class Constants
{
    public const string DefaultEnterpriseTenant = "tenant_ermay_master";
    public const string DatabaseFilename = "ErmayV4_Stable.db3";
    public static string DatabasePassword
    {
        get
        {
            var envKey = Environment.GetEnvironmentVariable("ERMAY_DB_KEY");
            return !string.IsNullOrWhiteSpace(envKey) ? envKey : string.Empty;
        }
    }


    private static string? _databasePath;
    public static string DatabasePath
    {
        get
        {
            if (_databasePath != null) return _databasePath;
            
            string appData = Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData), "ErmayMuhasebe");
            if (!Directory.Exists(appData)) Directory.CreateDirectory(appData);
            
            return Path.Combine(appData, DatabaseFilename);
        }
        set => _databasePath = value;
    }
}
