; ModuleID = 'tests/ll/c/arrays.c'
source_filename = "tests/ll/c/arrays.c"
target datalayout = "e-m:e-p:64:64-i64:64-i128:128-n32:64-S128"
target triple = "riscv64-unknown-linux-musl"

%struct.point = type { i8, i32, i64, i16 }
%struct.node = type { i32, ptr }

@.str = private unnamed_addr constant [4 x i8] c"%d \00", align 1
@.str.1 = private unnamed_addr constant [2 x i8] c"\0A\00", align 1
@__const.main.ps = private unnamed_addr constant [3 x { i8, [3 x i8], i32, i64, i16, [6 x i8] }] [{ i8, [3 x i8], i32, i64, i16, [6 x i8] } { i8 97, [3 x i8] zeroinitializer, i32 1, i64 2, i16 3, [6 x i8] zeroinitializer }, { i8, [3 x i8], i32, i64, i16, [6 x i8] } { i8 98, [3 x i8] zeroinitializer, i32 -4, i64 -5, i16 -6, [6 x i8] zeroinitializer }, { i8, [3 x i8], i32, i64, i16, [6 x i8] } { i8 99, [3 x i8] zeroinitializer, i32 7, i64 8, i16 9, [6 x i8] zeroinitializer }], align 8
@.str.2 = private unnamed_addr constant [20 x i8] c"structs %ld %d %ld\0A\00", align 1
@.str.3 = private unnamed_addr constant [15 x i8] c"grid %d %d %d\0A\00", align 1
@__const.main.n3 = private unnamed_addr constant { i32, [4 x i8], ptr } { i32 3, [4 x i8] zeroinitializer, ptr null }, align 8
@.str.4 = private unnamed_addr constant [9 x i8] c"list %d\0A\00", align 1
@.str.5 = private unnamed_addr constant [6 x i8] c"riscv\00", align 1
@.str.6 = private unnamed_addr constant [19 x i8] c"str %s %ld %ld %c\0A\00", align 1
@.str.7 = private unnamed_addr constant [13 x i8] c"hello, world\00", align 1
@.str.8 = private unnamed_addr constant [8 x i8] c"tbl %d\0A\00", align 1
@table = internal global [3 x ptr] [ptr @sq, ptr @neg, ptr @twice], align 8
@.str.9 = private unnamed_addr constant [4 x i8] c"%s \00", align 1
@.str.10 = private unnamed_addr constant [17 x i8] c"\0A%d %d %d %d %d\0A\00", align 1
@.str.11 = private unnamed_addr constant [5 x i8] c"zero\00", align 1
@.str.12 = private unnamed_addr constant [4 x i8] c"one\00", align 1
@.str.13 = private unnamed_addr constant [4 x i8] c"two\00", align 1
@.str.14 = private unnamed_addr constant [6 x i8] c"three\00", align 1
@.str.15 = private unnamed_addr constant [5 x i8] c"four\00", align 1
@.str.16 = private unnamed_addr constant [5 x i8] c"five\00", align 1
@.str.17 = private unnamed_addr constant [5 x i8] c"many\00", align 1

; Function Attrs: nounwind
define dso_local signext i32 @main() #0 {
  %1 = alloca i32, align 4
  %2 = alloca [10 x i32], align 4
  %3 = alloca i32, align 4
  %4 = alloca i32, align 4
  %5 = alloca i32, align 4
  %6 = alloca i32, align 4
  %7 = alloca i32, align 4
  %8 = alloca i32, align 4
  %9 = alloca [3 x %struct.point], align 8
  %10 = alloca i64, align 8
  %11 = alloca ptr, align 8
  %12 = alloca [4 x [5 x i32]], align 4
  %13 = alloca i32, align 4
  %14 = alloca i32, align 4
  %15 = alloca %struct.node, align 8
  %16 = alloca %struct.node, align 8
  %17 = alloca %struct.node, align 8
  %18 = alloca i32, align 4
  %19 = alloca ptr, align 8
  %20 = alloca [32 x i8], align 1
  %21 = alloca i32, align 4
  %22 = alloca i32, align 4
  store i32 0, ptr %1, align 4
  call void @llvm.lifetime.start.p0(ptr %2) #4
  call void @llvm.lifetime.start.p0(ptr %3) #4
  store i32 0, ptr %3, align 4, !tbaa !11
  br label %23

23:                                               ; preds = %35, %0
  %24 = load i32, ptr %3, align 4, !tbaa !11
  %25 = icmp slt i32 %24, 10
  br i1 %25, label %27, label %26

26:                                               ; preds = %23
  call void @llvm.lifetime.end.p0(ptr %3) #4
  br label %38

27:                                               ; preds = %23
  %28 = load i32, ptr %3, align 4, !tbaa !11
  %29 = mul nsw i32 %28, 7
  %30 = add nsw i32 %29, 3
  %31 = srem i32 %30, 10
  %32 = load i32, ptr %3, align 4, !tbaa !11
  %33 = sext i32 %32 to i64
  %34 = getelementptr inbounds [10 x i32], ptr %2, i64 0, i64 %33
  store i32 %31, ptr %34, align 4, !tbaa !11
  br label %35

35:                                               ; preds = %27
  %36 = load i32, ptr %3, align 4, !tbaa !11
  %37 = add nsw i32 %36, 1
  store i32 %37, ptr %3, align 4, !tbaa !11
  br label %23, !llvm.loop !12

38:                                               ; preds = %26
  call void @llvm.lifetime.start.p0(ptr %4) #4
  store i32 0, ptr %4, align 4, !tbaa !11
  br label %39

39:                                               ; preds = %85, %38
  %40 = load i32, ptr %4, align 4, !tbaa !11
  %41 = icmp slt i32 %40, 10
  br i1 %41, label %43, label %42

42:                                               ; preds = %39
  store i32 5, ptr %5, align 4
  call void @llvm.lifetime.end.p0(ptr %4) #4
  br label %88

43:                                               ; preds = %39
  call void @llvm.lifetime.start.p0(ptr %6) #4
  store i32 0, ptr %6, align 4, !tbaa !11
  br label %44

44:                                               ; preds = %81, %43
  %45 = load i32, ptr %6, align 4, !tbaa !11
  %46 = add nsw i32 %45, 1
  %47 = load i32, ptr %4, align 4, !tbaa !11
  %48 = sub nsw i32 10, %47
  %49 = icmp slt i32 %46, %48
  br i1 %49, label %51, label %50

50:                                               ; preds = %44
  store i32 8, ptr %5, align 4
  call void @llvm.lifetime.end.p0(ptr %6) #4
  br label %84

51:                                               ; preds = %44
  %52 = load i32, ptr %6, align 4, !tbaa !11
  %53 = sext i32 %52 to i64
  %54 = getelementptr inbounds [10 x i32], ptr %2, i64 0, i64 %53
  %55 = load i32, ptr %54, align 4, !tbaa !11
  %56 = load i32, ptr %6, align 4, !tbaa !11
  %57 = add nsw i32 %56, 1
  %58 = sext i32 %57 to i64
  %59 = getelementptr inbounds [10 x i32], ptr %2, i64 0, i64 %58
  %60 = load i32, ptr %59, align 4, !tbaa !11
  %61 = icmp sgt i32 %55, %60
  br i1 %61, label %62, label %80

62:                                               ; preds = %51
  call void @llvm.lifetime.start.p0(ptr %7) #4
  %63 = load i32, ptr %6, align 4, !tbaa !11
  %64 = sext i32 %63 to i64
  %65 = getelementptr inbounds [10 x i32], ptr %2, i64 0, i64 %64
  %66 = load i32, ptr %65, align 4, !tbaa !11
  store i32 %66, ptr %7, align 4, !tbaa !11
  %67 = load i32, ptr %6, align 4, !tbaa !11
  %68 = add nsw i32 %67, 1
  %69 = sext i32 %68 to i64
  %70 = getelementptr inbounds [10 x i32], ptr %2, i64 0, i64 %69
  %71 = load i32, ptr %70, align 4, !tbaa !11
  %72 = load i32, ptr %6, align 4, !tbaa !11
  %73 = sext i32 %72 to i64
  %74 = getelementptr inbounds [10 x i32], ptr %2, i64 0, i64 %73
  store i32 %71, ptr %74, align 4, !tbaa !11
  %75 = load i32, ptr %7, align 4, !tbaa !11
  %76 = load i32, ptr %6, align 4, !tbaa !11
  %77 = add nsw i32 %76, 1
  %78 = sext i32 %77 to i64
  %79 = getelementptr inbounds [10 x i32], ptr %2, i64 0, i64 %78
  store i32 %75, ptr %79, align 4, !tbaa !11
  call void @llvm.lifetime.end.p0(ptr %7) #4
  br label %80

80:                                               ; preds = %62, %51
  br label %81

81:                                               ; preds = %80
  %82 = load i32, ptr %6, align 4, !tbaa !11
  %83 = add nsw i32 %82, 1
  store i32 %83, ptr %6, align 4, !tbaa !11
  br label %44, !llvm.loop !15

84:                                               ; preds = %50
  br label %85

85:                                               ; preds = %84
  %86 = load i32, ptr %4, align 4, !tbaa !11
  %87 = add nsw i32 %86, 1
  store i32 %87, ptr %4, align 4, !tbaa !11
  br label %39, !llvm.loop !16

88:                                               ; preds = %42
  call void @llvm.lifetime.start.p0(ptr %8) #4
  store i32 0, ptr %8, align 4, !tbaa !11
  br label %89

89:                                               ; preds = %99, %88
  %90 = load i32, ptr %8, align 4, !tbaa !11
  %91 = icmp slt i32 %90, 10
  br i1 %91, label %93, label %92

92:                                               ; preds = %89
  store i32 11, ptr %5, align 4
  call void @llvm.lifetime.end.p0(ptr %8) #4
  br label %102

93:                                               ; preds = %89
  %94 = load i32, ptr %8, align 4, !tbaa !11
  %95 = sext i32 %94 to i64
  %96 = getelementptr inbounds [10 x i32], ptr %2, i64 0, i64 %95
  %97 = load i32, ptr %96, align 4, !tbaa !11
  %98 = call signext i32 (ptr, ...) @printf(ptr noundef @.str, i32 noundef signext %97)
  br label %99

99:                                               ; preds = %93
  %100 = load i32, ptr %8, align 4, !tbaa !11
  %101 = add nsw i32 %100, 1
  store i32 %101, ptr %8, align 4, !tbaa !11
  br label %89, !llvm.loop !17

102:                                              ; preds = %92
  %103 = call signext i32 (ptr, ...) @printf(ptr noundef @.str.1)
  call void @llvm.lifetime.start.p0(ptr %9) #4
  call void @llvm.memcpy.p0.p0.i64(ptr align 8 %9, ptr align 8 @__const.main.ps, i64 72, i1 false)
  call void @llvm.lifetime.start.p0(ptr %10) #4
  store i64 0, ptr %10, align 8, !tbaa !18
  call void @llvm.lifetime.start.p0(ptr %11) #4
  %104 = getelementptr inbounds [3 x %struct.point], ptr %9, i64 0, i64 0
  store ptr %104, ptr %11, align 8, !tbaa !20
  br label %105

105:                                              ; preds = %134, %102
  %106 = load ptr, ptr %11, align 8, !tbaa !20
  %107 = getelementptr inbounds [3 x %struct.point], ptr %9, i64 0, i64 0
  %108 = getelementptr inbounds %struct.point, ptr %107, i64 3
  %109 = icmp ult ptr %106, %108
  br i1 %109, label %111, label %110

110:                                              ; preds = %105
  store i32 14, ptr %5, align 4
  call void @llvm.lifetime.end.p0(ptr %11) #4
  br label %137

111:                                              ; preds = %105
  %112 = load ptr, ptr %11, align 8, !tbaa !20
  %113 = getelementptr inbounds nuw %struct.point, ptr %112, i32 0, i32 1
  %114 = load i32, ptr %113, align 4, !tbaa !23
  %115 = mul nsw i32 %114, 100
  %116 = sext i32 %115 to i64
  %117 = load ptr, ptr %11, align 8, !tbaa !20
  %118 = getelementptr inbounds nuw %struct.point, ptr %117, i32 0, i32 2
  %119 = load i64, ptr %118, align 8, !tbaa !26
  %120 = mul nsw i64 %119, 10
  %121 = add nsw i64 %116, %120
  %122 = load ptr, ptr %11, align 8, !tbaa !20
  %123 = getelementptr inbounds nuw %struct.point, ptr %122, i32 0, i32 3
  %124 = load i16, ptr %123, align 8, !tbaa !27
  %125 = sext i16 %124 to i64
  %126 = add nsw i64 %121, %125
  %127 = load ptr, ptr %11, align 8, !tbaa !20
  %128 = getelementptr inbounds nuw %struct.point, ptr %127, i32 0, i32 0
  %129 = load i8, ptr %128, align 8, !tbaa !28
  %130 = zext i8 %129 to i64
  %131 = add nsw i64 %126, %130
  %132 = load i64, ptr %10, align 8, !tbaa !18
  %133 = add nsw i64 %132, %131
  store i64 %133, ptr %10, align 8, !tbaa !18
  br label %134

134:                                              ; preds = %111
  %135 = load ptr, ptr %11, align 8, !tbaa !20
  %136 = getelementptr inbounds nuw %struct.point, ptr %135, i32 1
  store ptr %136, ptr %11, align 8, !tbaa !20
  br label %105, !llvm.loop !29

137:                                              ; preds = %110
  %138 = load i64, ptr %10, align 8, !tbaa !18
  %139 = getelementptr inbounds [3 x %struct.point], ptr %9, i64 0, i64 1
  %140 = getelementptr inbounds nuw %struct.point, ptr %139, i32 0, i32 1
  %141 = load i32, ptr %140, align 4, !tbaa !23
  %142 = getelementptr inbounds [3 x %struct.point], ptr %9, i64 0, i64 2
  %143 = getelementptr inbounds nuw %struct.point, ptr %142, i32 0, i32 3
  %144 = getelementptr inbounds [3 x %struct.point], ptr %9, i64 0, i64 0
  %145 = ptrtoint ptr %143 to i64
  %146 = ptrtoint ptr %144 to i64
  %147 = sub i64 %145, %146
  %148 = call signext i32 (ptr, ...) @printf(ptr noundef @.str.2, i64 noundef %138, i32 noundef signext %141, i64 noundef %147)
  call void @llvm.lifetime.start.p0(ptr %12) #4
  call void @llvm.lifetime.start.p0(ptr %13) #4
  store i32 0, ptr %13, align 4, !tbaa !11
  br label %149

149:                                              ; preds = %173, %137
  %150 = load i32, ptr %13, align 4, !tbaa !11
  %151 = icmp slt i32 %150, 4
  br i1 %151, label %153, label %152

152:                                              ; preds = %149
  store i32 17, ptr %5, align 4
  call void @llvm.lifetime.end.p0(ptr %13) #4
  br label %176

153:                                              ; preds = %149
  call void @llvm.lifetime.start.p0(ptr %14) #4
  store i32 0, ptr %14, align 4, !tbaa !11
  br label %154

154:                                              ; preds = %169, %153
  %155 = load i32, ptr %14, align 4, !tbaa !11
  %156 = icmp slt i32 %155, 5
  br i1 %156, label %158, label %157

157:                                              ; preds = %154
  store i32 20, ptr %5, align 4
  call void @llvm.lifetime.end.p0(ptr %14) #4
  br label %172

158:                                              ; preds = %154
  %159 = load i32, ptr %13, align 4, !tbaa !11
  %160 = mul nsw i32 %159, 10
  %161 = load i32, ptr %14, align 4, !tbaa !11
  %162 = add nsw i32 %160, %161
  %163 = load i32, ptr %13, align 4, !tbaa !11
  %164 = sext i32 %163 to i64
  %165 = getelementptr inbounds [4 x [5 x i32]], ptr %12, i64 0, i64 %164
  %166 = load i32, ptr %14, align 4, !tbaa !11
  %167 = sext i32 %166 to i64
  %168 = getelementptr inbounds [5 x i32], ptr %165, i64 0, i64 %167
  store i32 %162, ptr %168, align 4, !tbaa !11
  br label %169

169:                                              ; preds = %158
  %170 = load i32, ptr %14, align 4, !tbaa !11
  %171 = add nsw i32 %170, 1
  store i32 %171, ptr %14, align 4, !tbaa !11
  br label %154, !llvm.loop !30

172:                                              ; preds = %157
  br label %173

173:                                              ; preds = %172
  %174 = load i32, ptr %13, align 4, !tbaa !11
  %175 = add nsw i32 %174, 1
  store i32 %175, ptr %13, align 4, !tbaa !11
  br label %149, !llvm.loop !31

176:                                              ; preds = %152
  %177 = getelementptr inbounds [4 x [5 x i32]], ptr %12, i64 0, i64 3
  %178 = getelementptr inbounds [5 x i32], ptr %177, i64 0, i64 4
  %179 = load i32, ptr %178, align 4, !tbaa !11
  %180 = getelementptr inbounds [4 x [5 x i32]], ptr %12, i64 0, i64 2
  %181 = getelementptr inbounds [5 x i32], ptr %180, i64 0, i64 0
  %182 = load i32, ptr %181, align 4, !tbaa !11
  %183 = getelementptr inbounds [4 x [5 x i32]], ptr %12, i64 0, i64 0
  %184 = getelementptr inbounds [5 x i32], ptr %183, i64 0, i64 0
  %185 = getelementptr inbounds i32, ptr %184, i64 13
  %186 = load i32, ptr %185, align 4, !tbaa !11
  %187 = call signext i32 (ptr, ...) @printf(ptr noundef @.str.3, i32 noundef signext %179, i32 noundef signext %182, i32 noundef signext %186)
  call void @llvm.lifetime.start.p0(ptr %15) #4
  call void @llvm.memcpy.p0.p0.i64(ptr align 8 %15, ptr align 8 @__const.main.n3, i64 16, i1 false)
  call void @llvm.lifetime.start.p0(ptr %16) #4
  %188 = getelementptr inbounds nuw %struct.node, ptr %16, i32 0, i32 0
  store i32 2, ptr %188, align 8, !tbaa !32
  %189 = getelementptr i8, ptr %16, i64 4
  call void @llvm.memset.p0.i64(ptr align 4 %189, i8 0, i64 4, i1 false)
  %190 = getelementptr inbounds nuw %struct.node, ptr %16, i32 0, i32 1
  store ptr %15, ptr %190, align 8, !tbaa !35
  call void @llvm.lifetime.start.p0(ptr %17) #4
  %191 = getelementptr inbounds nuw %struct.node, ptr %17, i32 0, i32 0
  store i32 1, ptr %191, align 8, !tbaa !32
  %192 = getelementptr i8, ptr %17, i64 4
  call void @llvm.memset.p0.i64(ptr align 4 %192, i8 0, i64 4, i1 false)
  %193 = getelementptr inbounds nuw %struct.node, ptr %17, i32 0, i32 1
  store ptr %16, ptr %193, align 8, !tbaa !35
  call void @llvm.lifetime.start.p0(ptr %18) #4
  store i32 0, ptr %18, align 4, !tbaa !11
  call void @llvm.lifetime.start.p0(ptr %19) #4
  store ptr %17, ptr %19, align 8, !tbaa !36
  br label %194

194:                                              ; preds = %205, %176
  %195 = load ptr, ptr %19, align 8, !tbaa !36
  %196 = icmp ne ptr %195, null
  br i1 %196, label %198, label %197

197:                                              ; preds = %194
  store i32 23, ptr %5, align 4
  call void @llvm.lifetime.end.p0(ptr %19) #4
  br label %209

198:                                              ; preds = %194
  %199 = load i32, ptr %18, align 4, !tbaa !11
  %200 = mul nsw i32 %199, 10
  %201 = load ptr, ptr %19, align 8, !tbaa !36
  %202 = getelementptr inbounds nuw %struct.node, ptr %201, i32 0, i32 0
  %203 = load i32, ptr %202, align 8, !tbaa !32
  %204 = add nsw i32 %200, %203
  store i32 %204, ptr %18, align 4, !tbaa !11
  br label %205

205:                                              ; preds = %198
  %206 = load ptr, ptr %19, align 8, !tbaa !36
  %207 = getelementptr inbounds nuw %struct.node, ptr %206, i32 0, i32 1
  %208 = load ptr, ptr %207, align 8, !tbaa !35
  store ptr %208, ptr %19, align 8, !tbaa !36
  br label %194, !llvm.loop !37

209:                                              ; preds = %197
  %210 = load i32, ptr %18, align 4, !tbaa !11
  %211 = call signext i32 (ptr, ...) @printf(ptr noundef @.str.4, i32 noundef signext %210)
  call void @llvm.lifetime.start.p0(ptr %20) #4
  %212 = getelementptr inbounds [32 x i8], ptr %20, i64 0, i64 0
  %213 = call ptr @strcpy(ptr noundef %212, ptr noundef @.str.5) #4
  %214 = getelementptr inbounds [32 x i8], ptr %20, i64 0, i64 0
  store i8 82, ptr %214, align 1, !tbaa !38
  %215 = getelementptr inbounds [32 x i8], ptr %20, i64 0, i64 0
  %216 = getelementptr inbounds [32 x i8], ptr %20, i64 0, i64 0
  %217 = call i64 @mylen(ptr noundef %216)
  %218 = call i64 @mylen(ptr noundef @.str.7)
  %219 = getelementptr inbounds [32 x i8], ptr %20, i64 0, i64 4
  %220 = load i8, ptr %219, align 1, !tbaa !38
  %221 = zext i8 %220 to i32
  %222 = call signext i32 (ptr, ...) @printf(ptr noundef @.str.6, ptr noundef %215, i64 noundef %217, i64 noundef %218, i32 noundef signext %221)
  call void @llvm.lifetime.start.p0(ptr %21) #4
  store i32 0, ptr %21, align 4, !tbaa !11
  br label %223

223:                                              ; preds = %236, %209
  %224 = load i32, ptr %21, align 4, !tbaa !11
  %225 = icmp slt i32 %224, 3
  br i1 %225, label %227, label %226

226:                                              ; preds = %223
  store i32 26, ptr %5, align 4
  call void @llvm.lifetime.end.p0(ptr %21) #4
  br label %239

227:                                              ; preds = %223
  %228 = load i32, ptr %21, align 4, !tbaa !11
  %229 = sext i32 %228 to i64
  %230 = getelementptr inbounds [3 x ptr], ptr @table, i64 0, i64 %229
  %231 = load ptr, ptr %230, align 8, !tbaa !39
  %232 = load i32, ptr %21, align 4, !tbaa !11
  %233 = add nsw i32 %232, 5
  %234 = call signext i32 %231(i32 noundef signext %233)
  %235 = call signext i32 (ptr, ...) @printf(ptr noundef @.str.8, i32 noundef signext %234)
  br label %236

236:                                              ; preds = %227
  %237 = load i32, ptr %21, align 4, !tbaa !11
  %238 = add nsw i32 %237, 1
  store i32 %238, ptr %21, align 4, !tbaa !11
  br label %223, !llvm.loop !40

239:                                              ; preds = %226
  call void @llvm.lifetime.start.p0(ptr %22) #4
  store i32 -1, ptr %22, align 4, !tbaa !11
  br label %240

240:                                              ; preds = %248, %239
  %241 = load i32, ptr %22, align 4, !tbaa !11
  %242 = icmp slt i32 %241, 8
  br i1 %242, label %244, label %243

243:                                              ; preds = %240
  store i32 29, ptr %5, align 4
  call void @llvm.lifetime.end.p0(ptr %22) #4
  br label %251

244:                                              ; preds = %240
  %245 = load i32, ptr %22, align 4, !tbaa !11
  %246 = call ptr @name(i32 noundef signext %245)
  %247 = call signext i32 (ptr, ...) @printf(ptr noundef @.str.9, ptr noundef %246)
  br label %248

248:                                              ; preds = %244
  %249 = load i32, ptr %22, align 4, !tbaa !11
  %250 = add nsw i32 %249, 2
  store i32 %250, ptr %22, align 4, !tbaa !11
  br label %240, !llvm.loop !41

251:                                              ; preds = %243
  %252 = call signext i32 @sparse(i64 noundef 7)
  %253 = call signext i32 @sparse(i64 noundef -1000000)
  %254 = call signext i32 @sparse(i64 noundef 1099511627776)
  %255 = call signext i32 @sparse(i64 noundef 99999)
  %256 = call signext i32 @sparse(i64 noundef 8)
  %257 = call signext i32 (ptr, ...) @printf(ptr noundef @.str.10, i32 noundef signext %252, i32 noundef signext %253, i32 noundef signext %254, i32 noundef signext %255, i32 noundef signext %256)
  %258 = getelementptr inbounds [10 x i32], ptr %2, i64 0, i64 9
  %259 = load i32, ptr %258, align 4, !tbaa !11
  store i32 %259, ptr %1, align 4
  store i32 1, ptr %5, align 4
  call void @llvm.lifetime.end.p0(ptr %20) #4
  call void @llvm.lifetime.end.p0(ptr %18) #4
  call void @llvm.lifetime.end.p0(ptr %17) #4
  call void @llvm.lifetime.end.p0(ptr %16) #4
  call void @llvm.lifetime.end.p0(ptr %15) #4
  call void @llvm.lifetime.end.p0(ptr %12) #4
  call void @llvm.lifetime.end.p0(ptr %10) #4
  call void @llvm.lifetime.end.p0(ptr %9) #4
  call void @llvm.lifetime.end.p0(ptr %2) #4
  %260 = load i32, ptr %1, align 4
  ret i32 %260
}

; Function Attrs: nocallback nofree nosync nounwind willreturn memory(argmem: readwrite)
declare void @llvm.lifetime.start.p0(ptr captures(none)) #1

; Function Attrs: nocallback nofree nosync nounwind willreturn memory(argmem: readwrite)
declare void @llvm.lifetime.end.p0(ptr captures(none)) #1

declare dso_local signext i32 @printf(ptr noundef, ...) #2

; Function Attrs: nocallback nofree nosync nounwind willreturn memory(argmem: readwrite)
declare void @llvm.memcpy.p0.p0.i64(ptr noalias writeonly captures(none), ptr noalias readonly captures(none), i64, i1 immarg) #1

; Function Attrs: nocallback nofree nosync nounwind willreturn memory(argmem: write)
declare void @llvm.memset.p0.i64(ptr writeonly captures(none), i8, i64, i1 immarg) #3

; Function Attrs: nounwind
declare dso_local ptr @strcpy(ptr noundef, ptr noundef) #0

; Function Attrs: nounwind
define internal i64 @mylen(ptr noundef %0) #0 {
  %2 = alloca ptr, align 8
  %3 = alloca ptr, align 8
  store ptr %0, ptr %2, align 8, !tbaa !42
  call void @llvm.lifetime.start.p0(ptr %3) #4
  %4 = load ptr, ptr %2, align 8, !tbaa !42
  store ptr %4, ptr %3, align 8, !tbaa !42
  br label %5

5:                                                ; preds = %9, %1
  %6 = load ptr, ptr %3, align 8, !tbaa !42
  %7 = load i8, ptr %6, align 1, !tbaa !38
  %8 = icmp ne i8 %7, 0
  br i1 %8, label %9, label %12

9:                                                ; preds = %5
  %10 = load ptr, ptr %3, align 8, !tbaa !42
  %11 = getelementptr inbounds nuw i8, ptr %10, i32 1
  store ptr %11, ptr %3, align 8, !tbaa !42
  br label %5, !llvm.loop !44

12:                                               ; preds = %5
  %13 = load ptr, ptr %3, align 8, !tbaa !42
  %14 = load ptr, ptr %2, align 8, !tbaa !42
  %15 = ptrtoint ptr %13 to i64
  %16 = ptrtoint ptr %14 to i64
  %17 = sub i64 %15, %16
  call void @llvm.lifetime.end.p0(ptr %3) #4
  ret i64 %17
}

; Function Attrs: nounwind
define internal ptr @name(i32 noundef signext %0) #0 {
  %2 = alloca ptr, align 8
  %3 = alloca i32, align 4
  store i32 %0, ptr %3, align 4, !tbaa !11
  %4 = load i32, ptr %3, align 4, !tbaa !11
  switch i32 %4, label %11 [
    i32 0, label %5
    i32 1, label %6
    i32 2, label %7
    i32 3, label %8
    i32 4, label %9
    i32 5, label %10
  ]

5:                                                ; preds = %1
  store ptr @.str.11, ptr %2, align 8
  br label %12

6:                                                ; preds = %1
  store ptr @.str.12, ptr %2, align 8
  br label %12

7:                                                ; preds = %1
  store ptr @.str.13, ptr %2, align 8
  br label %12

8:                                                ; preds = %1
  store ptr @.str.14, ptr %2, align 8
  br label %12

9:                                                ; preds = %1
  store ptr @.str.15, ptr %2, align 8
  br label %12

10:                                               ; preds = %1
  store ptr @.str.16, ptr %2, align 8
  br label %12

11:                                               ; preds = %1
  store ptr @.str.17, ptr %2, align 8
  br label %12

12:                                               ; preds = %11, %10, %9, %8, %7, %6, %5
  %13 = load ptr, ptr %2, align 8
  ret ptr %13
}

; Function Attrs: nounwind
define internal signext i32 @sparse(i64 noundef %0) #0 {
  %2 = alloca i32, align 4
  %3 = alloca i64, align 8
  store i64 %0, ptr %3, align 8, !tbaa !18
  %4 = load i64, ptr %3, align 8, !tbaa !18
  switch i64 %4, label %9 [
    i64 -1000000, label %5
    i64 7, label %6
    i64 1099511627776, label %7
    i64 99999, label %8
  ]

5:                                                ; preds = %1
  store i32 1, ptr %2, align 4
  br label %10

6:                                                ; preds = %1
  store i32 2, ptr %2, align 4
  br label %10

7:                                                ; preds = %1
  store i32 3, ptr %2, align 4
  br label %10

8:                                                ; preds = %1
  store i32 4, ptr %2, align 4
  br label %10

9:                                                ; preds = %1
  store i32 0, ptr %2, align 4
  br label %10

10:                                               ; preds = %9, %8, %7, %6, %5
  %11 = load i32, ptr %2, align 4
  ret i32 %11
}

; Function Attrs: nounwind
define internal signext i32 @sq(i32 noundef signext %0) #0 {
  %2 = alloca i32, align 4
  store i32 %0, ptr %2, align 4, !tbaa !11
  %3 = load i32, ptr %2, align 4, !tbaa !11
  %4 = load i32, ptr %2, align 4, !tbaa !11
  %5 = mul nsw i32 %3, %4
  ret i32 %5
}

; Function Attrs: nounwind
define internal signext i32 @neg(i32 noundef signext %0) #0 {
  %2 = alloca i32, align 4
  store i32 %0, ptr %2, align 4, !tbaa !11
  %3 = load i32, ptr %2, align 4, !tbaa !11
  %4 = sub nsw i32 0, %3
  ret i32 %4
}

; Function Attrs: nounwind
define internal signext i32 @twice(i32 noundef signext %0) #0 {
  %2 = alloca i32, align 4
  store i32 %0, ptr %2, align 4, !tbaa !11
  %3 = load i32, ptr %2, align 4, !tbaa !11
  %4 = mul nsw i32 2, %3
  ret i32 %4
}

attributes #0 = { nounwind "no-trapping-math"="true" "stack-protector-buffer-size"="8" "target-cpu"="generic-rv64" "target-features"="+64bit,+d,+f,+i,+m,+zicsr,+zmmul,-a,-b,-c,-e,-experimental-p,-experimental-smpmpmt,-experimental-svukte,-experimental-xqccmt,-experimental-xsfmclic,-experimental-xsfsclic,-experimental-y,-experimental-zibi,-experimental-zicfilp,-experimental-zicfiss,-experimental-zvabd,-experimental-zvbc32e,-experimental-zvdot4a8i,-experimental-zvfbdota32f,-experimental-zvfbfa,-experimental-zvfofp8min,-experimental-zvfqwbdota8f,-experimental-zvfqwdota8f,-experimental-zvfwbdota16bf,-experimental-zvfwdota16bf,-experimental-zvkgs,-experimental-zvqwbdota16i,-experimental-zvqwbdota8i,-experimental-zvqwdota16i,-experimental-zvqwdota8i,-experimental-zvvfmm,-experimental-zvvmm,-experimental-zvvmtls,-experimental-zvvmttls,-experimental-zvzip,-h,-q,-relax,-sdext,-sdtrig,-sha,-shcounterenw,-shgatpa,-shlcofideleg,-shtvala,-shvsatpa,-shvstvala,-shvstvecd,-smaia,-smcdeleg,-smcntrpmf,-smcsrind,-smctr,-smdbltrp,-smepmp,-smmpm,-smnpm,-smrnmi,-smstateen,-ssaia,-ssccfg,-ssccptr,-sscofpmf,-sscounterenw,-sscsrind,-ssctr,-ssdbltrp,-ssnpm,-sspm,-ssqosid,-ssstateen,-ssstrict,-sstc,-sstvala,-sstvecd,-ssu64xl,-supm,-svade,-svadu,-svbare,-svinval,-svnapot,-svpbmt,-svrsw60t59b,-svvptc,-v,-xaifet,-xandesbfhcvt,-xandesperf,-xandesvbfhcvt,-xandesvdot,-xandesvpackfph,-xandesvsinth,-xandesvsintload,-xcheriot,-xcvalu,-xcvbi,-xcvbitmanip,-xcvelw,-xcvmac,-xcvmem,-xcvsimd,-xmipscbop,-xmipscmov,-xmipsexectl,-xmipslsp,-xqccmp,-xqci,-xqcia,-xqciac,-xqcibi,-xqcibm,-xqcicli,-xqcicm,-xqcics,-xqcicsr,-xqciint,-xqciio,-xqcilb,-xqcili,-xqcilia,-xqcilo,-xqcilsm,-xqcisim,-xqcisls,-xqcisync,-xsfcease,-xsfmm128t,-xsfmm16t,-xsfmm32a,-xsfmm32a16f,-xsfmm32a32f,-xsfmm32a8f,-xsfmm32a8i,-xsfmm32t,-xsfmm64a64f,-xsfmm64t,-xsfmmbase,-xsfvcp,-xsfvfbfexp16e,-xsfvfexp16e,-xsfvfexp32e,-xsfvfexpa,-xsfvfexpa64e,-xsfvfnrclipxfqf,-xsfvfwmaccqqq,-xsfvqmaccdod,-xsfvqmaccqoq,-xsifivecdiscarddlone,-xsifivecflushdlone,-xsmtvdot,-xsmtvdotii,-xtheadba,-xtheadbb,-xtheadbs,-xtheadcmo,-xtheadcondmov,-xtheadfmemidx,-xtheadmac,-xtheadmemidx,-xtheadmempair,-xtheadsync,-xtheadvdot,-xventanacondops,-xwchc,-za128rs,-za64rs,-zaamo,-zabha,-zacas,-zalasr,-zalrsc,-zama16b,-zawrs,-zba,-zbb,-zbc,-zbkb,-zbkc,-zbkx,-zbs,-zca,-zcb,-zcd,-zce,-zcf,-zclsd,-zcmop,-zcmp,-zcmt,-zdinx,-zfa,-zfbfmin,-zfh,-zfhmin,-zfinx,-zhinx,-zhinxmin,-zic64b,-zicbom,-zicbop,-zicboz,-ziccamoa,-ziccamoc,-ziccid,-ziccif,-zicclsm,-ziccrse,-zicntr,-zicond,-zifencei,-zihintntl,-zihintpause,-zihpm,-zilsd,-zimop,-zk,-zkn,-zknd,-zkne,-zknh,-zkr,-zks,-zksed,-zksh,-zkt,-ztso,-zvbb,-zvbc,-zve32f,-zve32x,-zve64d,-zve64f,-zve64x,-zvfbfmin,-zvfbfwma,-zvfh,-zvfhmin,-zvkb,-zvkg,-zvkn,-zvknc,-zvkned,-zvkng,-zvknha,-zvknhb,-zvks,-zvksc,-zvksed,-zvksg,-zvksh,-zvkt,-zvl1024b,-zvl128b,-zvl16384b,-zvl2048b,-zvl256b,-zvl32768b,-zvl32b,-zvl4096b,-zvl512b,-zvl64b,-zvl65536b,-zvl8192b" }
attributes #1 = { nocallback nofree nosync nounwind willreturn memory(argmem: readwrite) }
attributes #2 = { "no-trapping-math"="true" "stack-protector-buffer-size"="8" "target-cpu"="generic-rv64" "target-features"="+64bit,+d,+f,+i,+m,+zicsr,+zmmul,-a,-b,-c,-e,-experimental-p,-experimental-smpmpmt,-experimental-svukte,-experimental-xqccmt,-experimental-xsfmclic,-experimental-xsfsclic,-experimental-y,-experimental-zibi,-experimental-zicfilp,-experimental-zicfiss,-experimental-zvabd,-experimental-zvbc32e,-experimental-zvdot4a8i,-experimental-zvfbdota32f,-experimental-zvfbfa,-experimental-zvfofp8min,-experimental-zvfqwbdota8f,-experimental-zvfqwdota8f,-experimental-zvfwbdota16bf,-experimental-zvfwdota16bf,-experimental-zvkgs,-experimental-zvqwbdota16i,-experimental-zvqwbdota8i,-experimental-zvqwdota16i,-experimental-zvqwdota8i,-experimental-zvvfmm,-experimental-zvvmm,-experimental-zvvmtls,-experimental-zvvmttls,-experimental-zvzip,-h,-q,-relax,-sdext,-sdtrig,-sha,-shcounterenw,-shgatpa,-shlcofideleg,-shtvala,-shvsatpa,-shvstvala,-shvstvecd,-smaia,-smcdeleg,-smcntrpmf,-smcsrind,-smctr,-smdbltrp,-smepmp,-smmpm,-smnpm,-smrnmi,-smstateen,-ssaia,-ssccfg,-ssccptr,-sscofpmf,-sscounterenw,-sscsrind,-ssctr,-ssdbltrp,-ssnpm,-sspm,-ssqosid,-ssstateen,-ssstrict,-sstc,-sstvala,-sstvecd,-ssu64xl,-supm,-svade,-svadu,-svbare,-svinval,-svnapot,-svpbmt,-svrsw60t59b,-svvptc,-v,-xaifet,-xandesbfhcvt,-xandesperf,-xandesvbfhcvt,-xandesvdot,-xandesvpackfph,-xandesvsinth,-xandesvsintload,-xcheriot,-xcvalu,-xcvbi,-xcvbitmanip,-xcvelw,-xcvmac,-xcvmem,-xcvsimd,-xmipscbop,-xmipscmov,-xmipsexectl,-xmipslsp,-xqccmp,-xqci,-xqcia,-xqciac,-xqcibi,-xqcibm,-xqcicli,-xqcicm,-xqcics,-xqcicsr,-xqciint,-xqciio,-xqcilb,-xqcili,-xqcilia,-xqcilo,-xqcilsm,-xqcisim,-xqcisls,-xqcisync,-xsfcease,-xsfmm128t,-xsfmm16t,-xsfmm32a,-xsfmm32a16f,-xsfmm32a32f,-xsfmm32a8f,-xsfmm32a8i,-xsfmm32t,-xsfmm64a64f,-xsfmm64t,-xsfmmbase,-xsfvcp,-xsfvfbfexp16e,-xsfvfexp16e,-xsfvfexp32e,-xsfvfexpa,-xsfvfexpa64e,-xsfvfnrclipxfqf,-xsfvfwmaccqqq,-xsfvqmaccdod,-xsfvqmaccqoq,-xsifivecdiscarddlone,-xsifivecflushdlone,-xsmtvdot,-xsmtvdotii,-xtheadba,-xtheadbb,-xtheadbs,-xtheadcmo,-xtheadcondmov,-xtheadfmemidx,-xtheadmac,-xtheadmemidx,-xtheadmempair,-xtheadsync,-xtheadvdot,-xventanacondops,-xwchc,-za128rs,-za64rs,-zaamo,-zabha,-zacas,-zalasr,-zalrsc,-zama16b,-zawrs,-zba,-zbb,-zbc,-zbkb,-zbkc,-zbkx,-zbs,-zca,-zcb,-zcd,-zce,-zcf,-zclsd,-zcmop,-zcmp,-zcmt,-zdinx,-zfa,-zfbfmin,-zfh,-zfhmin,-zfinx,-zhinx,-zhinxmin,-zic64b,-zicbom,-zicbop,-zicboz,-ziccamoa,-ziccamoc,-ziccid,-ziccif,-zicclsm,-ziccrse,-zicntr,-zicond,-zifencei,-zihintntl,-zihintpause,-zihpm,-zilsd,-zimop,-zk,-zkn,-zknd,-zkne,-zknh,-zkr,-zks,-zksed,-zksh,-zkt,-ztso,-zvbb,-zvbc,-zve32f,-zve32x,-zve64d,-zve64f,-zve64x,-zvfbfmin,-zvfbfwma,-zvfh,-zvfhmin,-zvkb,-zvkg,-zvkn,-zvknc,-zvkned,-zvkng,-zvknha,-zvknhb,-zvks,-zvksc,-zvksed,-zvksg,-zvksh,-zvkt,-zvl1024b,-zvl128b,-zvl16384b,-zvl2048b,-zvl256b,-zvl32768b,-zvl32b,-zvl4096b,-zvl512b,-zvl64b,-zvl65536b,-zvl8192b" }
attributes #3 = { nocallback nofree nosync nounwind willreturn memory(argmem: write) }
attributes #4 = { nounwind }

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
!11 = !{!8, !8, i64 0}
!12 = distinct !{!12, !13, !14}
!13 = !{!"llvm.loop.mustprogress"}
!14 = !{!"llvm.loop.unroll.disable"}
!15 = distinct !{!15, !13, !14}
!16 = distinct !{!16, !13, !14}
!17 = distinct !{!17, !13, !14}
!18 = !{!19, !19, i64 0}
!19 = !{!"long", !9, i64 0}
!20 = !{!21, !21, i64 0}
!21 = !{!"p1 _ZTS5point", !22, i64 0}
!22 = !{!"any pointer", !9, i64 0}
!23 = !{!24, !8, i64 4}
!24 = !{!"point", !9, i64 0, !8, i64 4, !19, i64 8, !25, i64 16}
!25 = !{!"short", !9, i64 0}
!26 = !{!24, !19, i64 8}
!27 = !{!24, !25, i64 16}
!28 = !{!24, !9, i64 0}
!29 = distinct !{!29, !13, !14}
!30 = distinct !{!30, !13, !14}
!31 = distinct !{!31, !13, !14}
!32 = !{!33, !8, i64 0}
!33 = !{!"node", !8, i64 0, !34, i64 8}
!34 = !{!"p1 _ZTS4node", !22, i64 0}
!35 = !{!33, !34, i64 8}
!36 = !{!34, !34, i64 0}
!37 = distinct !{!37, !13, !14}
!38 = !{!9, !9, i64 0}
!39 = !{!22, !22, i64 0}
!40 = distinct !{!40, !13, !14}
!41 = distinct !{!41, !13, !14}
!42 = !{!43, !43, i64 0}
!43 = !{!"p1 omnipotent char", !22, i64 0}
!44 = distinct !{!44, !13, !14}
