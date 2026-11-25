$ErrorActionPreference = "Stop"

$Root = Split-Path -Parent $PSScriptRoot
$WavePath = "$Root\waveform.vcd"

if (-not (Test-Path $WavePath)) {
    Write-Host "[ERROR] Waveform file not found at: $WavePath" -ForegroundColor Red
    Write-Host "Please run a simulation first using: .\scripts\run_sim.ps1" -ForegroundColor Yellow
    exit 1
}

$gtkwave = Get-Command "gtkwave" -ErrorAction SilentlyContinue | Select-Object -ExpandProperty Source
if (-not $gtkwave -and (Test-Path "$env:USERPROFILE\iverilog\app\gtkwave\bin\gtkwave.exe")) {
    $gtkwave = "$env:USERPROFILE\iverilog\app\gtkwave\bin\gtkwave.exe"
}
if (-not $gtkwave) {
    Write-Host "[ERROR] GTKWave executable not found in PATH or standard installation directory." -ForegroundColor Red
    exit 1
}

$GtkwPath = "$Root\waveform.gtkw"
$args = if (Test-Path $GtkwPath) { "`"$WavePath`" `"$GtkwPath`"" } else { "`"$WavePath`"" }

Write-Host "Opening GTKWave with $WavePath..." -ForegroundColor Green
Start-Process $gtkwave -ArgumentList $args
