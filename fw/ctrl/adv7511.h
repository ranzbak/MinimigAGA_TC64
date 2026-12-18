#ifndef ADV7511_H
#define ADV7511_H

#define ADV_CTRL_ADDR 0x72
#define ADV_PACKET_ADDR 0x70

// initialize the ADV7511 video chip
void adv7511_init();

// Hot-plug handling; see adv7511.c.  adv7511_poll() re-initialises the part
// when a sink appears and returns non-zero when it did.
unsigned char adv7511_status(void);     // register 0x42: [6] HPD, [5] mon sense
unsigned char adv7511_int_flags(void);  // register 0x96: [7] HPD, [6] mon sense
int adv7511_poll(void);
// The enabled interrupt flags the last adv7511_poll found (0 with INT up: a
// pin that no flag explains, main.c's stuck guard)
extern unsigned char adv_poll_flags;
// Serial trace of the services, CEC frames and an LShift+'.' register dump:
// make clean && make EXTRA_CFLAGS=-DADV_TRACE
#ifdef ADV_TRACE
#define ADV_TR(...) printf(__VA_ARGS__)
#else
#define ADV_TR(...) ((void)0)
#endif
int adv7511_int_active(void);   // INT asserted: the part wants servicing

// Video clock delay, register 0xBA bits 7:5: step 0..7 = -1.2 .. +1.6 ns in
// 0.4 ns steps (3 = 0 ns).  Kept here so every (re-)initialisation, including
// the hot-plug one, applies it.  set_ writes the register at once.
#define ADV_CLKDELAY_DEFAULT 0  // -1.2 ns (2026-10-10: the bus is hold-limited; -0.8 left blue noise on dark greys), matches the RTL table (0xBA = 0x00)
extern unsigned char adv_clkdelay;
void adv7511_set_clkdelay(unsigned char step);
// Register 0xBA as the chip holds it now.  The RTL's own I2C master
// (rtl/openaars/adv7511/i2c_sender.vhd) shares the bus and re-sends its table,
// with its own 0xBA, on every edge of the interrupt pin -- this shows who won.
unsigned char adv7511_read_clkdelay(void);
// The CEA VIC the part detects in OUR video (0x3E[7:2]); 0 = not a CEA
// timing, which strict sinks (TVs) may refuse.  0x3f: no answer.
unsigned char adv7511_read_vic(void);

// Last status byte (register 0x42) the poll read, for the OSD to display.
// Bit 6 is Hot Plug Detect; 0xff means the device did not answer at all.
extern unsigned char adv_last_status;

// Last eight status bytes that changed, newest in the low byte.  Survives the
// display being off, which a live readout cannot: the OSD is unreadable then.
// 0x80 = nothing, |0x40 = HPD, |0x20 = Rx sense (the sink's TMDS termination).
extern unsigned long long adv_status_hist;

// Registers 0x41, 0x42, 0x94, 0x96, 0xD6 as LShift + keypad '.' found them,
// read just before its re-init (adv_snapped = 1 once taken).  After an HDMI
// cable pull that left the picture off they say why: 0x41[6] = 1 the part was
// reset, 0x94 = 00 its interrupt enables went with it, 0x96 != 0 a flag was
// latched but never serviced, 0xD6 whether the HPD override survived.
extern unsigned char adv_snap[5];
extern unsigned char adv_snapped;
void adv7511_snapshot(void);

#endif