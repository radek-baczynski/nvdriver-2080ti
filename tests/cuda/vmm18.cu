#include <cuda.h>
#include <cuda_runtime.h>
#include <cstdio>
#include <cstdlib>
#include <vector>
#include <algorithm>
#define CU(f) do{auto e=(f);if(e!=CUDA_SUCCESS){const char *s=nullptr;cuGetErrorString(e,&s);printf("ERROR %s %d %s\n",#f,e,s?s:"");return 2;}}while(0)
#define RT(f) do{auto e=(f);if(e!=cudaSuccess){printf("ERROR %s %d %s\n",#f,e,cudaGetErrorString(e));return 2;}}while(0)
__global__ void alter(unsigned *p,int n,unsigned v){
 int i=blockDim.x*blockIdx.x+threadIdx.x;
 if(i<n)p[i]^=v;
}
int main(int argc,char**argv){
 setbuf(stdout,nullptr);
 if(argc!=5)return 1;
 int a=atoi(argv[1]),pressure=atoi(argv[2]),blocks=atoi(argv[3]),mb=atoi(argv[4]);
 if(a<0||a>2||blocks<1||blocks>64||mb<1||mb>128)return 1;
 CU(cuInit(0));
 int count;RT(cudaGetDeviceCount(&count));if(count!=3)return 1;
 std::vector<unsigned*> pool;
 for(int d=0;d<3;d++){
  RT(cudaSetDevice(d));RT(cudaFree(nullptr));
  if(pressure){
   for(int m:{512,32,24,16,8,4,2,2,2,2,2,2,2,2}){
    unsigned* p;RT(cudaMalloc(&p,size_t(m)<<20));pool.push_back(p);
   }
  }
 }
 RT(cudaSetDevice(a));
 CUmemAllocationProp prop={};prop.type=CU_MEM_ALLOCATION_TYPE_PINNED;prop.location.type=CU_MEM_LOCATION_TYPE_DEVICE;prop.location.id=a;
 size_t gran=0;CU(cuMemGetAllocationGranularity(&gran,&prop,CU_MEM_ALLOC_GRANULARITY_RECOMMENDED));
 size_t bytes=((size_t(mb)<<20)+gran-1)/gran*gran;
 CUdeviceptr addr=0;size_t span=32ULL<<30;
 CU(cuMemAddressReserve(&addr,span,0,0,0));
 std::vector<CUmemAccessDesc> access;
 for(int d=0;d<3;d++){
  int peer=0;if(d!=a)RT(cudaDeviceCanAccessPeer(&peer,d,a));if(d!=a&&!peer)continue;
  CUmemAccessDesc desc={};desc.location.type=CU_MEM_LOCATION_TYPE_DEVICE;desc.location.id=d;desc.flags=CU_MEM_ACCESS_FLAGS_PROT_READWRITE;access.push_back(desc);
 }
 printf("gpu=%d pressure=%d gran=%zu bytes=%zu descriptors=%zu blocks=%d\n",a,pressure,gran,bytes,access.size(),blocks);
 unsigned n=bytes/4;std::vector<unsigned> h(n);
 for(int j=0;j<blocks;j++){
  RT(cudaSetDevice(a));CUdeviceptr p=addr+j*bytes;
  CUmemGenericAllocationHandle handle;CU(cuMemCreate(&handle,bytes,&prop,0));
  CU(cuMemMap(p,bytes,0,handle,0));CU(cuMemRelease(handle));
  auto rc=cuMemSetAccess(p,bytes,access.data(),access.size());
  if(rc!=CUDA_SUCCESS){
   printf("FAIL block=%d cuMemSetAccess=%d ",j,rc);
   for(auto &d:access)if(d.location.id==a)printf("local_only=%d\n",cuMemSetAccess(p,bytes,&d,1));
   CU(cuMemUnmap(addr,(j+1)*bytes));CU(cuMemAddressFree(addr,span));return 3;
  }
  for(unsigned i=0;i<n;i++)h[i]=i*123457u+3+j;
  CU(cuMemcpyHtoD(p,h.data(),bytes));
  for(auto &d:access){
   RT(cudaSetDevice(d.location.id));
   alter<<<(n+255)/256,256>>>((unsigned*)p,n,0xaefb5u+d.location.id);RT(cudaGetLastError());RT(cudaDeviceSynchronize());
  }
 }
 RT(cudaSetDevice(a));
 for(int j=0;j<blocks;j++){
  CU(cuMemcpyDtoH(h.data(),addr+j*bytes,bytes));
  for(unsigned i=0;i<n;i++){
   unsigned want=i*123457u+3+j;
   for(auto &d:access)want^=(0xaefb5u+d.location.id);
   if(h[i]!=want){printf("FAIL block=%d word=%u got=%x expected=%x\n",j,i,h[i],want);return 4;}
  }
 }
 CU(cuMemUnmap(addr,blocks*bytes));CU(cuMemAddressFree(addr,span));
 for(auto p:pool)RT(cudaFree(p));
 printf("PASS %zu MiB verified\n",blocks*bytes>>20);
}
