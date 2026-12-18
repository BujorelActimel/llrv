; GEP offsets folded into loads and stores (isel fold_gep_offsets) and
; constant GEPs recomputed in the blocks that use them (sunk): a chain of
; constant GEPs under a variable one, an alloca at the root, a residual
; offset beyond 12 bits, and a sunk GEP passed to a call and stored.
; Hand-written; lltest checks it against clang -O1.
target datalayout = "e-m:e-p:64:64-i64:64-i128:128-n32:64-S128"
target triple = "riscv64-unknown-linux-musl"

%struct.S = type { i64, [4 x i32], [600 x i64], [3 x ptr] }

@.fmt = private unnamed_addr constant [26 x i8] c"%lld %lld %lld %lld %lld\0A\00", align 1
@s = internal global %struct.S zeroinitializer

declare i32 @printf(ptr, ...)

define internal i64 @peek(ptr %p) noinline {
  %v = load i64, ptr %p
  ret i64 %v
}

; constant GEPs hoisted above a loop, used through variable GEPs inside
define internal i64 @sum(ptr %s, i32 %n) noinline {
entry:
  %arr = getelementptr inbounds %struct.S, ptr %s, i32 0, i32 2
  %small = getelementptr inbounds %struct.S, ptr %s, i32 0, i32 1
  %far = getelementptr inbounds [600 x i64], ptr %arr, i64 0, i64 590
  br label %loop
loop:
  %i = phi i32 [ 0, %entry ], [ %i1, %loop ]
  %acc = phi i64 [ 0, %entry ], [ %acc2, %loop ]
  %ix = sext i32 %i to i64
  %p = getelementptr inbounds [600 x i64], ptr %arr, i64 0, i64 %ix
  %v = load i64, ptr %p
  %q = getelementptr inbounds [4 x i32], ptr %small, i64 0, i64 %ix
  %w = load i32, ptr %q
  %we = sext i32 %w to i64
  %r = getelementptr inbounds i64, ptr %far, i64 %ix
  store i64 %ix, ptr %r
  %acc1 = add i64 %acc, %v
  %acc2 = add i64 %acc1, %we
  %i1 = add i32 %i, 1
  %done = icmp eq i32 %i1, %n
  br i1 %done, label %exit, label %loop
exit:
  ret i64 %acc2
}

; alloca at the root of a folded GEP; a sunk GEP used by a call and a store
define internal i64 @local(i32 %k, i1 %c) noinline {
entry:
  %a = alloca [8 x i64], align 8
  %pk = getelementptr inbounds [8 x i64], ptr %a, i64 0, i64 3
  store i64 11, ptr %pk
  %f = getelementptr inbounds %struct.S, ptr @s, i32 0, i32 3
  %g = getelementptr inbounds [3 x ptr], ptr %f, i64 0, i64 1
  br i1 %c, label %use, label %other
use:
  %kx = sext i32 %k to i64
  %pv = getelementptr inbounds [8 x i64], ptr %a, i64 0, i64 %kx
  %v = load i64, ptr %pv
  store ptr %pk, ptr %g
  %w = call i64 @peek(ptr %pk)
  %r = add i64 %v, %w
  br label %join
other:
  br label %join
join:
  %res = phi i64 [ %r, %use ], [ 5, %other ]
  ret i64 %res
}

define i32 @main() {
  store i64 3, ptr getelementptr inbounds (i8, ptr @s, i64 32)
  store i32 -7, ptr getelementptr inbounds (i8, ptr @s, i64 16)
  %a = call i64 @sum(ptr @s, i32 4)
  %fp = getelementptr inbounds i8, ptr @s, i64 4768
  %b = load i64, ptr %fp
  %c = call i64 @local(i32 3, i1 true)
  %d = call i64 @local(i32 3, i1 false)
  %gp = getelementptr inbounds i8, ptr @s, i64 4832
  %g = load ptr, ptr %gp
  %e = icmp eq ptr %g, null
  %ez = zext i1 %e to i64
  %p = call i32 (ptr, ...) @printf(ptr @.fmt, i64 %a, i64 %b, i64 %c, i64 %d, i64 %ez)
  ret i32 0
}
