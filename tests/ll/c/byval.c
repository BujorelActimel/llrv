// A 16-byte struct passed by value (like SQLite's Token), which clang
// passes as [2 x i64]: in two registers, split between a7 and the stack,
// fully on the stack, and forwarded from one call to the next.
#include <stdio.h>
struct tok { const char *z; unsigned n; };
static void show(struct tok t) { printf("%.*s|", (int)t.n, t.z); }
static unsigned split(long a, long b, long c, long d, long e, long f, long g, struct tok t) { show(t); return t.n + (unsigned)a; }
static unsigned stacked(long a, long b, long c, long d, long e, long f, long g, long h, struct tok t, struct tok u) { show(t); show(u); return t.n * 10 + u.n; }
static struct tok mk(const char *z, unsigned n) { struct tok t; t.z = z; t.n = n; return t; }
static void forward(struct tok t) { show(t); }
int main(void) {
	struct tok a = mk("hello world", 5), b = mk("token", 3);
	show(a);
	unsigned r1 = split(1, 2, 3, 4, 5, 6, 7, b);
	unsigned r2 = stacked(1, 2, 3, 4, 5, 6, 7, 8, a, b);
	forward(b);
	printf("\n%u %u\n", r1, r2);
	return (int)(r1 + r2);
}
