// GPT-6. Host model. No USB or real GPIO.
#include <assert.h>
#include <stdint.h>
#include <string.h>
#include <stdio.h>
#define HOST
static unsigned sent,got,idx,mode,draws,cmds,acks,waits;
static uint8_t buf[30184],block[500],image[30000];
static void emit(uint8_t v){assert(sent<sizeof buf);buf[sent++]=v;}
static void pause_ms(unsigned n){(void)n;}
static void reset_receiver(void){}
static int wait_for(int h,int n) {
    (void)n;
    int i=waits++;
    int expect=i<4?i%2:(i<64?(i-4)%2:(i-64)%2);
    assert(h==expect);
    return mode!=100u+(unsigned)i;
}
#include "bridge/main/bridge.c"
static uint8_t getByte(void);
static void handshake(void){}
static int panel(void){return mode!=5;}
static void ack(int h){
    int expected=acks==0?1:(acks<=60?(acks-1)%2:0);
    assert(h==expected);
    acks++;
}
static void command(int c){assert((c==16 && idx==0)||(c==19 && idx==15000));cmds++;}
static void put(uint8_t v){assert(idx<sizeof image); image[idx++]=v;}
static void delay_ms(unsigned n){(void)n;}
static int refresh(void){draws++;return mode!=6;}
#include "receiver/receiver.c"
static uint8_t getByte(void){
    if(got>=sent){bad=1;return 0;}
    return buf[got++];
}
int main(void) {
    assert(crc16((uint8_t*)"123456789",9)==0x29b1);
    for(unsigned j=0;j<sizeof frame;j++)frame[j]=j*97+j/13;
    for(mode=100;mode<168;mode++){
        sent=waits=0;
        assert(strcmp(display(),"DONE")!=0);
    }
    puts("PASS 68 missing ACK phases");
    for(mode=0;mode<9;mode++){
        bad=got=idx=draws=cmds=acks=sent=waits=0;
        assert(!strcmp(display(),"DONE") && sent==30184);
        if(mode==1)buf[3]^=1;
        if(mode==2)buf[502]^=2;
        if(mode==3)sent-=1;
        if(mode==4)buf[4+503*30]=29;
        if(mode==7)buf[30182]^=1;
        if(mode==8)buf[4+503*59+500]^=1;
        int ok=receive();
        assert(ok==(mode==0));
        assert(draws==(mode==0||mode==6));
        if(!mode)assert(!memcmp(image,frame,30000)&&got==sent&&cmds==2&&acks==62);
        printf("PASS receive case %d, bytes sent to panel %u, refresh %u\n",mode,idx,draws);
    }
}
