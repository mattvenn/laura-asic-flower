SIM ?= icarus
TOPLEVEL_LANG ?= verilog
SRC_DIR = $(PWD)/../src

VERILOG_SOURCES += $(SRC_DIR)/hvsync_generator.v
VERILOG_SOURCES += $(SRC_DIR)/drop_shape.v
VERILOG_SOURCES += $(SRC_DIR)/tt_um_flower.v

COMPILE_ARGS += -g2012

TOPLEVEL = tt_um_flower
COCOTB_TEST_MODULES = test_flower

include $(shell cocotb-config --makefiles)/Makefile.sim

clean::
	rm -rf sim_build results.xml tb.vcd
