SW_DIR = ../sw/bin
PROGRAM ?= helloworld

.PHONY: verilator build run

verilator:
	cd verilator && ./run_verilator.sh --build --run $(SW_DIR)/$(PROGRAM).hex

build:
	cd verilator && ./run_verilator.sh --build

run:
	cd verilator && ./run_verilator.sh --run $(SW_DIR)/$(PROGRAM).hex
