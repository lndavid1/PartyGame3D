#Requires -Version 5.1
<#
.SYNOPSIS
    Full release pipeline for Party Royale 3D:
    [1/6] Godot headless import & script/resource validation
    [2/6] Export single-file builds/LATEST_PartyGame.exe (embed_pck=true)
    [3/6] Automated EXE boot smoke-test (--quit-after 120, scan for 0 boot/script/resource errors)
    [4/6] Git commit (if -CommitMsg provided and changes exist)
    [5/6] Git push to origin/main (if -PushGitHub or remote origin exists)
    [6/6] Upload builds/LATEST_PartyGame.exe to GitHub Release tag 'latest'
#>
param(
    [string]$CommitMsg = "",
    [switch]$PushGitHub,
    [switch]$SkipRelease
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

function Find-GhExe {
    $c = Get-Command gh -ErrorAction SilentlyContinue
    if ($c) { return $c.Source }
    if (Test-Path "C:\Program Files\GitHub CLI\gh.exe") { return "C:\Program Files\GitHub CLI\gh.exe" }
    return $null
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

# ==============================================================================
# [1/6] Headless import & validation
# ==============================================================================
Write-Host "`n[1/6] Running headless import & script check..." -ForegroundColor Yellow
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

# ==============================================================================
# [2/6] Export single-file Windows Desktop executable
# ==============================================================================
Write-Host "`n[2/6] Exporting builds/LATEST_PartyGame.exe..." -ForegroundColor Yellow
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

# ==============================================================================
# [3/6] Automated Exported EXE Boot Smoke-Test
# ==============================================================================
Write-Host "`n[3/6] Running automated EXE boot smoke-test (120 frames)..." -ForegroundColor Yellow
$smokeLog = Join-Path $buildsDir "smoke_test.log"
if (Test-Path $smokeLog) { Remove-Item $smokeLog -Force }

$smokeProc = Start-Process -FilePath $outExe -ArgumentList @("--verbose", "--quit-after", "120", "--log-file", "`"$smokeLog`"") -Wait -PassThru
$smokeText = ""
if (Test-Path $smokeLog) {
    $smokeText = Get-Content $smokeLog -Raw -ErrorAction SilentlyContinue
}

if ($smokeProc.ExitCode -ne 0) {
    Write-Host $smokeText -ForegroundColor Red
    throw "EXE smoke-test crashed with exit code $($smokeProc.ExitCode)!"
}

$errorMatches = Select-String -InputObject $smokeText -Pattern "SCRIPT ERROR:|Parse Error:|Failed loading resource|Can't load dependency|File not found|ERROR:" -AllMatches
if ($errorMatches) {
    Write-Host "  FAILED! Detected runtime errors during EXE boot:" -ForegroundColor Red
    ($smokeText -split "`r?`n") | Where-Object { $_ -match "SCRIPT ERROR:|Parse Error:|Failed loading resource|Can't load dependency|File not found|ERROR:" } | ForEach-Object {
        Write-Host "    $_" -ForegroundColor Red
    }
    throw "Exported EXE boot smoke-test FAILED! Fix errors before pushing."
}

Remove-Item $smokeLog -Force -ErrorAction SilentlyContinue
Write-Host "  OK: Exported EXE booted 120 frames cleanly with 0 script/resource errors!" -ForegroundColor Green

# ==============================================================================
# [4/6] Git Commit
# ==============================================================================
$commitHash = ""
if ($CommitMsg -ne "") {
    Write-Host "`n[4/6] Committing changes to Git..." -ForegroundColor Yellow
    & git add -A
    $status = & git status --porcelain
    if ($status) {
        & git commit -m $CommitMsg
        $commitHash = (& git rev-parse --short HEAD).Trim()
        Write-Host "  OK: Committed as $commitHash" -ForegroundColor Green
    } else {
        $commitHash = (& git rev-parse --short HEAD).Trim()
        Write-Host "  INFO: No source changes to commit (HEAD: $commitHash)." -ForegroundColor DarkYellow
    }
} else {
    Write-Host "`n[4/6] Skipping Git commit (no -CommitMsg specified)." -ForegroundColor DarkYellow
}

# ==============================================================================
# [5/6] Git Push to GitHub (origin/main)
# ==============================================================================
$prevPref = $ErrorActionPreference
$ErrorActionPreference = "Continue"
$originUrl = (& git remote get-url origin 2>$null)
$hasOrigin = ($LASTEXITCODE -eq 0 -and -not [string]::IsNullOrWhiteSpace($originUrl))
$ErrorActionPreference = $prevPref

$shouldPush = $PushGitHub.IsPresent -or $hasOrigin
if ($shouldPush) {
    Write-Host "`n[5/6] Pushing source code to GitHub (origin/main)..." -ForegroundColor Yellow
    if (-not $hasOrigin) {
        Write-Host "  SKIP: Remote 'origin' chua duoc cau hinh." -ForegroundColor DarkYellow
        Write-Host "  -> Hay dang nhap 'gh auth login' va chay 'scripts/connect_github.ps1' de ket noi GitHub." -ForegroundColor Cyan
    } else {
        & git push -u origin main
        Write-Host "  OK: Pushed to $originUrl (branch: main)" -ForegroundColor Green
    }
} else {
    Write-Host "`n[5/6] Skipping Git push." -ForegroundColor DarkYellow
}

# ==============================================================================
# [6/6] Upload LATEST_PartyGame.exe to GitHub Releases (tag: latest)
# ==============================================================================
if ($SkipRelease.IsPresent) {
    Write-Host "`n[6/6] Skipping GitHub Release upload (-SkipRelease)." -ForegroundColor DarkYellow
} elseif (-not $hasOrigin) {
    Write-Host "`n[6/6] Skipping GitHub Release upload (no remote 'origin')." -ForegroundColor DarkYellow
} else {
    Write-Host "`n[6/6] Uploading builds/LATEST_PartyGame.exe to GitHub Release (tag: latest)..." -ForegroundColor Yellow
    $ghExe = Find-GhExe
    if (-not $ghExe) {
        Write-Host "  SKIP: GitHub CLI (gh) not found. Run scripts/setup_env.ps1." -ForegroundColor DarkYellow
    } else {
        $prevPref = $ErrorActionPreference
        $ErrorActionPreference = "Continue"
        & $ghExe auth status 2>&1 | Out-Null
        $ghAuthOk = ($LASTEXITCODE -eq 0)
        $ErrorActionPreference = $prevPref

        if (-not $ghAuthOk) {
            Write-Host "  SKIP: GitHub CLI chua dang nhap. Chay 'gh auth login' de tu dong upload Release." -ForegroundColor DarkYellow
        } else {
            $noteMsg = if ($CommitMsg -ne "") { $CommitMsg } else { "Auto release build" }
            $timestamp = Get-Date -Format "yyyy-MM-dd HH:mm"

            $prevPref = $ErrorActionPreference
            $ErrorActionPreference = "Continue"
            & $ghExe release view latest 2>&1 | Out-Null
            $releaseExists = ($LASTEXITCODE -eq 0)
            $ErrorActionPreference = $prevPref

            if (-not $releaseExists) {
                & $ghExe release create latest $outExe --title "Latest Playable Build" --notes "Cap nhat luc ${timestamp}: $noteMsg"
            } else {
                & $ghExe release upload latest $outExe --clobber
                & $ghExe release edit latest --notes "Cap nhat luc ${timestamp}: $noteMsg"
            }

            $repoUrl = (& $ghExe repo view --json url -q .url).Trim()
            $directUrl = "$repoUrl/releases/download/latest/LATEST_PartyGame.exe"
            Write-Host "  OK: Uploaded to GitHub Releases!" -ForegroundColor Green
            Write-Host "  Direct Download URL: $directUrl" -ForegroundColor Cyan
        }
    }
}

Write-Host "`nBUILD PIPELINE COMPLETE: $outExe ($sizeMB MB)" -ForegroundColor Green
