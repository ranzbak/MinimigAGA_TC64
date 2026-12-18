/* HDMI CEC: see cec.h.  Registers: ADV7511 Programming Guide 4.9 (CEC map
 * Tables 102, 104, 109) and Linux drivers/gpu/drm/bridge/adv7511/
 * adv7511_cec.c, which drives the same engine.
 *
 *   CEC map 0x00..0x0F  Tx frame (header, opcode, operands), 0x10 its length
 *                       (header included), 0x11[0] transmit, 0x12[6:4]
 *                       retries, 0x14 [7:4] low-drive / [3:0] NACK counts
 *   CEC map 0x15/0x27/0x38  Rx buffers 1..3 (header first), lengths 0x25/
 *                       0x37/0x48 [4:0]; 0x26 their arrival order (2 bits
 *                       each, 1 = oldest); 0x4A[3] use all three, [2:0]
 *                       toggled 1 -> 0 frees a buffer
 *   CEC map 0x4B[6:4]   logical device enables (bit 4 = device 0, default
 *                       on), 0x4C[3:0] device 0's logical address
 *   CEC map 0x4E        [7:2] clock divider (CEC clock / (n + 1) = 750 kHz,
 *                       the default timing registers' base), [1:0] 01 on
 *   main 0x95 / 0x97    [5] Tx ready, [4] arbitration lost, [3] retry
 *                       timeout, [2:0] Rx buffer 3..1 ready (enable / flag)
 *   main 0x94[2] / 0x96[2]  EDID ready
 *
 * The CEC clock is clk_28 (rtl/soc/minimig_openaars_top.v dv_cecclk,
 * 28.359375 MHz): / 38 = 746 kHz, 0.5% under the 750 kHz the default
 * timing registers count in -- well inside CEC's bit-timing tolerances. */
#include <stdio.h>
#include "cec.h"
#include "adv7511.h"
#include "i2c.h"

#define CEC_CLKDIV 37                 /* divide by 38 */

#define OP_FEATURE_ABORT   0x00
#define OP_GIVE_OSD_NAME   0x46
#define OP_SET_OSD_NAME    0x47
#define OP_GIVE_PHYS_ADDR  0x83
#define OP_REPORT_PHYS     0x84
#define OP_GIVE_VENDOR_ID  0x8C
#define OP_GIVE_POWER      0x8F
#define OP_REPORT_POWER    0x90
#define OP_CEC_VERSION     0x9E
#define OP_GET_CEC_VERSION 0x9F
#define OP_ABORT           0xFF

#define DEV_PLAYBACK 4                /* Report Physical Address device type */

unsigned char cec_la = 15;
unsigned short cec_pa = 0xFFFF;
unsigned char cec_rx_n, cec_tx_n, cec_tx_fail, cec_last_op;

/* the playback device addresses, tried in turn (CEC 1.4 10.2.1) */
static const unsigned char cand[] = { 4, 8, 11 };
static unsigned char cand_i;          /* the one being polled; 3 = none left */
static unsigned char polling;         /* the Tx in flight is that poll */
static unsigned char tries;           /* polls of this candidate that neither ACKed nor NACKed */
static unsigned char tx_busy;

#define QN 6
static unsigned char q[QN][16], qlen[QN], qh, qn;

static void wr(unsigned char dev, unsigned char reg, unsigned char v)
{
	i2c_set_address(dev);
	i2c_write(reg);
	i2c_write(v);
	i2c_stop();
	i2c_wait_not_busy();
}

static unsigned char rd(unsigned char reg)
{
	return i2c_read_reg(CEC_MAP_ADDR, reg);
}

static void tx_start(const unsigned char *m, unsigned char n)
{
	unsigned char i;
	wr(CEC_MAP_ADDR, 0x11, 0x00);
	for (i = 0; i < n; i++)
		wr(CEC_MAP_ADDR, i, m[i]);
	wr(CEC_MAP_ADDR, 0x10, n);
	wr(CEC_MAP_ADDR, 0x11, 0x01);
	tx_busy = 1;
	ADV_TR("%s", "CEC tx");
	for (i = 0; i < n && i < 3; i++)
		ADV_TR(" %02X", m[i]);
	ADV_TR("%s", "\n");
}

static void tx_next(void)
{
	if (tx_busy || !qn)
		return;
	polling = 0;
	tx_start(q[qh], qlen[qh]);
}

/* queue a frame: header from our address to dst, then opcode + operands */
static void send(unsigned char dst, unsigned char op, const unsigned char *arg, unsigned char n)
{
	unsigned char *m, i;
	if (qn == QN || n > 14)
		return;                         /* shortcut: a full queue drops the frame; CEC initiators retry */
	m = q[(qh + qn) % QN];
	m[0] = (unsigned char)(cec_la << 4 | dst);
	m[1] = op;
	for (i = 0; i < n; i++)
		m[2 + i] = arg[i];
	qlen[(qh + qn) % QN] = (unsigned char)(n + 2);
	qn++;
}

static void report_pa(void)
{
	unsigned char a[3] = { (unsigned char)(cec_pa >> 8), (unsigned char)cec_pa, DEV_PLAYBACK };
	send(15, OP_REPORT_PHYS, a, 3);
}

static void osd_name(unsigned char dst)
{
	static const char name[] = CEC_OSD_NAME;
	send(dst, OP_SET_OSD_NAME, (const unsigned char *)name, sizeof name - 1);
}

/* poll the next candidate address: a frame of the header alone, to itself */
static void poll_next(void)
{
	unsigned char h;
	if (cand_i >= sizeof cand || tries >= 3) {
		cec_la = 15;                    /* all taken, or the bus is dead: stay unregistered */
		return;
	}
	h = (unsigned char)(cand[cand_i] << 4 | cand[cand_i]);
	polling = 1;
	tx_start(&h, 1);
}

static void claim(unsigned char la)
{
	cec_la = la;
	wr(CEC_MAP_ADDR, 0x4C, (unsigned char)(0xF0 | la));
	report_pa();
	osd_name(0);                        /* to the TV, unasked: its source list shows it */
}

/* the physical address from the EDID's HDMI vendor-specific data block
   (CEA-861 extension, IEEE OUI 00-0C-03): 0xFFFF when there is none */
static unsigned short edid_pa(void)
{
	unsigned char d, i, len, tag;
	if (i2c_read_reg(CEC_EDID_ADDR, 0) != 0x00 || i2c_read_reg(CEC_EDID_ADDR, 1) != 0xFF ||
	    i2c_read_reg(CEC_EDID_ADDR, 126) == 0 || i2c_read_reg(CEC_EDID_ADDR, 128) != 0x02)
		return 0xFFFF;
	d = i2c_read_reg(CEC_EDID_ADDR, 130);       /* where the detailed timings start */
	if (d < 4 || d > 127)
		return 0xFFFF;
	for (i = 4; i < d; i = (unsigned char)(i + 1 + len)) {
		unsigned char b = i2c_read_reg(CEC_EDID_ADDR, (unsigned char)(128 + i));
		tag = b >> 5;
		len = b & 31;
		if (tag == 3 && len >= 5 &&
		    i2c_read_reg(CEC_EDID_ADDR, (unsigned char)(129 + i)) == 0x03 &&
		    i2c_read_reg(CEC_EDID_ADDR, (unsigned char)(130 + i)) == 0x0C &&
		    i2c_read_reg(CEC_EDID_ADDR, (unsigned char)(131 + i)) == 0x00)
			return (unsigned short)(i2c_read_reg(CEC_EDID_ADDR, (unsigned char)(132 + i)) << 8 |
			                        i2c_read_reg(CEC_EDID_ADDR, (unsigned char)(133 + i)));
	}
	return 0xFFFF;
}

/* (re)start the address allocation once the physical address is known */
static void start(void)
{
	unsigned short pa = edid_pa();
	if (pa == 0xFFFF || pa == cec_pa)
		return;
	cec_pa = pa;
	cec_la = 15;
	qn = 0;
	cand_i = tries = 0;
	if (!tx_busy)
		poll_next();
}

void cec_init(void)
{
	wr(CEC_MAP_ADDR, 0x4E, CEC_CLKDIV << 2 | 0x01);
	wr(CEC_MAP_ADDR, 0x4A, 0x0F);       /* all three buffers, and free them */
	wr(CEC_MAP_ADDR, 0x4A, 0x08);
	wr(CEC_MAP_ADDR, 0x4C, 0xFF);       /* no address until the poll found one */
	wr(CEC_MAP_ADDR, 0x11, 0x00);
	cec_la = 15;
	cec_pa = 0xFFFF;
	tx_busy = polling = 0;
	qh = qn = 0;
	start();                            /* the EDID may already be there */
}

static void tx_done(unsigned char f97)
{
	wr(CEC_MAP_ADDR, 0x11, 0x00);
	tx_busy = 0;
	if (polling) {
		polling = 0;
		if (f97 & 0x20) {               /* ACKed: the address is somebody's */
			cand_i++;
			tries = 0;
			poll_next();
		} else if (f97 & 0x08 && (rd(0x14) & 0x0F))
			claim(cand[cand_i]);        /* NACKed: it is free */
		else {
			tries++;                    /* lost arbitration / low drive: again */
			poll_next();
		}
		return;
	}
	if (f97 & 0x10)                     /* arbitration lost: the same frame again */
		return;
	if (f97 & 0x20)
		cec_tx_n++;
	else
		cec_tx_fail++;                  /* retry timeout: nobody ACKed it */
	qh = (unsigned char)((qh + 1) % QN);
	qn--;
}

static void rx(const unsigned char *m, unsigned char n)
{
	unsigned char from = m[0] >> 4, to = m[0] & 15, op, a[2];
	if (n < 2)
		return;
	op = m[1];
	cec_rx_n++;
	cec_last_op = op;
	if (to == 15 || cec_la == 15 || to != cec_la)
		return;                         /* broadcasts: nothing we must answer */
	switch (op) {
	case OP_GIVE_OSD_NAME:   osd_name(from); break;
	case OP_GIVE_PHYS_ADDR:  report_pa(); break;
	case OP_GIVE_POWER:      a[0] = 0x00; send(from, OP_REPORT_POWER, a, 1); break;   /* on */
	case OP_GET_CEC_VERSION: a[0] = 0x05; send(from, OP_CEC_VERSION, a, 1); break;    /* 1.4 */
	case OP_FEATURE_ABORT:   break;
	default:
		/* everything else, Give Device Vendor ID and Abort included: Feature
		   Abort, "unrecognized opcode" (Abort: "refused", CEC 1.4 13.15) */
		a[0] = op;
		a[1] = op == OP_ABORT ? 0x04 : 0x00;
		send(from, OP_FEATURE_ABORT, a, 2);
		break;
	}
}

void cec_service(unsigned char f96, unsigned char f97)
{
	static const unsigned char hdr[3] = { 0x15, 0x27, 0x38 }, lenr[3] = { 0x25, 0x37, 0x48 };
	if (f96 & 0x04)                     /* EDID ready: (new) physical address */
		start();
	if (f97 & 0x38)
		tx_done(f97);
	if (f97 & 0x07) {
		unsigned char order = rd(0x26), k, b, n, i, m[16];
		for (k = 1; k <= 3; k++)        /* oldest first */
			for (b = 0; b < 3; b++)
				if (((order >> (2 * b)) & 3) == k) {
					n = rd(lenr[b]) & 0x1F;
					if (n > 16)
						n = 16;
					for (i = 0; i < n; i++)
						m[i] = rd((unsigned char)(hdr[b] + i));
					wr(CEC_MAP_ADDR, 0x4A, (unsigned char)(0x08 | 1 << b));
					wr(CEC_MAP_ADDR, 0x4A, 0x08);
					ADV_TR("%s", "CEC rx");
					for (i = 0; i < n && i < 3; i++)
						ADV_TR(" %02X", m[i]);
					ADV_TR("%s", "\n");
					rx(m, n);
				}
	}
	tx_next();
}
