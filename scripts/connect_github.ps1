#Requires -Version 5.1
<#
.SYNOPSIS
    Creates a GitHub repository and connects it as remote 'origin' for Party Royale 3D.
    Run this once right after 'gh auth login'.
.EXAMPLE
    powershell -ExecutionPolicy Bypass -File scripts/connect_github.ps1 -RepoName PartyGame3D -Visibility public
#>
param(
    [string]$RepoName = "PartyGame3D",
    [ValidateSet("public", "private")]
    [string]$Visibility = "public"
)

$ErrorActionPreference = "Stop"
$ProjectRoot = Split-Path -Parent $PSScriptRoot
Set-Location $ProjectRoot

function Find-GhExe {
    $c = Get-Command gh -ErrorAction SilentlyContinue
    if ($c) { return $c.Source }
    if (Test-Path "C:\Program Files\GitHub CLI\gh.exe") { return "C:\Program Files\GitHub CLI\gh.exe" }
    throw "GitHub CLI (gh) not found. Run scripts/setup_env.ps1 first."
}

$ghExe = Find-GhExe

# Verify GitHub authentication
$prevPref = $ErrorActionPreference
$ErrorActionPreference = "Continue"
& $ghExe auth status 2>&1 | Out-Null
$authOk = ($LASTEXITCODE -eq 0)
$ErrorActionPreference = $prevPref

if (-not $authOk) {
    Write-Host "Ban chua dang nhap GitHub CLI!" -ForegroundColor Red
    Write-Host "Hay chay lenh sau roi chay lai script nay:" -ForegroundColor Yellow
    Write-Host "  `"$ghExe`" auth login" -ForegroundColor Cyan
    exit 1
}

# Ensure branch is 'main'
& git branch -M main

# Check existing origin
$prevPref = $ErrorActionPreference
$ErrorActionPreference = "Continue"
$existingOrigin = (& git remote get-url origin 2>$null)
$hasOrigin = ($LASTEXITCODE -eq 0 -and -not [string]::IsNullOrWhiteSpace($existingOrigin))
$ErrorActionPreference = $prevPref

if ($hasOrigin) {
    Write-Host "Remote 'origin' da ton tai: $existingOrigin" -ForegroundColor Green
    & git push -u origin main
} else {
    Write-Host "Dang tao GitHub repository '$RepoName' ($Visibility) va push nhanh main..." -ForegroundColor Cyan
    & $ghExe repo create $RepoName "--$Visibility" --source=. --remote=origin --push
}

$repoUrl = (& $ghExe repo view --json url -q .url).Trim()
Write-Host "`nDA KET NOI GITHUB THANH CONG!" -ForegroundColor Green
Write-Host "  Repository URL : $repoUrl" -ForegroundColor Cyan
Write-Host "  (De doi sang Private sau nay: gh repo edit --visibility private --accept-visibility-change-consequences)" -ForegroundColor DarkGray

# If LATEST_PartyGame.exe already exists, upload initial release too
$exePath = Join-Path $ProjectRoot "builds\LATEST_PartyGame.exe"
if (Test-Path $exePath) {
    Write-Host "`nDang upload ban builds/LATEST_PartyGame.exe dau tien len GitHub Releases (tag: latest)..." -ForegroundColor Yellow
    $prevPref = $ErrorActionPreference
    $ErrorActionPreference = "Continue"
    & $ghExe release view latest 2>&1 | Out-Null
    $hasRelease = ($LASTEXITCODE -eq 0)
    $ErrorActionPreference = $prevPref

    if (-not $hasRelease) {
        & $ghExe release create latest $exePath --title "Latest Playable Build" --notes "Initial playable build"
    } else {
        & $ghExe release upload latest $exePath --clobber
    }
    Write-Host "  Link tai truc tiep: $repoUrl/releases/download/latest/LATEST_PartyGame.exe" -ForegroundColor Green
}
