CF_MATH = ../../rtl/common_cells/cf_math_pkg.sv


OBI_PKG = ../../rtl/obi/obi_pkg.sv

PKG = ../rtl/horcrux_pkg.sv
DUT = ../rtl/horcrux_frontend.sv
TB  = ./horcrux_frontend_tb.sv

SIM_DIR = obj_dir

.PHONY: vsim clean

front:
	verilator --binary --timing --sv --trace \
		-Wno-fatal \
		--top-module horcrux_frontend_tb \
		--Mdir $(SIM_DIR) \
		$(CF_MATH) \
		$(OBI_PKG) \
		$(PKG) \
		$(DUT) \
		$(TB)
	./$(SIM_DIR)/Vhorcrux_frontend_tb

# HORCRUX core simulation

CORE_PKG = ../rtl/horcrux_pkg.sv

CORE_KERNELS = \
	../rtl/ref/bcop32.sv \
	../rtl/ref/rol32.v \
	../rtl/ref/karats.sv \
	../rtl/ref/gf_carryless_mul.sv \
	../rtl/ref/caddq.sv \
	../rtl/ref/modular_reduction.sv \
	../rtl/ref/cbd.sv \
	../rtl/ref/compress.sv

CORE_DUT = ../rtl/horcrux_core.sv
CORE_TB  = ./horcrux_core_tb.sv

CORE_SIM_DIR = obj_core

.PHONY: core clean_core

core:
	verilator --binary --timing --sv --trace \
		-Wno-fatal \
		--top-module horcrux_core_tb \
		--Mdir $(CORE_SIM_DIR) \
		$(CORE_PKG) \
		$(CORE_KERNELS) \
		$(CORE_DUT) \
		$(CORE_TB)
	./$(CORE_SIM_DIR)/Vhorcrux_core_tb

# ================================================================
# HORCRUX top-level simulation
# ================================================================

TOP_RTL = \
	$(DUT) \
	$(CORE_DUT) \
	../rtl/horcrux_top.sv

TOP_TB = ./horcrux_top_tb.sv

TOP_SIM_DIR = obj_top

.PHONY: top clean_top

top:
	verilator --binary --timing --sv --trace \
		-Wno-fatal \
		--top-module horcrux_top_tb \
		--Mdir $(TOP_SIM_DIR) \
		$(CF_MATH) \
		$(OBI_PKG) \
		$(PKG) \
		$(CORE_KERNELS) \
		$(TOP_RTL) \
		$(TOP_TB)
	./$(TOP_SIM_DIR)/Vhorcrux_top_tb

# NEW_JM: Standalone Keccak permutation verification

.PHONY: keccak

keccak:
	mkdir -p build/keccak
	verilator --binary --timing \
		-Wno-fatal \
		--top-module keccak32_tb \
		--Mdir build/keccak \
		../rtl/keccak32.sv \
		../tb/keccak32_tb.sv
	./build/keccak/Vkeccak32_tb

clean_top:
	rm -rf $(TOP_SIM_DIR) horcrux_top.vcd

clean_core:
	rm -rf $(CORE_SIM_DIR) horcrux_core.vcd

clean_front:
	rm -rf $(SIM_DIR) horcrux_sim horcrux_frontend.vcd

.PHONY: all clean front clean_front

all: front core top

clean: clean_front clean_core clean_top
