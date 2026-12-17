#include <cuda_runtime.h>
#include <cstdio>
#include <cstdlib>
#include <vector>
#include <chrono>
#define CK(f) do {cudaError_t e=(f); if(e!=cudaSuccess){printf("FAIL %s: %d %s\n",#f,(int)e,cudaGetErrorString(e));return 2;}}while(0)
__global__ void transfer(unsigned* dst,const unsigned* src,unsigned n,unsigned salt){
  unsigned i=blockDim.x*blockIdx.x+threadIdx.x;
  if(i<n) dst[i]=src[i]^salt;
}
int main(int argc,char** argv){
 setbuf(stdout,nullptr);
 int n=0; CK(cudaGetDeviceCount(&n));
 if(argc<3){
   printf("count=%d\n",n);
   for(int a=0;a<n;a++){
     char id[24]; CK(cudaDeviceGetPCIBusId(id,sizeof(id),a));
     printf("GPU%d %s access:",a,id);
     for(int b=0;b<n;b++) if(b!=a){int cap=0;CK(cudaDeviceCanAccessPeer(&cap,a,b));printf(" %d=%d",b,cap);}
     printf("\n");
   }
   return n!=3;
 }
 int a=atoi(argv[1]), b=atoi(argv[2]);
 bool self=a==b;
 unsigned bytes=(argc>3?atoi(argv[3]):8)*1024u*1024u, count=bytes/4;
 printf("executor=%d remote=%d %u MiB ",a,b,bytes>>20);
 if(!self){int cap=0; CK(cudaDeviceCanAccessPeer(&cap,a,b));printf("cap=%d ",cap);}
 unsigned *local,*remote;
 std::vector<unsigned> h(count);
 for(unsigned i=0;i<count;i++)h[i]=i*123457u+3;
 CK(cudaSetDevice(b));CK(cudaMalloc(&remote,bytes));CK(cudaMemcpy(remote,h.data(),bytes,cudaMemcpyHostToDevice));
 CK(cudaSetDevice(a));CK(cudaMalloc(&local,bytes));CK(cudaMemset(local,0,bytes));CK(cudaDeviceSynchronize());
 if(!self){CK(cudaDeviceEnablePeerAccess(b,0));printf("enabled ");}
 for(int leg=0;leg<2;leg++){
   unsigned* dst=leg?remote:local;
   unsigned* src=leg?local:remote;
   unsigned salt=leg?0x879a3:0x72511;
   int reps=bytes>=16777216?16:2;
   transfer<<<(count+255)/256,256>>>(dst,src,count,salt+91);
   CK(cudaGetLastError()); CK(cudaDeviceSynchronize());
   auto t=std::chrono::steady_clock::now();
   for(int r=0;r<reps;r++) transfer<<<(count+255)/256,256>>>(dst,src,count,salt+r);
   CK(cudaGetLastError()); CK(cudaDeviceSynchronize());
   double s=std::chrono::duration<double>(std::chrono::steady_clock::now()-t).count();
   CK(cudaSetDevice(leg?b:a)); CK(cudaMemcpy(h.data(),dst,bytes,cudaMemcpyDeviceToHost));
   for(unsigned i=0;i<count;i++) if(h[i]!=((i*123457u+3)^(0x72511u+reps-1)^(leg?(salt+reps-1):0u))){printf("MISMATCH leg=%d element=%u received=%x expected=%x\n",leg,i,h[i],((i*123457u+3)^(0x72511u+reps-1)^(leg?(salt+reps-1):0u)));return 3;}
   printf("%s PASS %.2fGB/s ",leg?"write":"read",double(bytes)*reps/1e9/s);
   CK(cudaSetDevice(a));
 }
 if(!self) {CK(cudaDeviceDisablePeerAccess(b));}
 CK(cudaFree(local));CK(cudaSetDevice(b));CK(cudaFree(remote));printf("OK\n");return 0;
}
