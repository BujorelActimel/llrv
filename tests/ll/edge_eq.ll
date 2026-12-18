; Phi copies of a constant that the edge's eq/ne compare proves equal to a
; register (isel reuses the register, edge_equal), and pure instructions
; whose result nothing reads (isel skips them, mark_dead). Hand-written;
; lltest checks it against clang -O1.
target datalayout = "e-m:e-p:64:64-i64:64-i128:128-n32:64-S128"
target triple = "riscv64-unknown-linux-musl"

@.fmt = private unnamed_addr constant [24 x i8] c"%d %d %d %d %lld %d %d\0A\00", align 1
@g = internal global i32 7

declare i32 @printf(ptr, ...)

define internal i32 @bump(i32 %x) noinline {
  %r = add i32 %x, 3
  ret i32 %r
}

; loop-carried flag: `if (t) t = bump(t)`, 0 on the edge where t == 0;
; the zext / sext / load chain is dead
define internal i32 @flag_loop(i32 %t0, i32 %n) noinline {
entry:
  br label %loop
loop:
  %i = phi i32 [ 0, %entry ], [ %i1, %join ]
  %t = phi i32 [ %t0, %entry ], [ %t1, %join ]
  %acc = phi i32 [ 0, %entry ], [ %acc1, %join ]
  %c = icmp ne i32 %t, 0
  %z = zext i1 %c to i32
  %s = sext i32 %z to i64
  %dl = load i32, ptr @g
  %dd = add i32 %dl, %z
  br i1 %c, label %call, label %join
call:
  %b = call i32 @bump(i32 %t)
  %bb = and i32 %b, 15
  br label %join
join:
  %t1 = phi i32 [ 0, %loop ], [ %bb, %call ]
  %acc1 = add i32 %acc, %t1
  %i1 = add i32 %i, 1
  %done = icmp eq i32 %i1, %n
  br i1 %done, label %exit, label %loop
exit:
  ret i32 %acc1
}

; icmp eq, constant on the left, taken edge; negative i8
define internal i8 @eq_i8(i8 %x) noinline {
entry:
  %c = icmp eq i8 -5, %x
  br i1 %c, label %join, label %other
other:
  %y = add i8 %x, 1
  br label %join
join:
  %r = phi i8 [ -5, %entry ], [ %y, %other ]
  ret i8 %r
}

; pointer compared with null
define internal i64 @ptr_null(ptr %p) noinline {
entry:
  %c = icmp ne ptr %p, null
  br i1 %c, label %load, label %join
load:
  %v = load i32, ptr %p
  %q = getelementptr inbounds i8, ptr %p, i64 4
  br label %join
join:
  %r = phi ptr [ null, %entry ], [ %q, %load ]
  %ri = ptrtoint ptr %r to i64
  %pi = ptrtoint ptr %p to i64
  %d = sub i64 %ri, %pi
  ret i64 %d
}

; both edges into the same block: no rewrite
define internal i32 @same_target(i32 %x) noinline {
entry:
  %c = icmp eq i32 %x, 9
  br i1 %c, label %join, label %join
join:
  %r = phi i32 [ 4, %entry ], [ 4, %entry ]
  ret i32 %r
}

; i32 argument that is not sign-extended in the IR sense: an upper-bits
; mismatch would show if the register held a different representation
define internal i32 @eq_big(i32 %x) noinline {
entry:
  %c = icmp eq i32 %x, -2147483648
  br i1 %c, label %join, label %other
other:
  br label %join
join:
  %r = phi i32 [ -2147483648, %entry ], [ 1, %other ]
  %s = ashr i32 %r, 31
  ret i32 %s
}

define i32 @main() {
  %a = call i32 @flag_loop(i32 5, i32 6)
  %b = call i32 @flag_loop(i32 0, i32 4)
  %c8 = call i8 @eq_i8(i8 -5)
  %c = sext i8 %c8 to i32
  %d8 = call i8 @eq_i8(i8 100)
  %d = sext i8 %d8 to i32
  %e = call i64 @ptr_null(ptr @g)
  %f = call i32 @same_target(i32 9)
  %h = call i32 @eq_big(i32 -2147483648)
  %h2 = call i32 @eq_big(i32 3)
  %h3 = add i32 %h, %h2
  %p = call i32 (ptr, ...) @printf(ptr @.fmt, i32 %a, i32 %b, i32 %c, i32 %d, i64 %e, i32 %f, i32 %h3)
  ret i32 0
}
