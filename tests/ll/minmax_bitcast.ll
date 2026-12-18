; llvm.smin/smax/umin/umax at every width and bitcast between integers and
; floating point (produced by opt's licm, instcombine and gvn; llrv lowers
; them since 2026-12-18). Hand-written; lltest checks it against clang -O1.
target datalayout = "e-m:e-p:64:64-i64:64-i128:128-n32:64-S128"
target triple = "riscv64-unknown-linux-musl"

@vals = internal constant [8 x i64] [i64 0, i64 1, i64 -1, i64 127, i64 -128, i64 2147483647, i64 -2147483648, i64 9223372036854775807]
@.fmt = private unnamed_addr constant [31 x i8] c"%lld %lld %lld %lld %lld %lld\0A\00", align 1
@.fbits = private unnamed_addr constant [20 x i8] c"%llx %llx %g %g %d\0A\00", align 1

declare i32 @printf(ptr, ...)
declare i8 @llvm.smin.i8(i8, i8)
declare i8 @llvm.umax.i8(i8, i8)
declare i16 @llvm.smax.i16(i16, i16)
declare i16 @llvm.umin.i16(i16, i16)
declare i32 @llvm.smin.i32(i32, i32)
declare i32 @llvm.smax.i32(i32, i32)
declare i32 @llvm.umin.i32(i32, i32)
declare i32 @llvm.umax.i32(i32, i32)
declare i64 @llvm.smin.i64(i64, i64)
declare i64 @llvm.umax.i64(i64, i64)

define internal void @minmax(i64 %a, i64 %b) noinline {
  %a8 = trunc i64 %a to i8
  %b8 = trunc i64 %b to i8
  %m8 = call i8 @llvm.smin.i8(i8 %a8, i8 %b8)
  %x8 = call i8 @llvm.umax.i8(i8 %a8, i8 %b8)
  %a16 = trunc i64 %a to i16
  %b16 = trunc i64 %b to i16
  %m16 = call i16 @llvm.smax.i16(i16 %a16, i16 %b16)
  %x16 = call i16 @llvm.umin.i16(i16 %a16, i16 %b16)
  %a32 = trunc i64 %a to i32
  %b32 = trunc i64 %b to i32
  %s1 = call i32 @llvm.smin.i32(i32 %a32, i32 %b32)
  %s2 = call i32 @llvm.smax.i32(i32 %a32, i32 %b32)
  %u1 = call i32 @llvm.umin.i32(i32 %a32, i32 %b32)
  %u2 = call i32 @llvm.umax.i32(i32 %a32, i32 %b32)
  %l1 = call i64 @llvm.smin.i64(i64 %a, i64 %b)
  %l2 = call i64 @llvm.umax.i64(i64 %a, i64 %b)
  %e1 = sext i8 %m8 to i64
  %e2 = zext i8 %x8 to i64
  %e3 = sext i16 %m16 to i64
  %e4 = zext i16 %x16 to i64
  %t1 = add i64 %e1, %e2
  %t2 = add i64 %e3, %e4
  %f1 = sext i32 %s1 to i64
  %f2 = sext i32 %s2 to i64
  %f3 = zext i32 %u1 to i64
  %f4 = zext i32 %u2 to i64
  %t3 = add i64 %f1, %f2
  %t4 = add i64 %f3, %f4
  %r = call i32 (ptr, ...) @printf(ptr @.fmt, i64 %t1, i64 %t2, i64 %t3, i64 %t4, i64 %l1, i64 %l2)
  ret void
}

define internal void @bits(double %d, float %f) noinline {
  %i = bitcast double %d to i64
  %j = bitcast float %f to i32
  %jj = zext i32 %j to i64
  %back = bitcast i64 %i to double
  %fb = bitcast i32 %j to float
  %fd = fpext float %fb to double
  %neg = icmp slt i32 %j, 0
  %n = zext i1 %neg to i32
  %r = call i32 (ptr, ...) @printf(ptr @.fbits, i64 %i, i64 %jj, double %back, double %fd, i32 %n)
  ret void
}

define i32 @main() {
entry:
  br label %outer
outer:
  %i = phi i64 [ 0, %entry ], [ %i1, %outer_next ]
  br label %inner
inner:
  %j = phi i64 [ 0, %outer ], [ %j1, %inner ]
  %pa = getelementptr [8 x i64], ptr @vals, i64 0, i64 %i
  %pb = getelementptr [8 x i64], ptr @vals, i64 0, i64 %j
  %a = load i64, ptr %pa, align 8
  %b = load i64, ptr %pb, align 8
  call void @minmax(i64 %a, i64 %b)
  %j1 = add i64 %j, 1
  %jd = icmp eq i64 %j1, 8
  br i1 %jd, label %outer_next, label %inner
outer_next:
  %i1 = add i64 %i, 1
  %id = icmp eq i64 %i1, 8
  br i1 %id, label %done, label %outer
done:
  call void @bits(double 1.5, float -2.25)
  call void @bits(double -0.0, float 3.0e+38)
  ret i32 0
}
