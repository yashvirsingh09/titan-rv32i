param (
    [string]$Test = "uart_firmware",
    [string]$ExpectUart = ""
)

$ErrorActionPreference = "Stop"

$Root = Split-Path -Parent $PSScriptRoot
$HexPath = "$Root\tests\program_$Test.hex"

if (-not (Test-Path $HexPath)) {
    Write-Host "[ERROR] Test program not found: $HexPath" -ForegroundColor Red
    Write-Host "Available tests: full_isa, hazards_complete, csr_traps, loop, uart_firmware" -ForegroundColor Yellow
    exit 1
}

Write-Host "================================================================" -ForegroundColor Cyan
Write-Host "  TITAN-RV32I SoC: Compiling & Running [$Test]" -ForegroundColor Cyan
Write-Host "================================================================" -ForegroundColor Cyan

$Pkg = "$Root\rtl\rv32i_pkg.sv"
$RTL = Get-ChildItem "$Root\rtl\*.sv" | Where-Object { $_.Name -ne "rv32i_pkg.sv" } | Select-Object -ExpandProperty FullName
$TB  = "$Root\tb\tb_rv32i_core.sv"
$SimOut = "$Root\sim.vvp"

$iverilog = Get-Command "iverilog" -ErrorAction SilentlyContinue | Select-Object -ExpandProperty Source
if (-not $iverilog -and (Test-Path "$env:USERPROFILE\iverilog\app\bin\iverilog.exe")) {
    $iverilog = "$env:USERPROFILE\iverilog\app\bin\iverilog.exe"
}
$vvp = Get-Command "vvp" -ErrorAction SilentlyContinue | Select-Object -ExpandProperty Source
if (-not $vvp -and (Test-Path "$env:USERPROFILE\iverilog\app\bin\vvp.exe")) {
    $vvp = "$env:USERPROFILE\iverilog\app\bin\vvp.exe"
}
if (-not $iverilog -or -not $vvp) {
    Write-Host "[ERROR] iverilog or vvp not found in PATH or standard installation directory." -ForegroundColor Red
    exit 1
}

& $iverilog -g2012 -Wall -o $SimOut $Pkg $RTL $TB
if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }

$HexArg = $HexPath -replace '\\', '/'
$ArgsList = @($SimOut, "+HEX_FILE=$HexArg")
if ($ExpectUart -ne "") {
    $ArgsList += "+EXPECT_UART=$ExpectUart"
}

& $vvp @ArgsList
if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
