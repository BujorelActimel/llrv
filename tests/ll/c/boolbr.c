// Branches on boolean expressions: `!p`, `!!x`, __builtin_expect around
// negations, comparisons wrapped in == 0 / != 0, and the same values used
// both in a branch and elsewhere. isel peels these layers into one
// compare-and-branch (analyze_uses); every path is checked against clang.
#include <stdio.h>

#define likely(x)   __builtin_expect(((x) != 0), 1)
#define unlikely(x) __builtin_expect(((x) != 0), 0)

static int sink;

__attribute__((noinline)) static int not_ptr(const char *p) {
	if (!p) return 1;
	return 2;
}

__attribute__((noinline)) static int unlikely_not(const char *p) {
	if (unlikely(!p)) return 10;
	return 20;
}

__attribute__((noinline)) static int likely_not(long x) {
	if (likely(!x)) return 30;
	return 40;
}

__attribute__((noinline)) static int not_not(int x) {
	if (!!x) return 50;
	return 60;
}

__attribute__((noinline)) static int not_cmp(int a, int b) {
	if (!(a < b)) return 70;
	return 80;
}

__attribute__((noinline)) static int not_not_cmp(unsigned a, unsigned b) {
	if (!!(a >= b)) return 90;
	return 100;
}

__attribute__((noinline)) static int eq_zero_of_cmp(long a, long b) {
	if ((a == b) == 0) return 110;
	return 120;
}

__attribute__((noinline)) static int ne_zero_of_not(int a) {
	if ((!a) != 0) return 130;
	return 140;
}

// the negation is also used outside the branch: it must still be computed
__attribute__((noinline)) static int not_used_twice(int a) {
	int n = !a;
	sink += n;
	if (n) return 150;
	return 160;
}

// a boolean from another block reaches the branch through a phi
__attribute__((noinline)) static int not_of_phi(int a, int b) {
	_Bool c = a ? (b > 3) : (b < -3);
	if (!c) return 170;
	return 180;
}

__attribute__((noinline)) static int unlikely_and(int a, int b) {
	if (unlikely(!(a & 1) && b)) return 190;
	return 200;
}

int main(void) {
	static const char s[] = "x";
	const char *ptrs[] = {0, s};
	long vals[] = {0, 1, -1, 2, 0x100000000L, -0x80000000L};
	int total = 0;
	for (int i = 0; i < 2; i++) {
		printf("%d %d\n", not_ptr(ptrs[i]), unlikely_not(ptrs[i]));
	}
	for (int i = 0; i < 6; i++) {
		for (int j = 0; j < 6; j++) {
			long a = vals[i], b = vals[j];
			int r = likely_not(a) + not_not((int)a) + not_cmp((int)a, (int)b)
				+ not_not_cmp((unsigned)a, (unsigned)b) + eq_zero_of_cmp(a, b)
				+ ne_zero_of_not((int)b) + not_used_twice((int)a)
				+ not_of_phi((int)a, (int)b * 5) + unlikely_and((int)a, (int)b);
			printf("%ld %ld %d\n", a, b, r);
			total += r;
		}
	}
	printf("total %d sink %d\n", total, sink);
	return total & 0x7f;
}
