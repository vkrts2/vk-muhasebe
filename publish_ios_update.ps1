<#
.SYNOPSIS
    VK Mobil (iOS) — Supabase Kablosuz Güncelleme (OTA) Yayınlama Betiği.

.DESCRIPTION
    1. ErmayMuhasebe.iOS/project.yml ve Info.plist sürüm numaralarını günceller.
    2. Belirtilen .ipa dosyasının (yerel dosya veya HTTPS URL) SHA-256 güvenlik özetini ve boyutunu hesaplar.
    3. İsteğe bağlı olarak küçük .ipa/.plist dosyasını Supabase Storage (app-updates/ios/) üzerine yükler.
    4. public.app_releases tablosuna platform='ios' kaydını yayınlar.

.EXAMPLE
    .\publish_ios_update.ps1 -Version "1.0.5" -IpaUrl "https://github.com/ORG/REPO/releases/download/latest-ios/VK.ipa" -ReleaseNotes "Face ID kaldırıldı, OTA güncelleme eklendi."
#>
param(
    [Parameter(Mandatory = $true)]
    [string]$Version,

    [string]$IpaPath = "",
    [string]$IpaUrl = "",
    [ValidateSet("ipa_direct", "ota_manifest")]
    [string]$PackageType = "ipa_direct",
    [string]$ReleaseNotes = "Performans iyileştirmeleri ve hata düzeltmeleri.",
    [switch]$Mandatory,
    [string]$Channel = "stable",
    [string]$MinSupportedVersion = "1.0.0",
    [int]$MinSchemaVersion = 13,
    [string]$SupabaseUrl = "",
    [string]$ServiceRoleKey = ""
)

$ErrorActionPreference = "Stop"
[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12

$RepoRoot = Split-Path -Parent $MyInvocation.MyCommand.Path
Set-Location $RepoRoot

$CleanVersion = $Version.Trim().TrimStart('v', 'V')
if ($CleanVersion -notmatch '^\d+\.\d+\.\d+$') {
    throw "Geçersiz iOS sürüm formatı: '$Version'. Örnek: 1.0.5"
}

# 1. project.yml ve Info.plist sürümünü güncelle
$projectYmlPath = Join-Path $RepoRoot "ErmayMuhasebe.iOS\project.yml"
if (Test-Path $projectYmlPath) {
    $yml = Get-Content -LiteralPath $projectYmlPath -Raw -Encoding UTF8
    $yml = [regex]::Replace($yml, 'MARKETING_VERSION:\s*".*?"', "MARKETING_VERSION: `"$CleanVersion`"")
    if ($yml -match 'CURRENT_PROJECT_VERSION:\s*"(\d+)"') {
        $nextBuild = ([int]$Matches[1]) + 1
        $yml = [regex]::Replace($yml, 'CURRENT_PROJECT_VERSION:\s*"\d+"', "CURRENT_PROJECT_VERSION: `"$nextBuild`"")
    }
    Set-Content -LiteralPath $projectYmlPath -Value $yml -Encoding UTF8 -NoNewline
    Write-Host "[1/4] project.yml -> v$CleanVersion güncellendi." -ForegroundColor Green
}

$plistPath = Join-Path $RepoRoot "ErmayMuhasebe.iOS\Sources\ErmayMobil\Info.plist"
if (Test-Path $plistPath) {
    $plist = Get-Content -LiteralPath $plistPath -Raw -Encoding UTF8
    $plist = [regex]::Replace($plist, '(<key>CFBundleShortVersionString</key>\s*<string>).*?(</string>)', "`${1}$CleanVersion`${2}")
    Set-Content -LiteralPath $plistPath -Value $plist -Encoding UTF8 -NoNewline
    Write-Host "[1/4] Info.plist -> v$CleanVersion güncellendi." -ForegroundColor Green
}

# 2. IPA boyut ve SHA-256 hesapla
$fileSizeBytes = 0L
$sha256 = ""
$tempDownloaded = $null

try {
    $hashTargetPath = $IpaPath
    if ([string]::IsNullOrWhiteSpace($hashTargetPath)) {
        if ([string]::IsNullOrWhiteSpace($IpaUrl)) {
            throw "-IpaPath veya -IpaUrl parametrelerinden en az biri verilmelidir."
        }
        if (-not $IpaUrl.StartsWith("https://", [System.StringComparison]::OrdinalIgnoreCase)) {
            throw "Güvenlik nedeniyle -IpaUrl mutlaka https:// ile başlamalıdır."
        }
        Write-Host "[2/4] Uzak paket indiriliyor ve SHA-256 doğrulanıyor..." -ForegroundColor Yellow
        $tempDownloaded = Join-Path $env:TEMP "vk_ios_$CleanVersion.ipa"
        Invoke-WebRequest -Uri $IpaUrl -OutFile $tempDownloaded -UseBasicParsing -TimeoutSec 180
        $hashTargetPath = $tempDownloaded
    }

    if (-not (Test-Path -LiteralPath $hashTargetPath)) {
        throw "Dosya bulunamadı: $hashTargetPath"
    }
    $fi = Get-Item -LiteralPath $hashTargetPath
    $fileSizeBytes = [int64]$fi.Length
    $sha256 = (Get-FileHash -LiteralPath $hashTargetPath -Algorithm SHA256).Hash.ToLowerInvariant()
    Write-Host "[2/4] Boyut: $([math]::Round($fileSizeBytes / 1MB, 2)) MB | SHA-256: $sha256" -ForegroundColor Green

    # 3. Supabase URL ve Service Role Key çözümle
    if ([string]::IsNullOrWhiteSpace($SupabaseUrl)) {
        $cfg = Join-Path $env:LOCALAPPDATA "ErmayMuhasebe\ermay_cloud_config.json"
        if (Test-Path -LiteralPath $cfg) {
            $SupabaseUrl = ((Get-Content -LiteralPath $cfg -Raw -Encoding UTF8 | ConvertFrom-Json).BaseUrl).Trim().TrimEnd('/')
        }
    }
    $SupabaseUrl = $SupabaseUrl.Trim().TrimEnd('/')
    if ([string]::IsNullOrWhiteSpace($SupabaseUrl)) { throw "Supabase URL bulunamadı." }

    if ([string]::IsNullOrWhiteSpace($ServiceRoleKey)) { $ServiceRoleKey = $env:SUPABASE_SERVICE_ROLE_KEY }
    if ([string]::IsNullOrWhiteSpace($ServiceRoleKey)) { throw "SUPABASE_SERVICE_ROLE_KEY gerekli." }

    $storagePath = "ios/VK_iOS_$CleanVersion.ipa"
    $finalDownloadUrl = $IpaUrl
    if ([string]::IsNullOrWhiteSpace($finalDownloadUrl)) {
        if ($fileSizeBytes -gt (48L * 1024L * 1024L)) {
            throw "IPA dosyası Supabase ücretsiz plan 50 MB sınırını aşıyor; lütfen GitHub Releases veya HTTPS URL ile -IpaUrl verin."
        }
        Write-Host "[3/4] Supabase Storage ($storagePath) yükleniyor..." -ForegroundColor Yellow
        $uploadUrl = "$SupabaseUrl/storage/v1/object/app-updates/$storagePath"
        $uploadHeaders = @{
            "apikey"        = $ServiceRoleKey
            "Authorization" = "Bearer $ServiceRoleKey"
            "x-upsert"      = "true"
            "Content-Type"  = "application/octet-stream"
        }
        Invoke-RestMethod -Uri $uploadUrl -Method Post -Headers $uploadHeaders -InFile $hashTargetPath -TimeoutSec 180 | Out-Null
        $finalDownloadUrl = "$SupabaseUrl/storage/v1/object/public/app-updates/$storagePath"
    }

    # 4. public.app_releases upsert
    Write-Host "[4/4] public.app_releases (platform=ios) yayınlanıyor..." -ForegroundColor Yellow
    $manifestObj = [ordered]@{
        version               = $CleanVersion
        channel               = $Channel.ToLowerInvariant()
        platform              = "ios"
        package_type          = $PackageType
        storage_bucket        = "app-updates"
        storage_path          = $storagePath
        download_url          = $finalDownloadUrl
        sha256                = $sha256
        file_size_bytes       = $fileSizeBytes
        release_notes         = $ReleaseNotes
        is_mandatory          = [bool]$Mandatory
        min_supported_version = $MinSupportedVersion
        min_schema_version    = $MinSchemaVersion
        is_active             = $true
        is_deleted            = $false
        published_at          = (Get-Date).ToUniversalTime().ToString("yyyy-MM-ddTHH:mm:ssZ")
    } | ConvertTo-Json -Depth 5 -Compress

    $restUrl = "$SupabaseUrl/rest/v1/app_releases?on_conflict=version,channel,platform"
    $restHeaders = @{
        "apikey"        = $ServiceRoleKey
        "Authorization" = "Bearer $ServiceRoleKey"
        "Content-Type"  = "application/json"
        "Prefer"        = "resolution=merge-duplicates,return=representation"
    }
    Invoke-RestMethod -Uri $restUrl -Method Post -Headers $restHeaders -Body ([System.Text.Encoding]::UTF8.GetBytes($manifestObj)) -TimeoutSec 60 | Out-Null
    Write-Host "[TAMAM] iOS v$CleanVersion kablosuz güncellemesi yayınlandı!" -ForegroundColor Green
} finally {
    if ($tempDownloaded -and (Test-Path -LiteralPath $tempDownloaded)) {
        Remove-Item -LiteralPath $tempDownloaded -Force -ErrorAction SilentlyContinue
    }
}
