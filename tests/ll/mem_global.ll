; Load, store and reload a global; FP and i1 globals round-trip through
; memory. Exit 99.
target datalayout = "e-m:e-p:64:64-i64:64-i128:128-n32:64-S128"
target triple = "riscv64-unknown-linux-musl"

@g = dso_local global i32 7, align 4
@d = internal global double 1.500000e+00, align 8
@f = internal global float 2.500000e-01, align 4
@b = internal global i1 false, align 1

define dso_local signext i32 @main() {
  %v = load i32, ptr @g, align 4
  store i32 99, ptr @g, align 4
  %x = load double, ptr @d, align 8
  store double %x, ptr @d, align 8
  %y = load float, ptr @f, align 4
  store float %y, ptr @f, align 4
  store i1 true, ptr @b, align 1
  %t = load i1, ptr @b, align 1
  store i1 %t, ptr @b, align 1
  %w = load i32, ptr @g, align 4
  ret i32 %w
}
