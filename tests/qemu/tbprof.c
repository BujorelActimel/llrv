/*
 * qemu TCG plugin: execution counts per translated block, for the
 * per-function profile of tools/insnprof.
 *
 * At exit, writes one line per block to the file given as out=<path>:
 *   <start pc, hex> <instructions in the block> <times executed>
 * Single-threaded guests only (the counters are not atomic).
 *
 *   qemu-riscv64-plugins -plugin /usr/local/lib/libtbprof.so,out=prof.txt <exe>
 */
#include <glib.h>
#include <inttypes.h>
#include <stdio.h>
#include <string.h>

#include <qemu-plugin.h>

QEMU_PLUGIN_EXPORT int qemu_plugin_version = QEMU_PLUGIN_VERSION;

typedef struct {
    uint64_t pc;
    uint64_t insns;
    uint64_t count;
} Block;

static GHashTable *blocks;
static GMutex lock;
static char *out_path;

static void exec_cb(unsigned int cpu, void *udata)
{
    ((Block *)udata)->count++;
}

static void tb_trans(qemu_plugin_id_t id, struct qemu_plugin_tb *tb)
{
    uint64_t pc = qemu_plugin_tb_vaddr(tb);
    uint64_t n = qemu_plugin_tb_n_insns(tb);
    /* a block can be retranslated with another length: key on both */
    uint64_t key = pc ^ (n << 52);
    g_mutex_lock(&lock);
    Block *b = g_hash_table_lookup(blocks, &key);
    if (!b) {
        uint64_t *k = g_new(uint64_t, 1);
        *k = key;
        b = g_new0(Block, 1);
        b->pc = pc;
        b->insns = n;
        g_hash_table_insert(blocks, k, b);
    }
    g_mutex_unlock(&lock);
    qemu_plugin_register_vcpu_tb_exec_cb(tb, exec_cb, QEMU_PLUGIN_CB_NO_REGS, b);
}

static void at_exit(qemu_plugin_id_t id, void *p)
{
    FILE *f = fopen(out_path, "w");
    if (!f) {
        qemu_plugin_outs("tbprof: cannot open the output file\n");
        return;
    }
    GHashTableIter it;
    gpointer k, v;
    g_hash_table_iter_init(&it, blocks);
    while (g_hash_table_iter_next(&it, &k, &v)) {
        Block *b = v;
        if (b->count) {
            fprintf(f, "%" PRIx64 " %" PRIu64 " %" PRIu64 "\n", b->pc, b->insns, b->count);
        }
    }
    fclose(f);
}

QEMU_PLUGIN_EXPORT int qemu_plugin_install(qemu_plugin_id_t id, const qemu_info_t *info,
                                           int argc, char **argv)
{
    for (int i = 0; i < argc; i++) {
        if (strncmp(argv[i], "out=", 4) == 0) {
            out_path = g_strdup(argv[i] + 4);
        }
    }
    if (!out_path) {
        qemu_plugin_outs("tbprof: needs out=<path>\n");
        return -1;
    }
    blocks = g_hash_table_new(g_int64_hash, g_int64_equal);
    qemu_plugin_register_vcpu_tb_trans_cb(id, tb_trans);
    qemu_plugin_register_atexit_cb(id, at_exit, NULL);
    return 0;
}
