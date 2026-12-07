# qemu user mode for running riscv64 Linux binaries, plus the riscv64
# libgcc.a that musl's printf needs (binary128 long double helpers).
#
# A second qemu-riscv64, built from source with TCG plugins enabled, plus
# qemu's own instruction-count plugin (tests/tcg/plugins/insn.c), for the
# dynamic instruction count proxy (tools/insncount), and tbprof.c, execution
# counts per translated block (tools/insnprof). Debian's qemu-user is built
# without plugin support. It stays the default runner.
#
#   /usr/local/bin/qemu-riscv64-plugins -plugin /usr/local/lib/libinsn.so <exe>
#   /usr/local/bin/qemu-riscv64-plugins -plugin /usr/local/lib/libtbprof.so,out=<file> <exe>

FROM debian:trixie-slim AS qemu-plugins
ARG QEMU_VERSION=10.0.8
RUN apt-get update \
 && apt-get install -y --no-install-recommends ca-certificates curl xz-utils \
      build-essential pkg-config meson ninja-build python3 python3-venv \
      libglib2.0-dev flex bison \
 && rm -rf /var/lib/apt/lists/*
RUN curl -fsSL https://download.qemu.org/qemu-${QEMU_VERSION}.tar.xz | tar -xJ -C /tmp \
 && cd /tmp/qemu-${QEMU_VERSION} \
 && ./configure --target-list=riscv64-linux-user --enable-plugins \
      --disable-system --disable-tools --disable-docs --disable-werror \
 && ninja -C build qemu-riscv64 \
 && install -m 755 build/qemu-riscv64 /usr/local/bin/qemu-riscv64-plugins \
 && gcc -O2 -shared -fPIC -I include/qemu $(pkg-config --cflags glib-2.0) \
      tests/tcg/plugins/insn.c -o /usr/local/lib/libinsn.so $(pkg-config --libs glib-2.0) \
 && install -D -m 644 include/qemu/qemu-plugin.h /usr/local/include/qemu-plugin.h \
 && rm -rf /tmp/qemu-${QEMU_VERSION}
COPY tbprof.c /tmp/tbprof.c
RUN gcc -O2 -shared -fPIC -I /usr/local/include $(pkg-config --cflags glib-2.0) \
      /tmp/tbprof.c -o /usr/local/lib/libtbprof.so $(pkg-config --libs glib-2.0)

FROM debian:trixie-slim
RUN apt-get update \
 && apt-get install -y --no-install-recommends qemu-user libgcc-14-dev-riscv64-cross libglib2.0-0t64 \
 && rm -rf /var/lib/apt/lists/* \
 && ln -s /usr/lib/gcc-cross/riscv64-linux-gnu/14/libgcc.a /libgcc.a
COPY --from=qemu-plugins /usr/local/bin/qemu-riscv64-plugins /usr/local/bin/qemu-riscv64-plugins
COPY --from=qemu-plugins /usr/local/lib/libinsn.so /usr/local/lib/libinsn.so
COPY --from=qemu-plugins /usr/local/lib/libtbprof.so /usr/local/lib/libtbprof.so
