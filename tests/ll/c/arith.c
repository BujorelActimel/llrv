// Integer arithmetic of every C width and signedness, comparisons, loops,
// recursion, and &&, ||, ?: (which produce phis and branches).
#include <stdio.h>
long fib(long n) { long a = 0, b = 1; for (long i = 0; i < n; i++) { long t = a + b; a = b; b = t; } return a; }
long fact(int n) { return n <= 1 ? 1 : n * fact(n - 1); }
int collatz(unsigned long x) { int steps = 0; while (x != 1) { x = (x % 2) ? 3 * x + 1 : x / 2; steps++; } return steps; }
int both(int a, int b) { return a > 0 && b > 0; }
int either(int a, int b) { return a > 0 || b > 0; }
unsigned gcd(unsigned a, unsigned b) { while (b) { unsigned t = a % b; a = b; b = t; } return a; }
int main(void) {
	int i = -7, j = 3;
	long l = -1234567890123L, m = 1000003;
	unsigned u = 4000000000u, v = 7;
	unsigned long ul = 18000000000000000000ul, vl = 3;
	printf("int  %d %d %d %d %d %d\n", i + j, i - j, i * j, i / j, i % j, -i);
	printf("bits %d %d %d %d %d %d\n", i & j, i | j, i ^ j, i << 4, i >> 1, ~i);
	printf("long %ld %ld %ld %ld %ld\n", l + m, l * m, l / m, l % m, l >> 3);
	printf("uns  %u %u %u %u %u\n", u + v, u * v, u / v, u % v, u >> 3);
	printf("ul   %lu %lu %lu %lu\n", ul + vl, ul / vl, ul % 7, ul >> 60);
	printf("cmp  %d %d %d %d %d %d\n", i < j, i <= j, i > j, i >= j, i == j, i != j);
	printf("ucmp %d %d %d %d\n", u < v, u > v, (unsigned)i > (unsigned)j, ul >= vl);
	printf("mix  %ld %lu %d\n", i * l, ul / u, (int)(l >> 32));
	printf("fib  %ld %ld %ld\n", fib(10), fib(50), fib(90));
	printf("fact %ld %ld\n", fact(10), fact(20));
	printf("coll %d %d\n", collatz(27), collatz(97));
	printf("logic %d %d %d %d\n", both(1, 2), both(1, -2), either(-1, 2), either(-1, -2));
	printf("gcd  %u %u\n", gcd(1071, 462), gcd(4000000000u, 1000000));
	printf("tern %d %d\n", i < 0 ? -i : i, j < 0 ? -j : j);
	return (int)(fib(12) % 256);
}
