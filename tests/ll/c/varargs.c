// Variadic function definitions: integer, pointer and double arguments read
// with va_arg, named parameters using some or all argument registers, and
// variadic arguments that continue on the stack.
#include <stdarg.h>
#include <stdio.h>
static long sum(int n, ...) {
	va_list ap;
	va_start(ap, n);
	long s = 0;
	for (int i = 0; i < n; i++) s += va_arg(ap, long);
	va_end(ap);
	return s;
}
static double dsum(const char *tag, int n, ...) {
	va_list ap;
	va_start(ap, n);
	double s = 0;
	for (int i = 0; i < n; i++) s += va_arg(ap, double);
	va_end(ap);
	printf("%s ", tag);
	return s;
}
static long after8(long a, long b, long c, long d, long e, long f, long g, long h, long i, ...) {
	va_list ap;
	va_start(ap, i);
	long x = va_arg(ap, long), y = va_arg(ap, long);
	va_end(ap);
	return a + h + i + x * 100 + y * 1000;
}
static void myprintf(const char *fmt, ...) {
	va_list ap;
	va_start(ap, fmt);
	vprintf(fmt, ap);
	va_end(ap);
}
int main(void) {
	printf("%ld %ld %ld\n", sum(0), sum(3, 1L, 2L, 3L), sum(12, 1L, 2L, 3L, 4L, 5L, 6L, 7L, 8L, 9L, 10L, 11L, 12L));
	printf("%.2f\n", dsum("d", 9, 0.5, 1.5, 2.5, 3.5, 4.5, 5.5, 6.5, 7.5, 8.5));
	printf("%ld\n", after8(1, 2, 3, 4, 5, 6, 7, 8, 9, 10L, 20L));
	myprintf("%s %d %.3f %c %ld\n", "forwarded", -42, 3.25, 'z', 1L << 40);
	return (int)sum(2, 30L, 12L);
}
