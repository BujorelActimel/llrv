; IR that C front ends do not produce but optimized IR does: arithmetic on
; i8, i16 and i1 (wrap-around, unsigned division and shifts of values with
; the top bit set), select on integers and doubles, a phi swap, and a loop
; whose exit uses the header phi (the "lost copy" shape that critical edge
; splitting exists for). Results are printed with printf.
target datalayout = "e-m:e-p:64:64-i64:64-i128:128-n32:64-S128"
target triple = "riscv64-unknown-linux-musl"

@fmt8 = private unnamed_addr constant [29 x i8] c"i8  %d %d %d %d %d %d %d %d\0A\00", align 1
@fmt16 = private unnamed_addr constant [26 x i8] c"i16 %d %d %d %d %d %d %d\0A\00", align 1
@fmt1 = private unnamed_addr constant [17 x i8] c"i1  %d %d %d %d\0A\00", align 1
@fmtsel = private unnamed_addr constant [19 x i8] c"sel %d %d %.2f %d\0A\00", align 1
@fmtloop = private unnamed_addr constant [19 x i8] c"loop %d %d %d %ld\0A\00", align 1

declare signext i32 @printf(ptr noundef, ...)

define internal void @i8ops(i8 signext %a, i8 signext %b) {
  %add = add i8 %a, %b          ; 100 + 100 wraps to -56
  %mul = mul i8 %a, 3           ; 300 -> 44
  %shl = shl i8 %a, 2           ; 400 -> -112
  %udiv = udiv i8 -16, 3        ; 240 / 3 = 80
  %urem = urem i8 -16, 7        ; 240 % 7 = 2
  %lshr = lshr i8 -128, 3       ; 128 >> 3 = 16
  %ashr = ashr i8 -128, 3       ; -16
  %sdiv = sdiv i8 -100, 7       ; -14
  %e0 = sext i8 %add to i32
  %e1 = sext i8 %mul to i32
  %e2 = sext i8 %shl to i32
  %e3 = sext i8 %udiv to i32
  %e4 = sext i8 %urem to i32
  %e5 = sext i8 %lshr to i32
  %e6 = sext i8 %ashr to i32
  %e7 = sext i8 %sdiv to i32
  %r = call i32 (ptr, ...) @printf(ptr @fmt8, i32 %e0, i32 %e1, i32 %e2, i32 %e3, i32 %e4, i32 %e5, i32 %e6, i32 %e7)
  ret void
}

define internal void @i16ops(i16 signext %a) {
  %add = add i16 %a, 1          ; 32767 + 1 -> -32768
  %sub = sub i16 0, %a          ; -32767
  %udiv = udiv i16 -2, 2        ; 65534 / 2 = 32767
  %urem = urem i16 -1, 10       ; 65535 % 10 = 5
  %lshr = lshr i16 -1, 15       ; 1
  %ult = icmp ult i16 -1, 1     ; 65535 < 1: false
  %slt = icmp slt i16 -1, 1     ; true
  %e0 = sext i16 %add to i32
  %e1 = sext i16 %sub to i32
  %e2 = sext i16 %udiv to i32
  %e3 = sext i16 %urem to i32
  %e4 = sext i16 %lshr to i32
  %e5 = zext i1 %ult to i32
  %e6 = zext i1 %slt to i32
  %r = call i32 (ptr, ...) @printf(ptr @fmt16, i32 %e0, i32 %e1, i32 %e2, i32 %e3, i32 %e4, i32 %e5, i32 %e6)
  ret void
}

define internal void @i1ops(i1 zeroext %a, i1 zeroext %b) {
  %add = add i1 %a, %b          ; 1 + 1 = 0
  %and = and i1 %a, %b          ; 1
  %or = or i1 %a, false         ; 1
  %neg = sext i1 %a to i32      ; -1
  %e0 = zext i1 %add to i32
  %e1 = zext i1 %and to i32
  %e2 = zext i1 %or to i32
  %r = call i32 (ptr, ...) @printf(ptr @fmt1, i32 %e0, i32 %e1, i32 %e2, i32 %neg)
  ret void
}

define internal void @selects(i32 signext %x) {
  %c = icmp sgt i32 %x, 0
  %s1 = select i1 %c, i32 10, i32 20
  %nc = xor i1 %c, true
  %s2 = select i1 %nc, i32 10, i32 20
  %d = select i1 %c, double 1.25, double 2.5
  %p = select i1 %c, ptr @fmt8, ptr null
  %pn = icmp eq ptr %p, null
  %e = zext i1 %pn to i32
  %r = call i32 (ptr, ...) @printf(ptr @fmtsel, i32 %s1, i32 %s2, double %d, i32 %e)
  ret void
}

; Swaps a and b n times through phis, counts i, and returns from the exit
; block the header phi's value (must be the last header value, not the
; latch's next value).
define internal void @loops(i32 signext %n) {
entry:
  br label %head
head:
  %a = phi i32 [ 1, %entry ], [ %b, %latch ]
  %b = phi i32 [ 2, %entry ], [ %a, %latch ]
  %i = phi i32 [ 0, %entry ], [ %inext, %latch ]
  %sum = phi i64 [ 0, %entry ], [ %sumnext, %latch ]
  %done = icmp eq i32 %i, %n
  br i1 %done, label %exit, label %latch
latch:
  %inext = add i32 %i, 1
  %wide = sext i32 %i to i64
  %sumnext = add i64 %sum, %wide
  %more = icmp slt i32 %inext, 1000
  br i1 %more, label %head, label %exit
exit:
  %r = call i32 (ptr, ...) @printf(ptr @fmtloop, i32 %a, i32 %b, i32 %i, i64 %sum)
  ret void
}

define dso_local signext i32 @main() {
  call void @i8ops(i8 signext 100, i8 signext 100)
  call void @i16ops(i16 signext 32767)
  call void @i1ops(i1 zeroext true, i1 zeroext true)
  call void @selects(i32 signext 5)
  call void @selects(i32 signext -5)
  call void @loops(i32 signext 7)
  call void @loops(i32 signext 0)
  call void @loops(i32 signext 5000)   ; leaves through the latch (i = 999)
  ret i32 0
}
