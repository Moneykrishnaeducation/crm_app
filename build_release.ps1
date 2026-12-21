param(
    [ValidateSet("apk", "appbundle")]
    [string]$Target = "apk",
    [string]$SigningSecret = $env:VT_APP_SIGNING_SECRET,
    [string]$ReleaseCertSha256 = $env:VT_RELEASE_CERT_SHA256
)

$ErrorActionPreference = "Stop"
Push-Location $PSScriptRoot
try {
    $argsList = @(
        "build",
        $Target,
        "--release",
        "--obfuscate",
        "--split-debug-info=build/app/outputs/symbols"
    )
    if (-not [string]::IsNullOrWhiteSpace($SigningSecret)) {
        $argsList += "--dart-define=VT_APP_SIGNING_SECRET=$SigningSecret"
    }
    if (-not [string]::IsNullOrWhiteSpace($ReleaseCertSha256)) {
        $env:VT_RELEASE_CERT_SHA256 = $ReleaseCertSha256
    }
    if (-not [string]::IsNullOrWhiteSpace($SigningSecret)) {
        $env:VT_APP_SIGNING_SECRET = $SigningSecret
    }

    Write-Host "Running: flutter $($argsList -join ' ')"
    & flutter @argsList
    if ($LASTEXITCODE -ne 0) {
        exit $LASTEXITCODE
    }
} finally {
    Pop-Location
}
