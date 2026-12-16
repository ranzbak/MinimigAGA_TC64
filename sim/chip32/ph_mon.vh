// ph_mon.vh -- chip32_tb.v includes this with -DPH_MON (not in run.sh's legs).
// For every clk_114 edge at which sdram_ctrl reads a chipset input, how many clk_114
// cycles before it that input last changed: the real budget of the dll_28 -> clk_114
// paths into those registers, which wizard.xdc's multicycle must not exceed.
//   ph1   chip_dma/chipRW (every ph1) and chipAddr/chipL/U/L2/U2 (ph1 that took a chip slot)
//   ph8   chipWR, ph10 chipWR2 (chip slot)
//   snoop chipAddr, chipWR, chipWR2 and byte enables (edges with snoop_act set)
// A change in the time step of a clk_114 edge or after it belongs to that edge (its
// launch); the register sampling at that edge still sees the value before it.
localparam integer T114 = 2*HALF114;
function integer eidx(input [63:0] t); eidx = t / T114; endfunction

integer a_last = -1000, a_prev = -1000;   // address + byte enables
integer c_last = -1000, c_prev = -1000;   // chip_dma, chipRW
integer w_last = -1000, w_prev = -1000;   // chipWR
integer v_last = -1000, v_prev = -1000;   // chipWR2
integer p_last [0:3];                     // last dll_28 edge per clk7_cnt value at that edge
integer e7_last = -1000;                  // last dll_28 edge at which clk7_en-enabled registers load
integer i_;
initial for (i_ = 0; i_ < 4; i_ = i_ + 1) p_last[i_] = -1000;

always @(ram_address or _ram_ble or _ram_bhe or _ram_ble2 or _ram_bhe2)
  if (eidx($time) != a_last) begin a_prev = a_last; a_last = eidx($time); end
always @(_ram_oe or _ram_we)
  if (eidx($time) != c_last) begin c_prev = c_last; c_last = eidx($time); end
always @(ram_data)
  if (eidx($time) != w_last) begin w_prev = w_last; w_last = eidx($time); end
always @(dw2)
  if (eidx($time) != v_last) begin v_prev = v_last; v_last = eidx($time); end
always @(posedge clk28) begin
  p_last[clk7_cnt] = eidx($time);
  if (clk7_en) e7_last = eidx($time);
end

function integer dcyc(input integer now, input integer last, input integer prev);
  dcyc = (last == now) ? now - prev : now - last;
endfunction
function integer cl(input integer d); cl = d > 31 ? 31 : (d < 0 ? 0 : d); endfunction

integer h_c[0:31], h_a[0:31], h_w[0:31], h_v[0:31], h_sa[0:31], h_sw[0:31], h_sv[0:31];
integer h_e7[0:31];
integer ph_seen [0:3];
initial for (i_ = 0; i_ < 32; i_ = i_ + 1) begin
  h_c[i_] = 0; h_a[i_] = 0; h_w[i_] = 0; h_v[i_] = 0; h_sa[i_] = 0; h_sw[i_] = 0; h_sv[i_] = 0; h_e7[i_] = 0;
end
initial for (i_ = 0; i_ < 4; i_ = i_ + 1) ph_seen[i_] = -1;

integer now_, a_d, pend_a = 0;
always @(posedge clk114) begin
  now_ = eidx($time);
  // sdram_ctrl updates its state with #1, so here it still holds the state of this edge
  if (sdc.sdram_state == 4'd1) begin
    h_c[cl(dcyc(now_, c_last, c_prev))] = h_c[cl(dcyc(now_, c_last, c_prev))] + 1;
    h_e7[cl(dcyc(now_, e7_last, e7_last))] = h_e7[cl(dcyc(now_, e7_last, e7_last))] + 1;
    for (i_ = 0; i_ < 4; i_ = i_ + 1) ph_seen[i_] = now_ - p_last[i_];
    a_d = dcyc(now_, a_last, a_prev); pend_a = 1;   // committed below if the slot is CHIP
  end
  if (sdc.sdram_state == 4'd8 && sdc.slot1_type == 3'd1)
    h_w[cl(dcyc(now_, w_last, w_prev))] = h_w[cl(dcyc(now_, w_last, w_prev))] + 1;
  if (sdc.sdram_state == 4'd10 && sdc.slot1_type == 3'd1)
    h_v[cl(dcyc(now_, v_last, v_prev))] = h_v[cl(dcyc(now_, v_last, v_prev))] + 1;
  if (sdc.snoop_act) begin
    h_sa[cl(dcyc(now_, a_last, a_prev))] = h_sa[cl(dcyc(now_, a_last, a_prev))] + 1;
    h_sw[cl(dcyc(now_, w_last, w_prev))] = h_sw[cl(dcyc(now_, w_last, w_prev))] + 1;
    h_sv[cl(dcyc(now_, v_last, v_prev))] = h_sv[cl(dcyc(now_, v_last, v_prev))] + 1;
  end
end
always @(negedge clk114)
  if (pend_a) begin
    pend_a = 0;
    if (sdc.slot1_type == 3'd1) h_a[cl(a_d)] = h_a[cl(a_d)] + 1;
  end

function void show(input [8*24-1:0] name, input integer which);
  integer k, n, mn;
  begin
    n = 0; mn = -1;
    $write("PH_MON %0s:", name);
    for (k = 0; k < 32; k = k + 1) begin
      case (which)
        0: n = h_c[k]; 1: n = h_a[k]; 2: n = h_w[k]; 3: n = h_v[k];
        4: n = h_sa[k]; 5: n = h_sw[k]; 6: n = h_sv[k]; 7: n = h_e7[k];
      endcase
      if (n) begin $write(" %0d:%0d", k, n); if (mn < 0) mn = k; end
    end
    $display("   (min %0d)", mn);
  end
endfunction

final begin
  $display("PH_MON cycles from the last change to the clk_114 edge that reads it (31 = 31 or more):");
  show("ph1 chip_dma/chipRW", 0);
  show("ph1 chipAddr/L/U", 1);
  show("ph8 chipWR", 2);
  show("ph10 chipWR2", 3);
  show("snoop chipAddr/L/U", 4);
  show("snoop chipWR", 5);
  show("snoop chipWR2", 6);
  show("ph1 since clk7_en load", 7);
  $display("PH_MON at ph1, cycles since the dll_28 edge with clk7_cnt = 0/1/2/3: %0d %0d %0d %0d",
           ph_seen[0], ph_seen[1], ph_seen[2], ph_seen[3]);
end
