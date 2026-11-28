; Global variables of every kind the corpus uses, for the data-emission test
; (checkpoint 3 of docs/codegen-roadmap.md). Compared against llc -O0.
target datalayout = "e-m:e-p:64:64-i64:64-i128:128-n32:64-S128"
target triple = "riscv64-unknown-linux-musl"

%struct.pad = type { i8, i32, i16, double }
%struct.packed = type <{ i8, i32 }>
%struct.withptr = type { i32, ptr, [3 x i16] }

; strings: mergeable (unnamed_addr, null-terminated), with an inner nul,
; without unnamed_addr, wide
@.str = private unnamed_addr constant [6 x i8] c"hello\00", align 1
@.str.1 = private unnamed_addr constant [4 x i8] c"a\00b\00", align 1
@.str.2 = private constant [3 x i8] c"hi\00", align 1
@.str.3 = private unnamed_addr constant [8 x i8] c"aligned\00", align 8
@wide = internal unnamed_addr constant [3 x i16] [i16 104, i16 105, i16 0], align 2
@wide32 = internal unnamed_addr constant [2 x i32] [i32 65, i32 0], align 4

; read-only scalars: mergeable (unnamed_addr) or not
@ci = internal constant i32 7, align 4
@cu = internal unnamed_addr constant i32 8, align 4
@cd = internal unnamed_addr constant double 2.500000e+00, align 8
@cf = internal unnamed_addr constant float 1.250000e+00, align 4
@c16 = internal unnamed_addr constant [4 x i32] [i32 1, i32 2, i32 3, i32 4], align 4
@c32 = internal unnamed_addr constant [4 x i64] [i64 1, i64 -1, i64 0, i64 9223372036854775807], align 8
@czero = internal unnamed_addr constant i32 0, align 4
@carr = internal constant [5 x i16] [i16 1, i16 -2, i16 3, i16 -4, i16 5], align 2

; zero-initialized writable data: .bss
@zi = dso_local global i32 0, align 4
@zp = internal global ptr null, align 8
@zarr = dso_local global [100 x i8] zeroinitializer, align 1
@zstruct = internal global %struct.pad zeroinitializer, align 8
@zbig = dso_local global [40 x i32] zeroinitializer, align 16

; initialized writable data
@gi = dso_local global i32 42, align 4
@gneg = dso_local global i64 -5, align 8
@gb = dso_local global i8 -1, align 1
@gs = dso_local global i16 300, align 2
@gbool = internal global i1 true, align 1
@gd = dso_local global double -1.500000e+00, align 8
@gf = dso_local global float 3.000000e+00, align 4
@gpad = dso_local global %struct.pad { i8 1, i32 2, i16 3, double 4.000000e+00 }, align 8
@gpacked = dso_local global %struct.packed <{ i8 9, i32 10 }>, align 1
@garr2 = dso_local global [2 x [3 x i8]] [[3 x i8] c"abc", [3 x i8] c"de\00"], align 1
@hid = hidden global i32 5, align 4

; addresses: in writable and read-only data, with offsets
@ext = external global i32, align 4
@unused_ext = external global i32, align 4
@pext = dso_local global ptr @ext, align 8
@pstr = dso_local global ptr @.str, align 8
@pmid = dso_local global ptr getelementptr inbounds ([6 x i8], ptr @.str, i64 0, i64 3), align 8
@pgi = internal global ptr @gi, align 8
@pfield = dso_local global ptr getelementptr inbounds (%struct.pad, ptr @gpad, i32 0, i32 3), align 8
@pelem = dso_local global ptr getelementptr inbounds ([40 x i32], ptr @zbig, i64 0, i64 7), align 8
@pfun = dso_local global ptr @puts, align 8
@table = internal constant [3 x ptr] [ptr @.str, ptr @.str.2, ptr null], align 8
@mixed = dso_local global %struct.withptr { i32 1, ptr @gi, [3 x i16] [i16 1, i16 2, i16 3] }, align 8
@self = dso_local global ptr @self, align 8

declare i32 @puts(ptr)
declare i32 @unused_fn(i32)

!llvm.module.flags = !{!0}
!0 = !{i32 8, !"SmallDataLimit", i32 0}
