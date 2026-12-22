using System;
using System.IO;
using System.Text.RegularExpressions;

namespace ErmayMuhasebe.Services
{
    /// <summary>
    /// Lightweight, thread-safe daily rolling file logger under %LocalAppData%\ErmayMuhasebe\logs\.
    /// Automatically masks JWTs, bearer tokens, passwords, and API keys before writing to disk.
    /// Keeps the last 14 daily log files.
    /// </summary>
    public static class AppLogger
    {
        private static readonly object _writeLock = new();
        private static readonly string _logDir = Path.Combine(
            Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData),
            "ErmayMuhasebe",
            "logs");
        private static DateTime _lastCleanupDate = DateTime.MinValue;

        private static readonly Regex SecretMaskRegex = new(
            @"(eyJ[A-Za-z0-9_\-]+\.[A-Za-z0-9_\-]+\.[A-Za-z0-9_\-]+|Bearer\s+[A-Za-z0-9_\-\.]+|apikey=[^&\s]+|password[""']?\s*[:=]\s*[""']?[^""',\s}]+)",
            RegexOptions.IgnoreCase | RegexOptions.Compiled);

        public static string LogDirectory => _logDir;

        public static void Info(string source, string message) => Write("INFO", source, message, null);
        public static void Warn(string source, string message, Exception? ex = null) => Write("WARN", source, message, ex);
        public static void Error(string source, string message, Exception? ex = null) => Write("ERROR", source, message, ex);

        private static void Write(string level, string source, string message, Exception? ex)
        {
            try
            {
                string safeMsg = MaskSecrets(message);
                string exPart = ex == null
                    ? string.Empty
                    : $" | {ex.GetType().Name}: {MaskSecrets(ex.Message)}";
                string line = $"[{DateTime.Now:yyyy-MM-dd HH:mm:ss.fff}] [{level}] [{source}] {safeMsg}{exPart}{Environment.NewLine}";

                System.Diagnostics.Debug.WriteLine(line.TrimEnd());

                lock (_writeLock)
                {
                    if (!Directory.Exists(_logDir))
                        Directory.CreateDirectory(_logDir);

                    string filePath = Path.Combine(_logDir, $"ermay_{DateTime.Now:yyyy-MM-dd}.log");
                    File.AppendAllText(filePath, line);

                    if (_lastCleanupDate.Date != DateTime.Today)
                    {
                        _lastCleanupDate = DateTime.Today;
                        CleanupOldLogs(14);
                    }
                }
            }
            catch
            {
                // Logger must never crash the application
            }
        }

        private static string MaskSecrets(string? input)
        {
            if (string.IsNullOrEmpty(input)) return string.Empty;
            return SecretMaskRegex.Replace(input, "[REDACTED]");
        }

        private static void CleanupOldLogs(int keepDays)
        {
            try
            {
                var cutoff = DateTime.Today.AddDays(-keepDays);
                foreach (var file in Directory.GetFiles(_logDir, "ermay_*.log"))
                {
                    try
                    {
                        if (File.GetLastWriteTime(file) < cutoff)
                            File.Delete(file);
                    }
                    catch { }
                }
            }
            catch { }
        }
    }
}
