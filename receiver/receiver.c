// GPT-6. VUSION GL340 CC2510F32. Panel wiring & init adapted from
// fanhuanji/VUSION4.2BWR_GL340, commit 58b83a0, MIT (LICENSE).
#include <stdint.h>
#define SIZE 500
#define BLOCKS 60
static uint8_t bad;
static uint16_t update(uint16_t c, uint8_t v) {
    uint8_t n;
    c ^= (uint16_t)v<<8;
    for(n=0;n<8;n++) c=(c&0x8000)?(c<<1)^0x1021:(c<<1);
    return c;
}
#ifndef HOST
#include <cc2510fx.h>
#define IN P2_2
#define ACK P2_1
#define POWER P0_0
#define CS P0_1
#define DC P1_2
#define BUSY P1_3
#define RESET P2_0
static __xdata uint8_t block[SIZE];
static uint16_t tick(void) {
    uint8_t l=T1CNTL;
    return ((uint16_t)T1CNTH<<8)|l;
}
static void delay_ms(uint16_t ms) {
    while(ms--) {
        uint16_t t=tick();
        while((uint16_t)(tick()-t)<813) {}
    }
}
static uint8_t getByte(void) {
    uint8_t i,v=0;
    for(i=0;i<8;i++) {
        uint16_t timeout=60000;
        uint8_t start,delta;
        while(!IN) if(!--timeout) { bad=1;return 0; }
        start=T1CNTL;
        while(IN) if((uint8_t)(T1CNTL-start)>150) { bad=1;return 0; }
        delta=T1CNTL-start;
        v<<=1;
        if(delta>=44 && delta<=116) v|=1;
        else if(delta<5 || delta>34) { bad=1;return 0; }
    }
    return v;
}
static void put(uint8_t value) {
    uint16_t t=4000;
    if(bad) return;
    CS=0; U0DBUF=value;
    __asm nop __endasm;
    while(U0CSR&1) if(!--t) { bad=1;break; }
    CS=1;
}
static void command(uint8_t c) { DC=0;put(c);DC=1; }
static uint8_t wait_idle(uint16_t timeout) {
    while(!BUSY && timeout) { delay_ms(1); timeout--; }
    if(!timeout || bad) return 0;
    delay_ms(200);
    return BUSY;
}
static uint8_t panel(void) {
    PERCFG &= ~1;
    U0CSR=0; U0GCR=0x31; U0BAUD=0; U0CSR=0x40;
    P0SEL|=0x28;
    P0DIR|=0x28;
    POWER=0; delay_ms(1000); RESET=0; delay_ms(10); RESET=1; delay_ms(10);
    command(6);put(0x17);put(0x17);put(0x17);
    command(4);delay_ms(5);
    if(!wait_idle(2000)) return 0;
    command(0);put(0x0f);put(0x0d);
    command(0x50);put(0x77);
    return !bad;
}
static uint8_t refresh(void) {
    command(0x12); delay_ms(100);
    if(BUSY || !wait_idle(35000)) return 0;
    command(2);delay_ms(10);
    if(!wait_idle(2000))return 0;
    delay_ms(1000);
    command(7);put(0xa5);delay_ms(10);
    return !bad;
}
static void handshake(void){
    ACK=0; P2DIR|=2; delay_ms(30); ACK=1; delay_ms(40); ACK=0;
}
static void ack(uint8_t high){ACK=high;}
#endif
static uint8_t receive(void) {
    uint8_t n;
    uint16_t i,c,reported;
    if(getByte()!=0x57 || getByte()!=0x33 || getByte()!=0x34 || getByte()!=0x30 || bad) return 0;
    handshake();
    if(!panel()) return 0;
    ack(1);
    for(n=0;n<BLOCKS;n++){
        if(getByte()!=n || bad) return 0;
        for(i=0;i<SIZE;i++){
            block[i]=getByte();
            if(bad) return 0;
        }
        reported=(uint16_t)getByte()<<8;
        reported|=getByte();
        c=update(0xffff,n);
        for(i=0;i<SIZE;i++) c=update(c,block[i]);
        if(bad || c!=reported) return 0;
        if(n==0)command(0x10);
        if(n==30)command(0x13);
        for(i=0;i<SIZE;i++)put(block[i]);
        if(bad)return 0;
        ack(n&1);
    }
    delay_ms(100);
    ack(0);
    return refresh();
}
#ifndef HOST
void main(void) {
    uint16_t t=65000;
    EA=0;
    P2DIR&=~6;
    P2INP|=6; P2SEL&=~1;
    POWER=1; CS=1; P0DIR|=3;
    DC=1; P1DIR=(P1DIR&~8)|4;
    RESET=1;P2DIR|=1;
    SLEEP&=~4;
    while(!(SLEEP&0x40)) if(!--t)goto end;
    CLKCON=0x80;
    t=65000;
    while(CLKCON&0x47) if(!--t)goto end;
    T1CTL=9; // free running, system clock / 32
    // Bound the initial wait. Each loop polls the edge continuously.
    for(t=0;t<64 && !IN;t++) {
        uint16_t fuel=60000;
        while(!IN && --fuel) {}
    }
    if(!IN)goto end;
    if(receive()) {
        POWER=1;
        ACK=1;delay_ms(150);ACK=0;delay_ms(150);ACK=1;delay_ms(150);
    }
end:
    POWER=1;
    P2DIR&=~2;
    for(;;){}
}
#endif
