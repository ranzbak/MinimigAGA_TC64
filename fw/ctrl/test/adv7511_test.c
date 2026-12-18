/* adv7511_poll(): the hot-plug re-initialisation, against a register-file
 * model of the ADV7511's main map (i2c.c stubbed).  The case that matters: a
 * display that drops HPD for less than one service interval reads HPD high at
 * both services, but the part was reset -- it must be configured again. */
#include <stdio.h>
#include "adv7511.h"
#include "i2c.h"

static unsigned char regs[256];   /* main map, 0x72 */
static int no_answer;             /* i2c_read_reg gives 0xff */
static unsigned char dev, wbuf[4];
static int wn, clears, status_reads, cleared_before_status;
static int fails;

void i2c_set_divider(unsigned short div) { (void)div; }
void i2c_set_address(unsigned char addr) { dev = addr; wn = 0; }
void i2c_write(unsigned char byte) { if (wn < 4) wbuf[wn++] = byte; }
void i2c_wait_not_busy(void) {}
void i2c_bus_recover(void) {}
void i2c_stop(void)
{
	int i;
	if (dev != ADV_CTRL_ADDR || wn < 2)
		return;
	for (i = 1; i < wn; i++) {
		unsigned char r = (unsigned char)(wbuf[0] + i - 1);
		if (r == 0x96 || r == 0x97)
			regs[r] &= (unsigned char)~wbuf[i];   /* write 1 to clear */
		else
			regs[r] = wbuf[i];
	}
	if (wbuf[0] == 0x96)
		clears++;
}
unsigned char i2c_read_reg(unsigned char d, unsigned char reg)
{
	if (reg == 0x42) {
		status_reads++;
		cleared_before_status = clears > 0;
	}
	return no_answer || d != ADV_CTRL_ADDR ? 0xff : regs[reg];
}

static void check(const char *what, int got, int want)
{
	if (got != want) {
		printf("FAIL %s: %d, want %d\n", what, got, want);
		fails++;
	}
}

/* the part as HPD leaves it: high = state bit set; low resets and powers
 * down, unless 0xD6[7:6] = 11 tells it to ignore the pin */
static void hpd(int high)
{
	regs[0x42] = (unsigned char)(0x80 | (high ? 0x40 : 0));
	if (!high && (regs[0xD6] & 0xC0) != 0xC0)
		regs[0x41] = 0x50;   /* reset value: powered down */
	regs[0x96] |= 0x80;      /* the HPD interrupt flag */
}

/* a reset the pin source cannot cause: power glitch, RTL table, ... */
static void part_reset(void)
{
	regs[0x41] = 0x50;
	regs[0xD6] = 0x00;
}

int main(void)
{
	regs[0x41] = 0x10;   /* the RTL table powered it up at reset */
	hpd(0);              /* a TV holding HPD low until it sees a signal */
	check("first service configures, HPD low", adv7511_poll(), 1);
	check("powered up", regs[0x41] & 0x40, 0);
	check("HPD pin ignored", regs[0xD6] & 0xC0, 0xC0);
	check("flags cleared before the status read", cleared_before_status, 1);
	check("flags clear", regs[0x96], 0);

	check("nothing changed: no re-init", adv7511_poll(), 0);

	hpd(1);
	check("display on: config kept, no re-init", adv7511_poll(), 0);
	hpd(0);
	check("display off: no re-init", adv7511_poll(), 0);
	check("display off: still powered up", regs[0x41] & 0x40, 0);

	/* a short HPD pulse between two services: nothing lost */
	hpd(0);
	hpd(1);
	check("short HPD pulse: no re-init", adv7511_poll(), 0);
	check("short HPD pulse: powered up", regs[0x41] & 0x40, 0);

	part_reset();
	check("part reset: re-init", adv7511_poll(), 1);
	check("part reset: powered up", regs[0x41] & 0x40, 0);

	no_answer = 1;
	check("no answer: no re-init", adv7511_poll(), 0);
	no_answer = 0;
	check("answer again: re-init", adv7511_poll(), 1);

	printf("adv7511_test: %s\n", fails ? "FAIL" : "ok");
	return fails != 0;
}
