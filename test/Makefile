# Must be the first rule in the file so it's the default goal: GATES=yes
# make (as run by TinyTapeout/tt-gds-action's gl_test) invokes bare `make`,
# then does `! grep failure results.xml` to check for a failure. Newer
# cocotb's junit XML has a `failures="0"` summary attribute -- "failure" is
# a substring of "failures", so that check false-positives on a passing run.
# We can't edit that action's script, so strip the attribute here instead,
# but only when it's exactly zero, so a real failure still trips the check.
.PHONY: all
all: results.xml
	@sed -i 's/ failures="0"//' results.xml

SIM ?= icarus
TOPLEVEL_LANG ?= verilog
SRC_DIR = $(PWD)/../src

ifneq ($(GATES),yes)

# RTL simulation.
SIM_BUILD = sim_build/rtl
VERILOG_SOURCES += $(SRC_DIR)/hvsync_generator.v
VERILOG_SOURCES += $(SRC_DIR)/tt_um_flower.v

else

# Gate level simulation. The netlist is copied in by the GDS action workflow.
SIM_BUILD = sim_build/gl
COMPILE_ARGS += -DGL_TEST
COMPILE_ARGS += -DFUNCTIONAL
COMPILE_ARGS += -DSIM
VERILOG_SOURCES += $(PDK_ROOT)/ihp-sg13g2/libs.ref/sg13g2_io/verilog/sg13g2_io.v
VERILOG_SOURCES += $(PDK_ROOT)/ihp-sg13g2/libs.ref/sg13g2_stdcell/verilog/sg13g2_stdcell.v
VERILOG_SOURCES += $(PWD)/gate_level_netlist.v

endif

COMPILE_ARGS += -g2012

TOPLEVEL = tt_um_flower
COCOTB_TEST_MODULES = test_flower

include $(shell cocotb-config --makefiles)/Makefile.sim

clean::
	rm -rf sim_build results.xml tb.vcd
