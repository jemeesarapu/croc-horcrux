OBI_PKG = ../../rtl/obi/obi_pkg.sv

PKG = ../rtl/horcrux_pkg.sv
DUT = ../rtl/horcrux_frontend.sv
TB  = ../rtl/horcrux_frontend_tb.sv

.PHONY: vsim clean

vsim:
	iverilog -g2012 -s horcrux_frontend_tb -o horcrux_sim \
		$(OBI_PKG) \
		$(PKG) \
		$(DUT) \
		$(TB)
	vvp horcrux_sim

.PHONY: keccak

keccak:
	mkdir -p build/keccak
	verilator --binary --timing \
		-Wno-fatal \
		--top-module keccak32_tb \
		--Mdir build/keccak \
		../rtl/horcrux/keccak32.sv \
		../tb/keccak32_tb.sv
	./build/keccak/Vkeccak32_tb
clean:
	rm -f horcrux_sim
