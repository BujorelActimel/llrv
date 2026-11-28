// Calling convention: more than 8 integer and FP arguments (stack), FP
// arguments spilling into integer registers, mixed classes, narrow
// signed/unsigned and bool arguments and returns, pointers, and variadic
// calls with arguments on the stack.
#include <stdio.h>
long last10(long a0, long a1, long a2, long a3, long a4, long a5, long a6, long a7, long a8, long a9) { return a9; }
long ninth(long a0, long a1, long a2, long a3, long a4, long a5, long a6, long a7, long a8, long a9) { return a8; }
double dlast(double d0, double d1, double d2, double d3, double d4, double d5, double d6, double d7, double d8, double d9) { return d9; }
double dninth(double d0, double d1, double d2, double d3, double d4, double d5, double d6, double d7, double d8, double d9) { return d8; }
double mixed(int i, double d, long l, double e) { return e; }
long mixed_int(int i, double d, long l, double e) { return l; }
int i3(int a, int b, int c) { return c; }
signed char sc(signed char c) { return c; }
unsigned char uc(unsigned char c) { return c; }
short ss(short s) { return s; }
unsigned short us(unsigned short s) { return s; }
unsigned int ui(unsigned int u) { return u; }
_Bool bl(_Bool b) { return b; }
const char *str(const char *s) { return s; }
int main(void) {
	printf("%ld %ld\n", last10(0, 1, 2, 3, 4, 5, 6, 7, 8, 9), ninth(0, 1, 2, 3, 4, 5, 6, 7, 8, 9));
	printf("%.2f %.2f\n", dlast(0, 1, 2, 3, 4, 5, 6, 7, 8, 9.5), dninth(0, 1, 2, 3, 4, 5, 6, 7, 8.25, 9));
	printf("%.2f %ld\n", mixed(1, 2.5, 3, 4.25), mixed_int(1, 2.5, 3, 4.25));
	printf("%d %d %d %d %d %u %d\n", i3(1, 2, -3), sc(-5), uc(200), ss(-30000), us(60000), ui(4000000000u), bl(1));
	printf("%s\n", str("pass-through"));
	printf("%d %d %d %d %d %d %d %d %d %d\n", 1, 2, 3, 4, 5, 6, 7, 8, 9, 10);
	printf("%.1f %.1f %.1f %.1f %.1f %.1f %.1f %.1f %.1f\n", 1.5, 2.5, 3.5, 4.5, 5.5, 6.5, 7.5, 8.5, 9.5);
	return i3(1, 2, 7);
}
