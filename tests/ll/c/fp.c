// Floating point: arithmetic in double and float, every comparison
// including NaN operands, conversions in all directions (unsigned ones only
// from non-negative values: converting a negative double to an unsigned
// type is undefined in C), fmod, math functions. Inputs come through
// parameters so the front end cannot fold them.
#include <math.h>
#include <stdio.h>
#include <stdlib.h>
static void arith(double a, double b, float c, float d) {
	printf("d %.6f %.6f %.6f %.6f %.6f %.6f\n", a + b, a - b, a * b, a / b, -a, fmod(a, b));
	printf("f %.4f %.4f %.4f %.4f %.4f\n", c + d, c - d, c * d, c / d, (double)fmodf(c, d));
}
static void cmp(double a, double b) {
	printf("cmp %d%d%d%d%d%d %d%d\n", a < b, a <= b, a > b, a >= b, a == b, a != b, !(a < b), !(a == b));
}
static void conv(double x, long l, unsigned long ul, unsigned u, int i, float f) {
	printf("conv %d %ld %lu %u %.1f %.1f %.1f %.1f %.3f %.3f\n", (int)x, (long)(x * 1e6), (unsigned long)(x * 1e9),
	       (unsigned)(x * 1e3), (double)l, (double)ul, (double)u, (double)i, (double)(float)x, (double)f);
	printf("char %d %d %d\n", (signed char)(int)x, (unsigned char)(unsigned)(x * 10), (short)(int)(x * -100));
}
int main(void) {
	arith(7.5, -2.25, 1.5f, 0.375f);
	cmp(1.0, 2.0);
	cmp(2.0, 2.0);
	double nan = 0.0;
	nan = nan / nan;
	cmp(nan, 1.0);
	cmp(1.0, nan);
	conv(123.456, -9000000000L, 18446744073709551615ul, 4294967295u, -7, 2.75f);
	conv(0.875, 1, 1, 1, 0, -0.5f);
	double neg = -7.9;
	printf("neg %d %ld %d %d\n", (int)neg, (long)(neg * 1e9), (signed char)(int)neg, (short)(int)(neg * 1000));
	printf("math %.6f %.6f %.6f %.6f %.6f %.6f %.6f\n", floor(-2.5), ceil(-2.5), sqrt(2.0), fabs(-3.25), pow(2.0, 10.5), log(10.0), exp(1.0));
	printf("trig %.6f %.6f %.6f %.6f\n", sin(1.0), cos(1.0), atan2(1.0, -1.0), log10(1000.0));
	printf("abs %d %d\n", abs(-17), abs(17));
	return (int)(sqrt(144.0) + 0.5);
}
