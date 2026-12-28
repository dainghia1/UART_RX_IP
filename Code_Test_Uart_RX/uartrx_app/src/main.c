#include "xparameters.h"
#include "xil_io.h"
#include "xil_printf.h"

#define UARTRX_IP_S_AXI_SLV_REG0_OFFSET 0
#define UARTRX_IP_S_AXI_SLV_REG1_OFFSET 4
#define UARTRX_IP_S_AXI_SLV_REG2_OFFSET 8
#define UARTRX_IP_S_AXI_SLV_REG3_OFFSET 12

#define UARTRX_BASE XPAR_UARTRX_IP_0_BASEADDR

#define REG_RX_DATA  (UARTRX_BASE + UARTRX_IP_S_AXI_SLV_REG0_OFFSET)
#define REG_STATUS   (UARTRX_BASE + UARTRX_IP_S_AXI_SLV_REG1_OFFSET)
#define REG_BAUD_DIV (UARTRX_BASE + UARTRX_IP_S_AXI_SLV_REG2_OFFSET)
#define REG_CTRL     (UARTRX_BASE + UARTRX_IP_S_AXI_SLV_REG3_OFFSET)

#define STATUS_RX_VALID  1
#define STATUS_FRAME_ERR 2
#define STATUS_RX_BUSY   4

int main(void)
{
    u32 baud_div, ctrl, status, rx_byte;

    xil_printf("\r\n=== KHOI DONG TEST UARTRX_IP TREN ARTY A7 ===\r\n");

    baud_div = Xil_In32(REG_BAUD_DIV);
    ctrl     = Xil_In32(REG_CTRL);
    status   = Xil_In32(REG_STATUS);
    xil_printf("Mac dinh sau Reset -> BAUD_DIV = %u, CTRL = 0x%02X, STATUS = 0x%02X\r\n",
               baud_div, ctrl, status);

    Xil_Out32(REG_BAUD_DIV, 54U);
    Xil_Out32(REG_CTRL, 0x01U);
    Xil_Out32(REG_STATUS, STATUS_RX_VALID | STATUS_FRAME_ERR);

    xil_printf("Dang cho du lieu UART 115200 8N1 tai chan Pmod JA1 (G13)...\r\n");

    while (1) {
        status = Xil_In32(REG_STATUS);

        if (status & STATUS_FRAME_ERR) {
            xil_printf("[ERR] Phat hien FRAME_ERR (Stop bit = 0)! STATUS = 0x%02X\r\n", status);
            Xil_Out32(REG_STATUS, STATUS_FRAME_ERR);
        }

        if (status & STATUS_RX_VALID) {
            rx_byte = Xil_In32(REG_RX_DATA) & 0xFFU;
            if (rx_byte >= 32U && rx_byte <= 126U) {
                xil_printf("[RX] Byte = 0x%02X ('%c')\r\n", rx_byte, (char)rx_byte);
            } else {
                xil_printf("[RX] Byte = 0x%02X\r\n", rx_byte);
            }
            Xil_Out32(REG_STATUS, STATUS_RX_VALID);
        }
    }

    return 0;
}