#include <inttypes.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>

/* The six arithmetic flags modeled by Kraken. Other RFLAGS bits are outside
 * this probe. CPUID POPCNT support is a precondition for executing the probe. */
#define ARITH_FLAGS UINT64_C(0x8d5)
#define ZF UINT64_C(0x40)
static unsigned reference(uint64_t x, unsigned width) {
    unsigned n = 0;
    for (unsigned i = 0; i < width; ++i) n += (unsigned)((x >> i) & 1);
    return n;
}
static void check(uint64_t x, unsigned width, uint64_t out, uint64_t flags) {
    uint64_t source = width == 32 ? (uint32_t)x : x;
    if (out != reference(x, width) || (flags & ARITH_FLAGS) != (source == 0 ? ZF : 0)) {
        fprintf(stderr, "mismatch width=%u input=%016" PRIx64 " out=%" PRIu64 " flags=%016" PRIx64 "\n", width, x, out, flags);
        exit(EXIT_FAILURE);
    }
}
static void probe(uint64_t x) {
    uint64_t out, flags, alias;
    /* Set CF before POPCNT; capture flags immediately after it. */
    __asm__ volatile("stc\n\tpopcntq %2, %0\n\tpushfq\n\tpopq %1" : "=&r"(out), "=&r"(flags) : "r"(x) : "cc", "memory");
    check(x, 64, out, flags);
    alias = x;
    __asm__ volatile("stc\n\tpopcntq %0, %0\n\tpushfq\n\tpopq %1" : "+r"(alias), "=&r"(flags) : : "cc", "memory");
    check(x, 64, alias, flags);
    out = UINT64_MAX;
    __asm__ volatile("stc\n\tpopcntl %k2, %k0\n\tpushfq\n\tpopq %1" : "+&r"(out), "=&r"(flags) : "r"(x) : "cc", "memory");
    check(x, 32, out, flags);
    alias = x;
    __asm__ volatile("stc\n\tpopcntl %k0, %k0\n\tpushfq\n\tpopq %1" : "+r"(alias), "=&r"(flags) : : "cc", "memory");
    check(x, 32, alias, flags);
}
int main(void) {
    unsigned count = 0;
    for (uint64_t x = 0; x < 8192; ++x) { probe(x); ++count; }
    probe(UINT64_MAX); ++count;
    for (unsigned i=0; i<64; ++i) {
        uint64_t bit = UINT64_C(1) << i;
        probe(bit); probe(~bit); count += 2;
    }
    uint64_t s = UINT64_C(0xc0ffee20261217);
    for (unsigned i=0; i<10000; ++i) {
        s ^= s << 13; s ^= s >> 7; s ^= s << 17;
        probe(s); ++count;
    }
    printf("PASS: %u inputs, %u POPCNT instructions; result and six arithmetic flags\n", count, 4*count);
    return EXIT_SUCCESS;
}
