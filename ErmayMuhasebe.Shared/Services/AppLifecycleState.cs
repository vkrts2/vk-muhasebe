namespace ErmayMuhasebe.Services
{
    /// <summary>
    /// Process-wide lifecycle flags shared across ViewModels and Views without SQLite dependencies.
    /// </summary>
    public static class AppLifecycleState
    {
        public static volatile bool IsResetting;
    }
}
