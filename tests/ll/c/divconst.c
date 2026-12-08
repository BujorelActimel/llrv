// Division, remainder and multiplication by constants, which llrv turns
// into shifts, adds and multiply-highs: signed and unsigned, 32 and 64 bits,
// powers of two from 1 to 2^62 (also negative), other divisors from 3 to the
// maximum, values at the edges (0, +-1, minimum, maximum, around the
// divisor) and pseudo-random ones, pointer differences (`sdiv exact`), and
// multipliers of the form (2^a +- 1) * 2^b next to ones that are not.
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
	S32(-1); S32(-2); S32(-4); S32(-16); S32(-2048); S64(-1); S64(-8); S64(-4096); // negative powers of two
	printf("neg %016llx\n", (unsigned long long)h);
	// any other divisor: multiply-high
	S32(3); S32(5); S32(6); S32(7); S32(9); S32(10); S32(11); S32(12); S32(13); S32(25); S32(60); S32(100);
	S32(641); S32(1000); S32(10000); S32(65535); S32(65537); S32(0x7fffffff); S32(-3); S32(-7); S32(-10); S32(-1000);
	printf("s32m %016llx\n", (unsigned long long)h);
	U32(3); U32(5); U32(7); U32(10); U32(13); U32(100); U32(641); U32(1000); U32(65535); U32(65537);
	U32(0x7fffffffu); U32(0x80000001u); U32(0xfffffffeu); U32(0xffffffffu);
	printf("u32m %016llx\n", (unsigned long long)h);
	S64(3); S64(7); S64(10); S64(100); S64(1000000007LL); S64(0xffffffffLL); S64(0x100000001LL); S64(1000000000000000000LL);
	S64(INT64_MAX); S64(-3); S64(-10); S64(-1000000007LL);
	printf("s64m %016llx\n", (unsigned long long)h);
	U64(3); U64(7); U64(10); U64(100); U64(1000000007ULL); U64(0xffffffffULL); U64(0x100000001ULL);
	U64(1000000000000000000ULL); U64(0x7fffffffffffffffULL); U64(0x8000000000000001ULL); U64(UINT64_MAX); U64(UINT64_MAX - 1);
	printf("u64m %016llx\n", (unsigned long long)h);
	// pseudo-random inputs
	uint64_t r = 88172645463325252ULL;
	for (int i = 0; i < 256; i++) {
		r ^= r << 13; r ^= r >> 7; r ^= r << 17;
		int32_t x32 = (int32_t)r; int64_t x64 = (int64_t)r;
		mix((uint32_t)(x32 / 7)); mix((uint32_t)(x32 % 7)); mix((uint32_t)(x32 / -10)); mix((uint32_t)(x32 % 1000));
		mix((uint32_t)x32 / 10u); mix((uint32_t)x32 % 641u); mix((uint32_t)x32 / 0xfffffffeu);
		mix((uint64_t)(x64 / 10)); mix((uint64_t)(x64 % 1000000007LL)); mix((uint64_t)(x64 / -7));
		mix((uint64_t)x64 / 10u); mix((uint64_t)x64 % 1000u); mix((uint64_t)x64 / 7u); mix((uint64_t)x64 / 0x8000000000000001ULL);
	}
	printf("rand %016llx\n", (unsigned long long)h);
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
