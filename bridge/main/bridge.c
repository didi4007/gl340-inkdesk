// GPT-6. RAM-only, no flash or CC debug operations.
#include <stdint.h>
#include <string.h>
#include <stdio.h>
static uint8_t frame[30000];
static uint16_t crc16(const uint8_t *data,int len) {
    uint16_t c=65535;
    while(len--) {
        c^=(uint16_t)*data++<<8;
        for(int i=0;i<8;i++) c=c&32768?(c<<1)^0x1021:c<<1;
    }
    return c;
}
#ifndef HOST
#include "driver/gpio.h"
#include "driver/usb_serial_jtag.h"
#include "esp_rom_sys.h"
#include "freertos/FreeRTOS.h"
#include "freertos/task.h"
#define OUT 4
#define ACK 5
#define RESET 6
static portMUX_TYPE mux=portMUX_INITIALIZER_UNLOCKED;
static void pause_ms(unsigned n){vTaskDelay(pdMS_TO_TICKS(n)+1);}
static void note(const char *s){
    usb_serial_jtag_write_bytes(s,strlen(s),pdMS_TO_TICKS(50));
}
static int read_all(uint8_t *dst,int len) {
    while(len>0){
        int n=usb_serial_jtag_read_bytes(dst,len,pdMS_TO_TICKS(4000));
        if(n<=0)return 0;
        dst+=n;len-=n;
    }
    return 1;
}
static void reset_receiver(void) {
    gpio_set_direction(ACK,GPIO_MODE_INPUT);
    gpio_set_pull_mode(ACK,GPIO_PULLDOWN_ONLY);
    gpio_set_level(RESET,0);
    gpio_set_direction(RESET,GPIO_MODE_OUTPUT);
    pause_ms(5);
    gpio_set_level(OUT,0);
    gpio_set_direction(OUT,GPIO_MODE_OUTPUT);
    pause_ms(10);
    gpio_set_level(RESET,1);
    pause_ms(150);
}
static void emit(uint8_t v){
    for(int m=128;m;m>>=1) {
        portENTER_CRITICAL(&mux);
        gpio_set_level(OUT,1);
        esp_rom_delay_us((v&m)?80:24);
        gpio_set_level(OUT,0);
        portEXIT_CRITICAL(&mux);
        esp_rom_delay_us(26);
    }
}
static int wait_for(int high,int limit){
    for(int i=0;i<limit;i++){
        if(gpio_get_level(ACK)==high){
            esp_rom_delay_us(200);
            if(gpio_get_level(ACK)==high)return 1;
        }
        vTaskDelay(1);
    }
    return 0;
}
#endif
static const char *display(void){
    uint8_t buf[501];
    reset_receiver();
    emit('W');emit('3');emit('4');emit('0');
    if(!wait_for(0,20)||!wait_for(1,70)||!wait_for(0,90))return "NO_HANDSHAKE";
    if(!wait_for(1,5000))return "NO_PANEL_READY";
    for(int n=0;n<60;n++){
        buf[0]=n;
        memcpy(buf+1,frame+500*n,500);
        uint16_t sum=crc16(buf,sizeof buf);
        for(int i=0;i<=500;i++)emit(buf[i]);
        emit(sum>>8);emit(sum);
        if(!wait_for(n&1,250))return "BLOCK_FAIL";
        pause_ms(1);
    }
    if(!wait_for(0,500))return "NO_REFRESH";
    if(!wait_for(1,44000)||!wait_for(0,400)||!wait_for(1,400))return "NO_FINISH";
    return "DONE";
}
#ifndef HOST
void app_main(void) {
    usb_serial_jtag_driver_config_t config={.rx_buffer_size=8192,.tx_buffer_size=512};
    ESP_ERROR_CHECK(usb_serial_jtag_driver_install(&config));
    pause_ms(350);
    note("WIRE READY\n");
    uint8_t hdr[6];
    const char *result="USB_FAIL";
    if(read_all(hdr,6) && !memcmp(hdr,"W340",4) && read_all(frame,sizeof frame) &&
       crc16(frame,sizeof frame)==((hdr[4]<<8)|hdr[5]))result=display();
    note("WIRE ");note(result);note("\n");
    // Keep draining USB input after the one shot. Never repeat a transfer.
    while(1)usb_serial_jtag_read_bytes(hdr,sizeof hdr,portMAX_DELAY);
}
#endif
