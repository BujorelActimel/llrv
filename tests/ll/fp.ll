; ModuleID = 'tests/ll/c/fp.c'
source_filename = "tests/ll/c/fp.c"
target datalayout = "e-m:e-p:64:64-i64:64-i128:128-n32:64-S128"
target triple = "riscv64-unknown-linux-musl"

@.str = private unnamed_addr constant [18 x i8] c"neg %d %ld %d %d\0A\00", align 1
@.str.1 = private unnamed_addr constant [41 x i8] c"math %.6f %.6f %.6f %.6f %.6f %.6f %.6f\0A\00", align 1
@.str.2 = private unnamed_addr constant [26 x i8] c"trig %.6f %.6f %.6f %.6f\0A\00", align 1
@.str.3 = private unnamed_addr constant [11 x i8] c"abs %d %d\0A\00", align 1
@.str.4 = private unnamed_addr constant [33 x i8] c"d %.6f %.6f %.6f %.6f %.6f %.6f\0A\00", align 1
@.str.5 = private unnamed_addr constant [28 x i8] c"f %.4f %.4f %.4f %.4f %.4f\0A\00", align 1
@.str.6 = private unnamed_addr constant [23 x i8] c"cmp %d%d%d%d%d%d %d%d\0A\00", align 1
@.str.7 = private unnamed_addr constant [50 x i8] c"conv %d %ld %lu %u %.1f %.1f %.1f %.1f %.3f %.3f\0A\00", align 1
@.str.8 = private unnamed_addr constant [15 x i8] c"char %d %d %d\0A\00", align 1

; Function Attrs: nounwind
define dso_local signext i32 @main() #0 {
  %1 = alloca i32, align 4
  %2 = alloca double, align 8
  %3 = alloca double, align 8
  store i32 0, ptr %1, align 4
  call void @arith(double noundef 7.500000e+00, double noundef -2.250000e+00, float noundef 1.500000e+00, float noundef 3.750000e-01)
  call void @cmp(double noundef 1.000000e+00, double noundef 2.000000e+00)
  call void @cmp(double noundef 2.000000e+00, double noundef 2.000000e+00)
  call void @llvm.lifetime.start.p0(ptr %2) #5
  store double 0.000000e+00, ptr %2, align 8, !tbaa !11
  %4 = load double, ptr %2, align 8, !tbaa !11
  %5 = load double, ptr %2, align 8, !tbaa !11
  %6 = fdiv double %4, %5
  store double %6, ptr %2, align 8, !tbaa !11
  %7 = load double, ptr %2, align 8, !tbaa !11
  call void @cmp(double noundef %7, double noundef 1.000000e+00)
  %8 = load double, ptr %2, align 8, !tbaa !11
  call void @cmp(double noundef 1.000000e+00, double noundef %8)
  call void @conv(double noundef 1.234560e+02, i64 noundef -9000000000, i64 noundef -1, i32 noundef signext -1, i32 noundef signext -7, float noundef 2.750000e+00)
  call void @conv(double noundef 8.750000e-01, i64 noundef 1, i64 noundef 1, i32 noundef signext 1, i32 noundef signext 0, float noundef -5.000000e-01)
  call void @llvm.lifetime.start.p0(ptr %3) #5
  store double -7.900000e+00, ptr %3, align 8, !tbaa !11
  %9 = load double, ptr %3, align 8, !tbaa !11
  %10 = fptosi double %9 to i32
  %11 = load double, ptr %3, align 8, !tbaa !11
  %12 = fmul double %11, 1.000000e+09
  %13 = fptosi double %12 to i64
  %14 = load double, ptr %3, align 8, !tbaa !11
  %15 = fptosi double %14 to i32
  %16 = trunc i32 %15 to i8
  %17 = sext i8 %16 to i32
  %18 = load double, ptr %3, align 8, !tbaa !11
  %19 = fmul double %18, 1.000000e+03
  %20 = fptosi double %19 to i32
  %21 = trunc i32 %20 to i16
  %22 = sext i16 %21 to i32
  %23 = call signext i32 (ptr, ...) @printf(ptr noundef @.str, i32 noundef signext %10, i64 noundef %13, i32 noundef signext %17, i32 noundef signext %22)
  %24 = call double @llvm.floor.f64(double -2.500000e+00)
  %25 = call double @llvm.ceil.f64(double -2.500000e+00)
  %26 = call double @llvm.sqrt.f64(double 2.000000e+00)
  %27 = call double @llvm.fabs.f64(double -3.250000e+00)
  %28 = call double @llvm.pow.f64(double 2.000000e+00, double 1.050000e+01)
  %29 = call double @llvm.log.f64(double 1.000000e+01)
  %30 = call double @llvm.exp.f64(double 1.000000e+00)
  %31 = call signext i32 (ptr, ...) @printf(ptr noundef @.str.1, double noundef %24, double noundef %25, double noundef %26, double noundef %27, double noundef %28, double noundef %29, double noundef %30)
  %32 = call double @llvm.sin.f64(double 1.000000e+00)
  %33 = call double @llvm.cos.f64(double 1.000000e+00)
  %34 = call double @llvm.atan2.f64(double 1.000000e+00, double -1.000000e+00)
  %35 = call double @llvm.log10.f64(double 1.000000e+03)
  %36 = call signext i32 (ptr, ...) @printf(ptr noundef @.str.2, double noundef %32, double noundef %33, double noundef %34, double noundef %35)
  %37 = call signext i32 (ptr, ...) @printf(ptr noundef @.str.3, i32 noundef signext 17, i32 noundef signext 17)
  %38 = call double @llvm.sqrt.f64(double 1.440000e+02)
  %39 = fadd double %38, 5.000000e-01
  %40 = fptosi double %39 to i32
  call void @llvm.lifetime.end.p0(ptr %3) #5
  call void @llvm.lifetime.end.p0(ptr %2) #5
  ret i32 %40
}

; Function Attrs: nounwind
define internal void @arith(double noundef %0, double noundef %1, float noundef %2, float noundef %3) #0 {
  %5 = alloca double, align 8
  %6 = alloca double, align 8
  %7 = alloca float, align 4
  %8 = alloca float, align 4
  store double %0, ptr %5, align 8, !tbaa !11
  store double %1, ptr %6, align 8, !tbaa !11
  store float %2, ptr %7, align 4, !tbaa !13
  store float %3, ptr %8, align 4, !tbaa !13
  %9 = load double, ptr %5, align 8, !tbaa !11
  %10 = load double, ptr %6, align 8, !tbaa !11
  %11 = fadd double %9, %10
  %12 = load double, ptr %5, align 8, !tbaa !11
  %13 = load double, ptr %6, align 8, !tbaa !11
  %14 = fsub double %12, %13
  %15 = load double, ptr %5, align 8, !tbaa !11
  %16 = load double, ptr %6, align 8, !tbaa !11
  %17 = fmul double %15, %16
  %18 = load double, ptr %5, align 8, !tbaa !11
  %19 = load double, ptr %6, align 8, !tbaa !11
  %20 = fdiv double %18, %19
  %21 = load double, ptr %5, align 8, !tbaa !11
  %22 = fneg double %21
  %23 = load double, ptr %5, align 8, !tbaa !11
  %24 = load double, ptr %6, align 8, !tbaa !11
  %25 = frem double %23, %24
  %26 = call signext i32 (ptr, ...) @printf(ptr noundef @.str.4, double noundef %11, double noundef %14, double noundef %17, double noundef %20, double noundef %22, double noundef %25)
  %27 = load float, ptr %7, align 4, !tbaa !13
  %28 = load float, ptr %8, align 4, !tbaa !13
  %29 = fadd float %27, %28
  %30 = fpext float %29 to double
  %31 = load float, ptr %7, align 4, !tbaa !13
  %32 = load float, ptr %8, align 4, !tbaa !13
  %33 = fsub float %31, %32
  %34 = fpext float %33 to double
  %35 = load float, ptr %7, align 4, !tbaa !13
  %36 = load float, ptr %8, align 4, !tbaa !13
  %37 = fmul float %35, %36
  %38 = fpext float %37 to double
  %39 = load float, ptr %7, align 4, !tbaa !13
  %40 = load float, ptr %8, align 4, !tbaa !13
  %41 = fdiv float %39, %40
  %42 = fpext float %41 to double
  %43 = load float, ptr %7, align 4, !tbaa !13
  %44 = load float, ptr %8, align 4, !tbaa !13
  %45 = frem float %43, %44
  %46 = fpext float %45 to double
  %47 = call signext i32 (ptr, ...) @printf(ptr noundef @.str.5, double noundef %30, double noundef %34, double noundef %38, double noundef %42, double noundef %46)
  ret void
}

; Function Attrs: nounwind
define internal void @cmp(double noundef %0, double noundef %1) #0 {
  %3 = alloca double, align 8
  %4 = alloca double, align 8
  store double %0, ptr %3, align 8, !tbaa !11
  store double %1, ptr %4, align 8, !tbaa !11
  %5 = load double, ptr %3, align 8, !tbaa !11
  %6 = load double, ptr %4, align 8, !tbaa !11
  %7 = fcmp olt double %5, %6
  %8 = zext i1 %7 to i32
  %9 = load double, ptr %3, align 8, !tbaa !11
  %10 = load double, ptr %4, align 8, !tbaa !11
  %11 = fcmp ole double %9, %10
  %12 = zext i1 %11 to i32
  %13 = load double, ptr %3, align 8, !tbaa !11
  %14 = load double, ptr %4, align 8, !tbaa !11
  %15 = fcmp ogt double %13, %14
  %16 = zext i1 %15 to i32
  %17 = load double, ptr %3, align 8, !tbaa !11
  %18 = load double, ptr %4, align 8, !tbaa !11
  %19 = fcmp oge double %17, %18
  %20 = zext i1 %19 to i32
  %21 = load double, ptr %3, align 8, !tbaa !11
  %22 = load double, ptr %4, align 8, !tbaa !11
  %23 = fcmp oeq double %21, %22
  %24 = zext i1 %23 to i32
  %25 = load double, ptr %3, align 8, !tbaa !11
  %26 = load double, ptr %4, align 8, !tbaa !11
  %27 = fcmp une double %25, %26
  %28 = zext i1 %27 to i32
  %29 = load double, ptr %3, align 8, !tbaa !11
  %30 = load double, ptr %4, align 8, !tbaa !11
  %31 = fcmp olt double %29, %30
  %32 = xor i1 %31, true
  %33 = zext i1 %32 to i32
  %34 = load double, ptr %3, align 8, !tbaa !11
  %35 = load double, ptr %4, align 8, !tbaa !11
  %36 = fcmp oeq double %34, %35
  %37 = xor i1 %36, true
  %38 = zext i1 %37 to i32
  %39 = call signext i32 (ptr, ...) @printf(ptr noundef @.str.6, i32 noundef signext %8, i32 noundef signext %12, i32 noundef signext %16, i32 noundef signext %20, i32 noundef signext %24, i32 noundef signext %28, i32 noundef signext %33, i32 noundef signext %38)
  ret void
}

; Function Attrs: nocallback nofree nosync nounwind willreturn memory(argmem: readwrite)
declare void @llvm.lifetime.start.p0(ptr captures(none)) #1

; Function Attrs: nounwind
define internal void @conv(double noundef %0, i64 noundef %1, i64 noundef %2, i32 noundef signext %3, i32 noundef signext %4, float noundef %5) #0 {
  %7 = alloca double, align 8
  %8 = alloca i64, align 8
  %9 = alloca i64, align 8
  %10 = alloca i32, align 4
  %11 = alloca i32, align 4
  %12 = alloca float, align 4
  store double %0, ptr %7, align 8, !tbaa !11
  store i64 %1, ptr %8, align 8, !tbaa !15
  store i64 %2, ptr %9, align 8, !tbaa !15
  store i32 %3, ptr %10, align 4, !tbaa !17
  store i32 %4, ptr %11, align 4, !tbaa !17
  store float %5, ptr %12, align 4, !tbaa !13
  %13 = load double, ptr %7, align 8, !tbaa !11
  %14 = fptosi double %13 to i32
  %15 = load double, ptr %7, align 8, !tbaa !11
  %16 = fmul double %15, 1.000000e+06
  %17 = fptosi double %16 to i64
  %18 = load double, ptr %7, align 8, !tbaa !11
  %19 = fmul double %18, 1.000000e+09
  %20 = fptoui double %19 to i64
  %21 = load double, ptr %7, align 8, !tbaa !11
  %22 = fmul double %21, 1.000000e+03
  %23 = fptoui double %22 to i32
  %24 = load i64, ptr %8, align 8, !tbaa !15
  %25 = sitofp i64 %24 to double
  %26 = load i64, ptr %9, align 8, !tbaa !15
  %27 = uitofp i64 %26 to double
  %28 = load i32, ptr %10, align 4, !tbaa !17
  %29 = uitofp i32 %28 to double
  %30 = load i32, ptr %11, align 4, !tbaa !17
  %31 = sitofp i32 %30 to double
  %32 = load double, ptr %7, align 8, !tbaa !11
  %33 = fptrunc double %32 to float
  %34 = fpext float %33 to double
  %35 = load float, ptr %12, align 4, !tbaa !13
  %36 = fpext float %35 to double
  %37 = call signext i32 (ptr, ...) @printf(ptr noundef @.str.7, i32 noundef signext %14, i64 noundef %17, i64 noundef %20, i32 noundef signext %23, double noundef %25, double noundef %27, double noundef %29, double noundef %31, double noundef %34, double noundef %36)
  %38 = load double, ptr %7, align 8, !tbaa !11
  %39 = fptosi double %38 to i32
  %40 = trunc i32 %39 to i8
  %41 = sext i8 %40 to i32
  %42 = load double, ptr %7, align 8, !tbaa !11
  %43 = fmul double %42, 1.000000e+01
  %44 = fptoui double %43 to i32
  %45 = trunc i32 %44 to i8
  %46 = zext i8 %45 to i32
  %47 = load double, ptr %7, align 8, !tbaa !11
  %48 = fmul double %47, -1.000000e+02
  %49 = fptosi double %48 to i32
  %50 = trunc i32 %49 to i16
  %51 = sext i16 %50 to i32
  %52 = call signext i32 (ptr, ...) @printf(ptr noundef @.str.8, i32 noundef signext %41, i32 noundef signext %46, i32 noundef signext %51)
  ret void
}

declare dso_local signext i32 @printf(ptr noundef, ...) #2

; Function Attrs: nocallback nocreateundeforpoison nofree nosync nounwind speculatable willreturn memory(none)
declare double @llvm.floor.f64(double) #3

; Function Attrs: nocallback nocreateundeforpoison nofree nosync nounwind speculatable willreturn memory(none)
declare double @llvm.ceil.f64(double) #3

; Function Attrs: nocallback nocreateundeforpoison nofree nosync nounwind speculatable willreturn memory(none)
declare double @llvm.sqrt.f64(double) #3

; Function Attrs: nocallback nocreateundeforpoison nofree nosync nounwind speculatable willreturn memory(none)
declare double @llvm.fabs.f64(double) #3

; Function Attrs: nocallback nocreateundeforpoison nofree nosync nounwind speculatable willreturn memory(none)
declare double @llvm.pow.f64(double, double) #3

; Function Attrs: nocallback nocreateundeforpoison nofree nosync nounwind speculatable willreturn memory(none)
declare double @llvm.log.f64(double) #3

; Function Attrs: nocallback nocreateundeforpoison nofree nosync nounwind speculatable willreturn memory(none)
declare double @llvm.exp.f64(double) #3

; Function Attrs: nocallback nocreateundeforpoison nofree nosync nounwind speculatable willreturn memory(none)
declare double @llvm.sin.f64(double) #3

; Function Attrs: nocallback nocreateundeforpoison nofree nosync nounwind speculatable willreturn memory(none)
declare double @llvm.cos.f64(double) #3

; Function Attrs: nocallback nofree nosync nounwind speculatable willreturn memory(none)
declare double @llvm.atan2.f64(double, double) #4

; Function Attrs: nocallback nocreateundeforpoison nofree nosync nounwind speculatable willreturn memory(none)
declare double @llvm.log10.f64(double) #3

; Function Attrs: nocallback nofree nosync nounwind speculatable willreturn memory(none)
declare i32 @llvm.abs.i32(i32, i1 immarg) #4

; Function Attrs: nocallback nofree nosync nounwind willreturn memory(argmem: readwrite)
declare void @llvm.lifetime.end.p0(ptr captures(none)) #1

attributes #0 = { nounwind "no-trapping-math"="true" "stack-protector-buffer-size"="8" "target-cpu"="generic-rv64" "target-features"="+64bit,+d,+f,+i,+m,+zicsr,+zmmul,-a,-b,-c,-e,-experimental-p,-experimental-smpmpmt,-experimental-svukte,-experimental-xqccmt,-experimental-xsfmclic,-experimental-xsfsclic,-experimental-y,-experimental-zibi,-experimental-zicfilp,-experimental-zicfiss,-experimental-zvabd,-experimental-zvbc32e,-experimental-zvdot4a8i,-experimental-zvfbdota32f,-experimental-zvfbfa,-experimental-zvfofp8min,-experimental-zvfqwbdota8f,-experimental-zvfqwdota8f,-experimental-zvfwbdota16bf,-experimental-zvfwdota16bf,-experimental-zvkgs,-experimental-zvqwbdota16i,-experimental-zvqwbdota8i,-experimental-zvqwdota16i,-experimental-zvqwdota8i,-experimental-zvvfmm,-experimental-zvvmm,-experimental-zvvmtls,-experimental-zvvmttls,-experimental-zvzip,-h,-q,-relax,-sdext,-sdtrig,-sha,-shcounterenw,-shgatpa,-shlcofideleg,-shtvala,-shvsatpa,-shvstvala,-shvstvecd,-smaia,-smcdeleg,-smcntrpmf,-smcsrind,-smctr,-smdbltrp,-smepmp,-smmpm,-smnpm,-smrnmi,-smstateen,-ssaia,-ssccfg,-ssccptr,-sscofpmf,-sscounterenw,-sscsrind,-ssctr,-ssdbltrp,-ssnpm,-sspm,-ssqosid,-ssstateen,-ssstrict,-sstc,-sstvala,-sstvecd,-ssu64xl,-supm,-svade,-svadu,-svbare,-svinval,-svnapot,-svpbmt,-svrsw60t59b,-svvptc,-v,-xaifet,-xandesbfhcvt,-xandesperf,-xandesvbfhcvt,-xandesvdot,-xandesvpackfph,-xandesvsinth,-xandesvsintload,-xcheriot,-xcvalu,-xcvbi,-xcvbitmanip,-xcvelw,-xcvmac,-xcvmem,-xcvsimd,-xmipscbop,-xmipscmov,-xmipsexectl,-xmipslsp,-xqccmp,-xqci,-xqcia,-xqciac,-xqcibi,-xqcibm,-xqcicli,-xqcicm,-xqcics,-xqcicsr,-xqciint,-xqciio,-xqcilb,-xqcili,-xqcilia,-xqcilo,-xqcilsm,-xqcisim,-xqcisls,-xqcisync,-xsfcease,-xsfmm128t,-xsfmm16t,-xsfmm32a,-xsfmm32a16f,-xsfmm32a32f,-xsfmm32a8f,-xsfmm32a8i,-xsfmm32t,-xsfmm64a64f,-xsfmm64t,-xsfmmbase,-xsfvcp,-xsfvfbfexp16e,-xsfvfexp16e,-xsfvfexp32e,-xsfvfexpa,-xsfvfexpa64e,-xsfvfnrclipxfqf,-xsfvfwmaccqqq,-xsfvqmaccdod,-xsfvqmaccqoq,-xsifivecdiscarddlone,-xsifivecflushdlone,-xsmtvdot,-xsmtvdotii,-xtheadba,-xtheadbb,-xtheadbs,-xtheadcmo,-xtheadcondmov,-xtheadfmemidx,-xtheadmac,-xtheadmemidx,-xtheadmempair,-xtheadsync,-xtheadvdot,-xventanacondops,-xwchc,-za128rs,-za64rs,-zaamo,-zabha,-zacas,-zalasr,-zalrsc,-zama16b,-zawrs,-zba,-zbb,-zbc,-zbkb,-zbkc,-zbkx,-zbs,-zca,-zcb,-zcd,-zce,-zcf,-zclsd,-zcmop,-zcmp,-zcmt,-zdinx,-zfa,-zfbfmin,-zfh,-zfhmin,-zfinx,-zhinx,-zhinxmin,-zic64b,-zicbom,-zicbop,-zicboz,-ziccamoa,-ziccamoc,-ziccid,-ziccif,-zicclsm,-ziccrse,-zicntr,-zicond,-zifencei,-zihintntl,-zihintpause,-zihpm,-zilsd,-zimop,-zk,-zkn,-zknd,-zkne,-zknh,-zkr,-zks,-zksed,-zksh,-zkt,-ztso,-zvbb,-zvbc,-zve32f,-zve32x,-zve64d,-zve64f,-zve64x,-zvfbfmin,-zvfbfwma,-zvfh,-zvfhmin,-zvkb,-zvkg,-zvkn,-zvknc,-zvkned,-zvkng,-zvknha,-zvknhb,-zvks,-zvksc,-zvksed,-zvksg,-zvksh,-zvkt,-zvl1024b,-zvl128b,-zvl16384b,-zvl2048b,-zvl256b,-zvl32768b,-zvl32b,-zvl4096b,-zvl512b,-zvl64b,-zvl65536b,-zvl8192b" }
attributes #1 = { nocallback nofree nosync nounwind willreturn memory(argmem: readwrite) }
attributes #2 = { "no-trapping-math"="true" "stack-protector-buffer-size"="8" "target-cpu"="generic-rv64" "target-features"="+64bit,+d,+f,+i,+m,+zicsr,+zmmul,-a,-b,-c,-e,-experimental-p,-experimental-smpmpmt,-experimental-svukte,-experimental-xqccmt,-experimental-xsfmclic,-experimental-xsfsclic,-experimental-y,-experimental-zibi,-experimental-zicfilp,-experimental-zicfiss,-experimental-zvabd,-experimental-zvbc32e,-experimental-zvdot4a8i,-experimental-zvfbdota32f,-experimental-zvfbfa,-experimental-zvfofp8min,-experimental-zvfqwbdota8f,-experimental-zvfqwdota8f,-experimental-zvfwbdota16bf,-experimental-zvfwdota16bf,-experimental-zvkgs,-experimental-zvqwbdota16i,-experimental-zvqwbdota8i,-experimental-zvqwdota16i,-experimental-zvqwdota8i,-experimental-zvvfmm,-experimental-zvvmm,-experimental-zvvmtls,-experimental-zvvmttls,-experimental-zvzip,-h,-q,-relax,-sdext,-sdtrig,-sha,-shcounterenw,-shgatpa,-shlcofideleg,-shtvala,-shvsatpa,-shvstvala,-shvstvecd,-smaia,-smcdeleg,-smcntrpmf,-smcsrind,-smctr,-smdbltrp,-smepmp,-smmpm,-smnpm,-smrnmi,-smstateen,-ssaia,-ssccfg,-ssccptr,-sscofpmf,-sscounterenw,-sscsrind,-ssctr,-ssdbltrp,-ssnpm,-sspm,-ssqosid,-ssstateen,-ssstrict,-sstc,-sstvala,-sstvecd,-ssu64xl,-supm,-svade,-svadu,-svbare,-svinval,-svnapot,-svpbmt,-svrsw60t59b,-svvptc,-v,-xaifet,-xandesbfhcvt,-xandesperf,-xandesvbfhcvt,-xandesvdot,-xandesvpackfph,-xandesvsinth,-xandesvsintload,-xcheriot,-xcvalu,-xcvbi,-xcvbitmanip,-xcvelw,-xcvmac,-xcvmem,-xcvsimd,-xmipscbop,-xmipscmov,-xmipsexectl,-xmipslsp,-xqccmp,-xqci,-xqcia,-xqciac,-xqcibi,-xqcibm,-xqcicli,-xqcicm,-xqcics,-xqcicsr,-xqciint,-xqciio,-xqcilb,-xqcili,-xqcilia,-xqcilo,-xqcilsm,-xqcisim,-xqcisls,-xqcisync,-xsfcease,-xsfmm128t,-xsfmm16t,-xsfmm32a,-xsfmm32a16f,-xsfmm32a32f,-xsfmm32a8f,-xsfmm32a8i,-xsfmm32t,-xsfmm64a64f,-xsfmm64t,-xsfmmbase,-xsfvcp,-xsfvfbfexp16e,-xsfvfexp16e,-xsfvfexp32e,-xsfvfexpa,-xsfvfexpa64e,-xsfvfnrclipxfqf,-xsfvfwmaccqqq,-xsfvqmaccdod,-xsfvqmaccqoq,-xsifivecdiscarddlone,-xsifivecflushdlone,-xsmtvdot,-xsmtvdotii,-xtheadba,-xtheadbb,-xtheadbs,-xtheadcmo,-xtheadcondmov,-xtheadfmemidx,-xtheadmac,-xtheadmemidx,-xtheadmempair,-xtheadsync,-xtheadvdot,-xventanacondops,-xwchc,-za128rs,-za64rs,-zaamo,-zabha,-zacas,-zalasr,-zalrsc,-zama16b,-zawrs,-zba,-zbb,-zbc,-zbkb,-zbkc,-zbkx,-zbs,-zca,-zcb,-zcd,-zce,-zcf,-zclsd,-zcmop,-zcmp,-zcmt,-zdinx,-zfa,-zfbfmin,-zfh,-zfhmin,-zfinx,-zhinx,-zhinxmin,-zic64b,-zicbom,-zicbop,-zicboz,-ziccamoa,-ziccamoc,-ziccid,-ziccif,-zicclsm,-ziccrse,-zicntr,-zicond,-zifencei,-zihintntl,-zihintpause,-zihpm,-zilsd,-zimop,-zk,-zkn,-zknd,-zkne,-zknh,-zkr,-zks,-zksed,-zksh,-zkt,-ztso,-zvbb,-zvbc,-zve32f,-zve32x,-zve64d,-zve64f,-zve64x,-zvfbfmin,-zvfbfwma,-zvfh,-zvfhmin,-zvkb,-zvkg,-zvkn,-zvknc,-zvkned,-zvkng,-zvknha,-zvknhb,-zvks,-zvksc,-zvksed,-zvksg,-zvksh,-zvkt,-zvl1024b,-zvl128b,-zvl16384b,-zvl2048b,-zvl256b,-zvl32768b,-zvl32b,-zvl4096b,-zvl512b,-zvl64b,-zvl65536b,-zvl8192b" }
attributes #3 = { nocallback nocreateundeforpoison nofree nosync nounwind speculatable willreturn memory(none) }
attributes #4 = { nocallback nofree nosync nounwind speculatable willreturn memory(none) }
attributes #5 = { nounwind }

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
!12 = !{!"double", !9, i64 0}
!13 = !{!14, !14, i64 0}
!14 = !{!"float", !9, i64 0}
!15 = !{!16, !16, i64 0}
!16 = !{!"long", !9, i64 0}
!17 = !{!8, !8, i64 0}
