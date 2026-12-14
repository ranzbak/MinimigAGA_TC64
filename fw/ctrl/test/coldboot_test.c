/* coldboot_test: ColdBoot() (main.c, cut out by the Makefile into
 * coldboot.inc: main.c holds main()) and the error page it leaves.
 *   - a boot that fails shows its error page itself (ShowError).  Before,
 *     only main()'s error loop called ShowError, once, on entering: a Reboot
 *     from the error page or the menu that failed again left the menu closed
 *     with the error still set (Paul, 2026-12-12/13: "Reset does not reset
 *     the OSD error"), and the Amiga held.
 *   - no card answering and no FAT partition are fatal errors (Enter on the
 *     error page reboots, i.e. tries again); before they set no error at
 *     all, so a Reboot without a card ended on an empty screen.
 *   - a good boot clears the old error and shows no page.
 */
#include <stdio.h>

#include "errors.h"
#include "config.h"
#include "hardware.h"
#include "osd.h"
#include "fat.h"
#include "fpga.h"
#include "boot.h"
#include "mmc.h"
#include "hdd.h"
#include "cdrom.h"
#include "sdc.h"
#include "menu.h"
#include "drivesounds.h"
#include "audio.h"
#include "arch/irq.h"

configTYPE config;
char s[40];

static int card_ok, fat_ok, rom_ok, read_err, shown, irq_setup;
static int shown_mask;

void hdd_cancel(void) {}
void CD_Cancel(void) {}
void OsdDoReset(int enter, int leave) { (void)enter; (void)leave; }
void IrqDisable(unsigned bit) { (void)bit; }
void sdc_init(void) {}
unsigned char MMC_Init(void) { return card_ok ? 2 : 0; }
unsigned char FindDrive(void)
{
	if (read_err)                   /* mmc.c's MMC_OpResult on a failed read */
		SetError(ERROR_SDCARD, "SD card read", 2048, 10);
	return fat_ok;
}
void ChangeDirectory(unsigned long c) { (void)c; }
void SetConfigurationFilename(int c) { (void)c; }
unsigned char LoadConfiguration(char *f) { (void)f; return 1; }
int ApplyConfiguration(char reload, char drives)
{
	(void)drives;
	if (reload && !rom_ok)
		FatalError(ERROR_ROM, "ROM missing", 0, 0);   /* config.c's path */
	return reload ? rom_ok : 1;
}
void fpga_init() {}
unsigned char OsdGetKeyLevel(void) { return 0; }
char BootPrint(const char *t) { (void)t; return 0; }
void BootPrintEx(char *t) { (void)t; }
int drivesounds_init(const char *f) { (void)f; SetError(ERROR_FILESYSTEM, "no drivesnd", 0, 0); return 0; }
int drivesounds_loaded() { return 0; }
void drivesounds_enable(int t) { (void)t; }
void audio_clear() {}
void ShowError() { shown++; shown_mask = ErrorMask; }
static void IrqSetupSources(void) { irq_setup++; }

#include "coldboot.inc"

static int fails;
static void check(const char *what, long got, long want)
{
	if (got != want) {
		printf("FAIL %s: %ld, want %ld\n", what, got, want);
		fails++;
	} else
		printf("ok   %s\n", what);
}

static void boot(int card, int fat, int rom)
{
	card_ok = card;
	fat_ok = fat;
	rom_ok = rom;
	shown = irq_setup = 0;
	shown_mask = 0;
	ColdBoot();
}

int main(void)
{
	/* a Reboot from the ROM error page that fails the same way */
	FatalError(ERROR_ROM, "ROM missing", 0, 0);
	boot(1, 1, 0);
	check("ROM still missing: the error page shown again", shown, 1);
	check("ROM still missing: its category", shown_mask, 1 << ERROR_ROM);
	check("ROM still missing: fatal (Enter reboots)", ErrorFatal, 1);
	check("ROM still missing: interrupts back on", irq_setup, 1);

	boot(0, 1, 1);
	check("no card: the error page", shown, 1);
	check("no card: SD card category", ErrorMask, 1 << ERROR_SDCARD);
	check("no card: fatal (Enter reboots)", ErrorFatal, 1);
	check("no card: interrupts back on", irq_setup, 1);

	boot(1, 0, 1);
	check("no FAT partition: the error page", shown, 1);
	check("no FAT partition: filesystem category", ErrorMask, 1 << ERROR_FILESYSTEM);
	check("no FAT partition: fatal (Enter reboots)", ErrorFatal, 1);

	read_err = 1;
	boot(1, 0, 1);
	read_err = 0;
	check("read error: the error page", shown, 1);
	check("read error: the SD card's error, no FAT error over it", ErrorMask, 1 << ERROR_SDCARD);
	check("read error: fatal (Enter reboots)", ErrorFatal, 1);

	boot(1, 1, 1);
	check("good boot: no error page", shown, 0);
	check("good boot: the old error cleared", ErrorMask, 0);
	check("good boot: not fatal", ErrorFatal, 0);

	printf(fails ? "coldboot_test: %d FAILED\n" : "coldboot_test: all passed\n", fails);
	return fails != 0;
}
