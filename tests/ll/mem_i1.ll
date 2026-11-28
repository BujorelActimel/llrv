; i1 true is stored as the byte 1 (not 0xff): read the byte back as i8 and
; widen through memory. Exit 1.
target datalayout = "e-m:e-p:64:64-i64:64-i128:128-n32:64-S128"
target triple = "riscv64-unknown-linux-musl"

define dso_local signext i32 @main() {
  %p = alloca i32, align 4
  store i32 0, ptr %p, align 4
  store i1 true, ptr %p, align 1
  %v = load i32, ptr %p, align 4
  ret i32 %v
}
