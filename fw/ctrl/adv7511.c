#include <stdio.h>
#include "adv7511.h"
#include "hardware.h"
#include "i2c.h"
#include "cec.h"

// Setup registers for the ADV7511, to output MDMI
unsigned char adv7511_init_main_vals[] = {
    // Power cycle
    0x41, 0x40, //  7 Power Down
    0x41, 0x10, //  7 Power Up
    0xD6, 0xD0, //  [7:6]=11: ignore the HPD pin (internal HPD always high), [4] TMDS soft turn on.
                //  Was 0x10 (HPD from the pin): a sink that pulses HPD as it wakes or as its
                //  input is selected resets the part and switches TMDS off, and the sink sees
                //  no signal (the suspicion for a Samsung UE32ES6140W, 2026-12-17; it still
                //  shows none, the cause is elsewhere).  Linux's adv7511 driver sets
                //  HPD_SRC_NONE at power-on for the same reason.  0xD6 is outside the ranges an
                //  HPD low resets (Table 97), so the part now keeps its configuration.
    // Setup mandatory registers
    0x98, 0x03, // ADI required Write
    0x99, 0x02, // ADI required Write
    0x9A, 0xE0, // ADI required Write
    0x9C, 0x30, // ADI required Write
    0x9D, 0x01, // ADI required Write
    0xA2, 0xA4, // ADI required Write
    0xA3, 0xA4, // ADI required Write
    0xE0, 0xD0, // ADI required Write
    0xF9, 0x00, // ADI required Write
    0xD0, 0x3E, // ADI required Write
    // Setup video input mode
    0x48, 0x20, // DDR alignment [35:24]
    0x15, 0x25, // Input 444 (RGB or YCrCb) with Separate Syncs DDR, 48kHz audio
    0x16, 0x38, // 8 bit, style 1, falling edge
    0x17, 0x02, // 12 bit, style 1, falling edge, 16:9
    0x18, 0x00, // CSC disabled
    0x55, 0x00, // 0 default
    0x56, 0x28, // AVI picture aspect 16:9 ([5:4] = 10; 0x18 said 4:3), active format = picture
    // Set output mode
    0xAF, 0x06, // HDMI mode (04 = DVI): AVI InfoFrame and audio packets go out
    0x40, 0x80, // GC and SPD Package Enable
    0x4A, 0x80, // Auto Checksum Enable
    // Tell the display the resolution
    0x3C, 0x04, // VIC to 720p @ 60Hz
    0xD1, 0xFF, // Nbr of times to search for good phase
    0xDE, 0x9C, // ADI required write
    0xE4, 0x9C, // ADI required write
    0x94, 0xC4, // Enable HPD, Monitor Sense and EDID ready (cec.c: the physical address) interrupts
    0x95, 0x3F, // Enable the CEC interrupts: Tx ready / arbitration lost / retry timeout, Rx buffers 1-3
    // Writing a 1 CLEARS an interrupt flag (Programming Guide 4.11); 0x00
    // cleared nothing and left the interrupt pin stuck active.  0xC0 clears
    // both HPD (bit 7) and Monitor Sense (bit 6).
    0x96, 0xC0, // Clear HPD + Monitor Sense interrupt flags
    0xFA, 0x00, // Nbr of times to search for good phase
    // Set the video clock delay
    0xBA, 0x00, // Clock delay -1.2 ns (2026-10-10), as the RTL table; the OSD HDMI page overrides it
    // Audio I2S
    0x01, 0x00, // N = 6144
    0x02, 0x18, // N and CTS for 48kHz @ 74.25 MHz pixel clock
    0x03, 0x00, // CTS is calculated
    0x0A, 0x00, //
    0x0C, 0x3C, // s0-s3 channel I2S
    0x14, 0x02, // 16bit samples
    0x44, 0x3A, // audio packet enable, AVI infroframe, audio info frame
    0x73, 0x01, //
    // Terminate transmission
    0x00, 0x00};

unsigned char adv7511_init_packet_vals[] = {
    // Set Source Product Description Infoframe (SPD)
    0x1f, 0x80, // Allow config of new packet, while sending previous data
    0x00, 0x83, // Packet type 3
    0x01, 0x01, // Version 1
    0x02, 0x19, // Length 0x19 (25)
    0x03, 0x40, //
    0x04, 0x41, //
    0x05, 0x42, //
    0x04, 0x43, //
    0x07, 0x44, //
    0x08, 0x45, //
    0x09, 0x00, //
    0x0a, 0x00, //
    0x0b, 0x30, // Product description start
    0x0c, 0x31, //
    0x0d, 0x32, //
    0x0e, 0x33, //
    0x0f, 0x34, //
    0x10, 0x00, //
    0x11, 0x00, //
    0x12, 0x00, //
    0x1c, 0x08, // Game Mode
    0x1f, 0x00, // send new information, latch current data to buffer

    0x40, 0xc0, // SPD Package Enable

    // Terminate transmission
    0x00, 0x00};

/**
 * The function sends configuration data over I2C by writing register addresses and values.
 *
 * @param i2c_addr The I2C address of the device to which the configuration is being sent.
 * @param cfg_buf A pointer to a buffer containing the configuration data to be sent over I2C.
 */
void adv_send_config(unsigned char i2c_addr, char *cfg_buf)
{

    while (1 == 1)
    {
        char adv_addr = *cfg_buf++;
        char adv_val = *cfg_buf++;
        // If 0x00 && 0x00 we reached the end of the configuration
        if (adv_addr == 0x00 && adv_val == 0x00)
        {
            break;
        }
        // Set the address of the ADV7511 device on the bus
        i2c_set_address(i2c_addr);

        // Write the registers addr first
        i2c_write(adv_addr);
        i2c_write(adv_val);
        i2c_stop();

        // Wait for the TX buffer to be empty
        i2c_wait_not_busy();
    }
}

/**
 * The function initializes the ADV7511 device by setting its address and writing configuration values
 * to its registers using I2C communication.
 */
// THE DISPLAY COMING BACK.  Switching a monitor off, or unplugging HDMI, takes
// Hot Plug Detect low; switching it on again takes it high, and the part must
// be configured again -- until now by hand, with LSHIFT + keypad '.'.
//
// Polled rather than interrupt-driven: the interrupt pin does reach the FPGA
// (dv_int, and rtl/openaars/adv7511/i2c_sender.vhd re-sends its table on a
// change), but that path does not recover the display on this board, and the
// firmware has to read 0x42 anyway -- an edge alone does not say whether the
// monitor arrived or left (Programming Guide 4.11.2: the interrupt fires on
// both transitions).
//
//   0x42[6] HPD state, 0x42[5] Monitor Sense state   (read only)
//   0x96[7] HPD interrupt, 0x96[6] Monitor Sense interrupt -- WRITE 1 TO CLEAR
//
// main.c calls it when INT is asserted (at most every 250 ms).  It initialises at
// the first answer and re-initialises whenever the part has been reset (see
// the test below).  HPD no longer gates it: the init table ignores the HPD
// pin (0xD6), so the output stays on whatever the sink does with HPD.
static unsigned char adv_hpd_was = 0;   // the part answered and was configured
static unsigned char adv_noanswer = 0;   // consecutive failed status reads

unsigned char adv7511_status(void)
{
    return i2c_read_reg(ADV_CTRL_ADDR, 0x42);
}

unsigned char adv7511_int_flags(void)
{
    return i2c_read_reg(ADV_CTRL_ADDR, 0x96);
}

// The last status byte the poll read, purely so the OSD can show it.  Costs no
// extra I2C traffic: the poll has already fetched it.  This exists to settle
// one question -- when the display is off, does the part stop answering (0xff)
// or does it answer with HPD still set?  Those need different fixes and the
// symptom is identical.
unsigned char adv_last_status = 0;

// The last eight status bytes that DIFFERED from the one before, newest in the
// low byte (the OSD HDMI line shows them oldest first).  A plain "last value" readout cannot answer the question that
// matters, because the reading wanted is the one taken while the display is
// off -- and the OSD cannot be read with the display off.  Keeping the changes
// means the sequence can be read afterwards, with the display back on.
unsigned long long adv_status_hist = 0;
unsigned char adv_poll_flags = 0;

unsigned char adv_snap[5];
unsigned char adv_snapped = 0;

void adv7511_snapshot(void)
{
    static const unsigned char reg[5] = { 0x41, 0x42, 0x94, 0x96, 0xD6 };
    int i;
    for (i = 0; i < 5; i++)
        adv_snap[i] = i2c_read_reg(ADV_CTRL_ADDR, reg[i]);
    adv_snapped = 1;
#ifdef ADV_TRACE
    // the whole main map
    printf("%s", "ADV dump\n");
    for (i = 0; i < 256; i++)
    {
        if ((i & 15) == 0)
            printf("%02X.", i);
        printf(" %02X", i2c_read_reg(ADV_CTRL_ADDR, (unsigned char)i));
        if ((i & 15) == 15)
            printf("%s", "\n");
    }
#endif
}

int adv7511_poll(void)
{
    // Clear every interrupt flag FIRST, then read the state: an HPD change
    // after this point raises INT again and gets its own service.  Clearing
    // last (as before) could swallow a change that came in meanwhile, and
    // with it the only INT edge this service is triggered by.
    // Clear EVERY flag, not just HPD/Monitor Sense: the main loop services
    // the part only on a rising INT edge, and a flag left set (EDID ready,
    // ...) holds INT high so no edge ever comes again.
    // 0x96 and 0x97 are both write-1-to-clear.  Since CEC (2026-12-18) the
    // flags are read first and exactly those cleared: cec.c acts on them
    // (EDID ready, CEC Tx done, Rx buffers).  A flag set after the read is
    // left for the next service, as before.
    unsigned char f96 = i2c_read_reg(ADV_CTRL_ADDR, 0x96);
    unsigned char f97 = i2c_read_reg(ADV_CTRL_ADDR, 0x97);
    i2c_set_address(ADV_CTRL_ADDR);
    i2c_write(0x96);
    i2c_write(f96);
    i2c_write(f97);
    i2c_stop();
    i2c_wait_not_busy();
    adv_poll_flags = (unsigned char)((f96 & 0xC4) | (f97 & 0x3F));

    unsigned char st  = adv7511_status();

    if (st != adv_last_status)
        adv_status_hist = (adv_status_hist << 8) | st;
    adv_last_status = st;
    int reinit = 0;
    ADV_TR("%s", "ADV");    // flags 96 97, status 42, then 41
    ADV_TR(" %02X", f96);
    ADV_TR(" %02X", f97);
    ADV_TR(" %02X", st);

    // 0xff is i2c_read_reg's "no answer": the device did not respond, or the
    // bus is held by the RTL's own master on the same pins.  Do nothing --
    // never re-initialise on a failed read, and never touch the bus again this
    // pass.  (0xff is not a plausible value here either: 0x42 has six reserved
    // bits that read 0.)
    if (st == 0xff)
    {
        // Treat "no answer" as the sink being gone, and SAY SO in adv_hpd_was.
        // Returning without touching it was a latent trap: if the part stops
        // answering while the display is off -- and HPD low resets most of its
        // registers, so that is entirely possible -- then adv_hpd_was stays at
        // 1 from when the display was on.  The display comes back, hpd reads 1,
        // and there is no rising edge to trigger on.  The re-init then never
        // happens again, which is exactly the fault Paul reported.
        //
        // Still no re-initialising on a failed read: we only record that there
        // is nothing there.  The worst this can cause is one extra re-init
        // after a transient read failure, which is harmless.
        adv_hpd_was = 0;
        // Eight failed reads in a row (two seconds) and the bus itself may be
        // wedged -- a slave stuck mid-byte holding SDA low, which no transfer
        // can get past.  Clock it free; the next good read with HPD high then
        // re-initialises the part (adv_hpd_was is 0).
        if (++adv_noanswer >= 8)
        {
            adv_noanswer = 0;
            i2c_bus_recover();
        }
        ADV_TR("%s", " noanswer\n");
        return 0;
    }
    adv_noanswer = 0;

    // Re-initialise when the part has lost its configuration: 0x41[6] = 1
    // (power down, its reset value; we write it 0 at init).  With the HPD pin
    // ignored (0xD6) an HPD low no longer resets it, but a reset by the pin
    // source before our first init, or a power glitch, still does.  Not gated
    // on HPD: a TV that holds HPD low until it sees TMDS would never get any.
    // !adv_hpd_was gives the first service's init at start-up.
    unsigned char r41 = adv_hpd_was ? i2c_read_reg(ADV_CTRL_ADDR, 0x41) : 0x40;
    ADV_TR(" %02X", r41);
    ADV_TR("%s", "\n");
    if (r41 & 0x40)
    {
        adv7511_init();
        reinit = 1;
    }
    else
        cec_service(f96, f97);
    adv_hpd_was = 1;

    return reinit;
}

unsigned char adv_clkdelay = ADV_CLKDELAY_DEFAULT;

static void adv_write_clkdelay(void)
{
    i2c_set_address(ADV_CTRL_ADDR);
    i2c_write(0xBA);
    i2c_write(adv_clkdelay << 5);
    i2c_stop();
    i2c_wait_not_busy();
}

void adv7511_set_clkdelay(unsigned char step)
{
    adv_clkdelay = step & 7;
    adv_write_clkdelay();
}

unsigned char adv7511_read_clkdelay(void)
{
    return i2c_read_reg(ADV_CTRL_ADDR, 0xBA);
}

unsigned char adv7511_read_vic(void)
{
    return i2c_read_reg(ADV_CTRL_ADDR, 0x3E) >> 2;
}

void adv7511_init(void)
{
    ADV_TR("%s", "ADV init\n");
    i2c_set_divider(0x0020);

    // Configure Main registers
    adv_send_config(ADV_CTRL_ADDR, (char *)adv7511_init_main_vals);
    // The table's 0xBA entry is the default; the OSD setting overrides it
    adv_write_clkdelay();
    // Configure Packet memory
    adv_send_config(ADV_PACKET_ADDR, (char *)adv7511_init_packet_vals);
    // CEC: the engine on, the address allocation (re)started
    cec_init();

    // Done
    return;
}

// The ADV7511's INT pin, as the FPGA's I2C master reports it (status 0x400).
// Reading it is a register read in the FPGA, not I2C traffic.
int adv7511_int_active(void)
{
    return (I2C(HW_I2C_STATUS) & STATUS_I2C_EXT_INT) != 0;
}
