; A double stored to memory and its bits read back as i32 (little-endian
; low word). 0x40000000000000c8 is a double whose low byte is 200: fsd then
; fld into a second slot, then lw -> exit 200.
target datalayout = "e-m:e-p:64:64-i64:64-i128:128-n32:64-S128"
target triple = "riscv64-unknown-linux-musl"

define dso_local signext i32 @main() {
  %p = alloca double, align 8
  %q = alloca double, align 8
  store double 0x40000000000000C8, ptr %p, align 8
  %d = load double, ptr %p, align 8
  store double %d, ptr %q, align 8
  %w = load i32, ptr %q, align 8
  ret i32 %w
}
