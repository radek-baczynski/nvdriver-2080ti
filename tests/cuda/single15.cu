#include <cuda_runtime.h>
#include <cstdio>
#include <cstdlib>
#include <vector>
#include <algorithm>
#include <cstdint>
#define OK(f) do{auto e=(f);if(e!=cudaSuccess){printf("FAIL %s: %s\n",#f,cudaGetErrorString(e));return 2;}}while(0)
__host__ __device__ unsigned tag(unsigned long long i,unsigned s){
 unsigned v=(unsigned)i*0x85ebca6bu ^ (unsigned)(i>>32)*0x9e3779b9u ^ (s*0x7f4a7c15u);
 v=(v^(v>>16))*0x7feb352du;v=(v^(v>>15))*0x846ca68bu;return v^(v>>16);
}
__global__ void sweep(unsigned *p,unsigned long long n,unsigned seed,unsigned *err){
 for(unsigned long long j=blockIdx.x*blockDim.x+threadIdx.x;j<n;j+=(unsigned long long)gridDim.x*blockDim.x) {
  unsigned old=p[j]; if(seed && old!=tag(j,seed-1))atomicAdd(err,1u);
  p[j]=tag(j,seed);
 }
}
int main(int argc,char**argv){
 setbuf(stdout,nullptr);
 int goal=argc==2?atoi(argv[1]):21400;
 if(goal<=0||goal>22016)return 1;
 OK(cudaSetDevice(0));unsigned *p=nullptr,*err=nullptr;OK(cudaMalloc(&err,4)); OK(cudaMemset(err,0,4));
 size_t freeB,total;OK(cudaMemGetInfo(&freeB,&total));
 printf("Initial free %zu MiB\n",freeB>>20);
 int mb=std::min(goal,int(freeB>>20)/8*8);
 for(;mb>0;mb-=8){
  cudaError_t e=cudaMalloc(&p,size_t(mb)<<20);
  if(e==cudaSuccess)break;
  printf("Allocation %d MiB: %s\n",mb,cudaGetErrorString(e));
  if(e!=cudaErrorMemoryAllocation||mb<goal-512)return 2;
  cudaGetLastError();
 }
 if(!p)return 2;
 size_t n=size_t(mb)<<18;
 printf("Single allocation %d MiB\n",mb);
 for(unsigned seed=0;seed<=48;seed++){
  sweep<<<8192,256>>>(p,n,seed,err);
  OK(cudaGetLastError());OK(cudaDeviceSynchronize());
  unsigned h;OK(cudaMemcpy(&h,err,4,cudaMemcpyDeviceToHost));
  if(h){printf("FAIL seed=%u wrong=%u\n",seed,h);return 3;}
  if(seed%12==0)printf("GPU pass %u/48\n",seed);
 }
 std::vector<unsigned> h(4<<20);
 for(size_t start=0;start<n;start+=h.size()){
  size_t len=std::min(h.size(),n-start);
  OK(cudaMemcpy(h.data(),p+start,len*4,cudaMemcpyDeviceToHost));
  for(size_t i=0;i<len;i++)if(h[i]!=tag(start+i,48)){
    printf("FAIL CPU word=%zu got=%x expected=%x\n",start+i,h[i],tag(start+i,48));return 4;
  }
 }
 OK(cudaFree(p));OK(cudaFree(err));
 printf("PASS %d MiB, 48 GPU comparisons and %zu words checked on CPU\n",mb,n);
}
