#Requires -Version 5.1
<#
.SYNOPSIS
    Checks and installs Windows development tools for Party Royale 3D:
    Git, GitHub CLI (gh) + Auth status, uv/uvx, Blender, Godot 4 + Export Templates, mcp-for-blender.
#>

$ErrorActionPreference = "Stop"
$ProjectRoot = Split-Path -Parent $PSScriptRoot

Write-Host "=====================================================" -ForegroundColor Cyan
Write-Host "  PARTY ROYALE 3D - ENVIRONMENT SETUP & CHECK" -ForegroundColor Cyan
Write-Host "=====================================================" -ForegroundColor Cyan

# 1. Check Git
Write-Host "`n[1/6] Checking Git..." -ForegroundColor Yellow
$gitCmd = Get-Command git -ErrorAction SilentlyContinue
if ($gitCmd) {
    $gitVer = (& git --version)
    Write-Host "  OK: $gitVer ($($gitCmd.Source))" -ForegroundColor Green
} else {
    Write-Host "  MISSING: git not found. Trying winget install..." -ForegroundColor DarkYellow
    $winget = Get-Command winget -ErrorAction SilentlyContinue
    if ($winget) {
        & winget install --id Git.Git -e --accept-source-agreements --accept-package-agreements
    } else {
        Write-Host "  ERROR: Please install Git for Windows manually." -ForegroundColor Red
    }
}

# 2. Check GitHub CLI (gh) + Auth Status
Write-Host "`n[2/6] Checking GitHub CLI (gh)..." -ForegroundColor Yellow
$ghExe = $null
$ghCmd = Get-Command gh -ErrorAction SilentlyContinue
if ($ghCmd) {
    $ghExe = $ghCmd.Source
} elseif (Test-Path "C:\Program Files\GitHub CLI\gh.exe") {
    $ghExe = "C:\Program Files\GitHub CLI\gh.exe"
}

if (-not $ghExe) {
    Write-Host "  MISSING: gh not found. Installing via winget (GitHub.cli)..." -ForegroundColor Yellow
    $winget = Get-Command winget -ErrorAction SilentlyContinue
    if ($winget) {
        & winget install --id GitHub.cli -e --accept-source-agreements --accept-package-agreements
        if (Test-Path "C:\Program Files\GitHub CLI\gh.exe") {
            $ghExe = "C:\Program Files\GitHub CLI\gh.exe"
        } else {
            $ghCmd = Get-Command gh -ErrorAction SilentlyContinue
            if ($ghCmd) { $ghExe = $ghCmd.Source }
        }
    }
}

$ghLoggedIn = $false
if ($ghExe) {
    $ghVer = (& $ghExe --version | Select-Object -First 1)
    Write-Host "  OK: $ghVer ($ghExe)" -ForegroundColor Green
    $prevPref = $ErrorActionPreference
    $ErrorActionPreference = "Continue"
    $authOut = & $ghExe auth status 2>&1
    $authExit = $LASTEXITCODE
    $ErrorActionPreference = $prevPref
    if ($authExit -eq 0) {
        $ghLoggedIn = $true
        Write-Host "  OK: GitHub CLI authenticated!" -ForegroundColor Green
    } else {
        Write-Host "  WARN: GitHub CLI chua dang nhap!" -ForegroundColor DarkYellow
        Write-Host "  -> Hay chay 1 lenh: gh auth login" -ForegroundColor Cyan
        Write-Host "     (Chon: GitHub.com -> HTTPS -> Login with a web browser)" -ForegroundColor Cyan
        Write-Host "  -> Sau do chay: powershell -ExecutionPolicy Bypass -File scripts/connect_github.ps1" -ForegroundColor Cyan
    }
} else {
    Write-Host "  WARN: Could not install/locate gh automatically. Run: winget install --id GitHub.cli -e" -ForegroundColor DarkYellow
}

# 3. Check uv / uvx
Write-Host "`n[3/6] Checking uv / uvx..." -ForegroundColor Yellow
$uvCmd = Get-Command uv -ErrorAction SilentlyContinue
$uvxCmd = Get-Command uvx -ErrorAction SilentlyContinue
if (-not $uvCmd) {
    $fallbackUv = @(
        "$env:USERPROFILE\.local\bin\uv.exe",
        "$env:USERPROFILE\.cargo\bin\uv.exe"
    ) | Where-Object { Test-Path $_ } | Select-Object -First 1
    if ($fallbackUv) {
        $uvCmd = Get-Item $fallbackUv
        $uvxPath = Join-Path (Split-Path $fallbackUv -Parent) "uvx.exe"
        if (Test-Path $uvxPath) { $uvxCmd = Get-Item $uvxPath }
    }
}
if ($uvCmd) {
    $uvPath = if ($uvCmd.Source) { $uvCmd.Source } else { $uvCmd.FullName }
    Write-Host "  OK: uv found at $uvPath" -ForegroundColor Green
} else {
    Write-Host "  WARN: uv/uvx not found. Install via: powershell -ExecutionPolicy ByPass -c `"irm https://astral.sh/uv/install.ps1 | iex`"" -ForegroundColor DarkYellow
}

# 4. Check Blender
Write-Host "`n[4/6] Checking Blender..." -ForegroundColor Yellow
$blenderExe = $null
$blenderCmd = Get-Command blender -ErrorAction SilentlyContinue
if ($blenderCmd) {
    $blenderExe = $blenderCmd.Source
} else {
    $blenderDirs = Get-ChildItem "C:\Program Files\Blender Foundation" -Directory -ErrorAction SilentlyContinue | Sort-Object Name -Descending
    foreach ($dir in $blenderDirs) {
        $candidate = Join-Path $dir.FullName "blender.exe"
        if (Test-Path $candidate) {
            $blenderExe = $candidate
            break
        }
    }
}

if ($blenderExe) {
    $blenderVer = (& $blenderExe --version | Select-Object -First 1)
    Write-Host "  OK: $blenderVer ($blenderExe)" -ForegroundColor Green
} else {
    Write-Host "  MISSING: Blender not found. Please install Blender 4.x/5.x." -ForegroundColor Red
}

# 5. Check Godot 4
Write-Host "`n[5/6] Checking Godot 4..." -ForegroundColor Yellow
$godotExe = $null

$localGodot = Get-ChildItem (Join-Path $ProjectRoot "tools\godot") -Filter "*console.exe" -ErrorAction SilentlyContinue | Select-Object -First 1
if (-not $localGodot) {
    $localGodot = Get-ChildItem (Join-Path $ProjectRoot "tools\godot") -Filter "Godot*.exe" -ErrorAction SilentlyContinue | Select-Object -First 1
}
if ($localGodot) { $godotExe = $localGodot.FullName }

if (-not $godotExe) {
    foreach ($name in @("godot4", "godot", "godot_console")) {
        $c = Get-Command $name -ErrorAction SilentlyContinue
        if ($c) { $godotExe = $c.Source; break }
    }
}

if (-not $godotExe) {
    $candidates = @("C:\Godot\Godot_console.exe", "C:\Godot\Godot.exe")
    $pfGodot = Get-ChildItem "C:\Program Files\Godot*" -Filter "Godot*.exe" -Recurse -ErrorAction SilentlyContinue | Select-Object -ExpandProperty FullName
    if ($pfGodot) { $candidates += $pfGodot }
    foreach ($c in $candidates) {
        if (Test-Path $c) { $godotExe = $c; break }
    }
}

if (-not $godotExe) {
    Write-Host "  Godot 4 not found locally. Querying GitHub Releases API..." -ForegroundColor Yellow
    [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
    $headers = @{ "User-Agent" = "PartyGameSetupScript" }
    $release = Invoke-RestMethod -Uri "https://api.github.com/repos/godotengine/godot/releases/latest" -Headers $headers
    $winAsset = $release.assets | Where-Object { $_.name -like "*_win64.exe.zip" } | Select-Object -First 1
    if (-not $winAsset) {
        throw "Could not find win64.exe.zip in latest Godot release $($release.tag_name)"
    }
    $godotDir = Join-Path $ProjectRoot "tools\godot"
    New-Item -ItemType Directory -Force -Path $godotDir | Out-Null
    $zipPath = Join-Path $godotDir $winAsset.name
    Write-Host "  Downloading $($winAsset.name)..." -ForegroundColor Cyan
    Invoke-WebRequest -Uri $winAsset.browser_download_url -OutFile $zipPath -UseBasicParsing
    Expand-Archive -Path $zipPath -DestinationPath $godotDir -Force
    Remove-Item $zipPath -Force
    $extracted = Get-ChildItem $godotDir -Filter "*console.exe" | Select-Object -First 1
    if (-not $extracted) {
        $extracted = Get-ChildItem $godotDir -Filter "Godot*.exe" | Select-Object -First 1
    }
    $godotExe = $extracted.FullName
}

$rawGodotVer = ""
try {
    $verOut = (& $godotExe --version 2>&1 | Out-String).Trim()
    if ($verOut -match '\d+\.\d+') { $rawGodotVer = $verOut }
} catch {}
if ([string]::IsNullOrWhiteSpace($rawGodotVer)) {
    $vi = (Get-Item $godotExe).VersionInfo
    $rawGodotVer = $vi.ProductVersion.Trim()
}
Write-Host "  OK: Godot $rawGodotVer ($godotExe)" -ForegroundColor Green

$verParts = $rawGodotVer -split '\.'
$flavorIdx = -1
for ($i = 0; $i -lt $verParts.Length; $i++) {
    if ($verParts[$i] -match '^(stable|rc\d*|beta\d*|dev\d*)$') {
        $flavorIdx = $i
        break
    }
}
if ($flavorIdx -lt 2) { throw "Unable to parse Godot version string: $rawGodotVer" }
$numVer = ($verParts[0..($flavorIdx - 1)] -join '.')
$flavor = $verParts[$flavorIdx]
$templateFolderName = "$numVer.$flavor"
$githubTag = "$numVer-$flavor"

# 6. Check Export Templates
Write-Host "`n[6/6] Checking Godot Export Templates ($templateFolderName)..." -ForegroundColor Yellow
$templateDir = Join-Path $env:APPDATA "Godot\export_templates\$templateFolderName"
$winReleaseTpl = Join-Path $templateDir "windows_release_x86_64.exe"

if (Test-Path $winReleaseTpl) {
    Write-Host "  OK: Export template found at $winReleaseTpl" -ForegroundColor Green
} else {
    Write-Host "  MISSING: $winReleaseTpl not found. Downloading matching .tpz for $githubTag..." -ForegroundColor Yellow
    [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
    $tpzUrl = "https://github.com/godotengine/godot/releases/download/$githubTag/Godot_v${githubTag}_export_templates.tpz"
    $tempZip = Join-Path $env:TEMP "Godot_v${githubTag}_export_templates.zip"
    $tempExtract = Join-Path $env:TEMP "godot_tpl_extract_$githubTag"

    Invoke-WebRequest -Uri $tpzUrl -OutFile $tempZip -UseBasicParsing
    if (Test-Path $tempExtract) { Remove-Item $tempExtract -Recurse -Force }
    Expand-Archive -Path $tempZip -DestinationPath $tempExtract -Force

    New-Item -ItemType Directory -Force -Path $templateDir | Out-Null
    $innerTemplates = Join-Path $tempExtract "templates"
    if (Test-Path $innerTemplates) {
        Copy-Item -Path (Join-Path $innerTemplates "*") -Destination $templateDir -Recurse -Force
    } else {
        Copy-Item -Path (Join-Path $tempExtract "*") -Destination $templateDir -Recurse -Force
    }

    Remove-Item $tempZip -Force -ErrorAction SilentlyContinue
    Remove-Item $tempExtract -Recurse -Force -ErrorAction SilentlyContinue

    if (Test-Path $winReleaseTpl) {
        Write-Host "  OK: Export templates installed to $templateDir" -ForegroundColor Green
    } else {
        throw "Export template installation failed: $winReleaseTpl still missing."
    }
}

# Bonus: mcp-for-blender
Write-Host "`n[Bonus] Checking mcp-for-blender..." -ForegroundColor Yellow
if ($uvxCmd) {
    try {
        $uvxBin = if ($uvxCmd.Source) { $uvxCmd.Source } else { $uvxCmd.FullName }
        & $uvxBin mcp-for-blender install-addon
        Write-Host "  OK: mcp-for-blender addon check/install completed." -ForegroundColor Green
    } catch {
        Write-Host "  WARN: mcp-for-blender install-addon returned error: $_" -ForegroundColor DarkYellow
    }
} else {
    Write-Host "  SKIP: uvx not installed; skipping mcp-for-blender addon auto-install." -ForegroundColor DarkYellow
}

Write-Host "`n=====================================================" -ForegroundColor Cyan
Write-Host "  ENVIRONMENT CHECK COMPLETE" -ForegroundColor Green
Write-Host "  Godot   : $rawGodotVer ($godotExe)"
Write-Host "  Blender : $blenderExe"
Write-Host "  GitHub  : $(if ($ghExe) { if ($ghLoggedIn) { 'Authenticated' } else { 'Installed (Not logged in)' } } else { 'Not installed' })"
Write-Host "  Template: $templateDir"
Write-Host "=====================================================" -ForegroundColor Cyan
