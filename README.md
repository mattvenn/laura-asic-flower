# Project Name

[![Made with Gen AI](https://img.shields.io/badge/Made%20with-Gen%20AI-4B5563)](https://github.com/mattvenn/laura-asic-flower)

A Tiny Tapeout ASIC project.

# Building

Needs [oss-cad-suite](https://github.com/YosysHQ/oss-cad-suite-build) on the path:

    export PATH=/path/to/oss-cad-suite/bin:$PATH

    make bitstream            # synth + place & route + pack, for the TT FPGA breakout
    make test                 # cocotb tests

`make bitstream` mirrors `tt_fpga.py harden` so it runs without the
tt-support-tools python environment. Deploying to the demoboard still needs the
real tool:

    python tt_fpga.py --project-dir . configure --upload

or, equivalently:

    make flash TT_TOOLS=/path/to/tt-support-tools PORT=/dev/ttyACM4

# Resources

* Tiny Tapeout VGA standard https://vga-playground.com/
* Tiny Tapeout ETR demoboard https://tinytapeout.com/guides/get-started-demoboard-etr/
* Tiny Tapeout FPGA breakout https://tinytapeout.com/guides/fpga-breakout/
