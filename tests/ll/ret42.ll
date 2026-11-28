; The smallest program: main returns a constant (exit status 42).
target datalayout = "e-m:e-p:64:64-i64:64-i128:128-n32:64-S128"
target triple = "riscv64-unknown-linux-musl"

define dso_local signext i32 @main() {
  ret i32 42
}
