// Host-runner acceptance/fault injection, not a physical bandwidth model.
#define _POSIX_C_SOURCE 200809L
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <time.h>
#include "board_config.h"
#include "uio_control.h"
static uint32_t registers[128];
void fail(const char *s) {fprintf(stderr,"%s\n",s);exit(1);}
void require(int ok,const char *s) {if(!ok) fail(s);}
void barrier(void) {}
double now(void) {struct timespec t;clock_gettime(CLOCK_MONOTONIC,&t);return t.tv_sec+t.tv_nsec/1e9;}
void open_control(void) {registers[0]=0x44525031;registers[1]=1;registers[2]=100000000;registers[7]=0x80010;}
void close_control(void) {}
uint32_t rd(unsigned o) {return o==0x20 ? (uint32_t)(uint64_t)(now()*100000000) : registers[o/4];}
static uint32_t word(uint64_t offset) {return (uint32_t)(offset/4)^0x9713abcdu;}
volatile uint32_t *map_reserved_region(uint64_t offset,uint64_t bytes,int writable) {
    require(!writable,"Host attempted a writable map");
    uint32_t *p=malloc(bytes);require(p!=NULL,"Mock allocation");
    for(uint64_t i=0;i<bytes/4;i++) p[i]=word(offset+i*4);
    return p;
}
void unmap_reserved_region(volatile uint32_t *p,uint64_t bytes) {(void)bytes;free((void *)p);}
void wr(unsigned o,uint32_t v) {
    registers[o/4]=v;if(o!=0x10 || !(v&1)) return;
    registers[0x14/4]=10000;
    for(unsigned p=0;p<4;p++) {
        unsigned b=(0x100+64*p)/4;
        uint64_t address=((uint64_t)registers[b+1]<<32)|registers[b];
        unsigned bytes=registers[b+2];
        for(unsigned i=4;i<=12;i++) registers[b+i]=0;
        if(!(registers[6]&(1u<<p))) continue;
        registers[b+4]=bytes/16+5;registers[b+5]=bytes/16;registers[b+6]=1;registers[b+8]=2;
        for(unsigned i=0;i<bytes/4;i++) registers[b+9+i%4]^=word(address-BITNET_DDR_BASE+4*i);
        if(getenv("PROBE_BAD_BEATS")) registers[b+5]++;
        if(getenv("PROBE_BAD_CHECKSUM")) registers[b+9]^=1;
    }
    registers[4]=getenv("PROBE_AXI_ERROR") ? 0x102 : 2;
}
