// Addresses: arrays, structs, pointer arithmetic and difference, 2D arrays,
// strings, a linked list, sorting, a function-pointer table, and switch
// statements (dense and sparse).
#include <stdio.h>
#include <string.h>
struct point { char tag; int x; long y; short z; };
struct node { int value; struct node *next; };
static int sq(int x) { return x * x; }
static int neg(int x) { return -x; }
static int twice(int x) { return 2 * x; }
static int (*table[])(int) = { sq, neg, twice };
static long mylen(const char *s) { const char *p = s; while (*p) p++; return p - s; }
static const char *name(int d) {
	switch (d) {
	case 0: return "zero"; case 1: return "one"; case 2: return "two"; case 3: return "three";
	case 4: return "four"; case 5: return "five"; default: return "many";
	}
}
static int sparse(long k) {
	switch (k) {
	case -1000000: return 1; case 7: return 2; case 1L << 40: return 3; case 99999: return 4;
	default: return 0;
	}
}
int main(void) {
	int a[10];
	for (int i = 0; i < 10; i++) a[i] = (i * 7 + 3) % 10;
	for (int i = 0; i < 10; i++)
		for (int j = 0; j + 1 < 10 - i; j++)
			if (a[j] > a[j + 1]) { int t = a[j]; a[j] = a[j + 1]; a[j + 1] = t; }
	for (int i = 0; i < 10; i++) printf("%d ", a[i]);
	printf("\n");

	struct point ps[3] = { { 'a', 1, 2, 3 }, { 'b', -4, -5, -6 }, { 'c', 7, 8, 9 } };
	long sum = 0;
	for (struct point *p = ps; p < ps + 3; p++) sum += p->x * 100 + p->y * 10 + p->z + p->tag;
	printf("structs %ld %d %ld\n", sum, ps[1].x, (long)((char *)&ps[2].z - (char *)ps));

	int grid[4][5];
	for (int i = 0; i < 4; i++) for (int j = 0; j < 5; j++) grid[i][j] = i * 10 + j;
	printf("grid %d %d %d\n", grid[3][4], grid[2][0], *(&grid[0][0] + 13));

	struct node n3 = { 3, 0 }, n2 = { 2, &n3 }, n1 = { 1, &n2 };
	int total = 0;
	for (struct node *n = &n1; n; n = n->next) total = total * 10 + n->value;
	printf("list %d\n", total);

	char buf[32];
	strcpy(buf, "riscv");
	buf[0] = 'R';
	printf("str %s %ld %ld %c\n", buf, mylen(buf), mylen("hello, world"), buf[4]);

	for (int i = 0; i < 3; i++) printf("tbl %d\n", table[i](i + 5));
	for (int d = -1; d < 8; d += 2) printf("%s ", name(d));
	printf("\n%d %d %d %d %d\n", sparse(7), sparse(-1000000), sparse(1L << 40), sparse(99999), sparse(8));
	return a[9];
}
