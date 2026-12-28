library IEEE;
use IEEE.STD_LOGIC_1164.ALL;
use IEEE.NUMERIC_STD.ALL;

entity uart_rx_core_tb is
end entity uart_rx_core_tb;

architecture sim of uart_rx_core_tb is

    constant BIT_PERIOD : time := 320 ns;

    signal clk           : std_logic := '0';
    signal rst_n         : std_logic := '0';
    signal rx            : std_logic := '1';
    signal rx_en         : std_logic := '1';
    signal soft_rst      : std_logic := '0';
    signal baud_div      : std_logic_vector(15 downto 0) := x"0002";
    signal clr_rx_valid  : std_logic := '0';
    signal clr_frame_err : std_logic := '0';

    signal tx_data       : std_logic_vector(7 downto 0) := x"00";
    signal rx_data       : std_logic_vector(7 downto 0);
    signal rx_valid      : std_logic;
    signal frame_err     : std_logic;
    signal rx_busy       : std_logic;

    signal sim_done      : boolean := false;

begin

    clk <= not clk after 5 ns when not sim_done else '0';

    DUT : entity work.uart_rx_core
        port map (
            clk           => clk,
            rst_n         => rst_n,
            rx            => rx,
            rx_en         => rx_en,
            soft_rst      => soft_rst,
            baud_div      => baud_div,
            clr_rx_valid  => clr_rx_valid,
            clr_frame_err => clr_frame_err,
            rx_data       => rx_data,
            rx_valid      => rx_valid,
            frame_err     => frame_err,
            rx_busy       => rx_busy
        );

    p_stim : process
        procedure send_uart_frame(
            constant data_byte : in std_logic_vector(7 downto 0);
            constant stop_bit  : in std_logic
        ) is
        begin
            tx_data <= data_byte;
            rx      <= '0';
            wait for BIT_PERIOD;

            for i in 0 to 7 loop
                rx <= data_byte(i);
                wait for BIT_PERIOD;
            end loop;

            rx <= stop_bit;
            wait for BIT_PERIOD;

            rx <= '1';
            wait for BIT_PERIOD;
        end procedure;
    begin
        rst_n <= '0';
        wait for 50 ns;
        rst_n <= '1';
        wait for 50 ns;

        send_uart_frame(x"A5", '1');

        if rx_data = x"A5" and rx_valid = '1' then
            report "[PASS] TEST 1: Nhan dung rx_data = 0xA5, rx_valid = 1";
        else
            report "[FAIL] TEST 1: Sai du lieu hoac chua bat rx_valid!" severity error;
        end if;

        wait until rising_edge(clk);
        clr_rx_valid <= '1';
        wait until rising_edge(clk);
        clr_rx_valid <= '0';
        wait for 50 ns;

        send_uart_frame(x"5A", '0');

        if frame_err = '1' then
            report "[PASS] TEST 2: Bat duoc co frame_err = 1 (Stop bit = 0)";
        else
            report "[FAIL] TEST 2: Khong bat duoc frame_err!" severity error;
        end if;

        wait until rising_edge(clk);
        clr_frame_err <= '1';
        wait until rising_edge(clk);
        clr_frame_err <= '0';

        wait for 100 ns;
        sim_done <= true;
        wait;
    end process p_stim;

end architecture sim;