// Author GPT-6. Single-target commissioning of a GL340 via TI SWRA124.
// Load only into C3 RAM. Never install this as a boot image.
#include <stdint.h>
#include <stdbool.h>
#include <stdio.h>
#include "image.h"
_Static_assert(sizeof cc_bin == 1340, "GL340 wire only");
#define CHUNK 128
#ifndef MOCK
#include "driver/gpio.h"
#include "esp_rom_sys.h"
#include "freertos/FreeRTOS.h"
#include "freertos/task.h"
#define CLK GPIO_NUM_4
#define DATA GPIO_NUM_5
#define RST GPIO_NUM_6
static void wait_tick(void) { vTaskDelay(1); }
static void reset_target(bool debug) {
    gpio_set_direction(DATA, GPIO_MODE_INPUT);
    gpio_set_level(RST, 0);
    gpio_set_direction(RST, GPIO_MODE_OUTPUT);
    gpio_set_level(CLK, 0);
    gpio_set_direction(CLK, GPIO_MODE_OUTPUT);
    esp_rom_delay_us(2200);
    if (debug) {
        for(int i=0;i<2;i++) {
            gpio_set_level(CLK,1);
            esp_rom_delay_us(20);
            gpio_set_level(CLK,0);
            esp_rom_delay_us(20);
        }
    }
    gpio_set_level(RST, 1);
    esp_rom_delay_us(2100);
    if(!debug) {
        gpio_set_direction(CLK, GPIO_MODE_INPUT);
        gpio_set_pull_mode(RST, GPIO_PULLUP_ONLY);
        gpio_set_direction(RST, GPIO_MODE_INPUT);
    }
}
static unsigned transfer(const uint8_t *tx, int n) {
    unsigned value=0;
    gpio_set_direction(DATA,GPIO_MODE_OUTPUT);
    for(int i=0;i<n;i++) {
        for(unsigned m=128;m;m>>=1) {
            gpio_set_level(DATA,!!(tx[i]&m));
            esp_rom_delay_us(4);
            gpio_set_level(CLK,1);
            esp_rom_delay_us(5);
            gpio_set_level(CLK,0);
        }
    }
    gpio_set_direction(DATA,GPIO_MODE_INPUT);
    esp_rom_delay_us(5);
    for(int i=0;i<(tx[0]==0x68?16:8);i++) {
        gpio_set_level(CLK,1);
        esp_rom_delay_us(5);
        value=(value<<1)|gpio_get_level(DATA);
        gpio_set_level(CLK,0);
        esp_rom_delay_us(5);
    }
    return value;
}
#endif
static unsigned cmd(uint8_t op) { return transfer(&op,1); }
static unsigned single(uint8_t op) { return transfer((uint8_t[]){0x55,op},2); }
static unsigned pair(uint8_t op,uint8_t a) { return transfer((uint8_t[]){0x56,op,a},3); }
static unsigned triple(uint8_t op,uint8_t a,uint8_t b) { return transfer((uint8_t[]){0x57,op,a,b},4); }
static void point(unsigned addr) { triple(0x90,addr>>8,addr); }
static bool valid_halt(unsigned s) { return s==0xb2 || s==0xba; }
static bool stage(unsigned addr,const uint8_t *p,unsigned len) {
    point(addr);
    for(unsigned i=0;i<len;i++) {
        pair(0x74,p[i]);
        single(0xf0);
        single(0xa3);
    }
    point(addr);
    for(unsigned i=0;i<len;i++) {
        if(single(0xe0)!=p[i]) return false;
        single(0xa3);
    }
    return true;
}
static bool verify(unsigned offset,unsigned len,bool empty) {
    triple(0x75,0xc7,1);
    point(offset);
    for(unsigned i=0;i<len;i++) {
        single(0xe4);
        unsigned v=single(0x93);
        unsigned expect=empty?0xff:cc_bin[offset+i];
        if(v!=expect) {
            printf("FAIL compare %04X empty=%d\n",offset+i,empty);
            return false;
        }
        single(0xa3);
        if((i&127)==127) {
            wait_tick();
            if(!valid_halt(cmd(0x34))) {
                puts("STOP status changed during verification");
                return false;
            }
        }
    }
    return true;
}
static bool write_block(unsigned off,unsigned len) {
    if(!len || len>CHUNK || ((off|len)&1) || off+len>sizeof cc_bin) return false;
    unsigned w=off/2;
    const uint8_t routine[]={
        0xc2,0xaf,                      // CLR EA
        0x75,0xad,w>>8, 0x75,0xac,w,   // FADDRH:L in words
        0x75,0xab,0x23,                // FWT, 26 MHz
        0x90,0xf0,0, 0x7d,len/2,       // DPTR and R5
        0x75,0xae,2,                   // FCTL.WRITE
        0xe0,0xf5,0xaf,0xa3,           // two bytes per word
        0xe0,0xf5,0xaf,0xa3,
        0xe5,0xae,0x20,0xe6,0xfb,      // wait for SWBSY
        0xdd,0xf1,                     // DJNZ R5 back 15
        0xa5                           // breakpoint
    };
    if(!stage(0xf000,cc_bin+off,len) || !stage(0xf100,routine,sizeof routine) || !valid_halt(cmd(0x34))) {
        printf("FAIL staging %04X\n",off);
        return false;
    }
    triple(0x75,0xc7,0x51);
    triple(0x02,0xf1,0);
    cmd(0x4c);
    for(int t=0;t<80;t++) {
        wait_tick();
        unsigned s=cmd(0x34);
        if((s&4) || s==0) return false;
        if(valid_halt(s)) return verify(off,len,false);
    }
    printf("FAIL halt %04X\n",off);
    return false;
}
static bool check_clock(void) {
    unsigned id=cmd(0x68), s=cmd(0x34);
    printf("check id=%04X status=%02X\n",id,s);
    if(id!=0x8104 || s!=0xb2) return false;
    triple(0x75,0xc6,0);
    for(int i=0;i<50;i++) {
        wait_tick();
        unsigned r=pair(0xe5,0xbe);
        if(r!=255 && (r&64) && !(pair(0xe5,0xc6)&0x47)) return true;
    }
    printf("FAIL oscillator\n");
    return false;
}
static bool install(void) {
    reset_target(true);
    for(int i=0;i<3;i++) {
        unsigned id=cmd(0x68), s=cmd(0x34);
        printf("before id=%04X status=%02X\n",id,s);
        if(id!=0x8104 || s!=0xb6) return false;
        wait_tick();
    }
    reset_target(true);
    if(cmd(0x34)!=0xb6) return false;
    printf("GL340 erase starting\n");
    fflush(stdout);
    // TI SWRA124 section 3.1.8. Update status before starting mass erase.
    single(0x00);
    unsigned immediate=cmd(0x14);
    wait_tick();
    unsigned early=cmd(0x34);
    // Allow 500 ms minimum with 100 Hz RTOS ticks before accepting completion.
    for(int t=0;t<52;t++) wait_tick();
    unsigned s=0;
    for(int t=0;t<200;t++) {
        wait_tick();
        s=cmd(0x34);
        if(s!=255 && (s&128)) break;
    }
    printf("erase returned=%02X early=%02X final=%02X\n",immediate,early,s);
    if(s!=0xb2 || (immediate!=0x32 && early!=0x32)) return false;
    // SWRS055G section 11.3: refresh status before reset and independent checks.
    single(0x00);
    unsigned refreshed=cmd(0x34);
    printf("after NOP=%02X\n",refreshed);
    if(refreshed!=0xb2)return false;
    // Confirm the completed mass erase in this session. No flash access if locked.
    for(int n=0;n<4;n++) {
        wait_tick();
        if(cmd(0x34)!=0xb2 || cmd(0x68)!=0x8104) {
            puts("STOP no stable unlocked target");
            return false;
        }
    }
    if(!check_clock() || cmd(0x34)!=0xb2) return false;
    // Confirm the debug data path responds to complementary values before
    // interpreting a run of FF bytes as empty flash.
    pair(0x74,0x5a);
    if(single(0x00)!=0x5a) { puts("STOP data check 1"); return false; }
    pair(0x74,0xa5);
    if(single(0x00)!=0xa5 || cmd(0x34)!=0xb2) { puts("STOP data check 2"); return false; }
    if(!verify(0,sizeof cc_bin,true) || cmd(0x34)!=0xb2) return false;
    printf("GL340 erased, blank checked\n");
    for(int off=(sizeof cc_bin-1)/CHUNK*CHUNK;off>=0;off-=CHUNK) {
        unsigned len=sizeof cc_bin-off;
        if(len>CHUNK) len=CHUNK;
        if(!valid_halt(cmd(0x34)) || !write_block(off,len)) return false;
        printf("verified offset=%04X size=%u\n",(unsigned)off,len);
        fflush(stdout);
    }
    if(!valid_halt(cmd(0x34)) || !verify(0,sizeof cc_bin,false) || !valid_halt(cmd(0x34))) return false;
    puts("GL340 FULL IMAGE MATCH BEFORE RESET");
    fflush(stdout);
    reset_target(true);
    if(!check_clock()) {
        puts("GL340 POST RESET NOT VERIFIED");
        reset_target(false);
        return false;
    }
    if(!verify(0,sizeof cc_bin,false) || !valid_halt(cmd(0x34))) return false;
    reset_target(false);
    printf("GL340 verified after reset: %u bytes; normal reset issued\n",cc_bin_len);
    return true;
}
#ifndef MOCK
void app_main(void) {
    vTaskDelay(pdMS_TO_TICKS(550));
    bool success=install();
    printf("GL340 END %s\n",success?"PASS":"STOP");
    fflush(stdout);
}
#endif
