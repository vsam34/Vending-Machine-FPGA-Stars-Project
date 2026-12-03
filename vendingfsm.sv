`default_nettype none
// STARS Mini Project - Vending Machine (ECE 270 simulator)
// Coins:  W = $1.00  X = $0.25  Y = $0.10  Z = $0.05   (max $5.00)
// Items:  0 = $1.25  1 = $1.50  2 = $0.75  3 = $2.00
// ss6-ss4 = price, ss2-ss0 = money in (or change after buying)
// red = not enough money, green = bought (showing change)
// Reset = hold 0 + 3 + W

module top (
  input  logic hz100, reset,
  input  logic [20:0] pb,
  output logic [7:0] left, right, ss7, ss6, ss5, ss4, ss3, ss2, ss1, ss0,
  output logic red, green, blue,
  output logic [7:0] txdata,
  input  logic [7:0] rxdata,
  output logic txclk, rxclk,
  input  logic txready, rxready
);
  logic nRST, coin_in, buy;
  logic [8:0] coin_value, total_money, price, change;

  assign nRST       = ~reset;
  assign coin_in    = |pb[19:16];
  assign coin_value = pb[16] ? 9'd100 : pb[17] ? 9'd25 : pb[18] ? 9'd10 : pb[19] ? 9'd5 : 9'd0;

  encoder        u_enc (.clk(hz100), .nRST(nRST), .coin_in(coin_in), .coin_value(coin_value),
                        .buy(buy), .total_money(total_money));
  button_encoder u_btn (.clk(hz100), .nRST(nRST), .button_press(pb[3:0]), .buy(buy), .price(price));
  decoder        u_dec (.clk(hz100), .nRST(nRST), .total_money(total_money), .price(price),
                        .buy(buy), .change(change));
  led_controller u_led (.clk(hz100), .nRST(nRST), .total_money(total_money), .price(price),
                        .buy(buy), .change(change), .ss6(ss6), .ss5(ss5), .ss4(ss4),
                        .ss2(ss2), .ss1(ss1), .ss0(ss0), .red(red), .green(green));

  assign {left, right, ss7, ss3, txdata} = '0;   // unused outputs
  assign {blue, txclk, rxclk} = '0;
endmodule

// Adds each coin to the total once per press; buy clears it.
module encoder (
  input  logic clk, nRST, coin_in, buy,
  input  logic [8:0] coin_value,
  output logic [8:0] total_money
);
  logic coin_prev;
  logic [9:0] new_total;
  assign new_total = total_money + coin_value;

  always_ff @(posedge clk, negedge nRST)
    if (!nRST) begin
      total_money <= '0;
      coin_prev   <= 1'b0;
    end else begin
      coin_prev <= coin_in;
      if (buy)                                          total_money <= '0;
      else if (coin_in && !coin_prev && new_total <= 500) total_money <= new_total[8:0];
    end
endmodule

// FSM: remembers the picked item, outputs its price, back to IDLE after buy.
module button_encoder (
  input  logic clk, nRST, buy,
  input  logic [3:0] button_press,
  output logic [8:0] price
);
  typedef enum logic [2:0] {IDLE, ITEM0, ITEM1, ITEM2, ITEM3} state_t;
  state_t state, next_state;
  logic [3:0] button_prev;

  always_comb begin
    next_state = state;
    casez (button_press & ~button_prev)   // only on a new press
      4'b???1: next_state = ITEM0;
      4'b??10: next_state = ITEM1;
      4'b?100: next_state = ITEM2;
      4'b1000: next_state = ITEM3;
      default: ;
    endcase
    if (buy) next_state = IDLE;
  end

  always_ff @(posedge clk, negedge nRST)
    if (!nRST) begin
      state       <= IDLE;
      button_prev <= '0;
    end else begin
      state       <= next_state;
      button_prev <= button_press;
    end

  always_comb
    case (state)
      ITEM0:   price = 9'd125;
      ITEM1:   price = 9'd150;
      ITEM2:   price = 9'd75;
      ITEM3:   price = 9'd200;
      default: price = 9'd0;
    endcase
endmodule

// Buys when an item is picked and there's enough money; saves the change.
module decoder (
  input  logic clk, nRST,
  input  logic [8:0] total_money, price,
  output logic buy,
  output logic [8:0] change
);
  assign buy = (price != 0) && (total_money >= price);

  always_ff @(posedge clk, negedge nRST)
    if (!nRST)    change <= '0;
    else if (buy) change <= total_money - price;
endmodule

// Drives the 7-segment displays and LEDs.
module led_controller (
  input  logic clk, nRST, buy,
  input  logic [8:0] total_money, price, change,
  output logic [7:0] ss6, ss5, ss4, ss2, ss1, ss0,
  output logic red, green
);
  logic show_change;   // 1 after buying, until a new coin or item
  always_ff @(posedge clk, negedge nRST)
    if (!nRST)                               show_change <= 1'b0;
    else if (buy)                            show_change <= 1'b1;
    else if (total_money != 0 || price != 0) show_change <= 1'b0;

  logic [7:0] p2, p1, p0;
  money_display u_price (.cents(price), .ss_d(p2), .ss_t(p1), .ss_o(p0));
  money_display u_money (.cents(show_change ? change : total_money), .ss_d(ss2), .ss_t(ss1), .ss_o(ss0));
  assign {ss6, ss5, ss4} = (price != 0) ? {p2, p1, p0} : '0;   // blank if no item

  assign green = show_change;
  assign red   = (price != 0) && (total_money < price);
endmodule

// Shows a value in cents as d.cc on 3 displays.
module money_display (
  input  logic [8:0] cents,
  output logic [7:0] ss_d, ss_t, ss_o
);
  function automatic logic [7:0] seg(input logic [3:0] n);   // {dp,g,f,e,d,c,b,a}
    case (n)
      4'd0: seg = 8'h3F;  4'd1: seg = 8'h06;  4'd2: seg = 8'h5B;  4'd3: seg = 8'h4F;
      4'd4: seg = 8'h66;  4'd5: seg = 8'h6D;  4'd6: seg = 8'h7D;  4'd7: seg = 8'h07;
      4'd8: seg = 8'h7F;  4'd9: seg = 8'h67;  default: seg = 8'h00;
    endcase
  endfunction

  logic [8:0] d, r, t, o;
  assign d = cents / 100;
  assign r = cents % 100;
  assign t = r / 10;
  assign o = r % 10;

  assign ss_d = seg(d[3:0]) | 8'h80;   // with decimal point
  assign ss_t = seg(t[3:0]);
  assign ss_o = seg(o[3:0]);
endmodule
