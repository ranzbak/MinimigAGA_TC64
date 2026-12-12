# Building

How to build the bitstream and the OSD firmware, and get them onto the board.
The in-depth runbook, with the debug (ILA) captures and the hardware test
list, is [build-program-test.md](build-program-test.md); parts of it describe
older stages of the project, so where the two differ, this file and the
scripts are current.

Everything here is for Linux (the commands were written on Ubuntu) and the
QMTech XC7A100T build only.

## 1. Tools

| Tool                                                     | Version                                                          | For                                               |
| -------------------------------------------------------- | ---------------------------------------------------------------- | ------------------------------------------------- |
| Vivado                                                   | **2023.2** (the project file is 2023.2)                          | synthesis, implementation, JTAG, flash, xsim      |
| git                                                      | any recent                                                       | the repository and its submodules                 |
| xPack `riscv-none-elf-gcc`                               | **15.2.0-1** (pinned, installed by `tools/riscv/fetch-xpack.sh`) | the OSD firmware and its boot loader              |
| gcc, gcc-multilib, make, curl, mtools, dosfstools, fdisk |                                                                  | the firmware's host tests and test card images    |
| `vasmm68k_mot`                                           | vasm, Motorola syntax                                            | 68k snippets in the firmware and the benches      |
| `xxd`                                                    |                                                                  | firmware build                                    |
| Icarus Verilog                                           | 12                                                               | most simulations ([simulation.md](simulation.md)) |
| python3                                                  | 3.x                                                              | decoders and bench helpers                        |

### Vivado 2023.2 on current Ubuntu

Vivado 2023.2 wants `libtinfo.so.5`, which Ubuntu no longer ships. Make a
directory that holds only a `.so.5` link, once:

```bash
mkdir -p ~/lib/tinfo5
ln -s /lib/x86_64-linux-gnu/libtinfo.so.6 ~/lib/tinfo5/libtinfo.so.5
```

Then run Vivado with that directory on `LD_LIBRARY_PATH`, per command, and
check it starts:

```bash
env LD_LIBRARY_PATH=$HOME/lib/tinfo5 LC_ALL=C LANG=C \
    /opt/Xilinx/Vivado/2023.2/bin/vivado -version
```

- Never put a whole library directory from a snap on `LD_LIBRARY_PATH`: it
  carries an old libc and breaks every other program in that shell.
- Don't pass `-stack` to Vivado 2023.2 (the router crashes). Some shell
  aliases add it; call the binary by its full path.
- `LC_ALL=C` avoids a locale error when synthesis runs next to a simulation.
- In zsh, `V="vivado -mode batch"; $V ...` runs nothing (zsh doesn't split
  words). Use a function (the README's `viv`) or bash.

For the JTAG cable, install Vivado's cable drivers (udev rules) once:

```bash
sudo /opt/Xilinx/Vivado/2023.2/data/xicom/cable_drivers/lin64/install_script/install_drivers/install_drivers
```

## 2. Getting the source

```bash
git clone --recursive -b 5.0-040-56mhz https://github.com/ranzbak/MinimigAGA_TC64.git
cd MinimigAGA_TC64
```

In an existing clone, `git submodule update --init` does the same.

| Submodule               | What                                                                                                                                   | Needed for                                                                                                                                                  |
| ----------------------- | -------------------------------------------------------------------------------------------------------------------------------------- | ----------------------------------------------------------------------------------------------------------------------------------------------------------- |
| `lib/AP68040-faster`    | the faster 68040 CPU core (repository AP68040, branch `minimig-56mhz`), the CPU of the default build                                   | the bitstream; without it the build falls back to the pipelined core                                                                                        |
| `lib/AP68040-pipelined` | the pipelined 68040 CPU core                                                                                                           | the bitstream with `FASTER=0`                                                                                                                               |
| `lib/AP68040`           | the non-pipelined reference 68040 (branch `ap68040-reference` of the AP68040-pipelined repository); the core itself is no longer built | `ap040_bus16_adapter.v`, which the faster core's build (`FASTER`) and its `sim/ddr3_cpu` leg take from it, and the pipelined core's own `compat:` test legs |

All submodule URLs are HTTPS (since commit 829167b), so no GitHub SSH key is
needed. On 2026-09-25 each submodule's pinned commit was fetched from its
GitHub URL; a complete `--recursive` clone was not run for this document.

## 3. Building the bitstream

The build is always `tools/vivado/build_ap040.tcl`, from the command line or
from the Vivado GUI. The Vivado project `project_1/` holds only the base
design: the script adds the CPU core, the DDR3 fast RAM, the IP cores, the
CPU, DDR3 and board constraints and the generics for its run, and takes them
out again at the end. So **Generate Bitstream on `project_1` alone does not
build this design**; run the script (the GUI way is below). The runs use the
constraint fileset `XC7A100T`, not `constrs_1`.

### Once: create the project

`project_1/` is not in git. Create it from `rebuild.tcl`, from the repository
root (`rebuild.sh` finds Vivado and adds the `libtinfo.so.5` shim of section 1
by itself):

```bash
./rebuild.sh
```

It stops if `project_1/` already exists; move the old one aside
(`mv project_1 project_1.old`) to recreate it.

### Choose the board

The `BOARD` environment variable picks the core board and the IO board. All
three are the XC7A100T in the FGG676 package (`xc7a100tfgg676-2`).

| `BOARD`              | Core board                                    | IO board    | Status                                                                                                                                                                                                                                             |
| -------------------- | --------------------------------------------- | ----------- | -------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| unset (or `qmtech`)  | the older QMTech XC7A100T core board          | OpenAARS v5 | the shipping image                                                                                                                                                                                                                                 |
| `qmtech-v01`         | QMTech core board, schematic V01 (2021-01-09) | OpenAARS v5 | only the core LED moves (T23). The board is wired like the older one (its PDF's header table is wrong in places), so the default build boots on it too                                                                                             |
| `qmtech-v01-aars-v4` | the same V01 core board                       | OpenAARS v4 | **not working yet**: the first image showed no picture (2026-12-11); the SD card and SDRAM pin corrections made since are untested. No RTC, the floppy port is unused, and there is one UART: the control console on the CP2102N (no Amiga `SER:`) |

A board other than the default takes the constraint files of its directory
(`fpga/openaars/aars_v5.0/xc7a100t_v01/` or
`fpga/openaars/aars_v4.0/xc7a100t_v01/`) in place of the same-named files in
`fpga/openaars/aars_v5.0/xc7a100t/`, for that run only. Any other value stops
the build before the project is touched. The build log names the files it
used:

```bash
grep "^build_ap040.tcl: board" build/$N.log     # no line: the default board
```

### From the command line

Run from the repository root, in bash. `BOARD=` empty is the default board:

```bash
N=my_build                       # output directory under build/
BOARD=                           # or qmtech-v01, or qmtech-v01-aars-v4
mkdir -p build
env LD_LIBRARY_PATH=$HOME/lib/tinfo5 LC_ALL=C LANG=C BOARD=$BOARD \
    nice -n 19 /opt/Xilinx/Vivado/2023.2/bin/vivado -mode batch -nolog -nojournal \
    -source tools/vivado/build_ap040.tcl \
    -tclargs $PWD/build/$N 0 $PWD 1 20 1024 > build/$N.log 2>&1
grep -q "=== ALL DONE ===" build/$N.log && echo BUILD OK || grep "^ERROR" build/$N.log
```

This is the command of the current images (`0`: no ILA, the shipping
configuration). It takes about 35-40 minutes, synthesis included (the
2026-12-11 builds). The bitstream is `build/$N/minimig_openaars_top.bit`, next
to the timing and utilisation reports. Check that the log names the CPU you
meant:

```bash
grep -E "^build_ap040.tcl: (FASTER core|PIPELINED build|CPU constraints)" build/$N.log
```

The default build wants `FASTER core from .../lib/AP68040-faster/rtl` and
`cpu_r2.xdc (CPU_CLK_DIVIDE 20)`. Without the `lib/AP68040-faster` submodule
the script quietly builds the pipelined core instead (section 2).

**Arguments** of `build_ap040.tcl`, in order:

| #   | Value above     | Meaning                                                                                                                                                                                                                                       |
| --- | --------------- | --------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| 1   | `$PWD/build/$N` | where the bitstream and reports go                                                                                                                                                                                                            |
| 2   | `0`             | `1` adds the debug ILAs                                                                                                                                                                                                                       |
| 3   | `$PWD`          | the source tree to build                                                                                                                                                                                                                      |
| 4   | `1`             | posted stores in the data cache (`0` only for experiments)                                                                                                                                                                                    |
| 5   | `20`            | CPU clock divider: 20 = 113.4375 / 2 = 56.7 MHz, the default for the faster core (constraints `cpu_r2.xdc`); 30 = 113.4375 / 3 = 37.8 MHz is the pipelined core's (`FASTER=0`, `cpu.xdc`). Leave out arguments 5 and 6 for the core's default |
| 6   | `1024`          | CPU ILA depth (default 4096); use 1024 whenever argument 2 is `1`                                                                                                                                                                             |

**Environment switches:**

| Variable                                                      | Effect                                                                                                                                                                                                                                                                                                                       |
| ------------------------------------------------------------- | ---------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| `FASTER=0`                                                    | build the pipelined core (`lib/AP68040-pipelined`, the CPU switches below) instead of the faster core; pass divider `30`                                                                                                                                                                                                     |
| `FAST_DUAL=0`, `FAST_DC1ATC=0`, `FAST_BTIC=0`, `FAST_ICHIP=0` | the faster core without dual issue, the data ATC's own port, the BTIC, or code from chip RAM and ROM in the instruction cache (A/B legs; all default 1)                                                                                                                                                                      |
| `RV_DEBUG=1`                                                  | the LAB bitstream: the OSD host CPU with its RISC-V debug module                                                                                                                                                                                                                                                             |
| `SDC_ILA=1`                                                   | adds the SD card path ILA; `SDC_ILA_DEPTH` (default 2048) is its depth                                                                                                                                                                                                                                                       |
| `IMPL_EFFORT=high`                                            | stronger placement and routing directives for this run                                                                                                                                                                                                                                                                       |
| `FASTRAM_ILA=0`                                               | with ILAs on, keep only the CPU ILA (both don't fit in block RAM)                                                                                                                                                                                                                                                            |
| `AP040_PIPE_DIR=<dir>`                                        | build the pipelined core from another checkout                                                                                                                                                                                                                                                                               |
| `STOP_AFTER_ROUTE=1`                                          | stop before writing a bitstream (timing experiments)                                                                                                                                                                                                                                                                         |
| `BOARD=qmtech-v01`                                            | QMTech core board of schematic V01 2021-01-09 (N25Q064A flash, 2 LEDs) with OpenAARS v5: the files in `fpga/openaars/aars_v5.0/xc7a100t_v01/` replace their namesakes (only the core LED, T23: the board is otherwise wired like the older core, and the default build boots on it)                                          |
| `BOARD=qmtech-v01-aars-v4`                                    | The same V01 core board on OpenAARS v4: the files in `fpga/openaars/aars_v4.0/xc7a100t_v01/` (the v4 header wiring; not yet working: no picture on 2026-12-11, SD and SDRAM pins corrected since). The CP2102N carries the control console (UART 1); Amiga SER: and the RTC have no connection; the floppy port stays unused |

**CPU switches of the pipelined core** (only with `FASTER=0`; the faster core
ignores them). Without any of them the build is the configuration the
pipelined core's board images ran (since 2026-10-05, build/stage_r04mis): MMU and FPU in, and
`STORE_BUF FWD RAS PRECISE SB_MMU COPYBACK LDX BTFN DFP_MIS WALLOC` all `1`;
`BTB`, `MISPLIT`, `POST_CHIP`, `POST_CI` and `CWF` `0`. Set one to `0` (e.g. `COPYBACK=0`) for an A/B; the
build log's `PIPELINED build from` line lists what the run used.

| Variable                            | Default | Effect                                                                                                                                                                                                                  |
| ----------------------------------- | ------- | ----------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| `AP040_PIPE_MMU` / `AP040_PIPE_FPU` | 1       | the MMU / the FPU (`0`: a 68LC040, or no MMU)                                                                                                                                                                           |
| `STORE_BUF`                         | 1       | posted stores (findings/storebuf)                                                                                                                                                                                       |
| `FWD`, `RAS`                        | 1       | store-to-load forwarding, return-address stack                                                                                                                                                                          |
| `PRECISE`, `SB_MMU`                 | 1       | address-precise fast reads; posting with translation on                                                                                                                                                                 |
| `COPYBACK`                          | 1       | the copyback data cache (CM = 01 pages on the DDR3 board)                                                                                                                                                               |
| `LDX`, `BTFN`                       | 1       | late-operand load dispatch; forward branches guessed not taken                                                                                                                                                          |
| `DFP_MIS`                           | 1       | misaligned accesses served from the data cache                                                                                                                                                                          |
| `WALLOC`                            | 1       | write-allocate: a copyback store miss fills its line (needs `COPYBACK`)                                                                                                                                                 |
| `BTB`, `MISPLIT`                    | 0       | branch target buffer; misaligned split (both off: not board-proven)                                                                                                                                                     |
| `POST_CHIP`, `POST_CI`              | 0       | with the MMU on, stores to chip RAM (`POST_CHIP=1`) and to cache-inhibited pages (`POST_CI=1`: CM = 11 -- MuFastChip, a demo's DTT0 = $0000C060; `2`: CM = 10 as well) posted too (findings/postchip; not board-proven) |
| `CWF`                               | 0       | critical-word-first data-cache line fills with early restart: a read miss fetches the missed longword first, the CPU goes on when it arrives and the line finishes in the background (M68040UM 4.6.1; not board-proven) |

Without `AP040_PIPE_DIR`, the script uses the `lib/AP68040-pipelined`
submodule. It sets its options on the project for the one run and clears them
afterwards, and it re-synthesises only when sources or options changed.

### From the Vivado GUI

The GUI runs the same script, so the result is the same bitstream. Two ways:

**Start the GUI with the build.** From the repository root, in bash:

```bash
N=my_build
BOARD=                           # or qmtech-v01, or qmtech-v01-aars-v4
mkdir -p build
env LD_LIBRARY_PATH=$HOME/lib/tinfo5 LC_ALL=C LANG=C BOARD=$BOARD \
    /opt/Xilinx/Vivado/2023.2/bin/vivado -mode gui -log build/$N.log -nojournal \
    -source tools/vivado/build_ap040.tcl \
    -tclargs $PWD/build/$N 0 $PWD 1 20 1024
```

The GUI opens `project_1`, synthesises and implements (the Design Runs tab
shows the progress; the Tcl Console is busy until the end) and finishes with
`=== ALL DONE ===` in the Tcl Console and the implemented design open.

**From the Tcl Console of a running Vivado.** Start Vivado with the same
environment (`env LD_LIBRARY_PATH=$HOME/lib/tinfo5 LC_ALL=C LANG=C /opt/Xilinx/Vivado/2023.2/bin/vivado`). The script opens `project_1` itself,
so no project may be open: on the Welcome page, or after **File → Project →
Close**. Then, in the Tcl Console (`/path/to/MinimigAGA_TC64` is your clone):

```tcl
cd /path/to/MinimigAGA_TC64
set N my_build
set ::env(BOARD) qmtech-v01        ;# the default board: unset -nocomplain ::env(BOARD)
set argv [list [pwd]/build/$N 0 [pwd] 1 20 1024]
source -notrace tools/vivado/build_ap040.tcl
```

`::env(...)` stays set for the rest of the Vivado session: unset `BOARD` (and
any other switch you set) before the next build, and close the project
before sourcing the script again.

**Afterwards, in either case:**

- The bitstream and the reports are in `build/$N/`, as from the command line.
  While the implemented design is open, **Reports → Timing → Report Timing
  Summary** and the other reports can be run on it interactively.
- **Don't use Run Synthesis, Run Implementation or Generate Bitstream** in the
  Flow Navigator. The script has put the project back to its base state
  (generics cleared, the CPU core's sources disabled, the board's constraint
  files removed), so those build a different, wrong design. Build again with
  the script.
- To look at the routed design later, open its checkpoint without the
  project: **File → Checkpoint → Open**,
  `project_1/project_1.runs/impl_1/minimig_openaars_top_postroute_physopt.dcp`.
  That is the final design, the one the bitstream is written from: the script
  turns on post-route physical optimisation, so `..._routed.dcp` is the step
  before it. The next build overwrites both.
- Loading the bitstream: section 4, or the Hardware Manager.

### When a build dies halfway

A build that stops before `=== ALL DONE ===` (an error, Ctrl-C, a crash)
doesn't restore the project. The next build sets the generics and the CPU
sources itself, but not the board files: after a `BOARD=qmtech-v01...` run
dies, its constraint files stay in the `XC7A100T` fileset and their
`aars_v5.0/xc7a100t` namesakes stay disabled, and a later default build
quietly uses them (a rerun for the same board doesn't help either: it ends
with the namesakes still disabled). So after a board build dies, fix the
project before the next build.

The sure fix is a new project: `mv project_1 project_1.old && ./rebuild.sh`.
In place, with no build running (Tcl Console, or `vivado -mode tcl`, from the
repository root):

```tcl
open_project project_1/project_1.xpr
foreach f [get_files -quiet -of_objects [get_filesets XC7A100T] */xc7a100t_v01/*] {
    remove_files -fileset XC7A100T $f
}
foreach f [get_files -quiet -of_objects [get_filesets XC7A100T] */aars_v5.0/xc7a100t/*.xdc] {
    set_property IS_ENABLED [expr {[file tail $f] ne "cpu_r2.xdc"}] $f
}
close_project
```

(`cpu_r2.xdc` off and `cpu.xdc` on is the project's resting state; every
build sets the one it needs.)

Notes:

- Builds use `project_1/` inside the tree, so two builds in one tree collide,
  and a GUI with `project_1` open must not run next to a command-line build.
  The runbook (section 2.5) shows how to build a second copy.
- The boot loader's ROM, `fw/ctrl_boot/OSDBoot_rv_ROM.vhd`, goes into the
  bitstream. It is committed together with its sources and
  `make -C fw/ctrl_boot` rebuilds it byte for byte (section 6).

### Checking timing

```bash
grep -E "^(clk_114 +clk_38|clk_38 +clk_38|clk_38 +clk_114|clk_gen_sdram +clk_114) " \
  build/$N/clock_interaction.rpt | awk '{printf "%-14s -> %-14s WNS %7s  fail %s / %s\n",$1,$2,$6,$8,$9}'
```

- The CPU clock rows (`clk_114 -> clk_38`, `clk_38 -> clk_38`,
  `clk_38 -> clk_114`) must show `fail 0`. The CPU clock keeps the name
  `clk_38` at divider 20 too, where it runs at 56.7 MHz (`cpu_r2.xdc`).
- `clk_gen_sdram -> clk_114` fails on **16 endpoints** (the SDRAM data input
  registers) by about -0.3 to -0.65 ns in every build since the start of the
  project, including the ones that work on the board. That's known. More
  endpoints, or a much worse number, is a new problem.
- `build/$N/timing_summary.rpt` has the full picture.

## 4. Loading the bitstream over JTAG

Temporary: it lasts until the board is powered off. Connect the JTAG cable,
then:

```bash
env LD_LIBRARY_PATH=$HOME/lib/tinfo5 LC_ALL=C LANG=C \
    /opt/Xilinx/Vivado/2023.2/bin/vivado -mode batch -nolog -nojournal \
    -source tools/vivado/program.tcl \
    -tclargs $PWD/build/$N/minimig_openaars_top.bit 2>&1 | grep -E "^===|ERROR"
```

It prints `=== DONE: ...minimig_openaars_top.bit loaded, DONE pin = 1 ===`.
Only one Vivado session may use the cable at a time: close the GUI's Hardware
Manager first.

In the GUI: Flow Navigator (or the Welcome page) → **Open Hardware Manager** →
**Open Target** → **Auto Connect**, then **Program Device** → `xc7a100t_0`,
Bitstream file `build/$N/minimig_openaars_top.bit`, Debug probes file empty
(or the `.ltx` next to the bitstream for an ILA build) → **Program**.

After a JTAG load: no HDMI picture can just mean the board needs a power cycle,
and RTG should only be judged after a cold start. See
[troubleshooting.md](troubleshooting.md).

## 5. Writing the flash (permanent)

The project's boards get their image for good in the Vivado GUI's Hardware
Manager, below. Only flash an image that has worked when loaded over JTAG.

The constraints set the configuration to 4-bit SPI (`SPI_BUSWIDTH 4`) at
3.3 V (`fpga/openaars/aars_v5.0/xc7a100t/generic.xdc`); they don't name the
flash chip. When in doubt, read its marking on your board. The parts, with their names in
Vivado 2023.2's flash list (`data/xicom/xicom_cfgmem_part_table.csv`):

| Core board                                     | Flash                                         | Vivado part                                              | Size  |
| ---------------------------------------------- | --------------------------------------------- | -------------------------------------------------------- | ----- |
| the older QMTech XC7A100T (default `BOARD`)    | Micron **MT25QL128** (confirmed on the board) | `mt25ql128-spi-x1_x2_x4` (also listed as `n25q128-3.3v`) | 16 MB |
| V01 (`BOARD=qmtech-v01`, `qmtech-v01-aars-v4`) | Micron **N25Q064A** (V01 schematic)           | `n25q64-3.3v-spi-x1_x2_x4`                               | 8 MB  |

1. **Tools → Generate Memory Configuration File**: format MCS, memory part the
   board's flash (table above), interface SPIx4, load the `.bit` at address
   `0x00000000`, write for example `build/$N/minimig_openaars_top.mcs`.
1. **Open Hardware Manager → Open Target → Auto Connect.**
1. Right-click the `xc7a100t_0` device → **Add Configuration Memory Device** →
   the same part.
1. **Program Configuration Memory Device** with the `.mcs`, with Erase,
   Program and Verify ticked.
1. When it reports success, power-cycle the board and check it boots the new
   image.

**From the command line:** no flash script is committed. The README's quick
start, step 6, writes one to `build/flash.tcl` and runs it: `write_cfgmem`
(`-size` 16 or 8, `-interface SPIx4`, the `.bit` at `0x00000000`) followed by
the Hardware Manager's own sequence (`create_hw_cfgmem` with the part above,
`program_hw_cfgmem` with erase, program and verify, then `boot_hw_device`).
It is Vivado's standard sequence and has not yet been run on the board.

## 6. Building the OSD firmware

The firmware runs on the OSD host CPU, a VexRiscv RV32IMC soft CPU
(`rtl/host/rv_hostcpu.v`), and is built with the pinned xPack
`riscv-none-elf-gcc` 15.2.0-1. Details: [fw/ctrl/README.md](../fw/ctrl/README.md),
[tools/riscv/README.md](../tools/riscv/README.md).

**Packages and the toolchain, once** (Ubuntu 24.04). `fetch-xpack.sh`
downloads the toolchain into `~/opt/xpack-riscv-none-elf-gcc-15.2.0-1` and
checks its sha256; newlib-nano comes with it:

```bash
sudo apt install build-essential gcc-multilib git curl python3 xxd mtools dosfstools fdisk
bash tools/riscv/fetch-xpack.sh
bash tools/riscv/check-toolchain.sh
```

Another install of the toolchain: put `RV_GCC_DIR=... RV_PREFIX=...` in front
of every `make` (`tools/riscv/toolchain.mk`).

**The firmware** (the boot loader first: the firmware's `check` reads its map):

```bash
make -C fw/ctrl_boot
make -C fw/ctrl
make -C fw/ctrl check
```

It writes `fw/ctrl/build/RV32OSDB.BIN` (and `fw/ctrl/build/version.h` with the
build date; `build/` is not in git). Copy it to the root of the SD card as
`RV32OSDB.BIN`. No bitstream rebuild or JTAG load is needed: the boot loader
reads it from the card at every power-on and after a card swap. The host
tests: `make -C fw/ctrl/test`.

Build the firmware and the bitstream from the same commit: the HDMI clock
delay the firmware sets (`fw/ctrl/adv7511.c`, register `0xBA`) has to match
the bitstream's video output timing
([troubleshooting.md](troubleshooting.md#2-firmware-and-bitstream-belong-together)).

**The boot loader** (`fw/ctrl_boot`) is part of the bitstream as
`OSDBoot_rv_ROM.vhd`. It looks for `RV32OSDB.BIN` on the card and runs it only
when the file's lock-step trailer names this bitstream's SD card peripheral
(otherwise it stops with **FIRMWARE MISMATCH**, white on red, on the screen, a
message on the UART and a cyan screen). The firmware is the same for every
`BOARD`. The name
is written once, in `fw/ctrl/fwname.mk`, for both builds; `make -C fw/ctrl check` fails if the committed boot loader looks for another one. Bitstreams
from before the SD card peripheral load `RV32OSDA.BIN` instead, so one card
can hold the firmware of both. Rebuilding it
(`make -C fw/ctrl_boot`) reproduces the committed `OSDBoot_rv.bin` and
`OSDBoot_rv_ROM.vhd`; when its sources change, commit both with them and
rebuild the bitstream.
