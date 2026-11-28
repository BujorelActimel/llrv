; Narrower stores overwrite the low bytes of a wider value (little-endian):
; i64 0x1122334455667788, then i16 0xfffe, then i8 0x5a at the same address;
; the i32 load sees 0x5566ff5a, exit 0x5a. The exit status only shows the low
; byte, so the i16 and i8 loads here are exercised but not observed; full
; values are checked once calls (printf) exist.
target datalayout = "e-m:e-p:64:64-i64:64-i128:128-n32:64-S128"
target triple = "riscv64-unknown-linux-musl"

define dso_local signext i32 @main() {
  %p = alloca i64, align 8
  %q = alloca i32, align 4
  store i64 1234605616436508552, ptr %p, align 8
  store i16 -2, ptr %p, align 2
  %h = load i16, ptr %p, align 2
  store i8 90, ptr %p, align 1
  %w = load i32, ptr %p, align 4
  %b = load i8, ptr %p, align 1
  store i8 %b, ptr %q, align 1
  store i16 %h, ptr %q, align 2
  %h2 = load i32, ptr %q, align 4
  store i32 %w, ptr %q, align 4
  %r = load i32, ptr %q, align 4
  ret i32 %r
}
