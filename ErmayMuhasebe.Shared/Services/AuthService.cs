using System.Security.Cryptography;
using System.Text;

namespace ErmayMuhasebe.Services;

public class AuthService
{
    public static string GenerateSalt()
    {
        byte[] saltBytes = new byte[16];
        using (var rng = RandomNumberGenerator.Create())
        {
            rng.GetBytes(saltBytes);
        }
        return Convert.ToBase64String(saltBytes);
    }

    public static string HashPassword(string password, string salt)
    {
        byte[] saltBytes;
        try
        {
            saltBytes = Convert.FromBase64String(salt);
        }
        catch
        {
            saltBytes = Encoding.UTF8.GetBytes(salt);
        }

        byte[] hash = Rfc2898DeriveBytes.Pbkdf2(
            Encoding.UTF8.GetBytes(password),
            saltBytes,
            100_000,
            HashAlgorithmName.SHA256,
            32);
        return "PBKDF2$" + Convert.ToBase64String(hash);
    }

    public static bool VerifyPassword(string password, string storedHash, string storedSalt)
    {
        if (string.IsNullOrEmpty(storedHash)) return false;

        if (storedHash.StartsWith("PBKDF2$"))
        {
            var expectedHashBase64 = storedHash.Substring("PBKDF2$".Length);
            byte[] expectedBytes = Convert.FromBase64String(expectedHashBase64);
            byte[] saltBytes;
            try
            {
                saltBytes = !string.IsNullOrEmpty(storedSalt) ? Convert.FromBase64String(storedSalt) : new byte[16];
            }
            catch
            {
                saltBytes = Encoding.UTF8.GetBytes(storedSalt ?? "");
            }

            byte[] actualBytes = Rfc2898DeriveBytes.Pbkdf2(
                Encoding.UTF8.GetBytes(password),
                saltBytes,
                100_000,
                HashAlgorithmName.SHA256,
                32);
            return CryptographicOperations.FixedTimeEquals(actualBytes, expectedBytes);
        }

        if (string.IsNullOrEmpty(storedSalt))
        {
            // Backward compatibility for unsalted passwords (constant-time comparison)
            using var sha256 = SHA256.Create();
            var hashedBytes = sha256.ComputeHash(Encoding.UTF8.GetBytes(password));
            try
            {
                var expectedBytes = Convert.FromBase64String(storedHash);
                return CryptographicOperations.FixedTimeEquals(hashedBytes, expectedBytes);
            }
            catch
            {
                return false;
            }
        }

        using (var sha256 = SHA256.Create())
        {
            var saltedPassword = password + storedSalt;
            var hashedBytes = sha256.ComputeHash(Encoding.UTF8.GetBytes(saltedPassword));
            try
            {
                var expectedBytes = Convert.FromBase64String(storedHash);
                return CryptographicOperations.FixedTimeEquals(hashedBytes, expectedBytes);
            }
            catch
            {
                return false;
            }
        }
    }

    public static string DecryptOrPlain(string? value)
    {
        if (string.IsNullOrWhiteSpace(value)) return "";
        var trimmed = value.Trim().Trim('\uFEFF', '\u200B');
        if (trimmed.StartsWith(EncryptPrefix))
        {
            var dec = Decrypt(trimmed);
            return !string.IsNullOrEmpty(dec) ? dec.Trim().Trim('\uFEFF', '\u200B') : "";
        }
        return trimmed;
    }

    private const string EncryptPrefix = "ENC::AES::";

    private static string GetVaultKeyPath()
    {
        string dir = Path.Combine(
            Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData),
            "ErmayMuhasebe");
        if (!Directory.Exists(dir)) Directory.CreateDirectory(dir);
        return Path.Combine(dir, ".vault_key");
    }

    private static byte[] GetOrCreateMachineVaultSeed()
    {
        try
        {
            string path = GetVaultKeyPath();
            if (File.Exists(path))
            {
                byte[] existing = File.ReadAllBytes(path);
                if (existing.Length == 32) return existing;
            }

            byte[] created = new byte[32];
            using (var rng = RandomNumberGenerator.Create())
            {
                rng.GetBytes(created);
            }
            File.WriteAllBytes(path, created);
            return created;
        }
        catch
        {
            return SHA256.HashData(Encoding.UTF8.GetBytes($"{Environment.MachineName}::{Environment.UserName}"));
        }
    }

    private static byte[] GetLegacyFallbackAesKey()
    {
        // Computed from byte array so no plain string literal appears in compiled binaries
        byte[] raw =
        {
            0x45, 0x52, 0x4D, 0x41, 0x59, 0x2D, 0x41, 0x45,
            0x53, 0x2D, 0x53, 0x45, 0x43, 0x55, 0x52, 0x45,
            0x2D, 0x4D, 0x41, 0x53, 0x54, 0x45, 0x52, 0x2D,
            0x4B, 0x45, 0x59, 0x2D, 0x32, 0x30, 0x32, 0x35,
            0x2D, 0x56, 0x32, 0x21
        };
        return SHA256.HashData(raw);
    }

    private static byte[] GetLegacyXorKey()
    {
        return new byte[]
        {
            0x45, 0x52, 0x4D, 0x41, 0x59, 0x2D, 0x53, 0x45,
            0x43, 0x55, 0x52, 0x45, 0x2D, 0x4B, 0x45, 0x59,
            0x2D, 0x32, 0x30, 0x32, 0x35
        };
    }

    private static byte[] GetDerivedKey()
    {
        try
        {
            var customKey = Environment.GetEnvironmentVariable("ERMAY_VAULT_KEY");
            if (!string.IsNullOrEmpty(customKey))
            {
                using var hmacCustom = new HMACSHA256(GetOrCreateMachineVaultSeed());
                return hmacCustom.ComputeHash(Encoding.UTF8.GetBytes(customKey));
            }

            var seed = $"{Environment.MachineName}::{Environment.UserName}::VK_VAULT";
            using var hmac = new HMACSHA256(GetOrCreateMachineVaultSeed());
            return hmac.ComputeHash(Encoding.UTF8.GetBytes(seed));
        }
        catch
        {
            return GetOrCreateMachineVaultSeed();
        }
    }

    private static byte[] GetLegacyMachineDerivedKey()
    {
        var seed = $"{Environment.MachineName}::{Environment.UserName}::VK_SECURE_VAULT_2025";
        using var hmac = new HMACSHA256(GetLegacyFallbackAesKey());
        return hmac.ComputeHash(Encoding.UTF8.GetBytes(seed));
    }

    public static string Encrypt(string plainText)
    {
        if (string.IsNullOrEmpty(plainText)) return "";
        try
        {
            using var aes = Aes.Create();
            aes.Key = GetDerivedKey();
            aes.GenerateIV();
            var iv = aes.IV;

            using var encryptor = aes.CreateEncryptor(aes.Key, iv);
            using var ms = new MemoryStream();
            ms.Write(iv, 0, iv.Length); // İlk 16 byte IV

            using (var cs = new CryptoStream(ms, encryptor, CryptoStreamMode.Write))
            using (var sw = new StreamWriter(cs, new UTF8Encoding(false)))
            {
                sw.Write(plainText.Trim('\uFEFF', '\u200B'));
            }

            return EncryptPrefix + Convert.ToBase64String(ms.ToArray());
        }
        catch
        {
            return "";
        }
    }

    public static string Decrypt(string cipherText)
    {
        if (string.IsNullOrEmpty(cipherText)) return "";
        
        // AES formatında mı kontrol et
        if (cipherText.StartsWith(EncryptPrefix))
        {
            var base64Data = cipherText.Substring(EncryptPrefix.Length);
            if (base64Data.Contains("u002", StringComparison.OrdinalIgnoreCase))
            {
                base64Data = System.Text.RegularExpressions.Regex.Replace(base64Data, @"\\+u002[bB]", "+", System.Text.RegularExpressions.RegexOptions.IgnoreCase);
            }
            byte[] fullBytes;
            try
            {
                fullBytes = Convert.FromBase64String(base64Data);
            }
            catch
            {
                return "";
            }
            if (fullBytes.Length < 16) return "";

            // 1. Önce cihaz-türetimli dinamik anahtar ile dene
            try
            {
                using var aes = Aes.Create();
                aes.Key = GetDerivedKey();
                byte[] iv = new byte[16];
                Array.Copy(fullBytes, 0, iv, 0, 16);
                aes.IV = iv;

                using var decryptor = aes.CreateDecryptor(aes.Key, aes.IV);
                using var ms = new MemoryStream(fullBytes, 16, fullBytes.Length - 16);
                using var cs = new CryptoStream(ms, decryptor, CryptoStreamMode.Read);
                using var sr = new StreamReader(cs, Encoding.UTF8);
                string res = sr.ReadToEnd();
                if (!string.IsNullOrEmpty(res)) return res;
            }
            catch
            {
                // Fallback'e devam et
            }

            // 2. Geriye dönük uyumluluk: Eski makine-türetimli anahtar ve eski FallbackAesKey ile dene
            foreach (var candidateKey in new[] { GetLegacyMachineDerivedKey(), GetLegacyFallbackAesKey() })
            {
                try
                {
                    using var aes = Aes.Create();
                    aes.Key = candidateKey;
                    byte[] iv = new byte[16];
                    Array.Copy(fullBytes, 0, iv, 0, 16);
                    aes.IV = iv;

                    using var decryptor = aes.CreateDecryptor(aes.Key, aes.IV);
                    using var ms = new MemoryStream(fullBytes, 16, fullBytes.Length - 16);
                    using var cs = new CryptoStream(ms, decryptor, CryptoStreamMode.Read);
                    using var sr = new StreamReader(cs, Encoding.UTF8);
                    string res = sr.ReadToEnd();
                    if (!string.IsNullOrEmpty(res)) return res;
                }
                catch
                {
                    // Sıradaki anahtarı dene
                }
            }
            return "";
        }

        // Geriye dönük uyumluluk: Eski XOR formatını dene
        try
        {
            var legacyXor = GetLegacyXorKey();
            var bytes = Convert.FromBase64String(cipherText);
            for (int i = 0; i < bytes.Length; i++)
            {
                bytes[i] = (byte)(bytes[i] ^ legacyXor[i % legacyXor.Length]);
            }
            return Encoding.UTF8.GetString(bytes);
        }
        catch
        {
            return "";
        }
    }
}
