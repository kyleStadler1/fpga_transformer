// Read-only reserved-DDR bandwidth measurement for the separate DRP1 firmware.
#define _POSIX_C_SOURCE 200809L
#include <errno.h>
#include <inttypes.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <time.h>
#include "board_config.h"
#include "reserved_memory.h"
#include "uio_control.h"

static uint64_t number(const char *s) {
    char *end; errno=0;
    require(*s && *s!='-',"Expected unsigned numeric argument");
    uint64_t value=strtoull(s,&end,0);
    require(!errno && !*end,"Invalid numeric argument");return value;
}
static void pause_ns(long ns) {
    struct timespec request={.tv_sec=0,.tv_nsec=ns};
    while(nanosleep(&request,&request) && errno==EINTR) {}
}
static void expected_checksum(uint64_t offset,uint32_t bytes,uint32_t result[4]) {
    uint64_t page=offset&~UINT64_C(4095),delta=offset-page;
    uint64_t mapped=(delta+bytes+4095)&~UINT64_C(4095);
    volatile uint32_t *base=map_reserved_region(page,mapped,0);
    volatile uint32_t *data=base+delta/4;
    for(unsigned j=0;j<4;j++) result[j]=0;
    for(uint32_t i=0;i<bytes/4;i++) result[i%4]^=data[i];
    unmap_reserved_region(base,mapped);
}
int main(int argc,char **argv) {
    if(argc!=7 && argc!=8) {
        fprintf(stderr,"Usage: %s results.json bytes offset0 offset1 offset2 offset3 [repeats]\nOffsets are relative to reserved DDR; all memory reads are read-only.\n",argv[0]);
        return 1;
    }
    uint64_t length=number(argv[2]),offsets[4];
    uint64_t repeats=argc==8 ? number(argv[7]) : 3;
    require(length && !(length%16) && length<=UINT64_C(512)*1024*1024,"Bytes must be 16-aligned, 16..512 MiB");
    require(repeats && repeats<=100,"Repeats must be 1..100");
    for(unsigned p=0;p<4;p++) {
        offsets[p]=number(argv[3+p]);
        require(!(offsets[p]%16) && offsets[p]<BITNET_DDR_LIMIT-BITNET_DDR_BASE &&
                length<=BITNET_DDR_LIMIT-BITNET_DDR_BASE-offsets[p],"Read range outside reserved DDR");
    }
    open_control();
    require(rd(0)==0x44525031 && rd(4)==1,"Load DRP1 read-probe firmware first");
    require(!(rd(0x10)&9),"Probe already active");
    uint32_t hz=rd(8),settings=rd(0x1c);
    require(hz>=1000000 && hz<=250000000,"Unexpected nominal clock");
    double start=now();uint32_t ticks=rd(0x20);
    pause_ns(50000000);
    uint32_t delta=rd(0x20)-ticks;double elapsed=now()-start;
    double observed=delta/elapsed;
    require(observed>hz*0.98 && observed<hz*1.02,"Probe clock differs from nominal");
    uint32_t expected[4][4];
    for(unsigned p=0;p<4;p++) expected_checksum(offsets[p],(uint32_t)length,expected[p]);
    FILE *f=fopen(argv[1],"w");if(!f) fail("Open probe results");
    fprintf(f,"{\"schema\":1,\"scope\":\"Read-only simultaneous DDR probe; no transformer compute\","
              "\"clock_hz\":%u,\"observed_clock_hz\":%.6f,\"outstanding\":%u,\"burst_beats\":%u,"
              "\"bytes_per_port\":%" PRIu64 ",\"offsets\":[%" PRIu64 ",%" PRIu64 ",%" PRIu64 ",%" PRIu64 "],\"records\":[",
              hz,observed,settings>>16,settings&65535,length,offsets[0],offsets[1],offsets[2],offsets[3]);
    unsigned record=0;
    for(unsigned mask=1;mask<16;mask++) for(unsigned repeat=0;repeat<repeats;repeat++) {
        for(unsigned p=0;p<4;p++) {
            unsigned base=0x100+64*p;uint64_t address=BITNET_DDR_BASE+offsets[p];
            wr(base,(uint32_t)address);wr(base+4,(uint32_t)(address>>32));wr(base+8,(uint32_t)length);
        }
        wr(0x18,mask);barrier();wr(0x10,1);
        double deadline=now()+10.0;
        uint32_t status;
        do {
            status=rd(0x10);
            if((status&3)==2 && !(status&8)) break;
            require(now()<deadline,"Probe completion timeout");pause_ns(50000);
        } while(1);
        require(!(status&0xf04),"Probe descriptor or AXI error");
        uint32_t cycles=rd(0x14);require(cycles>0,"Missing common cycle window");
        unsigned ports=0;for(unsigned p=0;p<4;p++) ports+=(mask>>p)&1;
        uint64_t useful_bytes=length*ports;
        fprintf(f,"%s{\"mask\":%u,\"repeat\":%u,\"cycles\":%u,\"useful_bytes\":%" PRIu64
                  ",\"bytes_per_second\":%.6f,\"ports\":[",record++?",":"",mask,repeat,cycles,useful_bytes,
                  (double)useful_bytes*hz/cycles);
        for(unsigned p=0;p<4;p++) {
            unsigned base=0x100+64*p;uint32_t c=rd(base+16),b=rd(base+20),as=rd(base+24),ds=rd(base+28),mw=rd(base+32),sum[4];
            for(unsigned j=0;j<4;j++) sum[j]=rd(base+36+4*j);
            int active=(mask>>p)&1;
            require(b==(active ? length/16 : 0),"Beat count mismatch");
            require(!ds && (active ? c>0 && c<=cycles : !c && !as && !mw),"Port counter mismatch");
            for(unsigned j=0;j<4;j++) require(sum[j]==(active ? expected[p][j] : 0),"Read checksum mismatch");
            fprintf(f,"%s{\"cycles\":%u,\"beats\":%u,\"address_stalls\":%u,\"data_stalls\":%u,\"memory_wait\":%u,"
                      "\"checksum\":[%u,%u,%u,%u]}",p?",":"",c,b,as,ds,mw,sum[0],sum[1],sum[2],sum[3]);
        }
        fprintf(f,"]}");fflush(f);
    }
    // Recheck source memory after all trials; no probe path is allowed to write.
    for(unsigned p=0;p<4;p++) {
        uint32_t after[4];expected_checksum(offsets[p],(uint32_t)length,after);
        for(unsigned j=0;j<4;j++) require(after[j]==expected[p][j],"Input DDR changed during probe");
    }
    fprintf(f,"],\"passed\":true}\n");require(!ferror(f),"Write probe results");require(!fclose(f),"Close probe results");
    close_control();printf("PASS: %u read-only bandwidth trials; clocks, checksums, counts and drain\n",record);
    return 0;
}
