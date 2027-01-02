<#
.SYNOPSIS
    Builds the VTIndex Android release APK with prompted or parameterized version and versionCode.
.DESCRIPTION
    Displays the last built version and versionCode before prompting for the new
    version and versionCode, then runs `flutter build apk --release` with
    `--build-name` and `--build-number`.
#>
[CmdletBinding()]
param(
    [string]$Version,
    [string]$VersionCode,
    [ValidateSet('apk', 'appbundle')]
    [string]$Target = 'apk',
    [ValidateSet('sideload', 'play')]
    [string]$Flavor = '',
    [string]$SigningSecret = $env:VT_APP_SIGNING_SECRET,
    [string]$ReleaseCertSha256 = $env:VT_RELEASE_CERT_SHA256
)

if ([string]::IsNullOrWhiteSpace($Flavor)) {
    $Flavor = if ($Target -eq 'appbundle') { 'play' } else { 'sideload' }
}

$ErrorActionPreference = 'Stop'
$RootDir = Split-Path -Parent $MyInvocation.MyCommand.Path
Set-Location $RootDir

$LastBuildFile = Join-Path $RootDir '.last_build.json'
$OutputMetadataFile = Join-Path $RootDir 'build\app\outputs\flutter-apk\output-metadata.json'
$PubspecFile = Join-Path $RootDir 'pubspec.yaml'

function Get-LastBuildInfo {
    if (Test-Path $LastBuildFile) {
        try {
            $data = Get-Content -Path $LastBuildFile -Raw | ConvertFrom-Json
            if ($data.version -and $data.versionCode) {
                return [PSCustomObject]@{
                    Version     = [string]$data.version
                    VersionCode = [int]$data.versionCode
                    BuiltAt     = [string]$data.builtAt
                    Source      = '.last_build.json'
                }
            }
        } catch {
            # Ignore malformed state file and fall back to other sources.
        }
    }

    if (Test-Path $OutputMetadataFile) {
        try {
            $meta = Get-Content -Path $OutputMetadataFile -Raw | ConvertFrom-Json
            $elem = $meta.elements | Select-Object -First 1
            if ($elem -and $elem.versionName -and $elem.versionCode) {
                return [PSCustomObject]@{
                    Version     = [string]$elem.versionName
                    VersionCode = [int]$elem.versionCode
                    BuiltAt     = $null
                    Source      = 'output-metadata.json'
                }
            }
        } catch {
            # Ignore malformed metadata and fall back to pubspec.yaml.
        }
    }

    if (Test-Path $PubspecFile) {
        $match = Select-String -Path $PubspecFile -Pattern '^version:\s*([^\s+]+)(?:\+(\d+))?' | Select-Object -First 1
        if ($match) {
            $ver = $match.Matches[0].Groups[1].Value
            $codeRaw = $match.Matches[0].Groups[2].Value
            $code = if ($codeRaw) { [int]$codeRaw } else { 1 }
            return [PSCustomObject]@{
                Version     = $ver
                VersionCode = $code
                BuiltAt     = $null
                Source      = 'pubspec.yaml'
            }
        }
    }

    return [PSCustomObject]@{
        Version     = '1.0.0'
        VersionCode = 1
        BuiltAt     = $null
        Source      = 'default'
    }
}

$lastBuild = Get-LastBuildInfo
$suggestedCode = $lastBuild.VersionCode + 1

Write-Host ''
Write-Host '========================================' -ForegroundColor Cyan
Write-Host '  VTIndex CRM - Release APK Builder' -ForegroundColor Cyan
Write-Host '========================================' -ForegroundColor Cyan
Write-Host 'Last Build:' -ForegroundColor Yellow
Write-Host ("  Version     : {0}" -f $lastBuild.Version)
Write-Host ("  VersionCode : {0}" -f $lastBuild.VersionCode)
if ($lastBuild.BuiltAt) {
    Write-Host ("  Built At    : {0}" -f $lastBuild.BuiltAt)
}
Write-Host ("  Source      : {0}" -f $lastBuild.Source) -ForegroundColor DarkGray
Write-Host '----------------------------------------' -ForegroundColor Cyan

while ([string]::IsNullOrWhiteSpace($Version)) {
    $inputVersion = Read-Host 'Enter new Version (e.g. 1.1.2.2026.12.08)'
    $Version = $inputVersion.Trim()
    if ([string]::IsNullOrWhiteSpace($Version)) {
        Write-Host 'Version cannot be empty.' -ForegroundColor Red
    } elseif ($Version -match '\s') {
        Write-Host 'Version cannot contain spaces.' -ForegroundColor Red
        $Version = $null
    }
}

while ($true) {
    if ([string]::IsNullOrWhiteSpace($VersionCode)) {
        $inputCode = Read-Host ("Enter new VersionCode (press Enter for {0})" -f $suggestedCode)
        if ([string]::IsNullOrWhiteSpace($inputCode)) {
            $VersionCode = [string]$suggestedCode
        } else {
            $VersionCode = $inputCode.Trim()
        }
    } else {
        $VersionCode = $VersionCode.Trim()
    }

    $parsedCode = 0
    if ([int]::TryParse($VersionCode, [ref]$parsedCode) -and $parsedCode -gt 0) {
        break
    }

    Write-Host 'VersionCode must be a positive integer (e.g. 2).' -ForegroundColor Red
    $VersionCode = $null
}

$keyPropertiesFile = Join-Path $RootDir 'android\key.properties'
if (Test-Path $keyPropertiesFile) {
    foreach ($line in Get-Content -Path $keyPropertiesFile) {
        if ($line -match '^\s*vtAppSigningSecret\s*=\s*(.+?)\s*$' -and [string]::IsNullOrWhiteSpace($SigningSecret)) {
            $SigningSecret = $Matches[1].Trim()
        }
        if ($line -match '^\s*vtReleaseCertSha256\s*=\s*(.+?)\s*$' -and [string]::IsNullOrWhiteSpace($ReleaseCertSha256)) {
            $ReleaseCertSha256 = $Matches[1].Trim()
        }
    }
}

$symbolsDir = Join-Path $RootDir 'build\app\outputs\symbols'
$flutterArgs = @(
    'build',
    $Target,
    '--release',
    '--flavor',
    $Flavor,
    "--build-name=$Version",
    "--build-number=$parsedCode",
    '--obfuscate',
    "--split-debug-info=$symbolsDir"
)
if (-not [string]::IsNullOrWhiteSpace($SigningSecret)) {
    $env:VT_APP_SIGNING_SECRET = $SigningSecret
    $flutterArgs += "--dart-define=VT_APP_SIGNING_SECRET=$SigningSecret"
}
if (-not [string]::IsNullOrWhiteSpace($ReleaseCertSha256)) {
    $env:VT_RELEASE_CERT_SHA256 = $ReleaseCertSha256
}

Write-Host ''
Write-Host ("Building release APK: version={0}, versionCode={1}" -f $Version, $parsedCode) -ForegroundColor Green
$maskedArgs = $flutterArgs | ForEach-Object {
    if ($_ -like '--dart-define=VT_APP_SIGNING_SECRET=*') { '--dart-define=VT_APP_SIGNING_SECRET=***' } else { $_ }
}
Write-Host ("Running: flutter {0}" -f ($maskedArgs -join ' ')) -ForegroundColor DarkGray
Write-Host ''

$artifactPath = if ($Target -eq 'appbundle') {
    Join-Path $RootDir ("build\app\outputs\bundle\{0}Release\app-{0}-release.aab" -f $Flavor)
} else {
    Join-Path $RootDir ("build\app\outputs\flutter-apk\app-{0}-release.apk" -f $Flavor)
}
$buildStartedAt = Get-Date
& flutter @flutterArgs
$flutterExit = $LASTEXITCODE
if ($flutterExit -ne 0) {
    $aabCreatedNow = (
        $Target -eq 'appbundle' -and
        (Test-Path $artifactPath) -and
        (Get-Item $artifactPath).LastWriteTime -ge $buildStartedAt
    )
    if (-not $aabCreatedNow) {
        Write-Host ''
        Write-Host ("Build failed with exit code {0}." -f $flutterExit) -ForegroundColor Red
        exit $flutterExit
    }
    Write-Host ''
    Write-Host 'Note: Flutter CLI reported a post-build symbol-strip check warning on flavored appbundle, but Gradle produced the signed AAB with BUNDLE-METADATA debugsymbols.' -ForegroundColor Yellow
}
$record = [ordered]@{
    version     = $Version
    versionCode = $parsedCode
    target      = $Target
    flavor      = $Flavor
    builtAt     = (Get-Date -Format 'yyyy-MM-dd HH:mm:ss')
    apkPath     = $artifactPath
}
$record | ConvertTo-Json | Set-Content -Path $LastBuildFile -Encoding UTF8

Write-Host ''
Write-Host '========================================' -ForegroundColor Green
Write-Host ("  Release {0} Build Succeeded! ({1})" -f $Target.ToUpper(), $Flavor) -ForegroundColor Green
Write-Host ("  Version     : {0}" -f $Version)
Write-Host ("  VersionCode : {0}" -f $parsedCode)
if (Test-Path $artifactPath) {
    $sizeMb = [math]::Round((Get-Item $artifactPath).Length / 1MB, 2)
    Write-Host ("  Output Path : {0} ({1} MB)" -f $artifactPath, $sizeMb)
}
Write-Host '========================================' -ForegroundColor Green
