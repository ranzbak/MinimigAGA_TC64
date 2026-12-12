# Minimig AGA with a pipelined 68040, for OpenAARS

An Amiga in an FPGA: the Minimig AGA chipset with a pipelined MC68040 CPU
(MMU and FPU included), for the [OpenAARS](https://github.com/ranzbak/qmtech_minimig)
IO board version 5.0 with the QMTech "Xilinx FPGA Artix7 development board
XC7A100T DDR3" core board. This is the `5.0-040-56mhz` branch.

The IO board design is at
[github.com/ranzbak/qmtech_minimig](https://github.com/ranzbak/qmtech_minimig).
It's made in KiCad 5 and is free to use. The core board can be bought on eBay
or AliExpress.

**Only this board is built and maintained.** The other ports under `fpga/`
(MiST, Chameleon v1/v2, DE0-Nano, DE10-Lite, virtual) share RTL with this
build but don't build from this branch. Tag `d3_stable` is the last version
that builds them, with the TG68K CPU; tag `osd-832-final` is the last one with
their EightThirtyTwo OSD host CPU ([fpga/README.md](fpga/README.md)).

## What you get

- **CPU:** a pipelined MC68040 with MMU, FPU (the 68040's hardware subset)
  and instruction and data caches. The default build uses the `faster` core of
  [AP68040](https://github.com/ranzbak/AP68040) (branch `minimig-56mhz`) at
  56.7 MHz; `FASTER=0` builds the earlier
  [AP68040-pipelined](https://github.com/ranzbak/AP68040-pipelined) at 37.8 MHz.
- **Chipset:** OCS, ECS or AGA, PAL or NTSC.
- **Memory:** up to 2 MB chip RAM, 1.5 MB slow RAM, 8 MB Zorro II fast RAM,
  and Zorro III fast RAM on the SDRAM and, 256 MB, on the core board's DDR3.
- **Video:** HDMI at 1280x720, 50 or 60 Hz, scaled from the Amiga picture,
  plus a Picasso96 RTG screen.
- **Sound:** Paula, a Toccata-compatible Zorro II sound card, floppy drive
  sounds.
- **Storage:** hard disk images (HDF) and floppy images (ADF) on a FAT32 SD card.
- **Input:** PS/2 keyboard and mouse (scroll wheel supported), two joystick ports.
- **Also:** a battery-backed real-time clock, HRTmon, an on-screen menu (OSD)
  run by a VexRiscv RV32IMC soft CPU.

Details and addresses: [doc/hardware.md](doc/hardware.md).

## Status (October 2026)

Experimental and still under test. Seen on the board so far:

- Kickstart 3.1.4 boots to Workbench.
- xSysInfo reports **1.44x** the speed of an A4000/040 at 25 MHz
  (47,413 Dhrystones) with the DDR3 fast RAM set to CopyBack in the MMU
  configuration; 1.13x (37,324) before the copyback cache and the
  misaligned-access work went in. A prototype with write-allocate on top
  (in development) reaches **1.50x (49,444)**, about 99 % of a real 68040
  per clock.
- With CopyBack on, restart with the OSD's reboot or a power cycle, not
  Ctrl-Amiga-Amiga: the keyboard reset does not yet write the cache back first
  ([doc/backlog.md](doc/backlog.md)).
- The WinUAE cputest 68040 disk ran for 2 hours without an error, Frontier:
  Elite II ran all night, and AIBB's Beachball test (68020 code with the FPU)
  completes.
- **Open problem:** the AIBB FPU FLOPS test crashes.
- **Serial port: 57600 baud is the practical maximum**, as on a real Amiga.
  Paula has a one-byte receive buffer, so at 115200 the CPU must read every
  byte within 87 us; under load (disk writes, heavy chipset DMA) it sometimes
  cannot, and bytes are lost (ZMODEM recovers, but slowly). 57600 is clean:
  a full ADF over ZMODEM with one retry. Real Amigas had the same limit and
  used buffered serial hardware (A2232, GVP IO Extender, Silversurfer) for
  115200\. Chip slots Fast (OSD, Chipset page) makes short bursts at 115200
  clean, but not a transfer to disk.

The 68040 has no hardware for some FPU instructions (sine, logarithms and so
on). As on a real 68040, those need an FPU emulation library such as
`68040.library`. See [doc/workbench-setup.md](doc/workbench-setup.md).

## Quick start: from a clone to a booting board

The commands are for Linux (written on Ubuntu 24.04), in bash or zsh, from the
repository root. Details and every option: [doc/building.md](doc/building.md).

### Which board do you have?

All supported boards carry the XC7A100T (`xc7a100tfgg676-2`). Pick the
`BOARD` value for the build, and the flash part for step 6.

| Core board                                    | IO board    | `BOARD`              | Configuration flash (Vivado part)                  | Status                                                                 |
| --------------------------------------------- | ----------- | -------------------- | -------------------------------------------------- | ---------------------------------------------------------------------- |
| the older QMTech XC7A100T DDR3 core board     | OpenAARS v5 | empty (or `qmtech`)  | Micron MT25QL128, 16 MB (`mt25ql128-spi-x1_x2_x4`) | the shipping image                                                     |
| QMTech core board, schematic V01 (2021-01-09) | OpenAARS v5 | `qmtech-v01`         | Micron N25Q064A, 8 MB (`n25q64-3.3v-spi-x1_x2_x4`) | works; only the core LED differs, so the default image boots on it too |
| QMTech core board V01                         | OpenAARS v4 | `qmtech-v01-aars-v4` | N25Q064A, 8 MB                                     | **not working yet**: no picture so far                                 |

The MT25QL128 is confirmed on the older board; the N25Q064A is what the V01
schematic lists. If your board differs, read the marking on the 8-pin flash
chip next to the FPGA and pick that part in Vivado.

### 1. Get the source

```bash
git clone --recursive -b 5.0-040-56mhz https://github.com/ranzbak/MinimigAGA_TC64.git
cd MinimigAGA_TC64
```

### 2. Install the tools (once)

- **Vivado 2023.2** (the free ML Standard edition covers the XC7A100T) from
  AMD, installed in `/opt/Xilinx`, with Artix-7 support. Other versions won't
  open the project. Then the JTAG cable drivers:

  ```bash
  sudo /opt/Xilinx/Vivado/2023.2/data/xicom/cable_drivers/lin64/install_script/install_drivers/install_drivers
  ```

- **The `libtinfo.so.5` shim** Vivado 2023.2 needs on current Ubuntu, and a
  shell function `viv` that runs Vivado with it. Define `viv` in every new
  shell (or put it in `~/.bashrc`). It calls the binary by its full path:
  never pass `-stack` to Vivado 2023.2 (its router crashes), which some
  aliases do.

  ```bash
  mkdir -p ~/lib/tinfo5
  ln -sf /lib/x86_64-linux-gnu/libtinfo.so.6 ~/lib/tinfo5/libtinfo.so.5
  viv() { env LD_LIBRARY_PATH=$HOME/lib/tinfo5 LC_ALL=C LANG=C /opt/Xilinx/Vivado/2023.2/bin/vivado "$@"; }
  viv -version
  ```

- **The RISC-V toolchain** for the OSD firmware (the pinned xPack
  `riscv-none-elf-gcc` 15.2.0-1, downloaded into `~/opt` and checked) and the
  host packages:

  ```bash
  sudo apt install build-essential gcc-multilib git curl python3 xxd mtools dosfstools fdisk
  bash tools/riscv/fetch-xpack.sh
  bash tools/riscv/check-toolchain.sh
  ```

### 3. Build the bitstream

```bash
./rebuild.sh                    # once: creates the Vivado project project_1/
export BOARD=                   # your board's value from the table; empty = the older QMTech board
N=my_build                      # output directory under build/
mkdir -p build
viv -mode batch -nolog -nojournal -source tools/vivado/build_ap040.tcl \
    -tclargs $PWD/build/$N 0 $PWD 1 20 1024 > build/$N.log 2>&1
grep -q "=== ALL DONE ===" build/$N.log && echo BUILD OK || grep "^ERROR" build/$N.log
```

It takes about 40 minutes. The bitstream is
`build/$N/minimig_openaars_top.bit`. Always build with this script, not with
Vivado's Generate Bitstream on `project_1` alone (that builds an incomplete
design; [doc/building.md](doc/building.md#3-building-the-bitstream) says why).

### 4. Build the OSD firmware and prepare the SD card

```bash
make -C fw/ctrl_boot && make -C fw/ctrl
cp fw/ctrl/build/RV32OSDB.BIN /path/to/sdcard/
```

The firmware is the same for every board. **Build it from the same commit as
the bitstream:** the boot loader in the bitstream checks the version trailer
of `RV32OSDB.BIN` and, when it doesn't match, stops with **FIRMWARE MISMATCH**
on the screen. The card is FAT32 and also needs a Kickstart ROM (`KICK.ROM`);
the full list is in [doc/getting-started.md](doc/getting-started.md#preparing-the-sd-card).
(Bitstreams from before the SD card peripheral load `RV32OSDA.BIN`; keep both
files on the card to boot either.)

### 5. Load the bitstream over JTAG (until the next power-off)

Connect a JTAG cable Vivado supports to the core board's JTAG header, power
the board, then:

```bash
viv -mode batch -nolog -nojournal -source tools/vivado/program.tcl \
    -tclargs $PWD/build/$N/minimig_openaars_top.bit 2>&1 | grep -E "^===|ERROR"
```

It prints `=== DONE: ... loaded, DONE pin = 1 ===`. With the SD card in,
the board boots: press **F12** for the menu, pick a hard disk or floppy image.
No picture after a JTAG load can just mean the board wants a power cycle
([doc/troubleshooting.md](doc/troubleshooting.md)).

### 6. Write the flash (boots by itself at every power-on)

Only flash an image that worked when loaded over JTAG. This writes
`build/flash.tcl` once (`build/` is not in git), then converts the bitstream to
an `.mcs` file and writes, verifies and boots the flash over JTAG. Pass your
board's flash part and its size in MB from the table:

```bash
cat > build/flash.tcl <<'EOF'
# flash.tcl <bitstream> <Vivado flash part> <flash size in MB>
lassign $argv bit part size
set mcs [file rootname $bit].mcs
write_cfgmem -force -format mcs -size $size -interface SPIx4 \
    -loadbit "up 0x00000000 $bit" -file $mcs
set cfgpart [lindex [get_cfgmem_parts $part] 0]
if {$cfgpart eq ""} { error "no flash part '$part' in this Vivado" }
open_hw_manager
connect_hw_server -allow_non_jtag
open_hw_target
set dev [lindex [get_hw_devices xc7a100t*] 0]
current_hw_device $dev
refresh_hw_device -update_hw_probes false $dev
create_hw_cfgmem -hw_device $dev $cfgpart
set mem [get_property PROGRAM.HW_CFGMEM $dev]
set_property PROGRAM.FILES [list $mcs] $mem
set_property PROGRAM.ADDRESS_RANGE use_file $mem
set_property PROGRAM.UNUSED_PIN_TERMINATION pull-none $mem
set_property PROGRAM.BLANK_CHECK 0 $mem
set_property PROGRAM.ERASE 1 $mem
set_property PROGRAM.CFG_PROGRAM 1 $mem
set_property PROGRAM.VERIFY 1 $mem
set_property PROGRAM.CHECKSUM 0 $mem
create_hw_bitstream -hw_device $dev [get_property PROGRAM.HW_CFGMEM_BITFILE $dev]
program_hw_devices $dev
refresh_hw_device $dev
program_hw_cfgmem -hw_cfgmem $mem
puts "=== FLASHED and verified: $mcs ($part) ==="
boot_hw_device $dev
close_hw_manager
EOF
# the older QMTech board; a V01 board: n25q64-3.3v-spi-x1_x2_x4 8
viv -mode batch -nolog -nojournal -source build/flash.tcl \
    -tclargs $PWD/build/$N/minimig_openaars_top.bit mt25ql128-spi-x1_x2_x4 16 \
    2>&1 | tee build/flash.log | grep -E "^===|ERROR"
```

It ends with `=== FLASHED and verified ... ===` and the board starts from the
flash. Power-cycle it once to check. This script is the standard Vivado flash
sequence and has not yet been run on the project's boards; the GUI way below
is the one in use.

### 7. The same in the Vivado GUI

- **Open the design:** `viv project_1/project_1.xpr &` opens the project to
  browse the sources. Don't press Run Synthesis, Run Implementation or
  Generate Bitstream there: build with the script. Close the project before a
  command-line build (both use `project_1`).

- **Build from the GUI:** start Vivado with the build. It opens `project_1`,
  runs synthesis and implementation (Design Runs tab) and ends with
  `=== ALL DONE ===` in the Tcl Console and the implemented design open, for
  timing and utilisation reports:

  ```bash
  viv -mode gui -log build/$N.log -nojournal -source tools/vivado/build_ap040.tcl \
      -tclargs $PWD/build/$N 0 $PWD 1 20 1024
  ```

  A Vivado that is already running can run the build from its Tcl Console:
  [doc/building.md](doc/building.md#from-the-vivado-gui).

- **Program the FPGA:** Flow Navigator → **Open Hardware Manager** → **Open
  Target** → **Auto Connect**, then **Program Device** → `xc7a100t_0`,
  Bitstream file `build/<name>/minimig_openaars_top.bit` → **Program**.

- **Write the flash:** **Tools → Generate Memory Configuration File** (MCS,
  your board's flash part, SPIx4, the `.bit` at address 0), then in the
  Hardware Manager right-click `xc7a100t_0` → **Add Configuration Memory
  Device** → the same part → **Program Configuration Memory Device** with the
  `.mcs`, Erase, Program and Verify ticked. Step by step:
  [doc/building.md](doc/building.md#5-writing-the-flash-permanent).

Only one program can use the JTAG cable at a time: close the Hardware Manager
in the GUI before you run the command-line scripts, and the other way round.

### 8. Next

A Workbench with the FPU, MMU and RTG screen working:
[doc/workbench-setup.md](doc/workbench-setup.md).

Something odd? Read [doc/troubleshooting.md](doc/troubleshooting.md) first:
several symptoms have a simple cause, such as a board that needs a power cycle.

## Documentation

| Document                                               | For        | What's in it                                                        |
| ------------------------------------------------------ | ---------- | ------------------------------------------------------------------- |
| [doc/getting-started.md](doc/getting-started.md)       | users      | SD card, first boot, OSD keys and menus                             |
| [doc/workbench-setup.md](doc/workbench-setup.md)       | users      | Workbench HDF, 68040/FPU/MMU libraries, RTG, sound, clock, fast RAM |
| [doc/troubleshooting.md](doc/troubleshooting.md)       | users      | symptom, cause, fix                                                 |
| [doc/hardware.md](doc/hardware.md)                     | everyone   | the emulated machine and its memory map                             |
| [doc/building.md](doc/building.md)                     | developers | toolchains, bitstream and firmware builds, JTAG, flash              |
| [doc/simulation.md](doc/simulation.md)                 | developers | the test benches and how to run them                                |
| [doc/build-program-test.md](doc/build-program-test.md) | developers | the detailed build, program and hardware-test runbook               |

## No warranty

This is experimental hardware description and firmware, provided as is,
without warranty of any kind. You use it at your own risk, including the risk
to your hardware and your data. See the license below and [LICENSE](LICENSE).

### Foreword

[minimig](http://en.wikipedia.org/wiki/Minimig) (short for Mini Amiga) is an open source re-implementation of an Amiga using a field-programmable gate array (FPGA). Original minimig author is Dennis van Weeren.

[Amiga](http://en.wikipedia.org/wiki/Amiga_500) was an amazing personal computer, announced around 1984, which - at the time - far surpassed any other personal computer on the market, with advanced graphic & sound capabilities, not to mention its great OS with preemptive multitasking capabilities.

This minimig variant has been upgraded with [AGA chipset](http://en.wikipedia.org/wiki/Amiga_Advanced_Graphics_Architecture) capabilites, which allows it to emulate the latest Amiga models ([Amiga 1200](http://en.wikipedia.org/wiki/Amiga_1200), [Amiga 4000](http://en.wikipedia.org/wiki/Amiga_4000) and (partially) [Amiga CD32](http://en.wikipedia.org/wiki/Amiga_CD32)). Ofcourse it also supports previous OCS/ECS Amigas like [Amiga 500](http://en.wikipedia.org/wiki/Amiga_500), [Amiga 600](http://en.wikipedia.org/wiki/Amiga_600) etc.

## Links & more info

Rok Krajnc's page [somuch.guru](http://somuch.guru/).

Further info about minimig can be found on the [Minimig Discussion Forum](http://www.minimig.net/).

The Turbo Chameleon 64 - [Individual Computers]http://wiki.icomp.de/wiki/Chameleon

MiST board support & other cores on the [MiST Project Page](https://github.com/mist-devel/mist-board/wiki)

## Credits

This project contains code written by:

- Jakub Bednarski
- Sascha Boing
- Tobias Gubener
- Till Harbaum
- Rok Krajnc
- Alastair M. Robinson
- Gyorgy Szombathelyi
- Dennis van Weeren

All code is copyright © 2005 - 2020 and the property of its respective authors.

### The 68040 CPU core

The CPU is [AP68040-pipelined](https://github.com/ranzbak/AP68040-pipelined)
(the `lib/AP68040-pipelined` submodule), a fork of
[AP68040](https://github.com/nonarkitten/AP68040):

- **Adam Polkosnik** wrote AP68040, the original sequential 68040 core with its
  MMU, FPU, caches and test benches, as part of
  [Minimig-AGA_MiSTer](https://github.com/apolkosnik/Minimig-AGA_MiSTer).
- **Renee Cousins (nonarkitten)** started the six-stage pipelined core.
- **Paul Honig** completed the pipelined core (the full integer ISA,
  exceptions, MMU, FPU, split read paths and timing closure) and its Minimig
  integration.

## License

This program is free software: you can redistribute it and/or modify
it under the terms of the GNU General Public License as published by
the Free Software Foundation, either version 3 of the License, or
(at your option) any later version.

This program is distributed in the hope that it will be useful,
but WITHOUT ANY WARRANTY; without even the implied warranty of
MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE. See the
GNU General Public License for more details.

You should have received a copy of the GNU General Public License
along with this program. If not, see <http://www.gnu.org/licenses/>.

## Sources

This sourcecode is based on Rok's previous project ([minimig-de1](https://github.com/rkrajnc/minimig-de1)), and it continues from there. It was split into a new project to allow changes that would never fit in the FPGA on the DE1 board.

Original minimig sources from Dennis van Weeren with updates by Jakub Bednarski are published on [Google Code](http://code.google.com/p/minimig/).

Some minimig updates are published on the [Minimig Discussion Forum](http://www.minimig.net/), done by Sascha Boing.

ARM firmware updates and minimig-tc64 port changes by Christian Vogelsang ([minimig_tc64](https://github.com/cnvogelg/minimig_tc64)) and A.M. Robinson ([minimig_tc64](https://github.com/robinsonb5/minimig_tc64)).

MiST board & firmware by Till Harbaum ([MiST](https://code.google.com/p/mist-board/)).

TG68K.C core by Tobias Gubener.
