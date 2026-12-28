`timescale 1ns / 1ps

import axi_vip_pkg::*;
import design_1_axi_vip_0_0_pkg::*;

module uartrx_ip_tb();

    bit        aclk      = 0;
    bit        aresetn   = 0;
    bit        rx        = 1;
    bit [7:0]  tx_data   = 8'h00;
    bit        rx_valid  = 0;
    bit        frame_err = 0;
    bit [31:0] rdata     = 32'h0000_0000;

    always #5ns aclk = ~aclk;

    design_1_wrapper DUT (
        .aclk_0   (aclk),
        .aresetn_0(aresetn),
        .rx_0     (rx)
    );

    localparam xil_axi_ulong ADDR_RX_DATA  = 32'hC000_0000;
    localparam xil_axi_ulong ADDR_STATUS   = 32'hC000_0004;
    localparam xil_axi_ulong ADDR_BAUD_DIV = 32'hC000_0008;
    localparam xil_axi_ulong ADDR_CTRL     = 32'hC000_000C;

    localparam time BIT_PERIOD = 320ns;

    design_1_axi_vip_0_0_mst_t master_agent;

    task automatic send_uart_frame(input logic [7:0] data, input logic stop_bit);
        tx_data = data;
        rx = 0; #(BIT_PERIOD);
        for (int i = 0; i < 8; i++) begin
            rx = data[i]; #(BIT_PERIOD);
        end
        rx = stop_bit; #(BIT_PERIOD);
        rx = 1;        #(BIT_PERIOD);
    endtask

    initial begin
        xil_axi_prot_t prot;
        xil_axi_resp_t resp;
        bit [31:0]     status_reg;

        prot = 0;
        master_agent = new("master vip agent", DUT.design_1_i.axi_vip_0.inst.IF);
        master_agent.start_master();

        #50ns;
        aresetn = 1;
        #50ns;

        master_agent.AXI4LITE_WRITE_BURST(ADDR_BAUD_DIV, prot, 32'd2, resp);
        #20ns;

        $display("--- BAT DAU TEST 1: Gui 0xA5 (Stop bit = 1) ---");
        send_uart_frame(8'hA5, 1'b1);

        master_agent.AXI4LITE_READ_BURST(ADDR_STATUS, prot, status_reg, resp);
        rx_valid  = status_reg[0];
        frame_err = status_reg[1];

        master_agent.AXI4LITE_READ_BURST(ADDR_RX_DATA, prot, rdata, resp);
        if (rdata[7:0] == 8'hA5 && rx_valid == 1'b1)
            $display("[PASS] TEST 1: RX_VALID = %0b, RX_DATA = 0x%02h", rx_valid, rdata[7:0]);
        else
            $display("[FAIL] TEST 1: RX_VALID = %0b, RX_DATA = 0x%02h", rx_valid, rdata[7:0]);

        master_agent.AXI4LITE_WRITE_BURST(ADDR_STATUS, prot, 32'h0000_0001, resp);
        master_agent.AXI4LITE_READ_BURST(ADDR_STATUS, prot, status_reg, resp);
        rx_valid  = status_reg[0];
        frame_err = status_reg[1];

        $display("--- BAT DAU TEST 2: Gui 0x5A (Stop bit = 0) ---");
        send_uart_frame(8'h5A, 1'b0);

        master_agent.AXI4LITE_READ_BURST(ADDR_STATUS, prot, status_reg, resp);
        rx_valid  = status_reg[0];
        frame_err = status_reg[1];

        if (frame_err == 1'b1)
            $display("[PASS] TEST 2: Bat duoc co FRAME_ERR = %0b", frame_err);
        else
            $display("[FAIL] TEST 2: Khong bat duoc FRAME_ERR = %0b", frame_err);

        master_agent.AXI4LITE_WRITE_BURST(ADDR_STATUS, prot, 32'h0000_0002, resp);
        master_agent.AXI4LITE_READ_BURST(ADDR_STATUS, prot, status_reg, resp);
        rx_valid  = status_reg[0];
        frame_err = status_reg[1];

        #100ns;
        $finish;
    end

endmodule