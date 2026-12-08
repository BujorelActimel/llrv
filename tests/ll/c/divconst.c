// Division, remainder and multiplication by constants, which llrv turns
// into shifts and adds: signed and unsigned, 32 and 64 bits, powers of two
// from 1 to 2^62, values at the edges (0, +-1, minimum, maximum, around the
// divisor), pointer differences (`sdiv exact`), and multipliers of the form
// (2^a +- 1) * 2^b next to ones that are not.
#include <stdint.h>
#include <stdio.h>

static const int32_t V32[] = {0, 1, -1, 2, -2, 3, -3, 7, -7, 8, -8, 9, -9, 15, -15, 16, -16, 17, -17,
	1023, -1023, 1024, -1024, 2047, -2047, 2048, -2048, 4097, -4097, 123456789, -123456789,
	INT32_MAX, INT32_MIN, INT32_MAX - 1, INT32_MIN + 1, 0x40000000, -0x40000000};
static const int64_t V64[] = {0, 1, -1, 2, -2, 3, -3, 7, -7, 8, -8, 15, -15, 16, -16, 4095, -4095, 4096, -4096,
	123456789012345LL, -123456789012345LL, INT64_MAX, INT64_MIN, INT64_MAX - 1, INT64_MIN + 1,
	0x4000000000000000LL, -0x4000000000000000LL, (int64_t)INT32_MAX + 1, (int64_t)INT32_MIN - 1};

#define N(a) ((int)(sizeof(a) / sizeof(a[0])))

static uint64_t h;
static void mix(uint64_t v) { h = (h ^ v) * 0x100000001b3ULL; }

#define S32(c) do { for (int i = 0; i < N(V32); i++) { int32_t x = V32[i]; mix((uint32_t)(x / (c))); mix((uint32_t)(x % (c))); } } while (0)
#define U32(c) do { for (int i = 0; i < N(V32); i++) { uint32_t x = (uint32_t)V32[i]; mix(x / (c)); mix(x % (c)); } } while (0)
#define S64(c) do { for (int i = 0; i < N(V64); i++) { int64_t x = V64[i]; mix((uint64_t)(x / (c))); mix((uint64_t)(x % (c))); } } while (0)
#define U64(c) do { for (int i = 0; i < N(V64); i++) { uint64_t x = (uint64_t)V64[i]; mix(x / (c)); mix(x % (c)); } } while (0)
#define M32(c) do { for (int i = 0; i < N(V32); i++) { mix((uint32_t)(V32[i] * (c))); mix((uint32_t)V32[i] * (uint32_t)(c)); } } while (0)
#define M64(c) do { for (int i = 0; i < N(V64); i++) { mix((uint64_t)V64[i] * (uint64_t)(c)); } } while (0)

struct p16 { int64_t a, b; };
struct p24 { int64_t a, b, c; };
static struct p16 a16[40];
static struct p24 a24[40];

int main(void) {
	h = 14695981039346656037ULL;
	S32(1); S32(2); S32(4); S32(8); S32(16); S32(1024); S32(2048); S32(4096); S32(0x40000000);
	printf("s32 %016llx\n", (unsigned long long)h);
	U32(1); U32(2); U32(4); U32(8); U32(16); U32(1024); U32(2048); U32(4096); U32(0x80000000u);
	printf("u32 %016llx\n", (unsigned long long)h);
	S64(1); S64(2); S64(4); S64(16); S64(2048); S64(4096); S64(1LL << 32); S64(1LL << 62);
	printf("s64 %016llx\n", (unsigned long long)h);
	U64(1); U64(2); U64(8); U64(2048); U64(4096); U64(1ULL << 32); U64(1ULL << 63);
	printf("u64 %016llx\n", (unsigned long long)h);
	S32(3); S32(-4); S32(-1); U32(10); S64(-8); U64(1000); // not powers of two (or negative): unchanged
	printf("other %016llx\n", (unsigned long long)h);
	M32(3); M32(5); M32(6); M32(7); M32(9); M32(10); M32(12); M32(15); M32(24); M32(40); M32(63); M32(65); M32(1000); M32(-3);
	printf("m32 %016llx\n", (unsigned long long)h);
	M64(3); M64(5); M64(7); M64(24); M64(40); M64(96); M64(255); M64(257); M64(1000); M64(0x7fffffffLL); M64(-5);
	printf("m64 %016llx\n", (unsigned long long)h);
	for (int i = 0; i < 40; i++) {
		for (int j = 0; j < 40; j += 7) {
			mix((uint64_t)(&a16[i] - &a16[j]));
			mix((uint64_t)(&a24[i] - &a24[j]));
		}
	}
	printf("ptr %016llx\n", (unsigned long long)h);
	return 0;
}
