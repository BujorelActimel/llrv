; ModuleID = 'tests/ll/c/arith.c'
source_filename = "tests/ll/c/arith.c"
target datalayout = "e-m:e-p:64:64-i64:64-i128:128-n32:64-S128"
target triple = "riscv64-unknown-linux-musl"

@.str = private unnamed_addr constant [24 x i8] c"int  %d %d %d %d %d %d\0A\00", align 1
@.str.1 = private unnamed_addr constant [24 x i8] c"bits %d %d %d %d %d %d\0A\00", align 1
@.str.2 = private unnamed_addr constant [26 x i8] c"long %ld %ld %ld %ld %ld\0A\00", align 1
@.str.3 = private unnamed_addr constant [21 x i8] c"uns  %u %u %u %u %u\0A\00", align 1
@.str.4 = private unnamed_addr constant [22 x i8] c"ul   %lu %lu %lu %lu\0A\00", align 1
@.str.5 = private unnamed_addr constant [24 x i8] c"cmp  %d %d %d %d %d %d\0A\00", align 1
@.str.6 = private unnamed_addr constant [18 x i8] c"ucmp %d %d %d %d\0A\00", align 1
@.str.7 = private unnamed_addr constant [17 x i8] c"mix  %ld %lu %d\0A\00", align 1
@.str.8 = private unnamed_addr constant [18 x i8] c"fib  %ld %ld %ld\0A\00", align 1
@.str.9 = private unnamed_addr constant [14 x i8] c"fact %ld %ld\0A\00", align 1
@.str.10 = private unnamed_addr constant [12 x i8] c"coll %d %d\0A\00", align 1
@.str.11 = private unnamed_addr constant [19 x i8] c"logic %d %d %d %d\0A\00", align 1
@.str.12 = private unnamed_addr constant [12 x i8] c"gcd  %u %u\0A\00", align 1
@.str.13 = private unnamed_addr constant [12 x i8] c"tern %d %d\0A\00", align 1

; Function Attrs: nounwind
define dso_local i64 @fib(i64 noundef %0) #0 {
  %2 = alloca i64, align 8
  %3 = alloca i64, align 8
  %4 = alloca i64, align 8
  %5 = alloca i64, align 8
  %6 = alloca i64, align 8
  store i64 %0, ptr %2, align 8, !tbaa !11
  call void @llvm.lifetime.start.p0(ptr %3) #3
  store i64 0, ptr %3, align 8, !tbaa !11
  call void @llvm.lifetime.start.p0(ptr %4) #3
  store i64 1, ptr %4, align 8, !tbaa !11
  call void @llvm.lifetime.start.p0(ptr %5) #3
  store i64 0, ptr %5, align 8, !tbaa !11
  br label %7

7:                                                ; preds = %18, %1
  %8 = load i64, ptr %5, align 8, !tbaa !11
  %9 = load i64, ptr %2, align 8, !tbaa !11
  %10 = icmp slt i64 %8, %9
  br i1 %10, label %12, label %11

11:                                               ; preds = %7
  call void @llvm.lifetime.end.p0(ptr %5) #3
  br label %21

12:                                               ; preds = %7
  call void @llvm.lifetime.start.p0(ptr %6) #3
  %13 = load i64, ptr %3, align 8, !tbaa !11
  %14 = load i64, ptr %4, align 8, !tbaa !11
  %15 = add nsw i64 %13, %14
  store i64 %15, ptr %6, align 8, !tbaa !11
  %16 = load i64, ptr %4, align 8, !tbaa !11
  store i64 %16, ptr %3, align 8, !tbaa !11
  %17 = load i64, ptr %6, align 8, !tbaa !11
  store i64 %17, ptr %4, align 8, !tbaa !11
  call void @llvm.lifetime.end.p0(ptr %6) #3
  br label %18

18:                                               ; preds = %12
  %19 = load i64, ptr %5, align 8, !tbaa !11
  %20 = add nsw i64 %19, 1
  store i64 %20, ptr %5, align 8, !tbaa !11
  br label %7, !llvm.loop !13

21:                                               ; preds = %11
  %22 = load i64, ptr %3, align 8, !tbaa !11
  call void @llvm.lifetime.end.p0(ptr %4) #3
  call void @llvm.lifetime.end.p0(ptr %3) #3
  ret i64 %22
}

; Function Attrs: nocallback nofree nosync nounwind willreturn memory(argmem: readwrite)
declare void @llvm.lifetime.start.p0(ptr captures(none)) #1

; Function Attrs: nocallback nofree nosync nounwind willreturn memory(argmem: readwrite)
declare void @llvm.lifetime.end.p0(ptr captures(none)) #1

; Function Attrs: nounwind
define dso_local i64 @fact(i32 noundef signext %0) #0 {
  %2 = alloca i32, align 4
  store i32 %0, ptr %2, align 4, !tbaa !16
  %3 = load i32, ptr %2, align 4, !tbaa !16
  %4 = icmp sle i32 %3, 1
  br i1 %4, label %5, label %6

5:                                                ; preds = %1
  br label %13

6:                                                ; preds = %1
  %7 = load i32, ptr %2, align 4, !tbaa !16
  %8 = sext i32 %7 to i64
  %9 = load i32, ptr %2, align 4, !tbaa !16
  %10 = sub nsw i32 %9, 1
  %11 = call i64 @fact(i32 noundef signext %10)
  %12 = mul nsw i64 %8, %11
  br label %13

13:                                               ; preds = %6, %5
  %14 = phi i64 [ 1, %5 ], [ %12, %6 ]
  ret i64 %14
}

; Function Attrs: nounwind
define dso_local signext i32 @collatz(i64 noundef %0) #0 {
  %2 = alloca i64, align 8
  %3 = alloca i32, align 4
  store i64 %0, ptr %2, align 8, !tbaa !11
  call void @llvm.lifetime.start.p0(ptr %3) #3
  store i32 0, ptr %3, align 4, !tbaa !16
  br label %4

4:                                                ; preds = %18, %1
  %5 = load i64, ptr %2, align 8, !tbaa !11
  %6 = icmp ne i64 %5, 1
  br i1 %6, label %7, label %22

7:                                                ; preds = %4
  %8 = load i64, ptr %2, align 8, !tbaa !11
  %9 = urem i64 %8, 2
  %10 = icmp ne i64 %9, 0
  br i1 %10, label %11, label %15

11:                                               ; preds = %7
  %12 = load i64, ptr %2, align 8, !tbaa !11
  %13 = mul i64 3, %12
  %14 = add i64 %13, 1
  br label %18

15:                                               ; preds = %7
  %16 = load i64, ptr %2, align 8, !tbaa !11
  %17 = udiv i64 %16, 2
  br label %18

18:                                               ; preds = %15, %11
  %19 = phi i64 [ %14, %11 ], [ %17, %15 ]
  store i64 %19, ptr %2, align 8, !tbaa !11
  %20 = load i32, ptr %3, align 4, !tbaa !16
  %21 = add nsw i32 %20, 1
  store i32 %21, ptr %3, align 4, !tbaa !16
  br label %4, !llvm.loop !17

22:                                               ; preds = %4
  %23 = load i32, ptr %3, align 4, !tbaa !16
  call void @llvm.lifetime.end.p0(ptr %3) #3
  ret i32 %23
}

; Function Attrs: nounwind
define dso_local signext i32 @both(i32 noundef signext %0, i32 noundef signext %1) #0 {
  %3 = alloca i32, align 4
  %4 = alloca i32, align 4
  store i32 %0, ptr %3, align 4, !tbaa !16
  store i32 %1, ptr %4, align 4, !tbaa !16
  %5 = load i32, ptr %3, align 4, !tbaa !16
  %6 = icmp sgt i32 %5, 0
  br i1 %6, label %7, label %10

7:                                                ; preds = %2
  %8 = load i32, ptr %4, align 4, !tbaa !16
  %9 = icmp sgt i32 %8, 0
  br label %10

10:                                               ; preds = %7, %2
  %11 = phi i1 [ false, %2 ], [ %9, %7 ]
  %12 = zext i1 %11 to i32
  ret i32 %12
}

; Function Attrs: nounwind
define dso_local signext i32 @either(i32 noundef signext %0, i32 noundef signext %1) #0 {
  %3 = alloca i32, align 4
  %4 = alloca i32, align 4
  store i32 %0, ptr %3, align 4, !tbaa !16
  store i32 %1, ptr %4, align 4, !tbaa !16
  %5 = load i32, ptr %3, align 4, !tbaa !16
  %6 = icmp sgt i32 %5, 0
  br i1 %6, label %10, label %7

7:                                                ; preds = %2
  %8 = load i32, ptr %4, align 4, !tbaa !16
  %9 = icmp sgt i32 %8, 0
  br label %10

10:                                               ; preds = %7, %2
  %11 = phi i1 [ true, %2 ], [ %9, %7 ]
  %12 = zext i1 %11 to i32
  ret i32 %12
}

; Function Attrs: nounwind
define dso_local signext i32 @gcd(i32 noundef signext %0, i32 noundef signext %1) #0 {
  %3 = alloca i32, align 4
  %4 = alloca i32, align 4
  %5 = alloca i32, align 4
  store i32 %0, ptr %3, align 4, !tbaa !16
  store i32 %1, ptr %4, align 4, !tbaa !16
  br label %6

6:                                                ; preds = %9, %2
  %7 = load i32, ptr %4, align 4, !tbaa !16
  %8 = icmp ne i32 %7, 0
  br i1 %8, label %9, label %15

9:                                                ; preds = %6
  call void @llvm.lifetime.start.p0(ptr %5) #3
  %10 = load i32, ptr %3, align 4, !tbaa !16
  %11 = load i32, ptr %4, align 4, !tbaa !16
  %12 = urem i32 %10, %11
  store i32 %12, ptr %5, align 4, !tbaa !16
  %13 = load i32, ptr %4, align 4, !tbaa !16
  store i32 %13, ptr %3, align 4, !tbaa !16
  %14 = load i32, ptr %5, align 4, !tbaa !16
  store i32 %14, ptr %4, align 4, !tbaa !16
  call void @llvm.lifetime.end.p0(ptr %5) #3
  br label %6, !llvm.loop !18

15:                                               ; preds = %6
  %16 = load i32, ptr %3, align 4, !tbaa !16
  ret i32 %16
}

; Function Attrs: nounwind
define dso_local signext i32 @main() #0 {
  %1 = alloca i32, align 4
  %2 = alloca i32, align 4
  %3 = alloca i32, align 4
  %4 = alloca i64, align 8
  %5 = alloca i64, align 8
  %6 = alloca i32, align 4
  %7 = alloca i32, align 4
  %8 = alloca i64, align 8
  %9 = alloca i64, align 8
  store i32 0, ptr %1, align 4
  call void @llvm.lifetime.start.p0(ptr %2) #3
  store i32 -7, ptr %2, align 4, !tbaa !16
  call void @llvm.lifetime.start.p0(ptr %3) #3
  store i32 3, ptr %3, align 4, !tbaa !16
  call void @llvm.lifetime.start.p0(ptr %4) #3
  store i64 -1234567890123, ptr %4, align 8, !tbaa !11
  call void @llvm.lifetime.start.p0(ptr %5) #3
  store i64 1000003, ptr %5, align 8, !tbaa !11
  call void @llvm.lifetime.start.p0(ptr %6) #3
  store i32 -294967296, ptr %6, align 4, !tbaa !16
  call void @llvm.lifetime.start.p0(ptr %7) #3
  store i32 7, ptr %7, align 4, !tbaa !16
  call void @llvm.lifetime.start.p0(ptr %8) #3
  store i64 -446744073709551616, ptr %8, align 8, !tbaa !11
  call void @llvm.lifetime.start.p0(ptr %9) #3
  store i64 3, ptr %9, align 8, !tbaa !11
  %10 = load i32, ptr %2, align 4, !tbaa !16
  %11 = load i32, ptr %3, align 4, !tbaa !16
  %12 = add nsw i32 %10, %11
  %13 = load i32, ptr %2, align 4, !tbaa !16
  %14 = load i32, ptr %3, align 4, !tbaa !16
  %15 = sub nsw i32 %13, %14
  %16 = load i32, ptr %2, align 4, !tbaa !16
  %17 = load i32, ptr %3, align 4, !tbaa !16
  %18 = mul nsw i32 %16, %17
  %19 = load i32, ptr %2, align 4, !tbaa !16
  %20 = load i32, ptr %3, align 4, !tbaa !16
  %21 = sdiv i32 %19, %20
  %22 = load i32, ptr %2, align 4, !tbaa !16
  %23 = load i32, ptr %3, align 4, !tbaa !16
  %24 = srem i32 %22, %23
  %25 = load i32, ptr %2, align 4, !tbaa !16
  %26 = sub nsw i32 0, %25
  %27 = call signext i32 (ptr, ...) @printf(ptr noundef @.str, i32 noundef signext %12, i32 noundef signext %15, i32 noundef signext %18, i32 noundef signext %21, i32 noundef signext %24, i32 noundef signext %26)
  %28 = load i32, ptr %2, align 4, !tbaa !16
  %29 = load i32, ptr %3, align 4, !tbaa !16
  %30 = and i32 %28, %29
  %31 = load i32, ptr %2, align 4, !tbaa !16
  %32 = load i32, ptr %3, align 4, !tbaa !16
  %33 = or i32 %31, %32
  %34 = load i32, ptr %2, align 4, !tbaa !16
  %35 = load i32, ptr %3, align 4, !tbaa !16
  %36 = xor i32 %34, %35
  %37 = load i32, ptr %2, align 4, !tbaa !16
  %38 = shl i32 %37, 4
  %39 = load i32, ptr %2, align 4, !tbaa !16
  %40 = ashr i32 %39, 1
  %41 = load i32, ptr %2, align 4, !tbaa !16
  %42 = xor i32 %41, -1
  %43 = call signext i32 (ptr, ...) @printf(ptr noundef @.str.1, i32 noundef signext %30, i32 noundef signext %33, i32 noundef signext %36, i32 noundef signext %38, i32 noundef signext %40, i32 noundef signext %42)
  %44 = load i64, ptr %4, align 8, !tbaa !11
  %45 = load i64, ptr %5, align 8, !tbaa !11
  %46 = add nsw i64 %44, %45
  %47 = load i64, ptr %4, align 8, !tbaa !11
  %48 = load i64, ptr %5, align 8, !tbaa !11
  %49 = mul nsw i64 %47, %48
  %50 = load i64, ptr %4, align 8, !tbaa !11
  %51 = load i64, ptr %5, align 8, !tbaa !11
  %52 = sdiv i64 %50, %51
  %53 = load i64, ptr %4, align 8, !tbaa !11
  %54 = load i64, ptr %5, align 8, !tbaa !11
  %55 = srem i64 %53, %54
  %56 = load i64, ptr %4, align 8, !tbaa !11
  %57 = ashr i64 %56, 3
  %58 = call signext i32 (ptr, ...) @printf(ptr noundef @.str.2, i64 noundef %46, i64 noundef %49, i64 noundef %52, i64 noundef %55, i64 noundef %57)
  %59 = load i32, ptr %6, align 4, !tbaa !16
  %60 = load i32, ptr %7, align 4, !tbaa !16
  %61 = add i32 %59, %60
  %62 = load i32, ptr %6, align 4, !tbaa !16
  %63 = load i32, ptr %7, align 4, !tbaa !16
  %64 = mul i32 %62, %63
  %65 = load i32, ptr %6, align 4, !tbaa !16
  %66 = load i32, ptr %7, align 4, !tbaa !16
  %67 = udiv i32 %65, %66
  %68 = load i32, ptr %6, align 4, !tbaa !16
  %69 = load i32, ptr %7, align 4, !tbaa !16
  %70 = urem i32 %68, %69
  %71 = load i32, ptr %6, align 4, !tbaa !16
  %72 = lshr i32 %71, 3
  %73 = call signext i32 (ptr, ...) @printf(ptr noundef @.str.3, i32 noundef signext %61, i32 noundef signext %64, i32 noundef signext %67, i32 noundef signext %70, i32 noundef signext %72)
  %74 = load i64, ptr %8, align 8, !tbaa !11
  %75 = load i64, ptr %9, align 8, !tbaa !11
  %76 = add i64 %74, %75
  %77 = load i64, ptr %8, align 8, !tbaa !11
  %78 = load i64, ptr %9, align 8, !tbaa !11
  %79 = udiv i64 %77, %78
  %80 = load i64, ptr %8, align 8, !tbaa !11
  %81 = urem i64 %80, 7
  %82 = load i64, ptr %8, align 8, !tbaa !11
  %83 = lshr i64 %82, 60
  %84 = call signext i32 (ptr, ...) @printf(ptr noundef @.str.4, i64 noundef %76, i64 noundef %79, i64 noundef %81, i64 noundef %83)
  %85 = load i32, ptr %2, align 4, !tbaa !16
  %86 = load i32, ptr %3, align 4, !tbaa !16
  %87 = icmp slt i32 %85, %86
  %88 = zext i1 %87 to i32
  %89 = load i32, ptr %2, align 4, !tbaa !16
  %90 = load i32, ptr %3, align 4, !tbaa !16
  %91 = icmp sle i32 %89, %90
  %92 = zext i1 %91 to i32
  %93 = load i32, ptr %2, align 4, !tbaa !16
  %94 = load i32, ptr %3, align 4, !tbaa !16
  %95 = icmp sgt i32 %93, %94
  %96 = zext i1 %95 to i32
  %97 = load i32, ptr %2, align 4, !tbaa !16
  %98 = load i32, ptr %3, align 4, !tbaa !16
  %99 = icmp sge i32 %97, %98
  %100 = zext i1 %99 to i32
  %101 = load i32, ptr %2, align 4, !tbaa !16
  %102 = load i32, ptr %3, align 4, !tbaa !16
  %103 = icmp eq i32 %101, %102
  %104 = zext i1 %103 to i32
  %105 = load i32, ptr %2, align 4, !tbaa !16
  %106 = load i32, ptr %3, align 4, !tbaa !16
  %107 = icmp ne i32 %105, %106
  %108 = zext i1 %107 to i32
  %109 = call signext i32 (ptr, ...) @printf(ptr noundef @.str.5, i32 noundef signext %88, i32 noundef signext %92, i32 noundef signext %96, i32 noundef signext %100, i32 noundef signext %104, i32 noundef signext %108)
  %110 = load i32, ptr %6, align 4, !tbaa !16
  %111 = load i32, ptr %7, align 4, !tbaa !16
  %112 = icmp ult i32 %110, %111
  %113 = zext i1 %112 to i32
  %114 = load i32, ptr %6, align 4, !tbaa !16
  %115 = load i32, ptr %7, align 4, !tbaa !16
  %116 = icmp ugt i32 %114, %115
  %117 = zext i1 %116 to i32
  %118 = load i32, ptr %2, align 4, !tbaa !16
  %119 = load i32, ptr %3, align 4, !tbaa !16
  %120 = icmp ugt i32 %118, %119
  %121 = zext i1 %120 to i32
  %122 = load i64, ptr %8, align 8, !tbaa !11
  %123 = load i64, ptr %9, align 8, !tbaa !11
  %124 = icmp uge i64 %122, %123
  %125 = zext i1 %124 to i32
  %126 = call signext i32 (ptr, ...) @printf(ptr noundef @.str.6, i32 noundef signext %113, i32 noundef signext %117, i32 noundef signext %121, i32 noundef signext %125)
  %127 = load i32, ptr %2, align 4, !tbaa !16
  %128 = sext i32 %127 to i64
  %129 = load i64, ptr %4, align 8, !tbaa !11
  %130 = mul nsw i64 %128, %129
  %131 = load i64, ptr %8, align 8, !tbaa !11
  %132 = load i32, ptr %6, align 4, !tbaa !16
  %133 = zext i32 %132 to i64
  %134 = udiv i64 %131, %133
  %135 = load i64, ptr %4, align 8, !tbaa !11
  %136 = ashr i64 %135, 32
  %137 = trunc i64 %136 to i32
  %138 = call signext i32 (ptr, ...) @printf(ptr noundef @.str.7, i64 noundef %130, i64 noundef %134, i32 noundef signext %137)
  %139 = call i64 @fib(i64 noundef 10)
  %140 = call i64 @fib(i64 noundef 50)
  %141 = call i64 @fib(i64 noundef 90)
  %142 = call signext i32 (ptr, ...) @printf(ptr noundef @.str.8, i64 noundef %139, i64 noundef %140, i64 noundef %141)
  %143 = call i64 @fact(i32 noundef signext 10)
  %144 = call i64 @fact(i32 noundef signext 20)
  %145 = call signext i32 (ptr, ...) @printf(ptr noundef @.str.9, i64 noundef %143, i64 noundef %144)
  %146 = call signext i32 @collatz(i64 noundef 27)
  %147 = call signext i32 @collatz(i64 noundef 97)
  %148 = call signext i32 (ptr, ...) @printf(ptr noundef @.str.10, i32 noundef signext %146, i32 noundef signext %147)
  %149 = call signext i32 @both(i32 noundef signext 1, i32 noundef signext 2)
  %150 = call signext i32 @both(i32 noundef signext 1, i32 noundef signext -2)
  %151 = call signext i32 @either(i32 noundef signext -1, i32 noundef signext 2)
  %152 = call signext i32 @either(i32 noundef signext -1, i32 noundef signext -2)
  %153 = call signext i32 (ptr, ...) @printf(ptr noundef @.str.11, i32 noundef signext %149, i32 noundef signext %150, i32 noundef signext %151, i32 noundef signext %152)
  %154 = call signext i32 @gcd(i32 noundef signext 1071, i32 noundef signext 462)
  %155 = call signext i32 @gcd(i32 noundef signext -294967296, i32 noundef signext 1000000)
  %156 = call signext i32 (ptr, ...) @printf(ptr noundef @.str.12, i32 noundef signext %154, i32 noundef signext %155)
  %157 = load i32, ptr %2, align 4, !tbaa !16
  %158 = icmp slt i32 %157, 0
  br i1 %158, label %159, label %162

159:                                              ; preds = %0
  %160 = load i32, ptr %2, align 4, !tbaa !16
  %161 = sub nsw i32 0, %160
  br label %164

162:                                              ; preds = %0
  %163 = load i32, ptr %2, align 4, !tbaa !16
  br label %164

164:                                              ; preds = %162, %159
  %165 = phi i32 [ %161, %159 ], [ %163, %162 ]
  %166 = load i32, ptr %3, align 4, !tbaa !16
  %167 = icmp slt i32 %166, 0
  br i1 %167, label %168, label %171

168:                                              ; preds = %164
  %169 = load i32, ptr %3, align 4, !tbaa !16
  %170 = sub nsw i32 0, %169
  br label %173

171:                                              ; preds = %164
  %172 = load i32, ptr %3, align 4, !tbaa !16
  br label %173

173:                                              ; preds = %171, %168
  %174 = phi i32 [ %170, %168 ], [ %172, %171 ]
  %175 = call signext i32 (ptr, ...) @printf(ptr noundef @.str.13, i32 noundef signext %165, i32 noundef signext %174)
  %176 = call i64 @fib(i64 noundef 12)
  %177 = srem i64 %176, 256
  %178 = trunc i64 %177 to i32
  call void @llvm.lifetime.end.p0(ptr %9) #3
  call void @llvm.lifetime.end.p0(ptr %8) #3
  call void @llvm.lifetime.end.p0(ptr %7) #3
  call void @llvm.lifetime.end.p0(ptr %6) #3
  call void @llvm.lifetime.end.p0(ptr %5) #3
  call void @llvm.lifetime.end.p0(ptr %4) #3
  call void @llvm.lifetime.end.p0(ptr %3) #3
  call void @llvm.lifetime.end.p0(ptr %2) #3
  ret i32 %178
}

declare dso_local signext i32 @printf(ptr noundef, ...) #2

attributes #0 = { nounwind "no-trapping-math"="true" "stack-protector-buffer-size"="8" "target-cpu"="generic-rv64" "target-features"="+64bit,+d,+f,+i,+m,+zicsr,+zmmul,-a,-b,-c,-e,-experimental-p,-experimental-smpmpmt,-experimental-svukte,-experimental-xqccmt,-experimental-xsfmclic,-experimental-xsfsclic,-experimental-y,-experimental-zibi,-experimental-zicfilp,-experimental-zicfiss,-experimental-zvabd,-experimental-zvbc32e,-experimental-zvdot4a8i,-experimental-zvfbdota32f,-experimental-zvfbfa,-experimental-zvfofp8min,-experimental-zvfqwbdota8f,-experimental-zvfqwdota8f,-experimental-zvfwbdota16bf,-experimental-zvfwdota16bf,-experimental-zvkgs,-experimental-zvqwbdota16i,-experimental-zvqwbdota8i,-experimental-zvqwdota16i,-experimental-zvqwdota8i,-experimental-zvvfmm,-experimental-zvvmm,-experimental-zvvmtls,-experimental-zvvmttls,-experimental-zvzip,-h,-q,-relax,-sdext,-sdtrig,-sha,-shcounterenw,-shgatpa,-shlcofideleg,-shtvala,-shvsatpa,-shvstvala,-shvstvecd,-smaia,-smcdeleg,-smcntrpmf,-smcsrind,-smctr,-smdbltrp,-smepmp,-smmpm,-smnpm,-smrnmi,-smstateen,-ssaia,-ssccfg,-ssccptr,-sscofpmf,-sscounterenw,-sscsrind,-ssctr,-ssdbltrp,-ssnpm,-sspm,-ssqosid,-ssstateen,-ssstrict,-sstc,-sstvala,-sstvecd,-ssu64xl,-supm,-svade,-svadu,-svbare,-svinval,-svnapot,-svpbmt,-svrsw60t59b,-svvptc,-v,-xaifet,-xandesbfhcvt,-xandesperf,-xandesvbfhcvt,-xandesvdot,-xandesvpackfph,-xandesvsinth,-xandesvsintload,-xcheriot,-xcvalu,-xcvbi,-xcvbitmanip,-xcvelw,-xcvmac,-xcvmem,-xcvsimd,-xmipscbop,-xmipscmov,-xmipsexectl,-xmipslsp,-xqccmp,-xqci,-xqcia,-xqciac,-xqcibi,-xqcibm,-xqcicli,-xqcicm,-xqcics,-xqcicsr,-xqciint,-xqciio,-xqcilb,-xqcili,-xqcilia,-xqcilo,-xqcilsm,-xqcisim,-xqcisls,-xqcisync,-xsfcease,-xsfmm128t,-xsfmm16t,-xsfmm32a,-xsfmm32a16f,-xsfmm32a32f,-xsfmm32a8f,-xsfmm32a8i,-xsfmm32t,-xsfmm64a64f,-xsfmm64t,-xsfmmbase,-xsfvcp,-xsfvfbfexp16e,-xsfvfexp16e,-xsfvfexp32e,-xsfvfexpa,-xsfvfexpa64e,-xsfvfnrclipxfqf,-xsfvfwmaccqqq,-xsfvqmaccdod,-xsfvqmaccqoq,-xsifivecdiscarddlone,-xsifivecflushdlone,-xsmtvdot,-xsmtvdotii,-xtheadba,-xtheadbb,-xtheadbs,-xtheadcmo,-xtheadcondmov,-xtheadfmemidx,-xtheadmac,-xtheadmemidx,-xtheadmempair,-xtheadsync,-xtheadvdot,-xventanacondops,-xwchc,-za128rs,-za64rs,-zaamo,-zabha,-zacas,-zalasr,-zalrsc,-zama16b,-zawrs,-zba,-zbb,-zbc,-zbkb,-zbkc,-zbkx,-zbs,-zca,-zcb,-zcd,-zce,-zcf,-zclsd,-zcmop,-zcmp,-zcmt,-zdinx,-zfa,-zfbfmin,-zfh,-zfhmin,-zfinx,-zhinx,-zhinxmin,-zic64b,-zicbom,-zicbop,-zicboz,-ziccamoa,-ziccamoc,-ziccid,-ziccif,-zicclsm,-ziccrse,-zicntr,-zicond,-zifencei,-zihintntl,-zihintpause,-zihpm,-zilsd,-zimop,-zk,-zkn,-zknd,-zkne,-zknh,-zkr,-zks,-zksed,-zksh,-zkt,-ztso,-zvbb,-zvbc,-zve32f,-zve32x,-zve64d,-zve64f,-zve64x,-zvfbfmin,-zvfbfwma,-zvfh,-zvfhmin,-zvkb,-zvkg,-zvkn,-zvknc,-zvkned,-zvkng,-zvknha,-zvknhb,-zvks,-zvksc,-zvksed,-zvksg,-zvksh,-zvkt,-zvl1024b,-zvl128b,-zvl16384b,-zvl2048b,-zvl256b,-zvl32768b,-zvl32b,-zvl4096b,-zvl512b,-zvl64b,-zvl65536b,-zvl8192b" }
attributes #1 = { nocallback nofree nosync nounwind willreturn memory(argmem: readwrite) }
attributes #2 = { "no-trapping-math"="true" "stack-protector-buffer-size"="8" "target-cpu"="generic-rv64" "target-features"="+64bit,+d,+f,+i,+m,+zicsr,+zmmul,-a,-b,-c,-e,-experimental-p,-experimental-smpmpmt,-experimental-svukte,-experimental-xqccmt,-experimental-xsfmclic,-experimental-xsfsclic,-experimental-y,-experimental-zibi,-experimental-zicfilp,-experimental-zicfiss,-experimental-zvabd,-experimental-zvbc32e,-experimental-zvdot4a8i,-experimental-zvfbdota32f,-experimental-zvfbfa,-experimental-zvfofp8min,-experimental-zvfqwbdota8f,-experimental-zvfqwdota8f,-experimental-zvfwbdota16bf,-experimental-zvfwdota16bf,-experimental-zvkgs,-experimental-zvqwbdota16i,-experimental-zvqwbdota8i,-experimental-zvqwdota16i,-experimental-zvqwdota8i,-experimental-zvvfmm,-experimental-zvvmm,-experimental-zvvmtls,-experimental-zvvmttls,-experimental-zvzip,-h,-q,-relax,-sdext,-sdtrig,-sha,-shcounterenw,-shgatpa,-shlcofideleg,-shtvala,-shvsatpa,-shvstvala,-shvstvecd,-smaia,-smcdeleg,-smcntrpmf,-smcsrind,-smctr,-smdbltrp,-smepmp,-smmpm,-smnpm,-smrnmi,-smstateen,-ssaia,-ssccfg,-ssccptr,-sscofpmf,-sscounterenw,-sscsrind,-ssctr,-ssdbltrp,-ssnpm,-sspm,-ssqosid,-ssstateen,-ssstrict,-sstc,-sstvala,-sstvecd,-ssu64xl,-supm,-svade,-svadu,-svbare,-svinval,-svnapot,-svpbmt,-svrsw60t59b,-svvptc,-v,-xaifet,-xandesbfhcvt,-xandesperf,-xandesvbfhcvt,-xandesvdot,-xandesvpackfph,-xandesvsinth,-xandesvsintload,-xcheriot,-xcvalu,-xcvbi,-xcvbitmanip,-xcvelw,-xcvmac,-xcvmem,-xcvsimd,-xmipscbop,-xmipscmov,-xmipsexectl,-xmipslsp,-xqccmp,-xqci,-xqcia,-xqciac,-xqcibi,-xqcibm,-xqcicli,-xqcicm,-xqcics,-xqcicsr,-xqciint,-xqciio,-xqcilb,-xqcili,-xqcilia,-xqcilo,-xqcilsm,-xqcisim,-xqcisls,-xqcisync,-xsfcease,-xsfmm128t,-xsfmm16t,-xsfmm32a,-xsfmm32a16f,-xsfmm32a32f,-xsfmm32a8f,-xsfmm32a8i,-xsfmm32t,-xsfmm64a64f,-xsfmm64t,-xsfmmbase,-xsfvcp,-xsfvfbfexp16e,-xsfvfexp16e,-xsfvfexp32e,-xsfvfexpa,-xsfvfexpa64e,-xsfvfnrclipxfqf,-xsfvfwmaccqqq,-xsfvqmaccdod,-xsfvqmaccqoq,-xsifivecdiscarddlone,-xsifivecflushdlone,-xsmtvdot,-xsmtvdotii,-xtheadba,-xtheadbb,-xtheadbs,-xtheadcmo,-xtheadcondmov,-xtheadfmemidx,-xtheadmac,-xtheadmemidx,-xtheadmempair,-xtheadsync,-xtheadvdot,-xventanacondops,-xwchc,-za128rs,-za64rs,-zaamo,-zabha,-zacas,-zalasr,-zalrsc,-zama16b,-zawrs,-zba,-zbb,-zbc,-zbkb,-zbkc,-zbkx,-zbs,-zca,-zcb,-zcd,-zce,-zcf,-zclsd,-zcmop,-zcmp,-zcmt,-zdinx,-zfa,-zfbfmin,-zfh,-zfhmin,-zfinx,-zhinx,-zhinxmin,-zic64b,-zicbom,-zicbop,-zicboz,-ziccamoa,-ziccamoc,-ziccid,-ziccif,-zicclsm,-ziccrse,-zicntr,-zicond,-zifencei,-zihintntl,-zihintpause,-zihpm,-zilsd,-zimop,-zk,-zkn,-zknd,-zkne,-zknh,-zkr,-zks,-zksed,-zksh,-zkt,-ztso,-zvbb,-zvbc,-zve32f,-zve32x,-zve64d,-zve64f,-zve64x,-zvfbfmin,-zvfbfwma,-zvfh,-zvfhmin,-zvkb,-zvkg,-zvkn,-zvknc,-zvkned,-zvkng,-zvknha,-zvknhb,-zvks,-zvksc,-zvksed,-zvksg,-zvksh,-zvkt,-zvl1024b,-zvl128b,-zvl16384b,-zvl2048b,-zvl256b,-zvl32768b,-zvl32b,-zvl4096b,-zvl512b,-zvl64b,-zvl65536b,-zvl8192b" }
attributes #3 = { nounwind }

!llvm.module.flags = !{!0, !1, !3, !4}
!llvm.ident = !{!5}
!llvm.errno.tbaa = !{!6}

!0 = !{i32 1, !"target-abi", !"lp64d"}
!1 = !{i32 6, !"riscv-isa", !2}
!2 = !{!"rv64i2p1_m2p0_f2p2_d2p2_zicsr2p0_zmmul1p0"}
!3 = !{i32 1, !"Code Model", i32 3}
!4 = !{i32 8, !"SmallDataLimit", i32 0}
!5 = !{!"Homebrew clang version 23.1.4"}
!6 = !{!7, !8, i64 0}
!7 = !{!"__libc_errno", !8, i64 0}
!8 = !{!"int", !9, i64 0}
!9 = !{!"omnipotent char", !10, i64 0}
!10 = !{!"Simple C/C++ TBAA"}
!11 = !{!12, !12, i64 0}
!12 = !{!"long", !9, i64 0}
!13 = distinct !{!13, !14, !15}
!14 = !{!"llvm.loop.mustprogress"}
!15 = !{!"llvm.loop.unroll.disable"}
!16 = !{!8, !8, i64 0}
!17 = distinct !{!17, !14, !15}
!18 = distinct !{!18, !14, !15}
