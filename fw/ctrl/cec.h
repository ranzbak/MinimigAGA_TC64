#ifndef CEC_H
#define CEC_H

/* HDMI CEC through the ADV7511's CEC engine (Programming Guide 4.9): the
 * board announces itself to the TV as a playback device named CEC_OSD_NAME
 * and answers the TV's standard queries.  Everything runs from the ADV7511
 * service (adv7511_poll), on its interrupt flags: no polling of its own. */

#define CEC_MAP_ADDR  0x78       /* the CEC map's I2C address (main 0xE1, its default) */
#define CEC_EDID_ADDR 0x7E       /* the EDID memory (main 0x43, its default) */
#define CEC_OSD_NAME  "Minimig AGA"

/* After the main map is configured: CEC engine on (clock divider for
 * clk_28, always active), receive buffers cleared, logical address
 * allocation started once the physical address is known (from the EDID). */
void cec_init(void);

/* The interrupt flags the ADV7511 service read (0x96, 0x97, already
 * cleared in the part): EDID ready, CEC Tx done, CEC Rx ready. */
void cec_service(unsigned char f96, unsigned char f97);

/* for the OSD HDMI page: logical address (15 = none yet), physical address
 * (0xFFFF = unknown), frames received / sent / failed, last opcode received */
extern unsigned char cec_la;
extern unsigned short cec_pa;
extern unsigned char cec_rx_n, cec_tx_n, cec_tx_fail, cec_last_op;

#endif
