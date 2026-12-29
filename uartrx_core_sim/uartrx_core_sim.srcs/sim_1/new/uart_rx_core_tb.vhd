library IEEE;
use IEEE.STD_LOGIC_1164.ALL;
use IEEE.NUMERIC_STD.ALL;

entity uart_rx_core_tb is
end entity uart_rx_core_tb;

architecture sim of uart_rx_core_tb is

    constant BIT_PERIOD : time := 320 ns;

    type bit_name_t is (IDLE, START, D0, D1, D2, D3, D4, D5, D6, D7, STOP);
    type data_bit_arr_t is array (0 to 7) of bit_name_t;
    constant DATA_BITS : data_bit_arr_t := (D0, D1, D2, D3, D4, D5, D6, D7);

    signal clk            : std_logic := '0';
    signal rst_n          : std_logic := '0';
    signal rx             : std_logic := '1';
    signal rx_en          : std_logic := '1';
    signal soft_rst       : std_logic := '0';
    signal baud_div       : std_logic_vector(15 downto 0) := x"0002";
    signal clr_rx_valid   : std_logic := '0';
    signal clr_frame_err  : std_logic := '0';

    signal tx_data        : std_logic_vector(7 downto 0) := x"00";
    signal bit_name       : bit_name_t := IDLE;
    signal sample_16x     : std_logic := '0';
    signal tick_cnt       : integer range 0 to 15 := 0;
    signal mid_bit_sample : std_logic := '0';
    signal sampled_bit    : std_logic := '1';

    signal rx_data        : std_logic_vector(7 downto 0);
    signal rx_valid       : std_logic;
    signal frame_err      : std_logic;
    signal rx_busy        : std_logic;

    signal sim_done       : boolean := false;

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

    p_sample_monitor : process(clk)
        type mon_state_t is (ST_IDLE, ST_START, ST_DATA, ST_STOP, ST_ERR_RECOVERY);
        variable v_state       : mon_state_t := ST_IDLE;
        variable prev_state    : mon_state_t := ST_IDLE;
        variable v_ff1         : std_logic := '1';
        variable v_sync        : std_logic := '1';
        variable v_sample_tick : std_logic := '0';
        variable v_div_cnt     : integer := 0;
        variable v_tick_cnt    : integer range 0 to 15 := 0;
        variable v_bit_cnt     : integer range 0 to 7 := 0;
    begin
        if rising_edge(clk) then
            mid_bit_sample <= '0';

            if rst_n = '0' or soft_rst = '1' then
                v_state       := ST_IDLE;
                v_ff1         := '1';
                v_sync        := '1';
                v_sample_tick := '0';
                v_div_cnt     := 0;
                v_tick_cnt    := 0;
                v_bit_cnt     := 0;
                sample_16x    <= '0';
                tick_cnt      <= 0;
                sampled_bit   <= '1';
            else
                prev_state := v_state;

                if rx_en = '0' then
                    v_state    := ST_IDLE;
                    v_tick_cnt := 0;
                    v_bit_cnt  := 0;
                else
                    case v_state is
                        when ST_IDLE =>
                            v_tick_cnt := 0;
                            v_bit_cnt  := 0;
                            if v_sync = '0' then
                                v_state := ST_START;
                            end if;

                        when ST_START =>
                            if v_sample_tick = '1' then
                                if v_tick_cnt = 7 then
                                    v_tick_cnt     := 0;
                                    mid_bit_sample <= '1';
                                    sampled_bit    <= v_sync;
                                    if v_sync = '0' then
                                        v_state := ST_DATA;
                                    else
                                        v_state := ST_IDLE;
                                    end if;
                                else
                                    v_tick_cnt := v_tick_cnt + 1;
                                end if;
                            end if;

                        when ST_DATA =>
                            if v_sample_tick = '1' then
                                if v_tick_cnt = 15 then
                                    v_tick_cnt     := 0;
                                    mid_bit_sample <= '1';
                                    sampled_bit    <= v_sync;
                                    if v_bit_cnt = 7 then
                                        v_bit_cnt := 0;
                                        v_state   := ST_STOP;
                                    else
                                        v_bit_cnt := v_bit_cnt + 1;
                                    end if;
                                else
                                    v_tick_cnt := v_tick_cnt + 1;
                                end if;
                            end if;

                        when ST_STOP =>
                            if v_sample_tick = '1' then
                                if v_tick_cnt = 15 then
                                    v_tick_cnt     := 0;
                                    mid_bit_sample <= '1';
                                    sampled_bit    <= v_sync;
                                    if v_sync = '1' then
                                        v_state := ST_IDLE;
                                    else
                                        v_state := ST_ERR_RECOVERY;
                                    end if;
                                else
                                    v_tick_cnt := v_tick_cnt + 1;
                                end if;
                            end if;

                        when ST_ERR_RECOVERY =>
                            if v_sync = '1' then
                                v_state := ST_IDLE;
                            end if;
                    end case;
                end if;

                if prev_state = ST_IDLE then
                    v_div_cnt     := 0;
                    v_sample_tick := '0';
                elsif unsigned(baud_div) <= 1 then
                    v_div_cnt     := 0;
                    v_sample_tick := '1';
                elsif v_div_cnt >= to_integer(unsigned(baud_div)) - 1 then
                    v_div_cnt     := 0;
                    v_sample_tick := '1';
                else
                    v_div_cnt     := v_div_cnt + 1;
                    v_sample_tick := '0';
                end if;

                v_sync := v_ff1;
                v_ff1  := rx;

                sample_16x <= v_sample_tick;
                tick_cnt   <= v_tick_cnt;
            end if;
        end if;
    end process p_sample_monitor;

    p_stim : process
        procedure send_uart_frame(
            constant data_byte : in std_logic_vector(7 downto 0);
            constant stop_bit  : in std_logic
        ) is
        begin
            tx_data  <= data_byte;
            bit_name <= START;
            rx       <= '0';
            wait for BIT_PERIOD;

            for i in 0 to 7 loop
                bit_name <= DATA_BITS(i);
                rx       <= data_byte(i);
                wait for BIT_PERIOD;
            end loop;

            bit_name <= STOP;
            rx       <= stop_bit;
            wait for BIT_PERIOD;

            bit_name <= IDLE;
            rx       <= '1';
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