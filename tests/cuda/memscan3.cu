#include <cuda_runtime.h>
#include <cstdio>
#include <cstdlib>
#include <cstdint>
#include <vector>
#include <algorithm>
#define CK(f) do{auto e=(f); if(e!=cudaSuccess){printf("ERROR %s %s\n",#f,cudaGetErrorString(e));return 2;}}while(0)
struct Hit{unsigned i,v,w;};
struct Report{unsigned count,mask;Hit hits[256];};
__device__ unsigned datum(unsigned i,unsigned s,unsigned k){
 unsigned x=(i+0x9e3779b9u*k)*123457u+3;
 switch((s<2?s+4:11)){
 case 0:return 0; case 1:return ~0u; case 2:return 0x55555555;case 3:return 0xaaaaaaaa;
 case 4:return x;case 5:return ~x;case 6:return 1u<<((s/12)%32);
 case 7:return ~(1u<<((s/12)%32));case 8:return i%2?0x55555555:0xaaaaaaaa;
 case 9:return x^0x72512;case 10:return x^0x72512^0x879a4;
 default: x^=s*0x85ebca6bu;x^=x>>16; x*=0x7feb352du;return x^(x>>15);
 }
}
__global__ void init(unsigned*p,unsigned s,unsigned k){unsigned i=blockDim.x*blockIdx.x+threadIdx.x;p[i]=datum(i,s,k);}
__global__ void check(const unsigned*p,unsigned s,unsigned k,Report*r){
 unsigned i=blockDim.x*blockIdx.x+threadIdx.x,v=p[i],w=datum(i,s,k);
 if(v!=w){unsigned n=atomicAdd(&r->count,1u); atomicOr(&r->mask,v^w);if(n<256)r->hits[n]={i,v,w};}
}
int main(int argc,char**argv){
 if(argc!=6)return 1;
 setbuf(stdout,nullptr);int a=atoi(argv[1]),mb=atoi(argv[2]),num=atoi(argv[3]),rounds=atoi(argv[4]),pad=atoi(argv[5]);
 if(a<0||a>1||mb<1||mb>1024||num<1||num>1024||rounds<1||rounds>2000||pad<0||pad>96)return 1;
 CK(cudaSetDevice(a));size_t freeB,totalB;CK(cudaMemGetInfo(&freeB,&totalB));
 printf("SCAN gpu=%d mb=%d num=%d rounds=%d pad=%d free=%zu\n",a,mb,num,rounds,pad,freeB>>20);
 if((size_t(mb)*num+pad+256)>(freeB>>20))return 2;
 unsigned *dummy=nullptr; if(pad)CK(cudaMalloc(&dummy,size_t(pad)<<20));
 std::vector<unsigned*> p(num);Report *r;CK(cudaMalloc(&r,sizeof(Report)));
 for(int k=0;k<num;k++){CK(cudaMalloc(&p[k],size_t(mb)<<20));printf("BUF k=%d va=%llx\n",k,(unsigned long long)p[k]);}
 unsigned blocks=mb*1024;unsigned long long count=0;unsigned bad=0,mask=0;
 for(unsigned s=0;s<(unsigned)rounds;s++){
   for(int k=0;k<num;k++){init<<<blocks,256>>>(p[k],s,k);CK(cudaGetLastError());} CK(cudaDeviceSynchronize());
   for(int k=0;k<num;k++){
     Report h;
     CK(cudaMemset(r,0,sizeof(Report)));check<<<blocks,256>>>(p[k],s,k,r);CK(cudaGetLastError());
     CK(cudaMemcpy(&h,r,sizeof(h),cudaMemcpyDeviceToHost));
     if(h.count){
       count+=h.count;bad++;mask|=h.mask;
       for(unsigned j=0;j<std::min(h.count,256u);j++){
          Hit hit=h.hits[j]; unsigned v2=0,v3=0;
          CK(cudaMemcpy(&v2,p[k]+hit.i,4,cudaMemcpyDeviceToHost));CK(cudaMemcpy(&v3,p[k]+hit.i,4,cudaMemcpyDeviceToHost));
          printf("HIT s=%u k=%d va=%llx off=%x got=%08x want=%08x again=%08x,%08x\n",s,k,(unsigned long long)(p[k]+hit.i),hit.i*4,hit.v,hit.w,v2,v3);
       }
       if(h.count>256||count>100000){printf("STOP excess errors\n");return 4;}
     }
   }
   if((s+1)%12==0 && num>10)printf("progress %u/%d bad=%u\n",s+1,rounds,bad);
 }
 for(auto q:p){CK(cudaFree(q));} CK(cudaFree(r)); if(dummy)CK(cudaFree(dummy));
 printf("END bad_words=%llu bad_chunks=%u mask=%08x\n",count,bad,mask);return count?3:0;
}
