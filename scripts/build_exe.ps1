#Requires -Version 5.1
<#
.SYNOPSIS
    Validates GDScript/resources via headless Godot import, builds single-file
    builds/LATEST_PartyGame.exe, and optionally commits changes to Git.
#>
param(
    [string]$CommitMsg = ""
)

$ErrorActionPreference = "Stop"
$ProjectRoot = Split-Path -Parent $PSScriptRoot
Set-Location $ProjectRoot

function Find-GodotExe {
    $localConsole = Get-ChildItem (Join-Path $ProjectRoot "tools\godot") -Filter "*console.exe" -ErrorAction SilentlyContinue | Select-Object -First 1
    if ($localConsole) { return $localConsole.FullName }
    $localAny = Get-ChildItem (Join-Path $ProjectRoot "tools\godot") -Filter "Godot*.exe" -ErrorAction SilentlyContinue | Select-Object -First 1
    if ($localAny) { return $localAny.FullName }

    foreach ($name in @("godot4", "godot", "godot_console")) {
        $c = Get-Command $name -ErrorAction SilentlyContinue
        if ($c) { return $c.Source }
    }

    foreach ($p in @("C:\Godot\Godot_console.exe", "C:\Godot\Godot.exe")) {
        if (Test-Path $p) { return $p }
    }

    $pf = Get-ChildItem "C:\Program Files\Godot*" -Filter "Godot*.exe" -Recurse -ErrorAction SilentlyContinue | Select-Object -First 1
    if ($pf) { return $pf.FullName }

    throw "Godot 4 executable not found. Run scripts/setup_env.ps1 first."
}

function Invoke-GodotHeadless {
    param(
        [string]$GodotExe,
        [string[]]$ArgsList,
        [string]$LogFile
    )
    if (Test-Path $LogFile) { Remove-Item $LogFile -Force }
    $fullArgs = @("--headless", "--path", "`"$ProjectRoot`"", "--log-file", "`"$LogFile`"") + $ArgsList
    $proc = Start-Process -FilePath $GodotExe -ArgumentList $fullArgs -Wait -PassThru -NoNewWindow
    $logText = ""
    if (Test-Path $LogFile) {
        $logText = Get-Content $LogFile -Raw -ErrorAction SilentlyContinue
    }
    return @{
        ExitCode = $proc.ExitCode
        LogText  = $logText
    }
}

$godotExe = Find-GodotExe
Write-Host "Using Godot: $godotExe" -ForegroundColor Cyan

# Step 1: Headless import & validation
Write-Host "`n[1/3] Running headless import & script check..." -ForegroundColor Yellow
$importLog = Join-Path $ProjectRoot "godot_import.log"
$resImport = Invoke-GodotHeadless -GodotExe $godotExe -ArgsList @("--import", "--quit") -LogFile $importLog
if ($resImport.LogText) {
    Write-Host $resImport.LogText
}
Remove-Item $importLog -Force -ErrorAction SilentlyContinue

if ($resImport.ExitCode -ne 0) {
    throw "Godot headless import failed with exit code $($resImport.ExitCode)"
}
if ($resImport.LogText -match "SCRIPT ERROR:|Parse Error:|Failed loading resource|ERROR:.*res://") {
    throw "Detected GDScript or resource errors during import!"
}
Write-Host "  OK: 0 GDScript / resource errors." -ForegroundColor Green

# Step 2: Export single-file Windows Desktop executable
Write-Host "`n[2/3] Exporting builds/LATEST_PartyGame.exe..." -ForegroundColor Yellow
$buildsDir = Join-Path $ProjectRoot "builds"
New-Item -ItemType Directory -Force -Path $buildsDir | Out-Null
$outExe = Join-Path $buildsDir "LATEST_PartyGame.exe"
if (Test-Path $outExe) {
    Remove-Item $outExe -Force
}

$exportLog = Join-Path $ProjectRoot "godot_export.log"
$resExport = Invoke-GodotHeadless -GodotExe $godotExe -ArgsList @("--export-release", "`"Windows Desktop`"", "`"$outExe`"") -LogFile $exportLog
if ($resExport.LogText) {
    Write-Host $resExport.LogText
}
Remove-Item $exportLog -Force -ErrorAction SilentlyContinue

if ($resExport.ExitCode -ne 0 -or -not (Test-Path $outExe)) {
    throw "Godot export failed (exit code $($resExport.ExitCode)) or $outExe was not created."
}

$fileInfo = Get-Item $outExe
$sizeMB = [Math]::Round($fileInfo.Length / 1MB, 2)
Write-Host "  OK: Exported $outExe ($sizeMB MB)" -ForegroundColor Green

# Step 3: Optional Git commit
if ($CommitMsg -ne "") {
    Write-Host "`n[3/3] Committing changes to Git..." -ForegroundColor Yellow
    & git add -A
    $status = & git status --porcelain
    if ($status) {
        & git commit -m $CommitMsg
        $hash = (& git rev-parse --short HEAD).Trim()
        Write-Host "  OK: Committed as $hash" -ForegroundColor Green
    } else {
        Write-Host "  INFO: No changes to commit." -ForegroundColor DarkYellow
    }
} else {
    Write-Host "`n[3/3] Skipping Git commit (no -CommitMsg specified)." -ForegroundColor DarkYellow
}

Write-Host "`nBUILD SUCCEEDED: $outExe ($sizeMB MB)" -ForegroundColor Green
