# ECE524 ZedBoard video project

Verilog implementation targeting the ZedBoard XC7Z020-CLG484-1, based on `ECE524 Final Project Proposal-1.pdf` and the hierarchical VGA design approach in `Lab4.pdf`. It generates a 1920 × 1080, 60 Hz pattern with an optional moving overlay, drives VGA, and configures/drives the onboard ADV7511 HDMI transmitter. No ARM software, DDR, framebuffer, or external pattern files are required.

**Validation status:** behavioral simulations and portable RTL structural checks pass. Vivado implementation, timing closure, bitstream generation, and physical display testing remain to be performed. The Windows Vivado installation could not be launched from the execution environment used to develop this code.

## Build and program

Open the existing `ece524_final_project.xpr` in Vivado 2023.2. Its source list, constraints, and simulation files have been updated. `main` is the hardware top; `tb_video` is the default simulation top.

For a reproducible build, open a **Vivado command prompt on Windows**, change to this project directory, and run:

```text
vivado -mode batch -source scripts/build.tcl
```

The script creates a separate generated project under `build/vivado`, performs synthesis, placement and routing, and writes reports under `build/`. It checks worst setup and hold slack before writing `build/main.bit`. Review `timing.rpt`, `drc.rpt`, and `cdc.rpt`; the script does not certify board-level signal integrity or clock pulse-width timing.

Connect and power a monitor that supports 1080p60 **before configuration**. In Vivado Hardware Manager, connect to the ZedBoard JTAG target and program `build/main.bit`. Press and release **BTNC** to reset/reinitialize if needed. After unplugging/reconnecting HDMI, press BTNC again: this initializer does not poll HPD or EDID. A computer's HDMI connector is usually an output; connect to a monitor's input.

Both VGA and HDMI run at 1080p60. VGA image quality at 148.5 MHz depends on the board resistor DAC, cable, and monitor. HDMI is the preferred demonstration output. Audio and HDCP are not enabled.

## Controls

| Control | Function |
| --- | --- |
| SW1 SW0 = 00 | Eight color bars |
| SW1 SW0 = 01 | French flag |
| SW1 SW0 = 10 | Russian flag |
| SW1 SW0 = 11 | 64 × 64 pixel checkerboard |
| SW2 = 1 | Enable a 256 × 256, 50 percent white overlay |
| SW3 = 1 | Pause overlay movement |
| BTNC | Reset timing, animation, clock generation, and HDMI configuration |
| LD0 | Pixel MMCM locked |
| LD1 | All HDMI configuration writes acknowledged |
| LD2 | I²C error; clears after a complete successful retry |
| LD3 | Frame heartbeat, approximately once per second |

Switches pass through two synchronizer stages and are sampled at the end of a frame. Mechanical switch bounce may affect the next selected frame but cannot change the mode halfway through a frame. LD1 reports successful I²C writes, not monitor detection or a verified picture.

## Architecture and optimization

```mermaid
flowchart LR
    CLK[100 MHz oscillator] --> MMCM[148.5 MHz MMCM]
    MMCM --> TIM[Horizontal and vertical counters]
    SW[Switch synchronizers] --> PAT[Pattern palette]
    TIM --> PAT
    PAT --> MIX[Registered half alpha overlay]
    MIX --> VGA[12 bit VGA RGB]
    MIX --> PACK[16 bit YCbCr 422]
    PACK --> ADV[ADV7511]
    CLK --> I2C[100 kHz I2C initializer]
    I2C --> ADV
    ADV --> HDMI[HDMI monitor]
```

`rtl/video_core.v` contains the pixel counters, pattern generator, and mixer. Pipeline stage 1 registers palette colors and overlay geometry; stage 2 mixes, blanks, and packs pixels. DE and sync travel through the same stages. The ADV7511 receives `{Cb,Y}` on even pixels and `{Cr,Y}` on odd pixels. All pattern boundaries and moving overlay edges are aligned to pairs of pixels, so each pair has consistent chroma without a line buffer or chroma filter. Arbitrary future images would require proper chroma subsampling.

Parallel constant RGB and BT.709 YCbCr palettes avoid FPGA color-conversion multipliers. A half-alpha white overlay uses nine-bit additions followed by shifts. The transmitter's internal color converter produces full-range RGB for HDMI. The resulting HDMI colors may differ slightly from VGA because of chroma reconstruction and integer rounding.

The pixel core uses no DSPs or RAM in the available Yosys synthesis check. This is an architectural resource optimization; no measured Fmax, power reduction, or optimality claim is made. Vivado's utilization and timing reports are the authoritative implementation results.

`rtl/video_clock.v` uses a 7-series MMCM with input divider 5, feedback multiplier 37.125, and output divider 5. Its VCO runs at 742.5 MHz, producing exactly 148.5 MHz nominally from the 100 MHz oscillator. An ODDR forwards an inverted pixel clock to place the ADV7511 sampling edge half a pixel after data launch. Resets assert asynchronously and release synchronously in each domain.

`rtl/adv7511_config.v` sends 46 register writes at approximately 100 kHz after a 20 ms startup delay. Both bus signals are open-drain. Every byte requires an ACK. NACK or a bus-high wait exceeding approximately 10 ms releases the bus, flags an error, and restarts after the startup delay. A permanently stuck bus requires the external device to release it; this controller does not perform nine-clock bus recovery. It assumes exclusive ownership of the HDMI I²C bus.

## Proposal and Lab 4 correspondence

| Proposal item | Implementation |
| --- | --- |
| ZedBoard and Verilog architecture | `main.v`, modular RTL, ZedBoard pin constraints |
| 1080p at 60 Hz | 148.5 MHz, 2200 × 1125 total raster |
| Pattern generator and video mixer | Four selectable patterns and a moving half-alpha layer |
| HDMI output | ADV7511 I²C initialization and 16-bit YCbCr input |
| VGA output | Blanked four-bit-per-channel RGB plus positive sync |
| Behavioral verification | Self-checking video and I²C testbenches |
| VTC, Clocking Wizard, AXI4-Stream to Video Out | Implemented with custom timing/output RTL and a direct MMCM primitive; these exact IP cores are **not instantiated** |

The proposal describes the Vivado IP cores as an implementation approach. This version chooses a small, fixed-mode RTL pipeline and does not expose AXI4-Stream. If the course requires those exact cores or AXI handshaking, that is a distinct integration requirement. The Lab 4 example's 25 MHz clock and 640 × 480 timings are replaced by the timing below. France and Russia patterns retain the lab's basic exercise; Japan's optional circle exercise is not part of this implementation.

| Timing | Active | Front porch | Sync | Back porch | Total |
| --- | ---: | ---: | ---: | ---: | ---: |
| Horizontal, pixels | 1920 | 88 | 44 | 148 | 2200 |
| Vertical, lines | 1080 | 4 | 5 | 36 | 1125 |

Sync polarity is positive. Horizontal rate is 67.5 kHz; refresh is 60 Hz. Horizontal pulse width is approximately 296.30 ns; vertical pulse width is approximately 74.074 µs. Unlike Lab 4's low-resolution waveform, vertical sync changes at the line boundary, not at the horizontal sync assertion position.

## Run verification

On Linux with Verilator 5 and a C++ compiler:

```sh
./scripts/test.sh
```

Build products/logs go to `/tmp/ece524-tests`, overridable with `BUILD_DIR`. The core test uses a scaled 10 ns clock and checks cycle counts, not physical MMCM frequency. It compares every pixel across 18 complete frames, including all 16 switch combinations; checks blanking, sync, color packing, overlay blending, frame-boundary changes, and reset. It does not simulate the analog DAC, ADV7511 internals, or MMCM lock characteristics.

The I²C test models an open-drain slave, validates initialization, injects NACKs into each of the three byte positions, exercises clock stretching, and releases a stuck clock after timeout to verify recovery.

For Vivado XSim:

```text
vivado -mode batch -source scripts/simulate.tcl -tclargs video
vivado -mode batch -source scripts/simulate.tcl -tclargs i2c
```

For a portable structural check from the project root:

```sh
yosys -s scripts/structure.ys
```

`scripts/lint_cells.v` supplies interface declarations for that check only. Never add it to Vivado's source files; Vivado supplies the real Xilinx primitive models.

## Board verification and references

Check LD0, then LD1; verify the monitor reports 1920 × 1080 at 60 Hz. Exercise all four patterns and overlay enable/pause. Check VGA blanking and sync with an oscilloscope; compare the periods above. Check the HDMI input clock and data setup/hold if the picture flickers. The XDC budgets 1.0 ns setup and 0.7 ns hold plus an assumed 0.2 ns board-skew margin; actual routed timing and board behavior must confirm that allowance.

Pin assignments follow the [Analog Devices ZedBoard constraints](https://github.com/analogdevicesinc/hdl/blob/main/projects/common/zed/zed_system_constr.xdc). Board data nets HD-D0 through HD-D15 connect to ADV7511 D8 through D23, as shown in the [ZedBoard schematic](https://digilent.com/reference/_media/reference/programmable-logic/zedboard/zedboard_sch.pdf). Register settings and the BT.709 conversion coefficients follow the [ADV7511 Programming Guide](https://www.analog.com/media/en/technical-documentation/user-guides/ADV7511_Programming_Guide.pdf), especially tables 14, 18, 28, and 57. Interface timing comes from the [ADV7511 Hardware User Guide](https://www.analog.com/media/en/technical-documentation/user-guides/ADV7511_Hardware_Users_Guide.pdf), page 13.
