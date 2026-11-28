; Store a negative i32 to a stack slot and load it back (exit 251).
target datalayout = "e-m:e-p:64:64-i64:64-i128:128-n32:64-S128"
target triple = "riscv64-unknown-linux-musl"

define dso_local signext i32 @main() {
  %p = alloca i32, align 4
  store i32 -5, ptr %p, align 4
  %v = load i32, ptr %p, align 4
  ret i32 %v
}
