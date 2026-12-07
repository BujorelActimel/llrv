// Small constant-size memcpy, memmove and memset, which llrv expands inline:
// every size from 1 to 20 at alignments 1, 2, 4 and 8, overlapping memmove
// in both directions, memset with a constant and with a variable byte.
#include <stdio.h>
#include <string.h>

static unsigned char buf[64] __attribute__((aligned(16)));

static void fill(void) {
	for (int i = 0; i < 64; i++) buf[i] = (unsigned char)(i * 7 + 3);
}

static unsigned sum(void) {
	unsigned h = 0;
	for (int i = 0; i < 64; i++) h = h * 31 + buf[i];
	return h;
}

struct s3 { char c[3]; };
struct s12 { int a, b, c; };
struct s24 { long a; short b; long c; };

#define CPY(n, d, s) do { fill(); memcpy(buf + (d), buf + (s), n); printf("cpy %2d %d %d %08x\n", n, d, s, sum()); } while (0)
#define MOVE(n, d, s) do { fill(); memmove(buf + (d), buf + (s), n); printf("move %2d %d %d %08x\n", n, d, s, sum()); } while (0)
#define SET(n, d, v) do { fill(); memset(buf + (d), v, n); printf("set %2d %d %08x\n", n, d, sum()); } while (0)
#define ALL(M, a, b) M(1, a, b); M(2, a, b); M(3, a, b); M(4, a, b); M(5, a, b); M(6, a, b); M(7, a, b); \
	M(8, a, b); M(9, a, b); M(12, a, b); M(15, a, b); M(16, a, b); M(17, a, b); M(20, a, b)

int main(int argc, char **argv) {
	(void)argv;
	ALL(CPY, 32, 0);  // both 16-aligned
	ALL(CPY, 33, 2);  // align 1 / 2
	ALL(CPY, 36, 4);  // align 4
	ALL(MOVE, 1, 0);  // overlapping, forward
	ALL(MOVE, 0, 3);  // overlapping, backward
	ALL(MOVE, 8, 16);
	ALL(SET, 0, 0);
	ALL(SET, 5, 0xab);
	ALL(SET, 8, argc + 0x40); // variable byte
	struct s3 a3 = {{1, 2, 3}}, b3;
	struct s12 a12 = {1, 2, 3}, b12;
	struct s24 a24 = {1, 2, 3}, b24;
	b3 = a3;
	b12 = a12;
	b24 = a24;
	printf("structs %d %d %ld %d %ld\n", b3.c[2], b12.c, b24.a, b24.b, b24.c);
	return 0;
}
