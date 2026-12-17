#include <cuda_runtime.h>
#include <cstdio>
#include <cstdlib>
#include <vector>
#define CK(f) do {cudaError_t e=(f); if(e!=cudaSuccess){printf("FAIL %s: %d %s\n",#f,(int)e,cudaGetErrorString(e));return 2;}}while(0)
__global__ void copy_part(unsigned *out, const unsigned *in, unsigned start, unsigned end, unsigned key) {
    unsigned i = blockIdx.x * blockDim.x + threadIdx.x + start;
    if (i < end) out[i] = in[i] ^ key;
}
static unsigned pattern(unsigned i, unsigned seed) {
    unsigned x = i ^ seed;
    x ^= x >> 16; x *= 0x7feb352dU;
    x ^= x >> 15; x *= 0x846ca68bU;
    return x ^ (x >> 16);
}
int main(int argc, char **argv) {
    setbuf(stdout, nullptr);
    if (argc != 3) return 1;
    const int a = atoi(argv[1]), b = 1 - a, mb = atoi(argv[2]);
    if (a < 0 || a > 1 || mb < 1 || mb > 108) return 1;
    unsigned bytes = mb << 20, n = bytes / 4;
    unsigned *local, *remote;
    std::vector<unsigned> h(n);
    printf("guarded executor=%d peer=%d %d MiB ", a, b, mb);
    CK(cudaSetDevice(b)); CK(cudaMalloc(&remote, bytes));
    CK(cudaSetDevice(a)); CK(cudaMalloc(&local, bytes));
    CK(cudaDeviceEnablePeerAccess(b, 0));
    for (unsigned round = 0; round < 256; ++round) {
        const unsigned seed = 0x4a703f17U * (round+1) + a;
        const unsigned lo = 1 + 17 * round, hi = n - 31 - 59 * round;
        const unsigned key = seed ^ 0xa57d341U, key2 = ~key;
        for (unsigned i=0; i<n; ++i) h[i] = pattern(i,seed);
        CK(cudaSetDevice(b));
        CK(cudaMemcpy(remote,h.data(),bytes,cudaMemcpyHostToDevice));
        CK(cudaDeviceSynchronize());
        CK(cudaSetDevice(a));
        CK(cudaMemset(local,0x33,bytes));
        copy_part<<<(n+255)/256,256>>>(local,remote,lo,hi,key);
        CK(cudaGetLastError()); CK(cudaDeviceSynchronize());
        CK(cudaMemcpy(h.data(),local,bytes,cudaMemcpyDeviceToHost));
        for(unsigned i=0;i<n;++i) {
            unsigned want = i<lo || i>=hi ? 0x33333333U : (pattern(i,seed)^key);
            if(h[i]!=want){ printf("FAIL read round=%u i=%u got=%x want=%x\n",round,i,h[i],want); return 3; }
        }
        copy_part<<<(n+255)/256,256>>>(remote,local,lo,hi,key2);
        CK(cudaGetLastError()); CK(cudaDeviceSynchronize());
        CK(cudaSetDevice(b)); CK(cudaMemcpy(h.data(),remote,bytes,cudaMemcpyDeviceToHost));
        for(unsigned i=0;i<n;++i) {
            unsigned want = pattern(i,seed) ^ (i<lo || i>=hi ? 0U : (key^key2));
            if(h[i]!=want){ printf("FAIL write round=%u i=%u got=%x want=%x\n",round,i,h[i],want); return 4; }
        }
    }
    CK(cudaFree(remote)); CK(cudaSetDevice(a)); CK(cudaDeviceDisablePeerAccess(b)); CK(cudaFree(local));
    printf("PASS 256 patterns\n");
    return 0;
}
