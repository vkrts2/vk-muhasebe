namespace ErmayMuhasebe.Services
{
    public class CloudConfig
    {
        public const string DefaultSupabaseUrl = "";
        public const string DefaultSupabaseKey = "";

        public string BaseUrl { get; set; } = DefaultSupabaseUrl;
        public string AuthSecret { get; set; } = DefaultSupabaseKey;
        public bool IsActive { get; set; } = false;
        public bool IsAutoSyncEnabled { get; set; } = true;
    }
}
