/* cec.c against a register model of the ADV7511's CEC map and EDID memory
 * (i2c.c stubbed): the physical address from the EDID, the logical address
 * poll, the announcement (Report Physical Address, Set OSD Name), the answers
 * to the TV's queries, the Rx buffers in arrival order. */
#include <stdio.h>
#include <string.h>
#include "cec.h"
#include "i2c.h"

static unsigned char cecm[256], edid[256];
static unsigned char dev, wbuf[20];
static int wn, fails;
static unsigned char sent[8][16], sentn[8];
static int nsent;

void i2c_set_divider(unsigned short div) { (void)div; }
void i2c_set_address(unsigned char addr) { dev = addr; wn = 0; }
void i2c_write(unsigned char byte) { if (wn < 20) wbuf[wn++] = byte; }
void i2c_wait_not_busy(void) {}
void i2c_bus_recover(void) {}
void i2c_stop(void)
{
	int i;
	if (dev != CEC_MAP_ADDR || wn < 2)
		return;
	for (i = 1; i < wn; i++)
		cecm[(unsigned char)(wbuf[0] + i - 1)] = wbuf[i];
	if (wbuf[0] == 0x11 && (wbuf[1] & 1) && nsent < 8) {   /* transmit: log the frame */
		sentn[nsent] = cecm[0x10];
		memcpy(sent[nsent], cecm, 16);
		nsent++;
	}
}
unsigned char i2c_read_reg(unsigned char d, unsigned char reg)
{
	if (d == CEC_MAP_ADDR) return cecm[reg];
	if (d == CEC_EDID_ADDR) return edid[reg];
	return 0xff;
}

static void check(const char *what, int got, int want)
{
	if (got != want) {
		printf("FAIL %s: %d (0x%x), want %d (0x%x)\n", what, got, got, want, want);
		fails++;
	}
}
static void check_frame(const char *what, int k, const unsigned char *want, int n)
{
	if (k >= nsent) {
		printf("FAIL %s: frame %d not sent (%d sent)\n", what, k, nsent);
		fails++;
		return;
	}
	if (sentn[k] != n || memcmp(sent[k], want, (size_t)n)) {
		int i;
		printf("FAIL %s: frame %d =", what, k);
		for (i = 0; i < sentn[k]; i++) printf(" %02x", sent[k][i]);
		printf("\n");
		fails++;
	}
}

/* an EDID with a CEA extension; vsdb: the HDMI VSDB with physical address pa */
static void mk_edid(int vsdb, unsigned pa)
{
	memset(edid, 0, sizeof edid);
	edid[1] = edid[2] = edid[3] = edid[4] = edid[5] = edid[6] = 0xFF;
	edid[126] = 1;
	edid[128] = 0x02; edid[129] = 0x03;
	edid[132] = 0x23; edid[133] = 0x09; edid[134] = 0x07; edid[135] = 0x07;   /* an audio block, 3 bytes */
	if (vsdb) {
		edid[136] = 0x65;                                  /* tag 3, 5 bytes */
		edid[137] = 0x03; edid[138] = 0x0C; edid[139] = 0x00;
		edid[140] = (unsigned char)(pa >> 8); edid[141] = (unsigned char)pa;
		edid[130] = 4 + 4 + 6;
	} else
		edid[130] = 4 + 4;
}

/* a received frame in Rx buffer b (0..2), ts its arrival order (1 = oldest) */
static void rx_buf(int b, int ts, const unsigned char *m, int n)
{
	static const unsigned char hdr[3] = { 0x15, 0x27, 0x38 }, len[3] = { 0x25, 0x37, 0x48 };
	memcpy(&cecm[hdr[b]], m, (size_t)n);
	cecm[len[b]] = (unsigned char)n;
	cecm[0x26] = (unsigned char)((cecm[0x26] & ~(3 << (2 * b))) | ts << (2 * b));
}

int main(void)
{
	static const unsigned char poll4[] = { 0x44 }, poll8[] = { 0x88 };
	static const unsigned char rpa[] = { 0x4F, 0x84, 0x20, 0x00, 0x04 };
	static const unsigned char name[] = { 0x40, 0x47, 'M','i','n','i','m','i','g',' ','A','G','A' };
	static const unsigned char give_name[] = { 0x04, 0x46 }, give_vendor[] = { 0x04, 0x8C };
	static const unsigned char give_power[] = { 0x04, 0x8F }, power[] = { 0x40, 0x90, 0x00 };
	static const unsigned char abort_vendor[] = { 0x40, 0x00, 0x8C, 0x00 };
	static const unsigned char to_other[] = { 0x05, 0x46 }, bcast[] = { 0x0F, 0x36 };
	static const unsigned char name_to_tv[] = { 0x40, 0x47, 'M','i','n','i','m','i','g',' ','A','G','A' };

	/* no VSDB (a DVI monitor): no address, nothing sent */
	mk_edid(0, 0);
	cec_init();
	check("CEC on: divider 37, always active", cecm[0x4E], 37 << 2 | 1);
	check("all Rx buffers, freed", cecm[0x4A], 0x08);
	check("no VSDB: physical address unknown", cec_pa, 0xFFFF);
	check("no VSDB: nothing sent", nsent, 0);

	/* the TV's EDID arrives: HDMI 2 = 2.0.0.0 */
	mk_edid(1, 0x2000);
	cec_service(0x04, 0);
	check("EDID ready: physical address 2.0.0.0", cec_pa, 0x2000);
	check_frame("poll 4", 0, poll4, 1);

	/* 4 ACKs: somebody has it; 8 is polled next */
	cec_service(0, 0x20);
	check_frame("4 taken: poll 8", 1, poll8, 1);
	check("Tx enable cleared before the next frame", cecm[0x11], 1);

	/* 8 NACKs every try: ours */
	cecm[0x14] = 0x02;
	cec_service(0, 0x08);
	check("logical address 8", cec_la, 8);
	check("logical device 0 = 8", cecm[0x4C], 0xF8);
	{
		unsigned char r8[] = { 0x8F, 0x84, 0x20, 0x00, 0x04 };
		check_frame("Report Physical Address, broadcast", 2, r8, 5);
	}
	cec_service(0, 0x20);
	{
		unsigned char n8[] = { 0x80, 0x47, 'M','i','n','i','m','i','g',' ','A','G','A' };
		check_frame("Set OSD Name to the TV, unasked", 3, n8, 13);
	}
	cec_service(0, 0x20);
	check("2 frames sent", cec_tx_n, 2);

	/* start over: 4 free at once */
	nsent = 0;
	cec_init();
	cecm[0x14] = 0x02;
	cec_service(0, 0x08);
	check("re-init: logical address 4", cec_la, 4);
	check_frame("re-init: Report Physical Address", 1, rpa, 5);
	cec_service(0, 0x20);
	check_frame("re-init: Set OSD Name", 2, name, 13);
	cec_service(0, 0x20);

	/* the TV asks for the name, power status and vendor id, out of order
	   in the buffers: answered oldest first */
	nsent = 0;
	cecm[0x26] = 0;
	rx_buf(2, 1, give_name, 2);
	rx_buf(0, 2, give_power, 2);
	rx_buf(1, 3, give_vendor, 2);
	cec_service(0, 0x07);
	check("3 frames received", cec_rx_n, 3);
	check("last opcode", cec_last_op, 0x8C);
	check_frame("Give OSD Name -> Set OSD Name", 0, name_to_tv, 13);
	cec_service(0, 0x20);
	check_frame("Give Device Power Status -> on", 1, power, 3);
	cec_service(0, 0x20);
	check_frame("Give Device Vendor ID -> Feature Abort", 2, abort_vendor, 4);
	cec_service(0, 0x20);
	check("buffers freed", cecm[0x4A], 0x08);

	/* not for us, broadcasts: no answer */
	nsent = 0;
	cecm[0x26] = 0;
	rx_buf(0, 1, to_other, 2);
	rx_buf(1, 2, bcast, 2);
	cec_service(0, 0x03);
	check("other address / broadcast: nothing sent", nsent, 0);

	/* arbitration lost: the same frame again */
	rx_buf(0, 1, give_name, 2);
	cecm[0x26] = 1;
	cec_service(0, 0x01);
	cec_service(0, 0x10);
	check_frame("arbitration lost: sent again", 1, name_to_tv, 13);
	cec_service(0, 0x20);

	/* a dead bus (low drive, no NACK): three tries, then no address */
	nsent = 0;
	cec_init();
	cecm[0x14] = 0x30;
	cec_service(0, 0x08);
	cec_service(0, 0x08);
	cec_service(0, 0x08);
	check("dead bus: 3 polls", nsent, 3);
	check("dead bus: unregistered", cec_la, 15);

	printf("cec_test: %s\n", fails ? "FAIL" : "ok");
	return fails != 0;
}
