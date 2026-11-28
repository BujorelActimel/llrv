// Indirect calls through function pointers, a static (internal) callee
// defined before and after its use, and memcpy/memset intrinsics.
#include <stdio.h>
#include <string.h>
static int first(int a, int b) { return a; }
static int second(int a, int b);
int apply(int (*f)(int, int), int x, int y) { return f(x, y); }
int main(void) {
	int (*fp)(int, int) = first;
	int (*gp)(int, int) = second;
	int a = 0x12345678, b = 0;
	memcpy(&b, &a, sizeof a);
	memset(&a, 0x7f, 1);
	printf("%d %d %d %d\n", apply(fp, 7, 8), fp(9, 1), gp(9, 1), apply(second, 5, 6));
	printf("%x %x\n", a, b);
	return 3;
}
static int second(int a, int b) { return b; }
