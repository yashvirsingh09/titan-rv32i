param (
    [string]$Test = "loop"
)

$ErrorActionPreference = "Stop"

$Root = Split-Path -Parent $PSScriptRoot
$HexPath = "$Root\tests\program_$Test.hex"

if (-not (Test-Path $HexPath)) {
    Write-Host "[ERROR] Test program not found: $HexPath" -ForegroundColor Red
    Write-Host "Available tests: basic, hazards, load_use, loop, corner_cases" -ForegroundColor Yellow
    exit 1
}

Write-Host "================================================================" -ForegroundColor Cyan
Write-Host "  TITAN-RV32I: Compiling & Simulating Test: [$Test]" -ForegroundColor Cyan
Write-Host "================================================================" -ForegroundColor Cyan

$Pkg = "$Root\rtl\rv32i_pkg.sv"
$RTL = Get-ChildItem "$Root\rtl\*.sv" | Where-Object { $_.Name -ne "rv32i_pkg.sv" } | Select-Object -ExpandProperty FullName
$TB  = "$Root\tb\dmem_imem.sv", "$Root\tb\tb_rv32i_core.sv"
$SimOut = "$Root\sim.vvp"

$iverilog = Get-Command "iverilog" -ErrorAction SilentlyContinue | Select-Object -ExpandProperty Source
if (-not $iverilog -and (Test-Path "$env:USERPROFILE\iverilog\app\bin\iverilog.exe")) {
    $iverilog = "$env:USERPROFILE\iverilog\app\bin\iverilog.exe"
}
if (-not $iverilog) {
    Write-Host "[ERROR] iverilog executable not found in PATH or standard installation directory." -ForegroundColor Red
    exit 1
}

$vvp = Get-Command "vvp" -ErrorAction SilentlyContinue | Select-Object -ExpandProperty Source
if (-not $vvp -and (Test-Path "$env:USERPROFILE\iverilog\app\bin\vvp.exe")) {
    $vvp = "$env:USERPROFILE\iverilog\app\bin\vvp.exe"
}
if (-not $vvp) {
    Write-Host "[ERROR] vvp executable not found in PATH or standard installation directory." -ForegroundColor Red
    exit 1
}

# 1. Compile with iverilog (IEEE 1800-2012 standard)
Write-Host "[1/2] Compiling SystemVerilog RTL with iverilog..." -ForegroundColor Green
& $iverilog -g2012 -o $SimOut $Pkg $RTL $TB

# 2. Execute simulation with vvp
Write-Host "[2/2] Running cycle-accurate simulation with vvp..." -ForegroundColor Green
& $vvp $SimOut "+HEX_FILE=$HexPath" "+VCD_FILE=$Root\waveform.vcd" "+TEST=$Test"

Write-Host "`n[SUCCESS] Simulation completed. Waveform generated at: $Root\waveform.vcd" -ForegroundColor Cyan
Write-Host "To view waveforms in GTKWave, run: .\scripts\view_wave.ps1" -ForegroundColor Yellow
