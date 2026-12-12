# Workbench setup

How to get a Workbench hard disk image that uses this machine properly: the
68040's FPU and MMU, the RTG screen, the sound card, the clock and the fast
RAM. Start with [getting-started.md](getting-started.md) if the board doesn't
boot yet.

Everything below is done inside AmigaOS unless it says otherwise. Steps that
were checked on this board say so; the rest is marked.

## 1. The base image: HstWB Installer

Build the Workbench HDF on a PC with
[HstWB Installer](https://hstwb.firstrealize.com/download), following its own
documentation. It needs your own AmigaOS installation files and a matching
Kickstart ROM (Amiga Forever has both). For this board:

- **Image size under 4 GB.** The SD card is FAT32, which can't hold a larger
  file.
- **Kickstart matching the OS.** Kickstart 3.1.4 (46.143) for OS 3.1.4, or
  3.2 (47.x) for OS 3.2. Put the ROM on the SD card and select it in the OSD
  (Memory → ROM).
- Copy the HDF to the SD card, then in the OSD: Harddisks → IDE on → Master →
  `Hardfile (disk img)` → choose the file. The OSD detects the image type by
  itself.

The image used for the board tests is built this way.

Set the OSD as in [getting-started.md](getting-started.md#settings-for-workbench)
(AGA, 2 MB chip RAM, FAST = Maximum, Turbo = BOTH) and save the configuration.

## 2. The 68040, its FPU and MMU: MMULib

The core is a 68040 with the MMU and the 68040's FPU hardware. Like a real
68040 it doesn't implement some FPU instructions (FSIN, FETOX, FLOGN, packed
decimal and others) in hardware. They trap, and a library has to emulate them:
the FPSP (floating-point software package). Without it, programs that use
those instructions crash.

Install Thomas Richter's **MMULib**: its `68040.library` (with the FPSP) and
`mmu.library`, both into `LIBS:`, following MMULib's own instructions. MMULib
is on Aminet (`util/libs/MMULib.lha`) (unverified link).

- **Checked:** `68040.library` version 40.2 from MMULib. Its FPSP passes 278
  checks on this CPU core in simulation, and AIBB's Beachball test (which uses
  the FPU) completes on the board.
- **SetPatch** loads `68040.library` at boot when it finds a 68040. Keep
  SetPatch as the first command in `S:Startup-Sequence`, as the standard
  script has it. (Standard AmigaOS behaviour, not checked separately here.)
- After a reboot, SysInfo or ShowConfig should report a 68040 with an FPU.

The OSD's Chipset page shows the CPU as `68040/FPU/MMU`: that's what the
bitstream contains, not a setting.

## 3. RTG screen: Picasso96 and minimig.card

The core has a simple RTG (retargetable graphics) display for Picasso96. Its
driver is `minimig.card`, in [amiga_sw/rtg](../amiga_sw/rtg) in this
repository (by Alastair M. Robinson, LGPL 2.1).

**Install the driver** (from `amiga_sw/rtg/README`):

1. Install Picasso96 with its installer. When it asks for a card, pick any
   (the steps below assume PicassoIV). It creates a monitor file in
   `DEVS:Monitors`.
1. Rename that monitor file (`PicassoIV`) to `Minimig`.
1. Edit the icon's tool types: set `BOARDTYPE` to `minimig`.
1. Copy `minimig.card` to `LIBS:Picasso96/`.
1. Reboot, then run Picasso96Mode (Workbench → Prefs) to set up screen modes.

**Add the MMU line.** With `68040.library` and `mmu.library` loaded, the MMU
tables don't cover the RTG registers at `$B80000`, so the driver can't find
the board and Picasso96 says there's no board. Tell `mmu.library` about that
range. In a Shell:

```
Echo >ENVARC:MMU-Configuration "SetCacheMode 0x00b80000 0x00080000 Valid IOSpace CacheInhibit"
Copy ENVARC:MMU-Configuration ENV:
```

If `ENVARC:MMU-Configuration` already exists, add the line with an editor
instead: the `Echo` above replaces the file. Then reboot.

**Keep the RTG screen memory write-through.** The RTG display reads its
picture straight from the Zorro II fast RAM (`$200000`-`$9FFFFF`), where the
driver allocates it. The core has a copyback data cache (since October 2026,
in the default build); in copyback it would hold the pixels the CPU draws in
the cache, and the screen would show old ones.
Mark the Zorro II board write-through by adding this line to
`ENVARC:MMU-Configuration` with an editor:

```
SetCacheMode 0x00200000 0x00800000 Valid WriteThrough
```

Then copy the file to `ENV:` and reboot, as above. Programs mostly run from
the DDR3 board (see [DDR3First](#let-programs-use-the-ddr3-board-first)), so
this costs little. (The line's syntax follows MMULib's `MMU-Configuration`;
not yet tried on the board.)

**Screen modes.** The HDMI output limits which modes give a stable picture.
These worked on Paul's display (enter them in Picasso96Mode):

| Resolution | Depth   | Width | Height | Clock | il  | ds  | or   | Framesize | BorderSize | pos | syncsize | syncpol | freq  |
| ---------- | ------- | ----- | ------ | ----- | --- | --- | ---- | --------- | ---------- | --- | -------- | ------- | ----- |
| 1024x768   | HiColor | 1024  | 768    | 56.72 |     |     | hor  | 1279      | 8          | 0   | 64       |         | 44kHz |
|            |         |       |        |       |     |     | vert | 802       | 0          | 18  | 8        |         | 55Hz  |
| 800x600    | HiColor | 800   | 600    | 56.72 |     |     | hor  | 1280      | 24         | 96  | 64       |         | 44Khz |
|            |         |       |        |       |     |     | vert | 768       | 0          | 0   | 6        |         | 57Hz  |
| 832x480    | 256Col  | 832   | 480    | 28.36 |     |     | hor  | 1012      | 0          | 55  | 64       |         | 28kHz |
|            |         |       |        |       |     |     | vert | 560       | 0          | 38  | 8        |         | 50hz  |
| 720x480    | HiColor | 720   | 480    | 28.36 |     |     | hor  | 940       | 0          | 72  | 64       |         | 30kHz |
|            |         |       |        |       |     |     | vert | 588       | 0          | 98  | 8        |         | 51hz  |

Since October 2026 an RTG mode whose frame has 736 to 775 lines (the
1280x720 modes below: 754 lines at 50 Hz, 757 at 60 Hz) is shown 1:1 (one
HD pixel per RTG pixel) and centred automatically; the core picks this
from the frame length by itself. Narrower 1:1 modes show centred with a
black border, wider ones lose their left and right edges. Every other RTG
mode is shown as before: the line's width by time and one RTG line per HD
line. So 640x480 shows tall and narrow, and 1024x768 is cut at 720 rows
(its bottom lines lost) and sits to the left (about 35 columns cut at
1280-pixel lines). Two details of the 1:1 picture: 256-colour (CLUT) modes
sit one pixel further right than HiColor ones (the first column black, the
last pixel lost), and modes with the active area one clock longer
(`rtg_ext`) show one extra column. The RTG picture has its own Video Pos
pair (its OSD items come with a later firmware), on either path: the OSD's
chipset Video Pos items do not move it.

**To be tried: 1280x720 modes that fill the screen 1:1.** These come from
the simulation bench (sim/hdmi_upsample, scaler_run.sh rtg legs), not yet
from the board. The driver sets the line length in colour clocks, so the
horizontal framesize moves in steps of 16 pixels at 56.72 MHz (32 at
113.44 MHz): 720p50's line falls between 1504 and 1520, and 720p60's between
2496 and 2528. The shorter one is the one to use: with 1520, four lines a
frame show twice. The vertical sync position (12) matters: with it the
picture's top line lands on the screen's top line, and with less (5) the
bottom two lines show twice. In general, a 1:1 mode whose frame has more
lines than the HD frame (750) needs a vertical sync position of 12 or more:
the picture falls a few lines behind during the frame. The horizontal
position does not move the picture (it is centred from the line's pixels).

| Resolution | Depth   | Width | Height | Clock  | il  | ds  | or   | Framesize | BorderSize | pos  | syncsize | syncpol | freq    |
| ---------- | ------- | ----- | ------ | ------ | --- | --- | ---- | --------- | ---------- | ---- | -------- | ------- | ------- |
| 1280x720   | HiColor | 1280  | 720    | 56.72  |     |     | hor  | 1504      | 0          | 96   | 64       |         | 37.7kHz |
|            |         |       |        |        |     |     | vert | 754       | 0          | 12   | 5        |         | 50Hz    |
| 1280x720   | 256Col  | 1280  | 720    | 113.44 |     |     | hor  | 2496      | 0          | 1088 | 64       |         | 45.4kHz |
|            |         |       |        |        |     |     | vert | 757       | 0          | 12   | 5        |         | 60Hz    |

**Things to know:**

- The frame buffer has to be in Zorro II fast RAM. The driver asks for 4 MB
  of it and, when there isn't enough, silently takes Zorro III memory, which
  the display can't reach. So keep FAST at Maximum (8 MB Zorro II) and Boards
  at "all". (From the lab notes; unverified in isolation.)
- **Judge RTG only after a cold start.** Right after a bitstream is loaded
  over JTAG, the memory still holds the previous session and the result is
  unreliable: the same bitstream has both failed and worked, depending on
  this alone. Power-cycle, then test.

## 4. Sound

- **Paula** (the Amiga's own four channels) works as on any Amiga.
- **Toccata**: the core has a Toccata-compatible Zorro II sound card (an
  AD1848-style codec; playback only, recording is a stub). It appears in
  ShowConfig after the fast RAM boards. Use it through AHI with a Toccata
  driver (which driver package was used on this board is unverified). The
  card is offered only together with the Zorro III boards; see section 6.
- **WavPlay** ([amiga_sw/WavPlay](../amiga_sw/WavPlay)) plays 44.1 kHz 16-bit
  stereo WAV files through the core's extra audio channel (unverified on this
  build).
- Floppy and hard disk sounds come from `DRIVESND.BIN` on the SD card and are
  switched in the OSD; they're not an Amiga feature.

All audio leaves the board on the headphone output.

## 5. Real-time clock

The board has a battery-backed clock chip (PCF2123). The core presents it to
the Amiga as the standard Amiga clock (an Oki MSM6242 at `$DC0000`), so
AmigaOS uses it without a driver. As usual:

- `SetClock LOAD` in `S:Startup-Sequence` (the standard script has it) reads
  the time at boot.
- Set the time in Prefs → Time and save, or with `Date` and `SetClock SAVE`.

(Standard AmigaOS commands; the clock was tested with an A1200 setup.)

## 6. Fast RAM

The OSD's Memory page sets it. **FAST**:

| Setting    | Boards the Amiga gets                                                                           |
| ---------- | ----------------------------------------------------------------------------------------------- |
| none       | none                                                                                            |
| 2 MB, 4 MB | a Zorro II board of that size                                                                   |
| Maximum    | 8 MB Zorro II, 16 MB Zorro III on the SDRAM, 256 MB Zorro III on the DDR3, and the Toccata card |

**Boards: DDR3 only** leaves out the Zorro II board and the SDRAM Zorro III
board, so all fast RAM is on the DDR3. It's there to measure the DDR3 memory
on its own. It also removes the Zorro II memory RTG needs.

The Zorro III boards and the Toccata card are offered only when the saved
configuration's CPU field says 68020, which the 68040 build's OSD can't set.
See [troubleshooting.md](troubleshooting.md#no-zorro-iii-fast-ram) (found in
the RTL and simulation, unverified on the board).

Check what AmigaOS found with `ShowConfig` in a Shell, or with SysInfo.

### Let programs use the DDR3 board first

The DDR3 board has its own memory controller, so the CPU doesn't compete
with the chipset for it the way it does on the SDRAM boards. Programs running
from it are faster: SysInfo's SPEED test measured 0.83x an A4000/040 with
all boards and 0.88x with the DDR3 board alone. By default AmigaOS doesn't
prefer it, so [amiga_sw/DDR3First](../amiga_sw/DDR3First) raises its
priority. It keeps every board configured, which RTG needs.

1. Copy `amiga_sw/DDR3First/DDR3First` to `C:`. To rebuild it, run `make`
   in that directory; it needs `vasmm68k_mot` and nothing else.

1. In `S:Startup-Sequence`, add this line right after the `SetPatch` line:

   ```text
   C:DDR3First
   ```

   It prints nothing. It returns WARN (5) when there's no DDR3 board, for
   example with FAST below Maximum, and the Startup-Sequence carries on.

1. Reboot. SysInfo's memory list should show the 256 MB DDR3 board at
   priority 10, above the other fast RAM, and SPEED should come out near
   0.88x.

Things to know:

- It only affects memory allocated after it runs, so keep it early in the
  Startup-Sequence.
- RTG is not affected when FAST is at Maximum: the RTG driver asks for Zorro
  II memory first (`MEMF_24BITDMA`), and the DDR3 board isn't that. If the
  Zorro II board is too small, the driver falls back to any fast RAM, and
  that would now be the DDR3 board, which the display can't read. So keep
  FAST at Maximum (see section 3).
- The board is found by its autoconfig IDs: manufacturer $1399, product $11,
  serial 3.

(Checked on the board, 2026-09-30: with DDR3First, xSysInfo's Dhrystone went from 33,265 to 33,807, 1.03x an A4000/040.)

## 7. Extras

- **Mouse wheel:** the core counts the PS/2 mouse's wheel in a Minimig
  register. `WheelDriver`
  ([amiga_sw/WheelDriver.adf](../amiga_sw/WheelDriver.adf)) turns it into
  scroll events.
- **HRTmon:** put `HRTMON.ROM` on the card, enable HRTmon on the Memory page,
  press Ctrl + Pause to enter it.

## Checklist

- [ ] HDF under 4 GB, IDE on, Master = the HDF, configuration saved
- [ ] Kickstart matches the OS version
- [ ] MMULib's `68040.library` and `mmu.library` in `LIBS:`, SetPatch first in the Startup-Sequence
- [ ] Picasso96 installed, `minimig.card` in `LIBS:Picasso96/`, monitor file `Minimig` with `BOARDTYPE=minimig`
- [ ] `ENVARC:MMU-Configuration` has the `SetCacheMode 0x00b80000 ...` line
- [ ] (copyback cores) `ENVARC:MMU-Configuration` has the `SetCacheMode 0x00200000 0x00800000 Valid WriteThrough` line
- [ ] FAST = Maximum, Boards = all
- [ ] `C:DDR3First` right after SetPatch in the Startup-Sequence
- [ ] RTG judged after a cold start
