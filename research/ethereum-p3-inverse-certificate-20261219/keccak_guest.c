/*
 * Independent Ethereum Keccak-256 oracle for the pinned leanVM guest.
 *
 * Prefix: ASCII "leanvm-v1" (9 bytes), followed by every raw little-endian
 * 64-bit stacked-bytecode word. Padding: Keccak 0x01 ... 0x80.
 *
 * Intentionally separate from the pinned Rust verifier and native VM crate;
 * this implementation is C11 with no external cryptographic library.
 * Two published Keccak-256 known-answer vectors run before hashing a file.
 *
 * This is independent executable evidence, not a formal Keccak proof.
 */
#include <inttypes.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

enum { KECCAK_RATE = 136, KECCAK_DIGEST = 32 };

static const uint64_t RC[24] = {
    UINT64_C(0x0000000000000001), UINT64_C(0x0000000000008082),
    UINT64_C(0x800000000000808a), UINT64_C(0x8000000080008000),
    UINT64_C(0x000000000000808b), UINT64_C(0x0000000080000001),
    UINT64_C(0x8000000080008081), UINT64_C(0x8000000000008009),
    UINT64_C(0x000000000000008a), UINT64_C(0x0000000000000088),
    UINT64_C(0x0000000080008009), UINT64_C(0x000000008000000a),
    UINT64_C(0x000000008000808b), UINT64_C(0x800000000000008b),
    UINT64_C(0x8000000000008089), UINT64_C(0x8000000000008003),
    UINT64_C(0x8000000000008002), UINT64_C(0x8000000000000080),
    UINT64_C(0x000000000000800a), UINT64_C(0x800000008000000a),
    UINT64_C(0x8000000080008081), UINT64_C(0x8000000000008080),
    UINT64_C(0x0000000080000001), UINT64_C(0x8000000080008008)
};
static const unsigned RHO[25] = {
    0, 1, 62, 28, 27, 36, 44, 6, 55, 20, 3, 10, 43,
    25, 39, 41, 45, 15, 21, 8, 18, 2, 61, 56, 14
};

typedef struct {
    uint64_t state[25];
    unsigned used;
} Keccak;

static uint64_t rotate_left(uint64_t x, unsigned shift) {
    return shift == 0 ? x : (x << shift) | (x >> (64u - shift));
}

static void keccak_f(uint64_t state[25]) {
    for (unsigned round = 0; round < 24; ++round) {
        uint64_t c[5], d[5], b[25];
        for (unsigned x = 0; x < 5; ++x) {
            c[x] = state[x] ^ state[x+5] ^ state[x+10] ^
                   state[x+15] ^ state[x+20];
        }
        for (unsigned x = 0; x < 5; ++x) {
            d[x] = c[(x+4)%5] ^ rotate_left(c[(x+1)%5], 1);
        }
        for (unsigned i = 0; i < 25; ++i) {
            state[i] ^= d[i%5];
        }
        for (unsigned i = 0; i < 25; ++i) {
            unsigned x = i%5, y = i/5;
            unsigned dest = y + 5*((2*x + 3*y)%5);
            b[dest] = rotate_left(state[i], RHO[i]);
        }
        for (unsigned y = 0; y < 5; ++y) {
            for (unsigned x = 0; x < 5; ++x) {
                unsigned i = 5*y+x;
                state[i] = b[i] ^
                    ((~b[5*y+(x+1)%5]) & b[5*y+(x+2)%5]);
            }
        }
        state[0] ^= RC[round];
    }
}

static void absorb(Keccak *ctx, const uint8_t *input, size_t count) {
    for (size_t i = 0; i < count; ++i) {
        unsigned n = ctx->used;
        ctx->state[n/8] ^= (uint64_t)input[i] << (8*(n%8));
        if (++ctx->used == KECCAK_RATE) {
            keccak_f(ctx->state);
            ctx->used = 0;
        }
    }
}

static void finish(Keccak *ctx, uint8_t output[KECCAK_DIGEST]) {
    unsigned used = ctx->used;
    ctx->state[used/8] ^= UINT64_C(1) << (8*(used%8));
    ctx->state[(KECCAK_RATE-1)/8] ^= UINT64_C(0x80)
        << (8*((KECCAK_RATE-1)%8));
    keccak_f(ctx->state);
    for (unsigned i = 0; i < KECCAK_DIGEST; ++i) {
        output[i] = (uint8_t)(ctx->state[i/8] >> (8*(i%8)));
    }
}

static void hex_digest(const uint8_t digest[KECCAK_DIGEST], char out[65]) {
    static const char digits[] = "0123456789abcdef";
    for (unsigned i = 0; i < KECCAK_DIGEST; ++i) {
        out[2*i] = digits[digest[i] >> 4];
        out[2*i+1] = digits[digest[i] & 15u];
    }
    out[64] = '\0';
}

static int selftest(void) {
    struct {
        const char *input;
        const char *expected;
    } tests[] = {
        { "", "c5d2460186f7233c927e7db2dcc703c0e500b653ca82273b7bfad8045d85a470" },
        { "abc", "4e03657aea45a94fc7d47ba826c8d667c0d1e6e33a64a036ec44f58fa12d6c45" },
    };
    for (unsigned i = 0; i < sizeof tests / sizeof tests[0]; ++i) {
        Keccak ctx = {0};
        uint8_t digest[KECCAK_DIGEST];
        char actual[65];
        absorb(&ctx, (const uint8_t *)tests[i].input, strlen(tests[i].input));
        finish(&ctx, digest);
        hex_digest(digest, actual);
        if (strcmp(actual, tests[i].expected) != 0) {
            fprintf(stderr, "Keccak-256 KAT %u FAILED: %s\n", i, actual);
            return 1;
        }
    }
    fprintf(stderr, "PASS: independent Keccak-256 KATs (empty, abc)\n");
    return 0;
}

int main(int argc, char **argv) {
    if (selftest() != 0) return 1;
    if (argc == 2 && strcmp(argv[1], "--selftest") == 0) return 0;
    if (argc != 2) {
        fprintf(stderr, "usage: keccak_guest RAW_WORDS_U64LE\n");
        return 2;
    }
    FILE *input = fopen(argv[1], "rb");
    if (input == NULL) {
        perror("open pinned raw guest");
        return 2;
    }
    Keccak ctx = {0};
    static const uint8_t tag[9] = { 'l','e','a','n','v','m','-','v','1' };
    uint8_t buffer[65536], digest[KECCAK_DIGEST];
    char result[65];
    uint64_t total = 0;
    absorb(&ctx, tag, sizeof tag);
    for (;;) {
        size_t got = fread(buffer, 1, sizeof buffer, input);
        if (got > 0) {
            if (total > UINT64_MAX - got) {
                fprintf(stderr, "input size overflow\n");
                fclose(input);
                return 2;
            }
            total += got;
            absorb(&ctx, buffer, got);
        }
        if (got < sizeof buffer) {
            if (ferror(input)) {
                perror("reading pinned raw guest");
                fclose(input);
                return 2;
            }
            break;
        }
    }
    if (fclose(input) != 0 || total % 8 != 0) {
        fprintf(stderr, "raw guest unreadable or word-misaligned\n");
        return 2;
    }
    finish(&ctx, digest);
    hex_digest(digest, result);
    puts(result);
    return 0;
}
