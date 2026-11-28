; A pointer stored in a stack slot, loaded, and dereferenced; volatile and
; monotonic atomic accesses on the way. Exit 33.
target datalayout = "e-m:e-p:64:64-i64:64-i128:128-n32:64-S128"
target triple = "riscv64-unknown-linux-musl"

@g = internal global i32 33, align 4

define dso_local signext i32 @main() {
  %pp = alloca ptr, align 8
  store ptr @g, ptr %pp, align 8
  %p = load volatile ptr, ptr %pp, align 8
  %v = load atomic i32, ptr %p monotonic, align 4
  store atomic i32 %v, ptr %p monotonic, align 4
  %w = load i32, ptr %p, align 4
  ret i32 %w
}
