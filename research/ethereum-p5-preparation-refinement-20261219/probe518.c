#include <string.h>
#include <stdint.h>
#include <assert.h>


int main(void) {
    typedef TYPE T;
    T src[12] = {1,2,3,4,5,6,7,8,9,10,11,12};
    T dst[12] = {0};
    size_t n = 0;
    __CPROVER_havoc_object(&n);
    __CPROVER_assume(n > 0 && n <= 12);
#ifdef FIX
    n = 7;
#endif
    size_t size = n*sizeof(T);
#if MODE == 0
    memcpy(dst,src,size);
#elif MODE == 1
    memmove(dst,src,size);
#elif MODE == 2
    unsigned char tmp[size];
    __CPROVER_array_copy(tmp,(unsigned char*)src);
    __CPROVER_array_replace((unsigned char*)dst,tmp);
#elif MODE == 3
    unsigned char tmp[sizeof(src)];
    __CPROVER_array_copy(tmp,(unsigned char*)src);
    for(size_t i=0;i<size;i++) ((unsigned char*)dst)[i]=tmp[i];
#elif MODE == 4
    unsigned char tmp[size];
    for(size_t i=0;i<size;i++) tmp[i]=((unsigned char*)src)[i];
    __CPROVER_array_replace((unsigned char*)dst,tmp);
#elif MODE == 5
    unsigned char tmp[size];
    __CPROVER_array_copy(tmp,(unsigned char*)src);
    for(size_t i=0;i<size;i++) ((unsigned char*)dst)[i]=tmp[i];
#elif MODE == 6
    T tmp[n];
    __CPROVER_array_copy(tmp,src);
    __CPROVER_array_replace(dst,tmp);
#elif MODE == 7
    unsigned char tmp[size];
    __CPROVER_array_copy(tmp,(unsigned char*)src);
    assert(tmp[0]==1);
    return 0;
#elif MODE == 8
    for(size_t i=0;i<n;i++) dst[i]=src[i];
#elif MODE == 9
    unsigned char tmp[sizeof(src)];
    __CPROVER_array_copy(tmp,(unsigned char*)src);
    __CPROVER_array_replace((unsigned char*)dst,tmp);
#endif
    assert(dst[n-1] == src[n-1]);
}
