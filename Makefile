# ==============================================================================
# Titan-RV32I Processor Core Simulation Makefile
# ==============================================================================

SIM      ?= iverilog
VVP      ?= vvp
WAVE     ?= gtkwave
SIMFLAGS ?= -g2012 -Wall

RTL_DIR  := rtl
TB_DIR   := tb
TEST_DIR := tests

PKG      := $(RTL_DIR)/rv32i_pkg.sv
RTL      := $(filter-out $(PKG), $(wildcard $(RTL_DIR)/*.sv))
TB       := $(wildcard $(TB_DIR)/*.sv)

TEST     ?= loop
HEX      := $(TEST_DIR)/program_$(TEST).hex
SIM_OUT  := sim.vvp
VCD_OUT  := waveform.vcd

.PHONY: all sim wave clean list-tests

all: sim

$(SIM_OUT): $(PKG) $(RTL) $(TB)
	@echo "==> Compiling SystemVerilog RTL with $(SIM)..."
	$(SIM) $(SIMFLAGS) -o $(SIM_OUT) $(PKG) $(RTL) $(TB)

sim: $(SIM_OUT)
	@echo "==> Running cycle-accurate simulation for test: $(TEST)..."
	$(VVP) $(SIM_OUT) +HEX_FILE=$(HEX) +VCD_FILE=$(VCD_OUT) +TEST=$(TEST)

wave: $(VCD_OUT)
	@echo "==> Launching GTKWave on $(VCD_OUT)..."
	$(WAVE) $(VCD_OUT) waveform.gtkw &

clean:
	@rm -f $(SIM_OUT) $(VCD_OUT) *.log

list-tests:
	@echo "Available test binaries in $(TEST_DIR):"
	@ls -1 $(TEST_DIR)/*.hex 2>/dev/null | sed 's/.*program_//;s/\.hex//' || true
