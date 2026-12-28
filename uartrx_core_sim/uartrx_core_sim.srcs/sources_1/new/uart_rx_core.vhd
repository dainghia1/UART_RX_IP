----------------------------------------------------------------------------------
-- Create Date: 12/22/2026 03:24:22 PM
-- Name: Dai Nghia
-- Module Name: uart_rx_core - Behavioral
-- Project Name: UART RX CORE
-- Target Devices: ARTY 7 
-- Tool Versions: VIVADO
----------------------------------------------------------------------------------

library IEEE;
use IEEE.STD_LOGIC_1164.ALL;
use IEEE.numeric_std.all;

entity uart_rx_core is
    port(
        clk     : in std_logic;
        rst_n   : in std_logic;
        rx      : in std_logic;
        rx_en   : in std_logic;
        soft_rst: in std_logic;
        baud_div: in std_logic_vector(15 downto 0);
        clr_rx_valid: in std_logic;
        clr_frame_err: in std_logic;
        rx_data: out std_logic_vector(7 downto 0);
        rx_busy: out std_logic;
        rx_valid: out std_logic;
        frame_err: out std_logic
        );
end uart_rx_core;

architecture rtl of uart_rx_core is
    type state_type is (ST_IDLE, ST_START, ST_DATA, ST_STOP, ST_ERR_RECOVERY);
    signal state: state_type := ST_IDLE;
    signal rx_ff1: std_logic := '1';
    signal rx_sync : std_logic := '1';
    signal div_cnt: unsigned(15 downto 0) := (others => '0');
    signal sample_tick: std_logic := '0';
    signal tick_cnt: unsigned(3 downto 0) := (others => '0');
    signal bit_cnt: unsigned(2 downto 0) := (others => '0');
    signal shift_reg: std_logic_vector(7 downto 0) := (others => '0');
    signal rx_data_reg: std_logic_vector(7 downto 0) := (others => '0');
    signal rx_valid_reg: std_logic := '0';
    signal frame_err_reg: std_logic := '0';
begin
    p_sync: process(clk)
    begin
      if rising_edge(clk) then
          if rst_n = '0' or soft_rst = '1' then
              rx_ff1  <= '1';
              rx_sync <= '1';
          else
              rx_ff1 <= rx;
              rx_sync <= rx_ff1;
          end if;
       end if;
    end process p_sync;
      
    p_baud_gen: process(clk)
    begin
      if rising_edge(clk) then
          if rst_n = '0' or soft_rst = '1' then
              div_cnt <= (others => '0');
              sample_tick <= '0';
          elsif state = ST_IDLE then
              div_cnt <= (others => '0');
              sample_tick <= '0';
          else
            if unsigned(baud_div) <= 1 then
                div_cnt <= (others => '0');
                sample_tick <= '1';
            elsif div_cnt >= unsigned(baud_div) - 1 then
                div_cnt <= (others => '0');
                sample_tick <= '1';
            else
                div_cnt <= div_cnt + 1;
                sample_tick <= '0';
            end if;
         end if;
      end if;
   end process p_baud_gen;
   
   p_fsm: process(clk)
   begin
     if rising_edge(clk) then
        if rst_n = '0' or soft_rst = '1' then
            state <= ST_IDLE;
            tick_cnt <= (others => '0');
            bit_cnt <= (others => '0');
            shift_reg <= (others => '0');
            rx_data_reg <= (others => '0');
            rx_valid_reg <= '0';
            frame_err_reg <= '0';
        else
            if clr_rx_valid = '1' then
                rx_valid_reg <= '0';
            end if;
            if clr_frame_err = '1' then
                frame_err_reg <= '0';
            end if;
            if rx_en = '0' then
                state <= ST_IDLE;
                tick_cnt <= (others => '0');
                bit_cnt <= (others => '0');
            else
                case state is
                    when ST_IDLE =>
                        tick_cnt <= (others => '0');
                        bit_cnt <= (others => '0');
                        if rx_sync = '0' then
                            state <= ST_START;
                        end if;
                     when ST_START =>
                        if sample_tick = '1' then
                            if tick_cnt = 7 then
                                tick_cnt <= (others => '0');
                                if rx_sync = '0' then
                                    state <= ST_DATA;
                                else
                                    state <= ST_IDLE;
                                end if;
                             else
                                tick_cnt <= tick_cnt + 1;
                             end if;
                        end if;
                     when ST_DATA =>
                        if sample_tick = '1' then
                            if tick_cnt = 15 then
                                tick_cnt <= (others => '0');
                                shift_reg <= rx_sync & shift_reg(7 downto 1);
                                if bit_cnt = 7 then
                                    bit_cnt <= (others => '0');
                                    state <= ST_STOP;
                                else
                                    bit_cnt <= bit_cnt + 1;
                                end if;
                            else 
                                tick_cnt <= tick_cnt + 1;
                            end if;
                        end if;
                     when ST_STOP =>
                        if sample_tick = '1' then
                            if tick_cnt = 15 then
                                tick_cnt <= (others => '0');
                                if rx_sync = '1' then
                                    rx_data_reg <= shift_reg;
                                    rx_valid_reg <= '1';
                                    state <= ST_IDLE;
                                else
                                    frame_err_reg <= '1';
                                    state <= ST_ERR_RECOVERY;
                                end if;
                            else
                                tick_cnt <= tick_cnt + 1;
                            end if;
                        end if;
                     when ST_ERR_RECOVERY =>
                        if rx_sync = '1' then
                            state <= ST_IDLE;
                        end if;
                     end case;
            end if;
         end if;            
     end if;
  end process p_fsm; 
     
    rx_data   <= rx_data_reg;
    rx_valid  <= rx_valid_reg;
    frame_err <= frame_err_reg;
    rx_busy   <= '0' when state = ST_IDLE else '1';                    
end architecture rtl;
