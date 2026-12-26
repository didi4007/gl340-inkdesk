// GPT-6. Standalone transport model, never accesses a serial device.
#define MOCK
#include <stdint.h>
#include <string.h>
#include <stdbool.h>
#include <assert.h>
#include <stdio.h>
static int mode,reset_count,ticks,erases,erased_at,writes,boots,dirty;
static uint8_t code[32768],ram[512],acc,clk,status;
static unsigned ptr,pc;
static void wait_tick(void){ ticks++; }
static void reset_target(bool debug){
    if(!debug){boots++;return;}
    dirty=0; reset_count++;
    if(erases && mode==12) status=0xb6;
    else status=(erases && mode!=11)?0xb2:0xb6;
    clk=0x41;
}
static unsigned transfer(const uint8_t *tx,int n){
    if(tx[0]==0x68){dirty=1;return (mode==1 || (mode==13 && erases))?0x0000:0x8104;}
    if(tx[0]==0x34){
        if(mode==2)return 0xff;
        if(mode==8 && !erases && reset_count>1)return 0xB2;
        if(mode==7 && erases)return 0x32;
        if(mode==17 && erases && ptr>=128 && ptr<256 && !writes) return 0xb6;
        if(mode==15 && erases && ticks-erased_at==55)return 0xb6;
        if(mode==16 && writes==11 && reset_count>2)code[0]^=1;
        if(erases && ticks-erased_at<20)return mode==3?0xb6:0x32;
        return status;
    }
    if(tx[0]==0x14){assert(erases==0);
        erases++;erased_at=ticks;
        if((mode==0 && dirty) || (mode==10 && !acc) || mode==11){status=0xb6;return status;}
        memset(code,0xff,sizeof code);
        if(mode==9)code[1339]=0;
        status=0xb2;
        return 0x32;
    }
    if(tx[0]==0x4c){
        assert(pc==0xf100 && erases==1 && status!=0xb6);
        uint8_t *r=ram+256;
        unsigned addr=2*(r[4]*256+r[7]),len=r[15]*2;
        assert(addr+len<=1340 && len<=128 && len && r[10]==0x23);
        assert(r[18]==2 && r[34]==0xa5);
        memcpy(code+addr,ram,len);
        if(mode==6)code[addr]^=1;
        writes++;status=0xba;
        return status;
    }
    assert(n>1);
    switch(tx[1]){
        case 0x00:if(!erases)acc=1;break;
        case 0x75:if(tx[2]==0xc6 && mode!=4)clk=tx[3];break;
        case 0x90:ptr=tx[2]*256+tx[3];break;
        case 0x02:pc=tx[2]*256+tx[3];break;
        case 0xe5:acc=(tx[2]==0xbe?0x40:clk);break;
        case 0xe4:acc=0;break;
        case 0x74:acc=mode==14?255:tx[2];break;
        case 0xf0:ram[ptr-0xf000]=acc;break;
        case 0xe0:acc=ram[ptr-0xf000]^(mode==5);break;
        case 0x93:acc=code[ptr+acc];break;
        case 0xa3:ptr++;break;
        default:assert(0);
    }
    return acc;
}
#include "main/install.c"
int main(void){
    int failures=0;
    for(mode=0;mode<18;mode++){
        acc=0; reset_count=ticks=erases=erased_at=writes=boots=dirty=0;
        memset(code,0,sizeof code);
        bool ok=install();
        bool match=mode==16 ? (!ok && writes==11 && !boots && erases==1) :
            mode==12 ?
            (!ok && writes==11 && !memcmp(code,cc_bin,sizeof cc_bin) && erases==1 && boots==1) :
            (mode==0 || mode==3 || mode==10)?
            (ok && boots==1 && erases==1 && writes==11 && !memcmp(code,cc_bin,sizeof cc_bin)):
            (!ok && !boots && (mode==6?writes==1:writes==0) &&
             ((mode==1||mode==2||mode==8)?erases==0:erases==1));
        printf("CASE %d %s\n",mode,match?"PASS":"FAIL");
        failures+=!match;
    }
    return failures;
}
