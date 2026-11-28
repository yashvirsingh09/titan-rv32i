$ErrorActionPreference = "Stop"

$Root = Split-Path -Parent $PSScriptRoot

Write-Host "================================================================" -ForegroundColor Cyan
Write-Host "  TITAN-RV32I FULL VERIFICATION REGRESSION" -ForegroundColor Cyan
Write-Host "================================================================" -ForegroundColor Cyan

Write-Host "`n[1/3] Regenerating directed & firmware HEX suites..." -ForegroundColor Yellow
python "$Root\tests\test_programs.py"
if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }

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

Write-Host "`n[2/3] Compiling SystemVerilog RTL & TB with iverilog -g2012 -Wall..." -ForegroundColor Yellow
$Pkg = "$Root\rtl\rv32i_pkg.sv"
$RTL = Get-ChildItem "$Root\rtl\*.sv" | Where-Object { $_.Name -ne "rv32i_pkg.sv" } | Select-Object -ExpandProperty FullName
$TB  = "$Root\tb\tb_rv32i_core.sv"
$SimOut = "$Root\sim.vvp"
& $iverilog -g2012 -Wall -o $SimOut $Pkg $RTL $TB
if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }

$Tests = @(
    @{ Name = "full_isa";         Extra = "+QUIET" },
    @{ Name = "hazards_complete"; Extra = "+QUIET" },
    @{ Name = "csr_traps";        Extra = "+QUIET" },
    @{ Name = "loop";             Extra = "+QUIET" },
    @{ Name = "uart_firmware";    Extra = "+EXPECT_UART=TITAN-RV32I OK FIB=55 SORT=-9,-1,0,3,7,12,42,99`n" }
)

foreach ($t in $Tests) {
    $name = $t.Name
    $hex = ("$Root\tests\program_$name.hex") -replace '\\', '/'
    Write-Host "`n--- Running Directed Suite: [$name] ---" -ForegroundColor Green
    if ($name -eq "uart_firmware") {
        $exp = "TITAN-RV32I OK FIB=55 SORT=-9,-1,0,3,7,12,42,99`n"
        & $vvp $SimOut "+HEX_FILE=$hex" "+QUIET" "+NO_VCD" "+EXPECT_UART=$exp"
    } else {
        & $vvp $SimOut "+HEX_FILE=$hex" "+QUIET" "+NO_VCD"
    }
    if ($LASTEXITCODE -ne 0) {
        Write-Host "[FAILED] Suite [$name] failed!" -ForegroundColor Red
        exit 1
    }
}

Write-Host "`n[3/3] Running Differential Verification vs Golden Python RV32I ISS..." -ForegroundColor Yellow
python "$Root\tests\diff_verify.py"
if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }

Write-Host "`n================================================================" -ForegroundColor Green
Write-Host "  ALL DIRECTED SUITES & DIFFERENTIAL FUZZ SEEDS PASSED (0 ERRORS)" -ForegroundColor Green
Write-Host "================================================================" -ForegroundColor Green
