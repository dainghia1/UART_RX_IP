# Thiết Kế Custom AXI4-Lite Slave IP Thu UART (`uartrx_ip`) Lấy Mẫu 16× & Phát Hiện Lỗi Frame

Dự án thiết kế ngoại vi thu UART bất đồng bộ (**`uartrx_ip`**) giao tiếp chuẩn **AXI4-Lite Slave (32-bit)** bằng ngôn ngữ **VHDL**, hỗ trợ **lấy mẫu quá mức 16× (16× Oversampling)**, **đồng bộ 2-FF chống Metastability**, **phát hiện lỗi khung (`FRAME_ERR`)**, và cơ chế xóa cờ **Write-1-to-Clear (W1C)**.

Hệ thống được kiểm chứng đầy đủ qua **3 cấp độ**: mô phỏng RTL độc lập, mô phỏng giao thức bus với **AXI Verification IP (AXI VIP)**, và triển khai thực tế cùng vi xử lý mềm **MicroBlaze** trên kit FPGA **Digilent Arty A7-35T** nhận dữ liệu từ vi điều khiển **STM32F103C8T6**.

---

## 1. Thông Số Công Cụ & Phần Cứng

| Hạng mục | Chi tiết |
| :--- | :--- |
| **Ngôn ngữ thiết kế & kiểm thử** | VHDL (RTL & Core TB), SystemVerilog (AXI VIP TB), Embedded C (Vitis & STM32 HAL) |
| **Phần mềm EDA / IDE** | AMD Vivado 2025.2, Vitis Unified IDE 2025.2 (SDT Flow), STM32CubeIDE |
| **Board FPGA đích** | Digilent Arty A7-35T (`xc7a35ticsg324-1L`), xung nhịp hệ thống `100 MHz` |
| **Thiết bị phát kiểm thử ngoài** | Kit STM32F103C8T6 (`USART1_TX` - `PA9`, khung truyền `115200 8N1` + `LIN Break`) |

---

## 2. Cấu Trúc Thư Mục Repository

```text
SelfCode/
├── ip_repo/
│   └── uartrx_ip_1_0/                  # Gói Custom AXI4-Lite Slave IP đóng gói hoàn chỉnh
│       ├── src/uart_rx_core.vhd        # Lõi thu UART RX (2-FF sync, chia tần 16x, FSM 5 trạng thái)
│       ├── hdl/uartrx_ip_slave_lite_v1_0_S_AXI.vhd  # Tầng thanh ghi AXI4-Lite & giải mã W1C
│       ├── hdl/uartrx_ip.vhd           # Top-level Wrapper của IP
│       └── component.xml               # Metadata đóng gói IP & Customization GUI
├── SelfProject/                        # Cấp độ 1: Project Vivado mô phỏng riêng lõi uart_rx_core
│   └── SelfProject.srcs/
│       ├── sources_1/new/uart_rx_core.vhd
│       └── sim_1/new/uart_rx_core_tb.vhd
├── uartrx_vip_sim/                     # Cấp độ 2: Project Vivado mô phỏng IP với AXI Verification IP
│   └── uartrx_vip_sim.srcs/
│       ├── sources_1/bd/design_1/design_1.bd
│       └── sim_1/new/uartrx_ip_tb.sv
├── uartrx_mb_arty/                     # Cấp độ 3: Hệ thống SoC MicroBlaze trên board Arty A7-35T
│   ├── design_1_wrapper.xsa            # File phần cứng xuất sang Vitis (đã kèm Bitstream)
│   └── uartrx_mb_arty.srcs/
│       ├── sources_1/bd/design_1/design_1.bd
│       └── constrs_1/new/constrain.xdc # Gán chân rx_0 vào Pmod JA1 (PACKAGE_PIN G13, LVCMOS33)
├── Code_Test_Uart_RX/
│   └── uartrx_app/src/main.c           # Phần mềm nhúng C chạy trên MicroBlaze (Vitis 2025.2)
├── STM32/
│   └── Test_UARTRX_STM32/              # Firmware STM32F103C8T6 phát chuỗi UART & tạo lỗi Break
└── docs/images/                        # Hình ảnh Block Design, Waveform mô phỏng & kết quả thực tế
```

---

## 3. Kiến Trúc Phần Cứng & Bản Đồ Thanh Ghi

### 3.1. Phân cấp thiết kế VHDL
Khối `uartrx_ip` được tổ chức theo cấu trúc 3 tầng rõ ràng:
1. **`uartrx_ip.vhd` (Top-level):** Mở tham số cấu hình `DEFAULT_BAUD_DIV` (hiển thị trên *Customization GUI* của Vivado) và cổng vật lý `rx : in std_logic`.
2. **`uartrx_ip_slave_lite_v1_0_S_AXI.vhd` (AXI4-Lite Slave Interface):** Quản lý bắt tay đọc/ghi chuẩn AXI4-Lite 32-bit, ánh xạ 4 thanh ghi, khởi tạo giá trị mặc định khi Reset và tạo xung xóa cờ `status_w1c_en`.
3. **`uart_rx_core.vhd` (UART Receiver Core):**
   - **Đồng bộ 2-FF (`rx_ff1` → `rx_sync`):** Chống hiện tượng *Metastability* khi đưa tín hiệu `rx` bất đồng bộ từ chân ngoài vào miền xung nhịp `S_AXI_ACLK` (`100 MHz`); mặc định reset về mức nghỉ `'1'`.
   - **Bộ tạo xung lấy mẫu 16× (`sample_tick`):** Đếm hệ số chia `BAUD_DIV` theo công thức:
     $$\text{BAUD\_DIV} = \left\lfloor \frac{f_{\text{ACLK}}}{16 \times \text{Baudrate}} \right\rfloor$$
     Với $f_{\text{ACLK}} = 100\text{ MHz}$ và $\text{Baudrate} = 115200\text{ bps}$, giá trị mặc định là `DEFAULT_BAUD_DIV = 54` (tốc độ thực tế `115741 bps`, sai số chỉ `+0.47%`). Bộ đếm `div_cnt` luôn được giữ ở `0` tại `ST_IDLE` để căn pha chính xác ngay khi phát hiện cạnh xuống Start bit.

### 3.2. Máy trạng thái hữu hạn (FSM 5 trạng thái)

```mermaid
stateDiagram-v2
    [*] --> ST_IDLE : Reset (rst_n = 0 / soft_rst = 1)
    ST_IDLE --> ST_START : rx_en = 1 & rx_sync = 0
    ST_START --> ST_DATA : Đủ 8 sample_tick (giữa Start bit) & rx_sync = 0
    ST_START --> ST_IDLE : Đủ 8 sample_tick & rx_sync = 1 (nhiễu xung ngắn)
    ST_DATA --> ST_DATA : Mỗi 16 sample_tick dịch 1 bit (D0..D6, LSB trước)
    ST_DATA --> ST_STOP : Đủ 16 sample_tick tại bit D7 (bit_cnt = 7)
    ST_STOP --> ST_IDLE : Đủ 16 sample_tick & rx_sync = 1 (Chốt rx_data, bật rx_valid = 1)
    ST_STOP --> ST_ERR_RECOVERY : Đủ 16 sample_tick & rx_sync = 0 (Bật frame_err = 1, giữ nguyên rx_data cũ)
    ST_ERR_RECOVERY --> ST_IDLE : rx_sync = 1 (Đường truyền hồi về mức nghỉ)
```

- **Vai trò của `ST_ERR_RECOVERY`:** Khi xảy ra lỗi khung (Stop bit bị kéo xuống `'0'` hoặc thiết bị phát gửi xung *LIN Break* dài 13 bit `'0'`), thời điểm kiểm tra mới nằm ở **chính giữa** vị trí Stop bit. Nếu quay về `ST_IDLE` ngay lập tức khi đường dây vẫn còn ở mức `'0'`, mạch sẽ nhận nhầm phần đuôi mức `'0'` thành một Start bit giả. Trạng thái `ST_ERR_RECOVERY` giữ cờ `rx_busy = 1` và đợi tới khi `rx_sync = '1'` mới cho phép thu khung kế tiếp.

### 3.3. Bản đồ 4 thanh ghi 32-bit (AXI4-Lite Register Map)

| Offset | Tên thanh ghi | Tín hiệu VHDL | Quyền truy cập | Giá trị Reset | Mô tả chức năng từng trường bit |
| :---: | :--- | :--- | :---: | :---: | :--- |
| `0x00` | **`RX_DATA`** | `reg0_rx_data` | **RO** | `0x0000_0000` | `[7:0]`: Byte UART 8-bit thu được hợp lệ gần nhất.<br>`[31:8]`: Luôn đọc về `0`. |
| `0x04` | **`STATUS`** | `reg1_status` | **R / W1C** | `0x0000_0000` | `bit 0` (**`RX_VALID`**): `1` = Có byte mới hợp lệ (ghi `1` để xóa cờ).<br>`bit 1` (**`FRAME_ERR`**): `1` = Lỗi Stop bit `= 0` (ghi `1` để xóa cờ).<br>`bit 2` (**`RX_BUSY`**): `1` = FSM đang bận xử lý khung (`state /= ST_IDLE`, chỉ đọc).<br>`[31:3]`: Luôn đọc về `0`. |
| `0x08` | **`BAUD_DIV`** | `slv_reg2` | **R/W** | `0x0000_0036` (`54`) | `[15:0]`: Hệ số chia tần số lấy mẫu 16× (`54` ứng với `115200 bps` @ `100 MHz`). |
| `0x0C` | **`CTRL`** | `slv_reg3` | **R/W** | `0x0000_0001` (`1`) | `bit 0` (**`RX_EN`**): `1` = Cho phép thu UART (mặc định bật sau Reset).<br>`bit 1` (**`SOFT_RST`**): `1` = Reset mềm lõi `uart_rx_core` và xóa các cờ. |

---

## 4. Kết Quả Mô Phỏng & Thực Nghiệm Phần Cứng

### 4.1. Cấp độ 1 — Mô phỏng RTL độc lập lõi `uart_rx_core` (`SelfProject`)
Testbench `uart_rx_core_tb.vhd` đặt `baud_div = 2` (`1 sample_tick = 20 ns` → `BIT_PERIOD = 320 ns` ở xung nhịp `100 MHz`):
- **TEST 1 (Khung hợp lệ):** Phát byte `0xA5` với `Stop bit = 1` → lõi chốt chính xác `rx_data = 0xA5`, bật cờ `rx_valid = 1`, sau đó xóa sạch cờ về `0` khi cấp xung `clr_rx_valid`.
- **TEST 2 (Khung lỗi Frame):** Phát byte `0x5A` với `Stop bit = 0` → lõi phát hiện lỗi bật cờ `frame_err = 1`, giữ `rx_busy = 1` trong suốt giai đoạn `ST_ERR_RECOVERY` cho tới khi `rx` hồi về `'1'`, đồng thời **bảo toàn nguyên vẹn `rx_data = 0xA5`** trước đó (không ghi đè dữ liệu hỏng) và xóa cờ khi có xung `clr_frame_err`.

![Waveform mô phỏng lõi uart_rx_core](docs/images/wave_uart_rx_core.jpg)

---

### 4.2. Cấp độ 2 — Mô phỏng giao thức bus với AXI Verification IP (`uartrx_vip_sim`)
Khối `uartrx_ip_0` (gán địa chỉ `0xC000_0000`) được nối trực tiếp với `AXI Verification IP` cấu hình ở chế độ **AXI4-Lite Master**:

![Block Design kiểm thử với AXI VIP](docs/images/bd_uart_rx_vip.jpg)

Testbench SystemVerilog `uartrx_ip_tb.sv` sử dụng API `AXI4LITE_WRITE_BURST` và `AXI4LITE_READ_BURST`:
1. Ghi `BAUD_DIV = 2` xuống địa chỉ `0xC000_0008`.
2. Bơm khung `0xA5` (`Stop = 1`) vào chân `rx_0` → đọc `STATUS` (`0xC000_0004`) xác nhận `rx_valid = 1`, đọc `RX_DATA` (`0xC000_0000`) thu về `rdata = 0x000000A5`, ghi W1C `0x01` vào `STATUS` xóa `rx_valid = 0`.
3. Bơm khung lỗi `0x5A` (`Stop = 0`) → đọc `STATUS` xác nhận bật `frame_err = 1` (`rdata` vẫn giữ `0x000000A5`), ghi W1C `0x02` vào `STATUS` xóa sạch `frame_err = 0`.

![Waveform mô phỏng AXI VIP](docs/images/wave_uart_rx_ip.jpg)

---

### 4.3. Cấp độ 3 — Kiểm thử phần cứng thực tế trên Arty A7-35T & STM32F103C8T6
Hệ thống SoC trên Vivado 2025.2 tích hợp vi xử lý mềm **MicroBlaze** (64 KB Local BRAM), **Clocking Wizard** (`100 MHz`, `Reset Active Low`), **AXI Uartlite** (`115200 bps` xuất log qua cáp USB-UART lên PC), và khối **`uartrx_ip_0`** tại địa chỉ cơ sở `0x44A0_0000`:

![Block Design hệ thống MicroBlaze trên Arty A7](docs/images/bd_uart_rx_mb.jpg)

#### Sơ đồ đấu nối phần cứng giữa STM32F103C8T6 và Arty A7-35T
| Kit phát STM32F103C8T6 | Board FPGA Arty A7-35T (Cổng Pmod `JA`) | Ghi chú |
| :--- | :--- | :--- |
| Chân **`PA9`** (`USART1_TX`) | **`JA1`** — Pin 1 (`PACKAGE_PIN G13`, `LVCMOS33`) | Đường truyền tín hiệu UART `115200 8N1` (`3.3V`) |
| Chân **`GND`** | **`GND`** — Pin 5 (Cổng Pmod `JA`) | Nối chung Mass tham chiếu giữa 2 board |

#### Kịch bản & Kết quả chạy thực tế trên Vitis Unified IDE 2025.2
- **Bên phát (`STM32`):** Định kỳ mỗi `1 giây` phát chuỗi `"Hello FPGA\r\n"` ở `115200 8N1`. Cứ sau mỗi `5 lần` gửi chuẩn, STM32 phát một xung **`HAL_LIN_SendBreak(&huart1)`** (kéo đường truyền xuống mức `0` trong 13 bit liên tiếp) để giả lập lỗi khung thực tế trên đường dây vật lý.
- **Bên thu (`Arty A7 - MicroBlaze`):**
  1. Đọc kiểm tra giá trị mặc định sau Reset: `BAUD_DIV = 54`, `CTRL = 0x01` (`RX_EN = 1`).
  2. Vòng lặp Polling đọc `REG_STATUS` (`0x44A0_0004`), thu và hiển thị các ký tự từ `REG_RX_DATA` (`0x44A0_0000`) lên cổng `COM10 (FTDI)` ở tốc độ `115200 bps`, đồng thời xóa cờ `RX_VALID` bằng cơ chế W1C.
  3. Đúng mỗi chu kỳ phát xung Break thứ 5, phần cứng bắt chính xác lỗi Stop bit `= 0` và báo `[ERR] Phat hien FRAME_ERR (Stop bit = 0)! STATUS = 0x06` (`0x06 = 0x04 [RX_BUSY đang ở ST_ERR_RECOVERY chờ kết thúc xung Break] | 0x02 [FRAME_ERR]`), sau đó xóa cờ W1C và tự động phục hồi thu bình thường ở các chu kỳ kế tiếp.

![Kết quả kiểm thử thực tế trên Vitis 2025.2 và Arty A7](docs/images/kt_uart_rx.jpg)

---

## 5. Hướng Dẫn Chạy Lại Dự Án

1. **Mô phỏng lõi hoặc AXI VIP trên Vivado 2025.2:**
   - Mở `SelfProject/SelfProject.xpr` (mô phỏng lõi VHDL) hoặc `uartrx_vip_sim/uartrx_vip_sim.xpr` (mô phỏng AXI VIP).
   - Chọn **Run Simulation → Run Behavioral Simulation**, nhấn **`F3` (Run All)** để chạy hết kịch bản kiểm thử.
2. **Tổng hợp phần cứng SoC MicroBlaze (`uartrx_mb_arty`):**
   - Mở `uartrx_mb_arty/uartrx_mb_arty.xpr` trên Vivado 2025.2 (đã trỏ sẵn IP Repository vào `../ip_repo/uartrx_ip_1_0`).
   - Chạy **Generate Bitstream** và **File → Export → Export Hardware (Include bitstream)** nếu muốn xuất lại file `.xsa` (trong repo đã kèm sẵn `uartrx_mb_arty/design_1_wrapper.xsa`).
3. **Biên dịch & Nạp phần mềm trên Vitis Unified IDE 2025.2:**
   - Mở workspace tại `Code_Test_Uart_RX/`, tạo **Platform Component** (`uartrx_platform`) từ file `uartrx_mb_arty/design_1_wrapper.xsa` (`standalone` trên `microblaze_0`) rồi bấm **Build**.
   - Chọn ứng dụng `uartrx_app` → bấm **Build** → mở Serial Terminal ở **`115200 8N1`** → bấm **Run / Debug**.
4. **Nạp mạch phát kiểm thử STM32:**
   - Mở project `STM32/Test_UARTRX_STM32/` bằng **STM32CubeIDE**, biên dịch và nạp xuống kit `STM32F103C8T6`, nối `PA9 → JA1 (G13)` và `GND → JA Pin 5`.
