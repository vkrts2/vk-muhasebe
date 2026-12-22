using System;
using System.Reflection;

namespace ErmayMuhasebe.Shared.Helpers
{
    public static class AppVersionHelper
    {
        public const string DefaultFallbackVersion = "2.0.0";

        public static string GetCurrentVersion()
        {
            var entryAsm = Assembly.GetEntryAssembly();
            var sharedAsm = typeof(AppVersionHelper).Assembly;

            string? candidate = ExtractVersionFromAssembly(entryAsm);
            if (!IsUsableAppVersion(candidate))
            {
                candidate = ExtractVersionFromAssembly(sharedAsm);
            }

            return NormalizeVersionString(candidate) ?? DefaultFallbackVersion;
        }

        private static bool IsUsableAppVersion(string? version)
        {
            if (string.IsNullOrWhiteSpace(version)) return false;
            var normalized = NormalizeVersionString(version);
            if (string.IsNullOrWhiteSpace(normalized)) return false;
            // Test host assemblies (e.g. testhost.dll) often report 15.x or 17.x or 1.0.0; prefer shared assembly if entry is not VK/Ermay
            var entryName = Assembly.GetEntryAssembly()?.GetName().Name ?? string.Empty;
            if (!string.IsNullOrEmpty(entryName) &&
                !entryName.StartsWith("VK", StringComparison.OrdinalIgnoreCase) &&
                !entryName.StartsWith("ErmayMuhasebe", StringComparison.OrdinalIgnoreCase))
            {
                return false;
            }
            return true;
        }

        private static string? ExtractVersionFromAssembly(Assembly? assembly)
        {
            if (assembly == null) return null;

            var infoAttr = assembly.GetCustomAttribute<AssemblyInformationalVersionAttribute>();
            if (!string.IsNullOrWhiteSpace(infoAttr?.InformationalVersion))
            {
                return infoAttr.InformationalVersion;
            }

            var ver = assembly.GetName().Version;
            if (ver != null)
            {
                return $"{ver.Major}.{Math.Max(0, ver.Minor)}.{Math.Max(0, ver.Build)}";
            }

            return null;
        }

        public static string? NormalizeVersionString(string? raw)
        {
            if (string.IsNullOrWhiteSpace(raw)) return null;

            string s = raw.Trim();
            if (s.StartsWith("v", StringComparison.OrdinalIgnoreCase))
            {
                s = s[1..].Trim();
            }

            // Strip build metadata (+sha...)
            int plusIdx = s.IndexOf('+');
            if (plusIdx >= 0)
            {
                s = s[..plusIdx].Trim();
            }

            return string.IsNullOrWhiteSpace(s) ? null : s;
        }

        public static int CompareVersions(string? left, string? right)
        {
            var l = ParseSemVer(left);
            var r = ParseSemVer(right);

            int cmp = l.Major.CompareTo(r.Major);
            if (cmp != 0) return cmp;

            cmp = l.Minor.CompareTo(r.Minor);
            if (cmp != 0) return cmp;

            cmp = l.Patch.CompareTo(r.Patch);
            if (cmp != 0) return cmp;

            cmp = l.Revision.CompareTo(r.Revision);
            if (cmp != 0) return cmp;

            // Release > Prerelease (e.g., 2.0.1 > 2.0.1-beta)
            bool lHasPre = !string.IsNullOrEmpty(l.Prerelease);
            bool rHasPre = !string.IsNullOrEmpty(r.Prerelease);

            if (!lHasPre && !rHasPre) return 0;
            if (!lHasPre && rHasPre) return 1;
            if (lHasPre && !rHasPre) return -1;

            return string.Compare(l.Prerelease, r.Prerelease, StringComparison.OrdinalIgnoreCase);
        }

        public static bool IsNewerVersion(string? currentVersion, string? candidateVersion)
        {
            if (string.IsNullOrWhiteSpace(candidateVersion)) return false;
            return CompareVersions(candidateVersion, currentVersion) > 0;
        }

        private readonly record struct ParsedSemVer(int Major, int Minor, int Patch, int Revision, string Prerelease);

        private static ParsedSemVer ParseSemVer(string? raw)
        {
            var normalized = NormalizeVersionString(raw);
            if (string.IsNullOrWhiteSpace(normalized))
                return new ParsedSemVer(0, 0, 0, 0, string.Empty);

            string core = normalized;
            string pre = string.Empty;

            int dashIdx = normalized.IndexOf('-');
            if (dashIdx >= 0)
            {
                core = normalized[..dashIdx];
                pre = normalized[(dashIdx + 1)..].Trim();
            }

            // Strip trailing non-numeric space-separated labels like "1.2.5 LTS"
            int spaceIdx = core.IndexOf(' ');
            if (spaceIdx >= 0)
            {
                core = core[..spaceIdx];
            }

            var parts = core.Split('.', StringSplitOptions.RemoveEmptyEntries);
            int major = parts.Length > 0 && int.TryParse(parts[0], out var m) ? m : 0;
            int minor = parts.Length > 1 && int.TryParse(parts[1], out var n) ? n : 0;
            int patch = parts.Length > 2 && int.TryParse(parts[2], out var p) ? p : 0;
            int rev = parts.Length > 3 && int.TryParse(parts[3], out var rv) ? rv : 0;

            return new ParsedSemVer(major, minor, patch, rev, pre);
        }
    }
}
