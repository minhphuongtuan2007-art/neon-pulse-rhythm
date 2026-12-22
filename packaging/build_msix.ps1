param(
    [Parameter(Mandatory=$true)][string]$IdentityName,
    [Parameter(Mandatory=$true)][string]$Publisher,
    [Parameter(Mandatory=$true)][string]$PublisherDisplayName,
    [string]$Version = "1.9.1.0",
    [string]$DisplayName = "pulse break 4*4"
)

$ErrorActionPreference = "Stop"

$repo = Split-Path -Parent $PSScriptRoot
$exeSrc = Join-Path $repo "exports\windows\NeonPulse4x4.exe"
$assetsSrc = Join-Path $PSScriptRoot "msix\Assets"
$manifestTpl = Join-Path $PSScriptRoot "msix\AppxManifest.template.xml"
$outDir = Join-Path $repo "exports\msix"
$stageDir = Join-Path $outDir "stage"
$sdkDir = Join-Path $repo "exports\tools\sdk"

if (-not (Test-Path $exeSrc)) {
    throw "Exported executable not found: $exeSrc. Run Godot Windows Desktop export first."
}
if (-not (Test-Path $assetsSrc)) {
    throw "MSIX Assets directory not found: $assetsSrc"
}

function Find-MakeAppx {
    $cmd = Get-Command "makeappx.exe" -ErrorAction SilentlyContinue
    if ($cmd) { return $cmd.Source }
    $roots = @(
        "C:\Program Files (x86)\Windows Kits\10\bin",
        $sdkDir
    )
    foreach ($r in $roots) {
        if (Test-Path $r) {
            $hit = Get-ChildItem -Path $r -Filter "makeappx.exe" -Recurse -ErrorAction SilentlyContinue |
                Where-Object { $_.FullName -match "\\x64\\" } |
                Sort-Object FullName -Descending |
                Select-Object -First 1
            if ($hit) { return $hit.FullName }
        }
    }
    return $null
}

$makeAppx = Find-MakeAppx
if (-not $makeAppx) {
    Write-Host "[INFO] makeappx.exe not found; downloading Microsoft.Windows.SDK.BuildTools NuGet package..."
    New-Item -ItemType Directory -Force -Path $sdkDir | Out-Null
    $idx = Invoke-RestMethod -Uri "https://api.nuget.org/v3-flatcontainer/microsoft.windows.sdk.buildtools/index.json"
    $latest = $idx.versions | Where-Object { $_ -notmatch "-" } | Select-Object -Last 1
    $nupkg = Join-Path $sdkDir "sdk.buildtools.$latest.nupkg"
    $zipPath = Join-Path $sdkDir "sdk.buildtools.$latest.zip"
    $extractDir = Join-Path $sdkDir "pkg_$latest"
    $url = "https://api.nuget.org/v3-flatcontainer/microsoft.windows.sdk.buildtools/$latest/microsoft.windows.sdk.buildtools.$latest.nupkg"
    Write-Host "[INFO] Fetching $url"
    Invoke-WebRequest -Uri $url -OutFile $nupkg
    if (Test-Path $zipPath) { Remove-Item $zipPath -Force }
    Move-Item $nupkg $zipPath -Force
    if (Test-Path $extractDir) { Remove-Item $extractDir -Recurse -Force }
    Expand-Archive -Path $zipPath -DestinationPath $extractDir -Force
    Remove-Item $zipPath -Force -ErrorAction SilentlyContinue
    $makeAppx = Find-MakeAppx
    if (-not $makeAppx) {
        throw "Failed to locate makeappx.exe after downloading Microsoft.Windows.SDK.BuildTools."
    }
}

Write-Host "[OK] Using makeappx.exe: $makeAppx"
$makePri = Join-Path (Split-Path -Parent $makeAppx) "makepri.exe"
$hasMakePri = Test-Path $makePri
if ($hasMakePri) {
    Write-Host "[OK] Using makepri.exe: $makePri"
} else {
    Write-Host "[WARN] makepri.exe not found; staging base unqualified PNG assets only."
}

if (Test-Path $stageDir) { Remove-Item $stageDir -Recurse -Force }
New-Item -ItemType Directory -Force -Path (Join-Path $stageDir "Assets") | Out-Null
New-Item -ItemType Directory -Force -Path $outDir | Out-Null

Copy-Item $exeSrc (Join-Path $stageDir "PulseBreak4x4.exe") -Force
if ($hasMakePri) {
    Copy-Item (Join-Path $assetsSrc "*.png") (Join-Path $stageDir "Assets") -Force
} else {
    foreach ($basePng in @("StoreLogo.png", "Square44x44Logo.png", "Square150x150Logo.png", "Wide310x150Logo.png", "SplashScreen.png")) {
        Copy-Item (Join-Path $assetsSrc $basePng) (Join-Path $stageDir "Assets\$basePng") -Force
    }
}

function Escape-XmlAttr([string]$val) {
    return [System.Security.SecurityElement]::Escape($val)
}

$manifest = Get-Content -Path $manifestTpl -Raw -Encoding UTF8
$manifest = $manifest.Replace("{{IDENTITY_NAME}}", (Escape-XmlAttr $IdentityName))
$manifest = $manifest.Replace("{{PUBLISHER}}", (Escape-XmlAttr $Publisher))
$manifest = $manifest.Replace("{{PUBLISHER_DISPLAY_NAME}}", (Escape-XmlAttr $PublisherDisplayName))
$manifest = $manifest.Replace("{{VERSION}}", (Escape-XmlAttr $Version))
$manifest = $manifest.Replace("{{DISPLAY_NAME}}", (Escape-XmlAttr $DisplayName))

$manifestOut = Join-Path $stageDir "AppxManifest.xml"
$utf8NoBom = New-Object System.Text.UTF8Encoding($false)
[System.IO.File]::WriteAllText($manifestOut, $manifest, $utf8NoBom)

if ($hasMakePri) {
    $priCfg = Join-Path $outDir "priconfig.xml"
    $priOut = Join-Path $stageDir "resources.pri"
    if (Test-Path $priCfg) { Remove-Item $priCfg -Force }
    if (Test-Path $priOut) { Remove-Item $priOut -Force }
    & $makePri createconfig /cf $priCfg /dq en-US /o
    if ($LASTEXITCODE -ne 0) {
        throw "makepri createconfig failed with exit code $LASTEXITCODE"
    }
    & $makePri new /pr $stageDir /cf $priCfg /mn $manifestOut /of $priOut /o
    if ($LASTEXITCODE -ne 0) {
        throw "makepri new failed with exit code $LASTEXITCODE"
    }
    Write-Host "[OK] Generated resources.pri"
}

$msixPath = Join-Path $outDir "PulseBreak4x4_${Version}_x64.msix"
if (Test-Path $msixPath) { Remove-Item $msixPath -Force }

& $makeAppx pack /o /d $stageDir /p $msixPath
if ($LASTEXITCODE -ne 0) {
    throw "makeappx pack failed with exit code $LASTEXITCODE"
}

$sizeMb = [Math]::Round(((Get-Item $msixPath).Length / 1MB), 2)
Write-Host "[OK] Built MSIX package: $msixPath ($sizeMb MB)"
