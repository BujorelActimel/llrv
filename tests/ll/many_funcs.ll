; Several functions in one object, main last. The others are not called yet
; (no calls before checkpoint 6) but must compile, link and not disturb main:
; FP and zeroext returns, a void function, a global address.
target datalayout = "e-m:e-p:64:64-i64:64-i128:128-n32:64-S128"
target triple = "riscv64-unknown-linux-musl"

@g = internal global i32 5, align 4

define internal double @two() {
  ret double 2.000000e+00
}

define internal float @half() {
  ret float 5.000000e-01
}

define internal zeroext i8 @byte() {
  ret i8 -56
}

define internal void @nothing() {
  ret void
}

define internal ptr @addr() {
  ret ptr @g
}

define dso_local signext i32 @main() {
  ret i32 7
}
