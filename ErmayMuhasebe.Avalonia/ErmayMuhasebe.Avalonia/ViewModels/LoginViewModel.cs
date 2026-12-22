using CommunityToolkit.Mvvm.ComponentModel;
using CommunityToolkit.Mvvm.Input;
using ErmayMuhasebe.Data;
using ErmayMuhasebe.Repositories;
using ErmayMuhasebe.Services;
using System;
using System.Collections.Generic;
using System.Linq;
using System.Net.Http;
using System.Security.Cryptography;
using System.Text;
using System.Text.Json;
using System.Threading.Tasks;

namespace ErmayMuhasebe.Avalonia.ViewModels;

public partial class LoginViewModel : ViewModelBase
{
    private readonly ISupabaseDataClient _supabaseClient;
    private readonly ILocalSettingsService _settings;
    private readonly IUnitOfWork? _uow;
    private readonly Action<string?> _onLoginSuccess;

    [ObservableProperty]
    private string _username = "";

    [ObservableProperty]
    private string _password = "";

    [ObservableProperty]
    private bool _rememberMe;

    [ObservableProperty]
    private string _errorMessage = "";

    [ObservableProperty]
    private bool _isBusy;

    [ObservableProperty] private bool _showResetPasswordPanel;
    [ObservableProperty] private string _resetUsername = "";
    [ObservableProperty] private bool _isResetCodeSent;
    [ObservableProperty] private string _resetVerificationCode = "";
    [ObservableProperty] private bool _isResetCodeVerified;
    [ObservableProperty] private string _resetOneTimePassword = "";
    [ObservableProperty] private string _resetNewPassword = "";
    [ObservableProperty] private string _successMessage = "";

    // İlk Kurulum & Hızlı Bulut Yapılandırması
    [ObservableProperty] private bool _showCloudConfigPanel;
    [ObservableProperty] private string _cloudUrl = "";
    [ObservableProperty] private string _cloudSecret = "";

    private bool _isInitialStartup = true;
    private Task? _installerRegistrationTask;
    private bool _pendingProfileConfig;
    private string _pendingSmtpUser = "";
    private string _pendingSmtpHost = "smtp.gmail.com";
    private int _pendingSmtpPort = 587;
    private bool _pendingSmtpSsl = true;
    private string _pendingSmtpPass = "";
    private string _pendingFactoryResetPass = "";
    private bool _hasPendingSmtpEmail;
    private bool _hasPendingSmtpPass;
    private bool _hasPendingFactoryPass;

    public LoginViewModel(
        ISupabaseDataClient supabaseClient,
        ILocalSettingsService settings,
        IUnitOfWork uow,
        Action<string?> onLoginSuccess)
    {
        _supabaseClient = supabaseClient ?? throw new ArgumentNullException(nameof(supabaseClient));
        _settings = settings ?? throw new ArgumentNullException(nameof(settings));
        _uow = uow ?? throw new ArgumentNullException(nameof(uow));
        _onLoginSuccess = onLoginSuccess;
        LoadSavedCredentials();
    }

    [RelayCommand]
    private void ToggleCloudConfig()
    {
        ShowCloudConfigPanel = !ShowCloudConfigPanel;
        ShowResetPasswordPanel = false;
        ErrorMessage = "";
        SuccessMessage = "";
        if (ShowCloudConfigPanel)
        {
            var config = _settings.GetCloudConfig();
            CloudUrl = config.BaseUrl;
            CloudSecret = config.AuthSecret;
        }
    }

    [RelayCommand]
    private void SaveCloudConfig()
    {
        try
        {
            var cfg = _settings.GetCloudConfig();
            cfg.BaseUrl = CloudUrl?.Trim() ?? "";
            cfg.AuthSecret = CloudSecret?.Trim() ?? "";
            cfg.IsActive = !string.IsNullOrWhiteSpace(cfg.BaseUrl) && !string.IsNullOrWhiteSpace(cfg.AuthSecret);
            cfg.IsAutoSyncEnabled = cfg.IsActive;
            _settings.SaveCloudConfig(cfg);
            _supabaseClient.Configure(cfg.BaseUrl, cfg.AuthSecret, _supabaseClient.CurrentTenantId);

            SuccessMessage = "Bulut (Supabase) yapılandırması başarıyla kaydedildi.";
            ShowCloudConfigPanel = false;
        }
        catch (Exception ex)
        {
            ErrorMessage = $"Yapılandırma kaydedilemedi: {ex.Message}";
        }
    }

    public void LoadSavedCredentials()
    {
        try
        {
            var configDir = _settings.AppDataDirectory;
            if (!System.IO.Directory.Exists(configDir)) System.IO.Directory.CreateDirectory(configDir);

            var setupUserPath = System.IO.Path.Combine(configDir, "setup_initial_user.json");
            var permanentConfigPath = System.IO.Path.Combine(configDir, "setup_config.json");

            string? jsonToProcess = null;
            bool isNewSetup = false;

            if (System.IO.File.Exists(setupUserPath))
            {
                try
                {
                    jsonToProcess = System.IO.File.ReadAllText(setupUserPath);
                    isNewSetup = true;
                    try { System.IO.File.Copy(setupUserPath, permanentConfigPath, true); } catch { }
                    try { System.IO.File.Delete(setupUserPath); } catch { }
                }
                catch { }
            }
            else if (System.IO.File.Exists(permanentConfigPath) && !System.IO.File.Exists(GetCredentialsPath()))
            {
                try
                {
                    jsonToProcess = System.IO.File.ReadAllText(permanentConfigPath);
                }
                catch { }
            }

            if (!string.IsNullOrEmpty(jsonToProcess))
            {
                ProcessInstallerConfig(jsonToProcess, isNewSetup);
            }

            var path = GetCredentialsPath();
            if (System.IO.File.Exists(path))
            {
                var lines = System.IO.File.ReadAllLines(path);
                if (lines.Length >= 1)
                {
                    var savedUser = AuthService.Decrypt(lines[0]);
                    if (!string.IsNullOrEmpty(savedUser))
                    {
                        Username = savedUser;
                        RememberMe = true;
                    }
                }
                if (lines.Length >= 2)
                {
                    var savedPass = AuthService.Decrypt(lines[1]);
                    if (!string.IsNullOrEmpty(savedPass))
                    {
                        Password = savedPass;
                    }
                }
            }
        }
        catch { }
    }

    private void ProcessInstallerConfig(string jsonToProcess, bool isNewSetup)
    {
        try
        {
            using var doc = JsonDocument.Parse(jsonToProcess);
            var root = doc.RootElement;

            // Apply Supabase config if provided and valid
            if (root.TryGetProperty("SupabaseUrl", out var suElem) && suElem.ValueKind == JsonValueKind.String)
            {
                var sUrl = suElem.GetString()?.Trim() ?? "";
                var sKey = root.TryGetProperty("SupabaseKey", out var skElem) && skElem.ValueKind == JsonValueKind.String
                    ? skElem.GetString()?.Trim() ?? ""
                    : "";

                if (!string.IsNullOrEmpty(sUrl) && !string.IsNullOrEmpty(sKey) &&
                    !sUrl.Contains("firebaseio.com", StringComparison.OrdinalIgnoreCase))
                {
                    var curr = _settings.GetCloudConfig();
                    if (isNewSetup || string.IsNullOrWhiteSpace(curr.BaseUrl) || !curr.BaseUrl.Contains("supabase.co", StringComparison.OrdinalIgnoreCase))
                    {
                        curr.BaseUrl = sUrl;
                        curr.AuthSecret = sKey;
                        curr.IsActive = true;
                        curr.IsAutoSyncEnabled = true;
                        _settings.SaveCloudConfig(curr);
                        _supabaseClient.Configure(sUrl, sKey, _supabaseClient.CurrentTenantId);
                    }
                }
            }

            if (!isNewSetup) return;

            // Capture SMTP & Factory Reset settings to push after authenticated login
            if (root.TryGetProperty("SmtpEmail", out var seElem) && seElem.ValueKind == JsonValueKind.String)
            {
                var v = seElem.GetString()?.Trim() ?? "";
                if (!string.IsNullOrWhiteSpace(v))
                {
                    _pendingSmtpUser = v;
                    _hasPendingSmtpEmail = true;
                    _pendingProfileConfig = true;
                }
            }
            if (root.TryGetProperty("SmtpHost", out var shElem) && shElem.ValueKind == JsonValueKind.String)
            {
                var v = shElem.GetString()?.Trim();
                if (!string.IsNullOrWhiteSpace(v)) _pendingSmtpHost = v;
            }
            if (root.TryGetProperty("SmtpPort", out var spElem) && spElem.ValueKind == JsonValueKind.Number && spElem.TryGetInt32(out int portVal) && portVal > 0)
            {
                _pendingSmtpPort = portVal;
            }
            if (root.TryGetProperty("SmtpSsl", out var ssElem) && (ssElem.ValueKind == JsonValueKind.True || ssElem.ValueKind == JsonValueKind.False))
            {
                _pendingSmtpSsl = ssElem.GetBoolean();
            }
            if (root.TryGetProperty("SmtpPass", out var spwElem) && spwElem.ValueKind == JsonValueKind.String)
            {
                var v = spwElem.GetString()?.Trim() ?? "";
                if (!string.IsNullOrWhiteSpace(v))
                {
                    _pendingSmtpPass = v;
                    _hasPendingSmtpPass = true;
                    _pendingProfileConfig = true;
                }
            }
            if (root.TryGetProperty("FactoryResetPassword", out var frpElem) && frpElem.ValueKind == JsonValueKind.String)
            {
                var v = AuthService.DecryptOrPlain(frpElem.GetString()?.Trim());
                if (!string.IsNullOrWhiteSpace(v))
                {
                    _pendingFactoryResetPass = v;
                    _hasPendingFactoryPass = true;
                    _pendingProfileConfig = true;
                }
            }

            // Register installer users directly on Supabase via register_or_setup_user RPC
            var usersToRegister = new List<(string Username, string Password, string Email, string Role, string TenantId)>();
            if (root.TryGetProperty("Users", out var uArr) && uArr.ValueKind == JsonValueKind.Array && uArr.GetArrayLength() > 0)
            {
                foreach (var uEl in uArr.EnumerateArray())
                {
                    var uName = uEl.TryGetProperty("Username", out var unProp) ? unProp.GetString()?.Trim().ToLowerInvariant() ?? "" : "";
                    var uPass = uEl.TryGetProperty("Password", out var pwProp) ? AuthService.DecryptOrPlain(pwProp.GetString()?.Trim()) : "";
                    var uEmail = uEl.TryGetProperty("Email", out var emProp) ? emProp.GetString()?.Trim() ?? "" : "";
                    var uRole = uEl.TryGetProperty("Role", out var rlProp) ? rlProp.GetString()?.Trim() ?? "Admin" : "Admin";
                    var uTenant = uEl.TryGetProperty("TenantId", out var tnProp) ? tnProp.GetString()?.Trim() ?? Constants.DefaultEnterpriseTenant : Constants.DefaultEnterpriseTenant;
                    if (!string.IsNullOrWhiteSpace(uName) && !string.IsNullOrWhiteSpace(uPass))
                    {
                        usersToRegister.Add((uName, uPass, uEmail, uRole, LocalSettingsService.NormalizeTenantId(uTenant)));
                    }
                }
            }
            else if (root.TryGetProperty("username", out var singleUserElem) && singleUserElem.ValueKind == JsonValueKind.String)
            {
                var uName = singleUserElem.GetString()?.Trim().ToLowerInvariant() ?? "";
                var uPass = root.TryGetProperty("password", out var pwElem) ? AuthService.DecryptOrPlain(pwElem.GetString()?.Trim()) : "";
                var uEmail = root.TryGetProperty("email", out var emElem) ? emElem.GetString()?.Trim() ?? "" : "";
                if (!string.IsNullOrWhiteSpace(uName) && !string.IsNullOrWhiteSpace(uPass))
                {
                    usersToRegister.Add((uName, uPass, uEmail, "Admin", Constants.DefaultEnterpriseTenant));
                }
            }

            if (usersToRegister.Count > 0)
            {
                Username = usersToRegister[0].Username;
                Password = usersToRegister[0].Password;
                RememberMe = true;
                SaveCredentials();

                _installerRegistrationTask = Task.Run(async () =>
                {
                    foreach (var u in usersToRegister)
                    {
                        try
                        {
                            var salt = AuthService.GenerateSalt();
                            var hash = AuthService.HashPassword(u.Password, salt);
                            await _supabaseClient.RpcAsync("register_or_setup_user", new
                            {
                                p_kullanici_adi = u.Username,
                                p_email = u.Email,
                                p_sifre_hash = hash,
                                p_sifre_salt = salt,
                                p_ad_soyad = u.Username,
                                p_tenant_id = u.TenantId,
                                p_role = u.Role,
                                p_factory_reset_password = _hasPendingFactoryPass ? _pendingFactoryResetPass : ""
                            }, idempotentRetry: true, invalidateTables: new[] { "kullanicilar", "firma_profili" }).ConfigureAwait(false);
                        }
                        catch (Exception ex)
                        {
                            System.Diagnostics.Debug.WriteLine($"[LoginVM] Installer user sync error: {ex.Message}");
                        }
                    }
                });
            }
        }
        catch { }
    }

    private async Task ApplyPendingSetupProfileAsync()
    {
        if (!_pendingProfileConfig || _uow == null) return;
        _pendingProfileConfig = false;

        try
        {
            var profil = await _uow.GetFirmaProfiliAsync().ConfigureAwait(false);
            bool updated = false;

            if (_hasPendingSmtpEmail)
            {
                profil.SmtpUser = _pendingSmtpUser;
                profil.SmtpHost = _pendingSmtpHost;
                profil.SmtpPort = _pendingSmtpPort;
                profil.SmtpSsl = _pendingSmtpSsl;
                updated = true;
            }
            if (_hasPendingSmtpPass)
            {
                profil.SmtpPass = _pendingSmtpPass;
                updated = true;
            }
            if (_hasPendingFactoryPass)
            {
                profil.FactoryResetPassword = _pendingFactoryResetPass;
                updated = true;
            }

            if (updated)
            {
                await _uow.SaveFirmaProfiliAsync(profil).ConfigureAwait(false);
            }
        }
        catch (Exception ex)
        {
            System.Diagnostics.Debug.WriteLine($"[LoginVM] ApplyPendingSetupProfileAsync error: {ex.Message}");
        }
    }

    public void SaveGoogleCredentials(string username, string email)
    {
        try
        {
            var path = GetCredentialsPath();
            if (RememberMe && !string.IsNullOrWhiteSpace(username))
            {
                var dir = System.IO.Path.GetDirectoryName(path);
                if (dir != null && !System.IO.Directory.Exists(dir)) System.IO.Directory.CreateDirectory(dir);

                System.IO.File.WriteAllLines(path, new[]
                {
                    AuthService.Encrypt(username.Trim())
                });
            }
            else if (System.IO.File.Exists(path))
            {
                System.IO.File.Delete(path);
            }
        }
        catch { }
    }

    private void SaveCredentials()
    {
        try
        {
            var path = GetCredentialsPath();
            if (RememberMe)
            {
                if (string.IsNullOrWhiteSpace(Username)) return;

                var dir = System.IO.Path.GetDirectoryName(path);
                if (dir != null && !System.IO.Directory.Exists(dir)) System.IO.Directory.CreateDirectory(dir);

                var linesToSave = string.IsNullOrWhiteSpace(Password)
                    ? new[] { AuthService.Encrypt(Username.Trim()) }
                    : new[] { AuthService.Encrypt(Username.Trim()), AuthService.Encrypt(Password.Trim()) };

                System.IO.File.WriteAllLines(path, linesToSave);
            }
            else if (System.IO.File.Exists(path))
            {
                System.IO.File.Delete(path);
            }
        }
        catch { }
    }

    partial void OnRememberMeChanged(bool value)
    {
        if (!value)
        {
            try
            {
                var path = GetCredentialsPath();
                if (System.IO.File.Exists(path)) System.IO.File.Delete(path);
            }
            catch { }
        }
    }

    private async Task AutoLoginGoogleUserAsync(string username, string? email)
    {
        try
        {
            IsBusy = true;
            ErrorMessage = "";

            if (!_supabaseClient.IsConfigured) _supabaseClient.ReloadConfiguration();

            var lookupKey = !string.IsNullOrWhiteSpace(email) ? email.Trim().ToLowerInvariant() : username.Trim().ToLowerInvariant();
            var userRow = await FindRemoteUserAsync(lookupKey).ConfigureAwait(false);

            if (userRow != null)
            {
                string resolvedUser = SupabaseDataClient.GetFirstString(userRow.Value, "username", "kullanici_adi");
                if (string.IsNullOrWhiteSpace(resolvedUser)) resolvedUser = username;
                string tenantId = LocalSettingsService.NormalizeTenantId(SupabaseDataClient.GetString(userRow.Value, "tenant_id"));

                _supabaseClient.CurrentTenantId = tenantId;
                _settings.SaveTenantId(tenantId);
                Username = resolvedUser;
                SuccessMessage = $"Hoş geldiniz, {resolvedUser}!";
                _ = ApplyPendingSetupProfileAsync();
                _onLoginSuccess?.Invoke(resolvedUser);
                return;
            }

            RememberMe = false;
            ErrorMessage = "Kayıtlı Google kullanıcısı bulunamadı, lütfen tekrar giriş yapın.";
        }
        catch (Exception ex)
        {
            ErrorMessage = $"Otomatik giriş hatası: {ex.Message}";
        }
        finally
        {
            IsBusy = false;
        }
    }

    private string GetCredentialsPath()
    {
        return System.IO.Path.Combine(_settings.AppDataDirectory, "login_settings.txt");
    }

    private async Task<JsonElement?> FindRemoteUserAsync(string identifier)
    {
        if (string.IsNullOrWhiteSpace(identifier)) return null;
        string clean = Uri.EscapeDataString(identifier.Trim().ToLowerInvariant());
        var rows = await _supabaseClient.QueryRawAsync(
            "kullanicilar",
            $"or=(username.ilike.{clean},kullanici_adi.ilike.{clean},email.ilike.{clean},eposta.ilike.{clean})",
            order: "updated_at.desc",
            pageSize: 5,
            includeAllTenants: true,
            bypassCache: true).ConfigureAwait(false);

        return rows.Count > 0 ? rows[0] : null;
    }

    private static string ComputeLegacySha256Base64(string password, string salt)
    {
        using var sha256 = SHA256.Create();
        var input = string.IsNullOrEmpty(salt) ? password : password + salt;
        var bytes = sha256.ComputeHash(Encoding.UTF8.GetBytes(input));
        return Convert.ToBase64String(bytes);
    }

    [RelayCommand]
    private async Task LoginAsync()
    {
        var identifier = Username.Trim().ToLowerInvariant();
        var trimmedPassword = Password.Trim();

        if (string.IsNullOrEmpty(identifier) || string.IsNullOrEmpty(trimmedPassword))
        {
            ErrorMessage = "Kullanıcı adı/e-posta ve şifre boş bırakılamaz.";
            return;
        }

        IsBusy = true;
        ErrorMessage = "";

        try
        {
            if (_installerRegistrationTask != null)
            {
                try { await _installerRegistrationTask.ConfigureAwait(false); } catch { }
            }

            if (!_supabaseClient.IsConfigured)
            {
                _supabaseClient.ReloadConfiguration();
            }

            if (!_supabaseClient.IsConfigured)
            {
                ErrorMessage = "Bulut veritabanı (Supabase) yapılandırılmamış. Sağ üstteki Bulut Ayarları simgesinden bağlantıyı tanımlayın.";
                return;
            }

            // 1. Resolve salt + tenant + hash format by username OR email
            string salt = "";
            bool isPbkdf2 = true;
            string resolvedTenant = "tenant_ermay_master";
            string resolvedUsername = identifier;
            string expectedHash = "";
            string userId = "";
            bool userFound = false;

            try
            {
                var saltRes = await _supabaseClient.RpcAsync("get_user_salt_v2", new
                {
                    p_identifier = identifier,
                    p_tenant_id = "auto"
                }, idempotentRetry: true).ConfigureAwait(false);

                if (SupabaseDataClient.GetBool(saltRes, "found"))
                {
                    salt = SupabaseDataClient.GetString(saltRes, "password_salt");
                    isPbkdf2 = SupabaseDataClient.GetBool(saltRes, "is_pbkdf2", true);
                    resolvedTenant = SupabaseDataClient.GetString(saltRes, "tenant_id", "tenant_ermay_master");
                    resolvedUsername = SupabaseDataClient.GetString(saltRes, "username", identifier);
                    userFound = true;
                }
            }
            catch
            {
                // RPC not present in schema cache, fall back to direct table query
            }

            if (!userFound)
            {
                try
                {
                    var filter = $"or=(username.ilike.{Uri.EscapeDataString(identifier)},kullanici_adi.ilike.{Uri.EscapeDataString(identifier)},email.ilike.{Uri.EscapeDataString(identifier)},eposta.ilike.{Uri.EscapeDataString(identifier)})&is_deleted=is.false";
                    var userRows = await _supabaseClient.QueryRawAsync("kullanicilar", filter, select: "*", order: null, pageSize: 1).ConfigureAwait(false);
                    if (userRows != null && userRows.Count > 0)
                    {
                        var row = userRows[0];
                        salt = SupabaseDataClient.GetString(row, "password_salt");
                        expectedHash = SupabaseDataClient.GetString(row, "password_hash");
                        if (string.IsNullOrEmpty(expectedHash)) expectedHash = SupabaseDataClient.GetString(row, "sifre");
                        resolvedTenant = SupabaseDataClient.GetString(row, "tenant_id", "tenant_ermay_master");
                        resolvedUsername = SupabaseDataClient.GetString(row, "username");
                        if (string.IsNullOrEmpty(resolvedUsername)) resolvedUsername = SupabaseDataClient.GetString(row, "kullanici_adi", identifier);
                        userId = SupabaseDataClient.GetString(row, "id");
                        isPbkdf2 = string.IsNullOrEmpty(expectedHash) || expectedHash.StartsWith("PBKDF2$", StringComparison.OrdinalIgnoreCase);
                        userFound = true;
                    }
                }
                catch { }
            }

            if (!userFound)
            {
                ErrorMessage = "Hatalı kullanıcı adı/e-posta veya şifre.";
                return;
            }

            string computedHash = isPbkdf2
                ? AuthService.HashPassword(trimmedPassword, salt)
                : ComputeLegacySha256Base64(trimmedPassword, salt);

            // 2. Verify password hash on PostgreSQL server (with direct fallback)
            bool isVerified = false;
            string finalTenant = LocalSettingsService.NormalizeTenantId(resolvedTenant);
            string finalUsername = resolvedUsername;

            try
            {
                var verifyRes = await _supabaseClient.RpcAsync("verify_user_login_v2", new
                {
                    p_identifier = identifier,
                    p_password_hash = computedHash,
                    p_tenant_id = string.IsNullOrWhiteSpace(resolvedTenant) ? (string?)null : resolvedTenant
                }, idempotentRetry: true).ConfigureAwait(false);

                if (SupabaseDataClient.GetBool(verifyRes, "success"))
                {
                    finalTenant = LocalSettingsService.NormalizeTenantId(
                        SupabaseDataClient.GetString(verifyRes, "tenant_id", resolvedTenant));
                    finalUsername = SupabaseDataClient.GetString(verifyRes, "username", resolvedUsername);
                    userId = SupabaseDataClient.GetString(verifyRes, "user_id", userId);
                    string sessionToken = SupabaseDataClient.GetString(verifyRes, "session_token");
                    if (!string.IsNullOrWhiteSpace(sessionToken))
                    {
                        _supabaseClient.SessionToken = sessionToken;
                    }
                    isVerified = true;
                }
            }
            catch
            {
                // Fall back to direct comparison if verify_user_login_v2 RPC is not in schema cache
            }

            if (!isVerified)
            {
                if (!string.IsNullOrEmpty(expectedHash) && string.Equals(computedHash, expectedHash, StringComparison.Ordinal))
                {
                    isVerified = true;
                }
                else
                {
                    // If expectedHash was not fetched yet, fetch and compare
                    var checkFilter = $"or=(username.ilike.{Uri.EscapeDataString(identifier)},kullanici_adi.ilike.{Uri.EscapeDataString(identifier)},email.ilike.{Uri.EscapeDataString(identifier)},eposta.ilike.{Uri.EscapeDataString(identifier)})&is_deleted=is.false";
                    var checkRows = await _supabaseClient.QueryRawAsync("kullanicilar", checkFilter, select: "*", order: null, pageSize: 1).ConfigureAwait(false);
                    if (checkRows != null && checkRows.Count > 0)
                    {
                        var row = checkRows[0];
                        var storedHash = SupabaseDataClient.GetString(row, "password_hash");
                        if (string.IsNullOrEmpty(storedHash)) storedHash = SupabaseDataClient.GetString(row, "sifre");
                        if (string.Equals(computedHash, storedHash, StringComparison.Ordinal))
                        {
                            isVerified = true;
                            userId = SupabaseDataClient.GetString(row, "id", userId);
                        }
                    }
                }
            }

            if (!isVerified)
            {
                ErrorMessage = "Hatalı kullanıcı adı/e-posta veya şifre.";
                return;
            }

            _supabaseClient.CurrentTenantId = finalTenant;
            _settings.SaveTenantId(finalTenant);

            Username = finalUsername;
            SaveCredentials();

            // Transparently upgrade legacy SHA-256 user passwords to PBKDF2-SHA256
            if (!isPbkdf2 && !string.IsNullOrWhiteSpace(userId))
            {
                _ = Task.Run(async () =>
                {
                    try
                    {
                        var newSalt = AuthService.GenerateSalt();
                        var newHash = AuthService.HashPassword(trimmedPassword, newSalt);
                        await _supabaseClient.RpcAsync("change_user_password", new
                        {
                            p_user_id = userId,
                            p_old_password_hash = computedHash,
                            p_new_password_hash = newHash,
                            p_new_password_salt = newSalt,
                            p_tenant_id = finalTenant
                        }, idempotentRetry: false).ConfigureAwait(false);
                    }
                    catch { }
                });
            }

            _ = ApplyPendingSetupProfileAsync();
            _onLoginSuccess?.Invoke(finalUsername);
        }
        catch (Exception ex)
        {
            ErrorMessage = "Giriş hatası: " + ex.Message;
            if (ex.InnerException != null) ErrorMessage += " -> " + ex.InnerException.Message;
        }
        finally
        {
            IsBusy = false;
        }
    }

    [RelayCommand]
    private void ForgotPassword()
    {
        ShowResetPasswordPanel = !ShowResetPasswordPanel;
        ErrorMessage = "";
        SuccessMessage = "";
        IsResetCodeSent = false;
        IsResetCodeVerified = false;
        ResetUsername = "";
        ResetVerificationCode = "";
        ResetOneTimePassword = "";
        ResetNewPassword = "";
        _generatedResetCode = "";
        _generatedOneTimePassword = "";
        OnPropertyChanged(nameof(ShowVerifyResetCodePanel));
    }

    public bool ShowVerifyResetCodePanel => IsResetCodeSent && !IsResetCodeVerified;

    private string _generatedResetCode = "";
    private string _generatedOneTimePassword = "";

    private string GenerateTempPassword()
    {
        const string chars = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789";
        var result = new char[8];
        for (int i = 0; i < result.Length; i++)
        {
            result[i] = chars[RandomNumberGenerator.GetInt32(chars.Length)];
        }
        return new string(result);
    }

    [RelayCommand]
    private async Task SendResetCodeAsync()
    {
        var username = string.IsNullOrWhiteSpace(ResetUsername) ? "admin" : ResetUsername.Trim().ToLowerInvariant();
        try
        {
            IsBusy = true;
            ErrorMessage = "";
            SuccessMessage = "";

            var userRow = await FindRemoteUserAsync(username);
            if (userRow == null)
            {
                ErrorMessage = "Girdiğiniz kullanıcı adı veya e-postaya ait hesap bulunamadı.";
                return;
            }

            string userTenant = LocalSettingsService.NormalizeTenantId(SupabaseDataClient.GetString(userRow.Value, "tenant_id"));
            _supabaseClient.CurrentTenantId = userTenant;
            string userEmail = SupabaseDataClient.GetFirstString(userRow.Value, "email", "eposta");

            if (string.IsNullOrWhiteSpace(userEmail))
            {
                ErrorMessage = "Bu kullanıcının e-posta adresi tanımlanmamış. Lütfen yöneticinizle iletişime geçin.";
                return;
            }

            var randomCode = RandomNumberGenerator.GetInt32(100000, 1000000).ToString();
            string subject = "Ermay Muhasebe - Şifre Sıfırlama Doğrulama Kodu";
            string body = $@"Hesap şifrenizi sıfırlamak için doğrulama kodu talep ettiniz.
            
Doğrulama Kodunuz: {randomCode}

Lütfen bu kodu sisteme girerek doğrulamayı tamamlayın.";

            var successMsg = await SendEmailAsync(userEmail.Trim(), subject, body);

            _generatedResetCode = randomCode;
            _generatedOneTimePassword = "";
            ResetOneTimePassword = "";
            ResetVerificationCode = "";
            ResetNewPassword = "";
            IsResetCodeSent = true;
            IsResetCodeVerified = false;
            OnPropertyChanged(nameof(ShowVerifyResetCodePanel));
            SuccessMessage = successMsg;
        }
        catch (Exception ex)
        {
            ErrorMessage = $"Doğrulama kodu gönderilirken hata oluştu: {ex.Message}";
        }
        finally
        {
            IsBusy = false;
        }
    }

    [RelayCommand]
    private async Task SendResetCodeViaTelegramAsync()
    {
        var username = string.IsNullOrWhiteSpace(ResetUsername) ? "admin" : ResetUsername.Trim().ToLowerInvariant();
        try
        {
            IsBusy = true;
            ErrorMessage = "";
            SuccessMessage = "";

            var userRow = await FindRemoteUserAsync(username);
            if (userRow == null)
            {
                ErrorMessage = "Girdiğiniz kullanıcı adına ait hesap bulunamadı.";
                return;
            }

            string userTenant = LocalSettingsService.NormalizeTenantId(SupabaseDataClient.GetString(userRow.Value, "tenant_id"));
            _supabaseClient.CurrentTenantId = userTenant;
            string chatId = SupabaseDataClient.GetString(userRow.Value, "telegram_chat_id");

            if (string.IsNullOrWhiteSpace(chatId))
            {
                ErrorMessage = "Bu kullanıcının Telegram Chat ID bilgisi tanımlanmamış. Lütfen yöneticinizle iletişime geçin.";
                return;
            }

            var profil = _uow != null ? await _uow.GetFirmaProfiliAsync() : null;
            if (string.IsNullOrWhiteSpace(profil?.TelegramBotToken))
            {
                ErrorMessage = "Sistem Telegram Bot Token tanımlanmamış.";
                return;
            }

            var randomCode = RandomNumberGenerator.GetInt32(100000, 1000000).ToString();
            await TelegramService.SendVerificationCodeAsync(profil.TelegramBotToken, chatId, randomCode);

            _generatedResetCode = randomCode;
            _generatedOneTimePassword = "";
            ResetOneTimePassword = "";
            ResetVerificationCode = "";
            ResetNewPassword = "";
            IsResetCodeSent = true;
            IsResetCodeVerified = false;
            OnPropertyChanged(nameof(ShowVerifyResetCodePanel));
            SuccessMessage = "6 haneli doğrulama kodu Telegram ile başarıyla gönderildi.";
        }
        catch (Exception ex)
        {
            ErrorMessage = $"Telegram ile doğrulama kodu gönderilemedi: {ex.Message}";
        }
        finally
        {
            IsBusy = false;
        }
    }

    private async Task<string> SendEmailAsync(string toEmail, string subject, string body)
    {
        var profil = _uow != null ? await _uow.GetFirmaProfiliAsync() : null;
        bool smtpConfigured = profil != null && !string.IsNullOrWhiteSpace(profil.SmtpUser) && !string.IsNullOrWhiteSpace(profil.SmtpPass);

        if (!smtpConfigured)
        {
            throw new Exception("E-posta gönderilemedi: SMTP e-posta ayarlarınız yapılandırılmamış. Lütfen Ayarlar > E-Posta (SMTP) bölümünden kendi kurumsal/kişisel SMTP bilgilerinizi tanımlayın veya Telegram ile sıfırlama yöntemini kullanın.");
        }

        try
        {
            var host = !string.IsNullOrWhiteSpace(profil!.SmtpHost) ? profil.SmtpHost : "smtp.gmail.com";
            var port = profil.SmtpPort > 0 ? profil.SmtpPort : 587;
            var smtpPass = AuthService.DecryptOrPlain(profil.SmtpPass).Trim();

            using var smtp = new System.Net.Mail.SmtpClient(host, port);
            smtp.EnableSsl = profil.SmtpSsl;
            smtp.Credentials = new System.Net.NetworkCredential(profil.SmtpUser.Trim(), smtpPass);
            smtp.DeliveryMethod = System.Net.Mail.SmtpDeliveryMethod.Network;
            smtp.Timeout = 8000;

            using var msg = new System.Net.Mail.MailMessage();
            msg.From = new System.Net.Mail.MailAddress(profil.SmtpUser.Trim(), "VK Ön Muhasebe");
            msg.To.Add(toEmail.Trim());
            msg.Subject = subject;
            msg.Body = body;
            msg.IsBodyHtml = false;

            await smtp.SendMailAsync(msg);
            return $"6 haneli kod SMTP üzerinden {toEmail} adresine başarıyla gönderildi.";
        }
        catch (Exception ex)
        {
            throw new Exception($"SMTP Hatası: {ex.Message}");
        }
    }

    [RelayCommand]
    private async Task VerifyResetCodeAsync()
    {
        if (string.IsNullOrEmpty(ResetVerificationCode))
        {
            ErrorMessage = "Lütfen doğrulama kodunu girin.";
            return;
        }

        if (ResetVerificationCode.Trim() != _generatedResetCode)
        {
            ErrorMessage = "Girdiğiniz doğrulama kodu hatalı.";
            return;
        }

        var username = string.IsNullOrWhiteSpace(ResetUsername) ? "admin" : ResetUsername.Trim().ToLowerInvariant();
        try
        {
            IsBusy = true;
            ErrorMessage = "";
            SuccessMessage = "";

            var userRow = await FindRemoteUserAsync(username);
            if (userRow == null)
            {
                ErrorMessage = "Kullanıcı bulunamadı.";
                return;
            }

            string userTenant = LocalSettingsService.NormalizeTenantId(SupabaseDataClient.GetString(userRow.Value, "tenant_id"));
            _supabaseClient.CurrentTenantId = userTenant;
            string chatId = SupabaseDataClient.GetString(userRow.Value, "telegram_chat_id");

            if (string.IsNullOrWhiteSpace(chatId))
            {
                ErrorMessage = "Tek kullanımlık şifrenin gönderilebilmesi için Telegram Chat ID'nizin kayıtlı olması gerekmektedir.";
                return;
            }

            var profil = _uow != null ? await _uow.GetFirmaProfiliAsync() : null;
            if (string.IsNullOrWhiteSpace(profil?.TelegramBotToken))
            {
                ErrorMessage = "Telegram Bot Token yapılandırılmamış.";
                return;
            }

            var otp = GenerateTempPassword();
            string message = $"🔑 <b>Ermay Muhasebe - Tek Kullanımlık Şifre</b>\n\n" +
                             $"Doğrulama başarılı! Şifrenizi güncellemek için kullanacağınız tek kullanımlık şifreniz:\n\n" +
                             $"📌 <code>{otp}</code>\n\n" +
                             $"Lütfen bu şifreyi ve yeni şifrenizi ekrandaki alanlara girerek işlemi tamamlayın.";

            await TelegramService.SendMessageAsync(profil.TelegramBotToken, chatId, message);

            _generatedOneTimePassword = otp;
            IsResetCodeVerified = true;
            OnPropertyChanged(nameof(ShowVerifyResetCodePanel));
            SuccessMessage = "Kod başarıyla doğrulandı. Tek kullanımlık şifreniz Telegram botu üzerinden gönderildi.";
        }
        catch (Exception ex)
        {
            ErrorMessage = $"Tek kullanımlık şifre gönderilirken hata oluştu: {ex.Message}";
        }
        finally
        {
            IsBusy = false;
        }
    }

    [RelayCommand]
    private async Task ConfirmResetPasswordAsync()
    {
        if (string.IsNullOrEmpty(ResetOneTimePassword))
        {
            ErrorMessage = "Lütfen Telegram botundan aldığınız tek kullanımlık şifreyi girin.";
            return;
        }

        if (ResetOneTimePassword.Trim() != _generatedOneTimePassword)
        {
            ErrorMessage = "Girdiğiniz tek kullanımlık şifre hatalı.";
            return;
        }

        var trimmedNewPassword = ResetNewPassword?.Trim();
        if (string.IsNullOrWhiteSpace(trimmedNewPassword))
        {
            ErrorMessage = "Yeni şifre boş olamaz.";
            return;
        }

        try
        {
            IsBusy = true;
            ErrorMessage = "";
            SuccessMessage = "";

            var ident = string.IsNullOrWhiteSpace(ResetUsername) ? "admin" : ResetUsername.Trim().ToLowerInvariant();
            var userRow = await FindRemoteUserAsync(ident);
            if (userRow == null)
            {
                ErrorMessage = "Kullanıcı bulunamadı.";
                return;
            }

            string targetUsername = SupabaseDataClient.GetFirstString(userRow.Value, "username", "kullanici_adi");
            if (string.IsNullOrWhiteSpace(targetUsername)) targetUsername = ident;
            string targetEmail = SupabaseDataClient.GetFirstString(userRow.Value, "email", "eposta");
            string targetTenant = LocalSettingsService.NormalizeTenantId(SupabaseDataClient.GetString(userRow.Value, "tenant_id"));
            string targetRole = SupabaseDataClient.GetFirstString(userRow.Value, "role", "rol");
            if (string.IsNullOrWhiteSpace(targetRole)) targetRole = "Admin";

            var salt = AuthService.GenerateSalt();
            var hash = AuthService.HashPassword(trimmedNewPassword, salt);

            var res = await _supabaseClient.RpcAsync("register_or_setup_user", new
            {
                p_kullanici_adi = targetUsername,
                p_email = targetEmail,
                p_sifre_hash = hash,
                p_sifre_salt = salt,
                p_ad_soyad = SupabaseDataClient.GetString(userRow.Value, "ad_soyad", targetUsername),
                p_tenant_id = targetTenant,
                p_role = targetRole,
                p_factory_reset_password = ""
            }, idempotentRetry: false, invalidateTables: new[] { "kullanicilar" });

            if (!SupabaseDataClient.GetBool(res, "success", true))
            {
                ErrorMessage = SupabaseDataClient.GetString(res, "message", "Şifre güncellenemedi.");
                return;
            }

            SuccessMessage = $"'{targetUsername}' şifresi başarıyla güncellendi. Yeni şifrenizle giriş yapabilirsiniz.";
            ShowResetPasswordPanel = false;
            IsResetCodeSent = false;
            IsResetCodeVerified = false;
            ResetUsername = "";
            ResetVerificationCode = "";
            ResetOneTimePassword = "";
            ResetNewPassword = "";
            _generatedResetCode = "";
            _generatedOneTimePassword = "";
            OnPropertyChanged(nameof(ShowVerifyResetCodePanel));
        }
        catch (Exception ex)
        {
            ErrorMessage = $"Şifre güncellenirken hata oluştu: {ex.Message}";
        }
        finally
        {
            IsBusy = false;
        }
    }

    [RelayCommand]
    private async Task LoginWithGoogleAsync()
    {
        if (IsBusy) return;

        IsBusy = true;
        ErrorMessage = "";
        SuccessMessage = "Google ile giriş başlatılıyor...";

        try
        {
            var cfg = _settings.GetCloudConfig();
            var cleanBase = string.IsNullOrWhiteSpace(cfg.BaseUrl) ? _supabaseClient.BaseUrl : cfg.BaseUrl.Trim().TrimEnd('/');
            if (string.IsNullOrWhiteSpace(cleanBase))
            {
                ErrorMessage = "Supabase sunucu adresi yapılandırılmamış.";
                return;
            }

            int port = 54328;
            string redirectUri = $"http://localhost:{port}/auth/callback/";
            string authUrl = $"{cleanBase}/auth/v1/authorize?provider=google&redirect_to={Uri.EscapeDataString(redirectUri)}&prompt=select_account";

            using var listener = new System.Net.HttpListener();
            listener.Prefixes.Add($"http://localhost:{port}/");
            listener.Start();

            System.Diagnostics.Process.Start(new System.Diagnostics.ProcessStartInfo
            {
                FileName = authUrl,
                UseShellExecute = true
            });

            SuccessMessage = "Lütfen tarayıcınızdan Google hesabınızı seçiniz...";

            var cts = new System.Threading.CancellationTokenSource(TimeSpan.FromSeconds(90));
            string? accessToken = null;
            string? userEmail = null;
            string? authErrorMessage = null;

            while (!cts.IsCancellationRequested && string.IsNullOrEmpty(accessToken))
            {
                var contextTask = listener.GetContextAsync();
                var completedTask = await Task.WhenAny(contextTask, Task.Delay(TimeSpan.FromSeconds(90), cts.Token));
                if (completedTask != contextTask) break;

                var context = await contextTask;
                var req = context.Request;
                var res = context.Response;

                var rawPath = req.Url?.AbsolutePath?.ToLowerInvariant() ?? "";
                if (rawPath.Contains("favicon.ico"))
                {
                    res.StatusCode = 204;
                    res.Close();
                    continue;
                }

                var queryError = req.QueryString["error"];
                var queryErrorDesc = req.QueryString["error_description"] ?? req.QueryString["error_message"];

                if (!string.IsNullOrEmpty(queryError) || !string.IsNullOrEmpty(queryErrorDesc))
                {
                    var rawDesc = !string.IsNullOrEmpty(queryErrorDesc) ? queryErrorDesc : queryError;
                    authErrorMessage = Uri.UnescapeDataString(rawDesc ?? "Bilinmeyen hata");
                    while (authErrorMessage.Contains("%25") || authErrorMessage.Contains("%3A") || authErrorMessage.Contains("%2F"))
                    {
                        try { authErrorMessage = Uri.UnescapeDataString(authErrorMessage); } catch { break; }
                    }

                    string extraHint = authErrorMessage.Contains("Unable to exchange external code")
                        ? "<div style='margin-top:12px; font-size:12px; color:#fcd34d; background:rgba(245,158,11,0.1); border:1px solid rgba(245,158,11,0.3); border-radius:6px; padding:8px;'><strong>Yapılandırma Uyuşmazlığı:</strong> Supabase ile Google Cloud Console arasındaki 'Client Secret' veya 'Authorized redirect URIs' uyuşmuyor.</div>"
                        : "";

                    string errorHtml = $@"<!DOCTYPE html>
<html>
<head><meta charset='utf-8'><title>Giriş Başarısız</title>
<style>body {{ font-family: -apple-system, BlinkMacSystemFont, 'Segoe UI', Roboto, sans-serif; background: #0f172a; color: #f8fafc; display: flex; align-items: center; justify-content: center; height: 100vh; margin: 0; }} .card {{ background: #1e293b; border: 1px solid #334155; border-radius: 16px; padding: 36px; max-width: 480px; width: 90%; text-align: center; }} .err-box {{ background: rgba(239, 68, 68, 0.1); border-radius: 8px; padding: 12px; color: #fca5a5; font-size: 13px; word-break: break-word; text-align: left; font-family: monospace; }}</style>
</head>
<body><div class='card'><h2>Google ile Giriş Başarısız</h2><div class='err-box'>{System.Net.WebUtility.HtmlEncode(authErrorMessage)}</div>{extraHint}</div></body></html>";
                    var buffer = Encoding.UTF8.GetBytes(errorHtml);
                    res.ContentType = "text/html; charset=utf-8";
                    res.ContentLength64 = buffer.Length;
                    await res.OutputStream.WriteAsync(buffer, 0, buffer.Length);
                    res.OutputStream.Close();
                    await Task.Delay(1500);
                    break;
                }

                var token = req.QueryString["access_token"];
                if (!string.IsNullOrEmpty(token))
                {
                    accessToken = token;
                    string successHtml = @"<!DOCTYPE html>
<html><head><meta charset='utf-8'><title>Giriş Başarılı</title>
<style>body { font-family: -apple-system, BlinkMacSystemFont, 'Segoe UI', Roboto, sans-serif; background: #0f172a; color: #f8fafc; display: flex; align-items: center; justify-content: center; height: 100vh; margin: 0; } .card { background: #1e293b; border: 1px solid #334155; border-radius: 16px; padding: 36px; max-width: 480px; width: 90%; text-align: center; }</style>
</head><body><div class='card'><h2>Giriş Başarılı!</h2><p>VK Ön Muhasebe'ye bağlandınız. Bu sekme kapatılıyor...</p></div><script>setTimeout(function(){ window.close(); }, 2000);</script></body></html>";
                    var buffer = Encoding.UTF8.GetBytes(successHtml);
                    res.ContentType = "text/html; charset=utf-8";
                    res.ContentLength64 = buffer.Length;
                    await res.OutputStream.WriteAsync(buffer, 0, buffer.Length);
                    res.OutputStream.Close();
                    await Task.Delay(1500);
                    break;
                }
                else
                {
                    string redirectHtml = @"<!DOCTYPE html><html><head><meta charset='utf-8'><title>Kimlik Doğrulanıyor...</title><script>if (window.location.hash) { window.location.href = '/auth/token?' + window.location.hash.substring(1); } else if (window.location.search) { window.location.href = '/auth/token' + window.location.search; } else { document.body.innerText = 'Kimlik doğrulama bilgisi bulunamadı.'; }</script></head><body>Giriş onaylanıyor...</body></html>";
                    var buffer = Encoding.UTF8.GetBytes(redirectHtml);
                    res.ContentType = "text/html; charset=utf-8";
                    res.ContentLength64 = buffer.Length;
                    await res.OutputStream.WriteAsync(buffer, 0, buffer.Length);
                    res.OutputStream.Close();
                }
            }

            try { listener.Stop(); } catch { }

            if (!string.IsNullOrEmpty(accessToken))
            {
                using var client = new HttpClient();
                client.DefaultRequestHeaders.Add("Authorization", $"Bearer {accessToken}");
                client.DefaultRequestHeaders.Add("apikey", cfg.AuthSecret);

                var userRes = await client.GetAsync($"{cleanBase}/auth/v1/user");
                if (userRes.IsSuccessStatusCode)
                {
                    var userJson = await userRes.Content.ReadAsStringAsync();
                    using var doc = JsonDocument.Parse(userJson);
                    if (doc.RootElement.TryGetProperty("email", out var emailProp))
                    {
                        userEmail = emailProp.GetString();
                    }
                }
            }

            if (!string.IsNullOrEmpty(userEmail))
            {
                var cleanEmail = userEmail.Trim().ToLowerInvariant();
                var existing = await FindRemoteUserAsync(cleanEmail);
                string resolvedTenant = existing != null
                    ? LocalSettingsService.NormalizeTenantId(SupabaseDataClient.GetString(existing.Value, "tenant_id"))
                    : Constants.DefaultEnterpriseTenant;
                string resolvedUsername = existing != null
                    ? SupabaseDataClient.GetFirstString(existing.Value, "username", "kullanici_adi")
                    : cleanEmail;
                if (string.IsNullOrWhiteSpace(resolvedUsername)) resolvedUsername = cleanEmail;

                if (existing == null)
                {
                    var salt = AuthService.GenerateSalt();
                    var randomPassHash = AuthService.HashPassword(Guid.NewGuid().ToString("N"), salt);
                    await _supabaseClient.RpcAsync("register_or_setup_user", new
                    {
                        p_kullanici_adi = resolvedUsername,
                        p_email = cleanEmail,
                        p_sifre_hash = randomPassHash,
                        p_sifre_salt = salt,
                        p_ad_soyad = resolvedUsername,
                        p_tenant_id = resolvedTenant,
                        p_role = "Admin",
                        p_factory_reset_password = _hasPendingFactoryPass ? _pendingFactoryResetPass : ""
                    }, idempotentRetry: true, invalidateTables: new[] { "kullanicilar" });
                }

                _supabaseClient.CurrentTenantId = resolvedTenant;
                _settings.SaveTenantId(resolvedTenant);

                Username = resolvedUsername;
                if (RememberMe)
                {
                    SaveGoogleCredentials(resolvedUsername, cleanEmail);
                }
                else
                {
                    var path = GetCredentialsPath();
                    if (System.IO.File.Exists(path)) System.IO.File.Delete(path);
                }

                _ = ApplyPendingSetupProfileAsync();
                SuccessMessage = $"Hoş geldiniz, {resolvedUsername}!";
                _onLoginSuccess?.Invoke(resolvedUsername);
            }
            else
            {
                ErrorMessage = !string.IsNullOrEmpty(authErrorMessage)
                    ? $"Google ile giriş başarısız: {authErrorMessage}"
                    : "Google ile giriş zaman aşımına uğradı veya tamamlanamadı.";
                SuccessMessage = "";
            }
        }
        catch (Exception ex)
        {
            ErrorMessage = $"Google ile giriş hatası: {ex.Message}";
            SuccessMessage = "";
        }
        finally
        {
            IsBusy = false;
        }
    }
}
