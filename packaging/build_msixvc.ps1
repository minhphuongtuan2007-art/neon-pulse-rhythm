param(
    [Parameter(Mandatory=$true)][string]$IdentityName,
    [Parameter(Mandatory=$true)][string]$Publisher,
    [Parameter(Mandatory=$true)][string]$PublisherDisplayName,
    [Parameter(Mandatory=$true)][string]$StoreId,
    [string]$Version = "1.9.2.0",
    [string]$DisplayName = "Pulse break 4",
    [switch]$EncryptForStore
)

$ErrorActionPreference = "Stop"

$repo = Split-Path -Parent $PSScriptRoot
$exeSrc = Join-Path $repo "exports\windows\NeonPulse4x4.exe"
$assetsSrc = Join-Path $PSScriptRoot "msixvc\Assets"
$cfgTpl = Join-Path $PSScriptRoot "msixvc\MicrosoftGame.template.config"
$outDir = Join-Path $repo "exports\msixvc"
$stageDir = Join-Path $outDir "stage"
$makePkg = Join-Path $repo "exports\tools\gdk\core_2610\native\bin\makepkg.exe"

if (-not (Test-Path $makePkg)) {
    throw "makepkg.exe not found at $makePkg. Download Microsoft.GDK.Core NuGet into exports\tools\gdk\core_2610 first."
}
if (-not (Test-Path $exeSrc)) {
    throw "Exported executable not found: $exeSrc"
}

if (Test-Path $stageDir) { Remove-Item $stageDir -Recurse -Force }
New-Item -ItemType Directory -Force -Path (Join-Path $stageDir "Assets") | Out-Null
New-Item -ItemType Directory -Force -Path $outDir | Out-Null

# Clean old outputs so the directory only holds the latest build
Get-ChildItem -Path $outDir -File -ErrorAction SilentlyContinue | Remove-Item -Force -ErrorAction SilentlyContinue

Copy-Item $exeSrc (Join-Path $stageDir "PulseBreak4.exe") -Force
Copy-Item (Join-Path $assetsSrc "*.png") (Join-Path $stageDir "Assets") -Force

function Escape-XmlAttr([string]$val) {
    return [System.Security.SecurityElement]::Escape($val)
}

$cfg = Get-Content -Path $cfgTpl -Raw -Encoding UTF8
$cfg = $cfg.Replace("{{IDENTITY_NAME}}", (Escape-XmlAttr $IdentityName))
$cfg = $cfg.Replace("{{PUBLISHER}}", (Escape-XmlAttr $Publisher))
$cfg = $cfg.Replace("{{PUBLISHER_DISPLAY_NAME}}", (Escape-XmlAttr $PublisherDisplayName))
$cfg = $cfg.Replace("{{STORE_ID}}", (Escape-XmlAttr $StoreId))
$cfg = $cfg.Replace("{{VERSION}}", (Escape-XmlAttr $Version))
$cfg = $cfg.Replace("{{DISPLAY_NAME}}", (Escape-XmlAttr $DisplayName))

$cfgOut = Join-Path $stageDir "MicrosoftGame.config"
$utf8NoBom = New-Object System.Text.UTF8Encoding($false)
[System.IO.File]::WriteAllText($cfgOut, $cfg, $utf8NoBom)

$layoutXml = Join-Path $outDir "layout.xml"
Write-Host "[INFO] Running makepkg genmap..."
& $makePkg genmap /f $layoutXml /d $stageDir
if ($LASTEXITCODE -ne 0) {
    throw "makepkg genmap failed with exit code $LASTEXITCODE"
}

Write-Host "[INFO] Running makepkg pack /pc..."
$packArgs = @("pack", "/pc", "/f", $layoutXml, "/d", $stageDir, "/pd", $outDir)
if ($EncryptForStore) {
    $packArgs += "/l"
}
& $makePkg @packArgs
if ($LASTEXITCODE -ne 0) {
    throw "makepkg pack failed with exit code $LASTEXITCODE"
}

Write-Host "[OK] Output files in $outDir :"
Get-ChildItem -Path $outDir -File | ForEach-Object {
    Write-Host ("  {0} ({1} MB)" -f $_.Name, [Math]::Round($_.Length / 1MB, 2))
}
