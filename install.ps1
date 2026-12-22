# ==============================================================================
# Sema Studio & Engine (v0.2.6 / v2.5.1) - Windows Universal Installer
# Nama Research Lab (https://github.com/Nama-ResearchLab/Sema)
# Usage: irm https://nama-researchlab.github.io/Sema/downloads/install.ps1 | iex
# ==============================================================================
param(
    [string]$Version = "v0.2.6",
    [switch]$FromSource,
    [switch]$NoShortcut
)

$ErrorActionPreference = "Stop"

Write-Host ""
Write-Host "  ____                        " -ForegroundColor Cyan
Write-Host " / ___|  ___ _ __ ___   __ _  " -ForegroundColor Cyan
Write-Host " \___ \ / _ \ '_ `` _ \ / _`` | " -ForegroundColor Cyan
Write-Host "  ___) |  __/ | | | | | (_| | " -ForegroundColor Cyan
Write-Host " |____/ \___|_| |_| |_|\__,_| " -ForegroundColor Cyan
Write-Host " Offline Swahili Language Studio & Deterministic Engine ($Version)" -ForegroundColor White
Write-Host ""

$Arch = if ([Environment]::Is64BitOperatingSystem) {
    if ($env:PROCESSOR_ARCHITECTURE -eq "ARM64") { "aarch64" } else { "x86_64" }
} else {
    throw "Sema requires a 64-bit Windows environment."
}

$InstallRoot = Join-Path $env:LOCALAPPDATA "Sema"
$BinDir = Join-Path $InstallRoot "bin"
$DataDir = Join-Path $InstallRoot "data"
New-Item -ItemType Directory -Force -Path $BinDir, $DataDir | Out-Null

$ZipName = "sema-$Version-windows-$Arch.zip"
$ReleaseUrl = "https://github.com/Nama-ResearchLab/Sema/releases/download/$Version/$ZipName"
$PagesUrl = "https://nama-researchlab.github.io/Sema/downloads/$ZipName"
$RawDataBase = "https://raw.githubusercontent.com/Nama-ResearchLab/Sema/$Version/data"

$InstalledFromBinary = $false

if (-not $FromSource -and $Arch -eq "x86_64") {
    $TmpZip = Join-Path $env:TEMP "sema-$Version-win.zip"
    $TmpExtract = Join-Path $env:TEMP ("sema-extract-" + [Guid]::NewGuid().ToString("N"))

    foreach ($Url in @($ReleaseUrl, $PagesUrl)) {
        try {
            Write-Host "[1/3] Downloading prebuilt Windows release pack..." -ForegroundColor Yellow
            Write-Host "      $Url" -ForegroundColor DarkGray
            [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
            Invoke-WebRequest -Uri $Url -OutFile $TmpZip -UseBasicParsing
            if ((Get-Item $TmpZip).Length -gt 100000) {
                Expand-Archive -Path $TmpZip -DestinationPath $TmpExtract -Force
                $ExeMatch = Get-ChildItem -Path $TmpExtract -Recurse -Filter "sema.exe" | Select-Object -First 1
                if ($null -ne $ExeMatch) {
                    $PackDir = $ExeMatch.DirectoryName
                    foreach ($Bin in @("sema.exe", "sema-gui.exe", "sema_cc.exe", "sema-distill.exe")) {
                        $SrcBin = Join-Path $PackDir $Bin
                        if (Test-Path $SrcBin) {
                            Copy-Item $SrcBin -Destination (Join-Path $BinDir $Bin) -Force
                        }
                    }
                    $Launcher = Join-Path $PackDir "Launch Sema Studio.bat"
                    if (Test-Path $Launcher) {
                        Copy-Item $Launcher -Destination (Join-Path $InstallRoot "Launch Sema Studio.bat") -Force
                    }
                    $PackData = Join-Path $PackDir "data"
                    if (Test-Path $PackData) {
                        Copy-Item (Join-Path $PackData "*") -Destination $DataDir -Force -Recurse
                    }
                    $InstalledFromBinary = $true
                    break
                }
            }
        } catch {
            Write-Host "      Prebuilt pack unavailable at $Url; checking next source..." -ForegroundColor DarkGray
        } finally {
            if (Test-Path $TmpZip) { Remove-Item $TmpZip -Force -ErrorAction SilentlyContinue }
            if (Test-Path $TmpExtract) { Remove-Item $TmpExtract -Recurse -Force -ErrorAction SilentlyContinue }
        }
    }
}

if (-not $InstalledFromBinary) {
    Write-Host "[1/3] Building Sema $Version natively with Cargo..." -ForegroundColor Yellow
    if (-not (Get-Command cargo -ErrorAction SilentlyContinue)) {
        throw "Cargo/Rust not found. Install Rust from https://rustup.rs or download $ZipName directly."
    }
    cargo install --git https://github.com/Nama-ResearchLab/Sema.git --tag $Version --bins --force
    $CargoBin = Join-Path $env:USERPROFILE ".cargo\bin"
    foreach ($Bin in @("sema.exe", "sema-gui.exe", "sema_cc.exe", "sema-distill.exe")) {
        $SrcBin = Join-Path $CargoBin $Bin
        if (Test-Path $SrcBin) {
            Copy-Item $SrcBin -Destination (Join-Path $BinDir $Bin) -Force
        }
    }
    foreach ($File in @("swahili.distilled.jsonl", "terms.clinical.tsv", "terms.core.tsv", "terms.general.tsv")) {
        $DestFile = Join-Path $DataDir $File
        if (-not (Test-Path $DestFile)) {
            try {
                Invoke-WebRequest -Uri "$RawDataBase/$File" -OutFile $DestFile -UseBasicParsing
            } catch {}
        }
    }
}

# Create double-click launcher if not already copied
$BatPath = Join-Path $InstallRoot "Launch Sema Studio.bat"
if (-not (Test-Path $BatPath)) {
    @"
@echo off
title Sema Studio ($Version)
set "SEMA_DATA_DIR=%~dp0data"
"%~dp0bin\sema-gui.exe" %*
if errorlevel 1 pause
"@ | Set-Content -Path $BatPath -Encoding ASCII
}

Write-Host "[2/3] Configuring Windows PATH and Start Menu..." -ForegroundColor Yellow
$UserPath = [Environment]::GetEnvironmentVariable("Path", "User")
if (-not $UserPath) { $UserPath = "" }
$PathParts = $UserPath -split ";" | Where-Object { $_ -ne "" }
if ($PathParts -notcontains $BinDir) {
    $NewPath = ($PathParts + $BinDir) -join ";"
    [Environment]::SetEnvironmentVariable("Path", $NewPath, "User")
    $env:Path = "$BinDir;$env:Path"
    Write-Host "      Added $BinDir to User PATH" -ForegroundColor Green
} else {
    $env:Path = "$BinDir;$env:Path"
}

if (-not $NoShortcut) {
    try {
        $StartMenuDir = Join-Path $env:APPDATA "Microsoft\Windows\Start Menu\Programs\Sema"
        New-Item -ItemType Directory -Force -Path $StartMenuDir | Out-Null
        $Wsh = New-Object -ComObject WScript.Shell
        $Shortcut = $Wsh.CreateShortcut((Join-Path $StartMenuDir "Sema Studio.lnk"))
        $Shortcut.TargetPath = Join-Path $BinDir "sema-gui.exe"
        $Shortcut.WorkingDirectory = $InstallRoot
        $Shortcut.Description = "Offline Swahili Language Studio ($Version)"
        $Shortcut.Save()
        Write-Host "      Created Start Menu shortcut: Sema Studio" -ForegroundColor Green
    } catch {
        Write-Host "      Skipped Start Menu shortcut creation." -ForegroundColor DarkGray
    }
}

Write-Host "[3/3] Running post-install verification..." -ForegroundColor Yellow
$SemaExe = Join-Path $BinDir "sema.exe"
$env:SEMA_DATA_DIR = $DataDir
$SynthOut = (& $SemaExe synth --subj 3PL --tense FUT --root jibu --obj ku --neg).Trim()
$RelOut = (& $SemaExe synth --subj 3PL --tense FUT --rel C2 --root jibu).Trim()
if ($SynthOut -eq "hawatakujibu" -and $RelOut -eq "watakaojibu") {
    Write-Host "      Self-Test PASSED: $SynthOut | $RelOut" -ForegroundColor Green
} else {
    Write-Host "      Installed at $SemaExe (outputs: $SynthOut, $RelOut)" -ForegroundColor Yellow
}

Write-Host ""
Write-Host "========================================================================" -ForegroundColor Green
Write-Host "  Sema $Version Windows Installation Complete!" -ForegroundColor Green
Write-Host "========================================================================" -ForegroundColor Green
Write-Host "  Binaries:   $BinDir"
Write-Host "  Lexicon:    $DataDir"
Write-Host "  Launcher:   $BatPath"
Write-Host ""
Write-Host "Quick Start (open a fresh PowerShell or Terminal):" -ForegroundColor White
Write-Host "  sema --help" -ForegroundColor Cyan
Write-Host "  sema synth --subj 3PL --tense FUT --rel C2 --root jibu" -ForegroundColor Cyan
Write-Host "  sema compose `"{t:child} {poss:@child|1SG} {loc_cop:@child|ko} {loc:@hospital}`"" -ForegroundColor Cyan
Write-Host "  sema gui" -ForegroundColor Cyan
Write-Host ""
