; ModuleID = 'tests/ll/c/divconst.c'
source_filename = "tests/ll/c/divconst.c"
target datalayout = "e-m:e-p:64:64-i64:64-i128:128-n32:64-S128"
target triple = "riscv64-unknown-linux-musl"

%struct.p16 = type { i64, i64 }
%struct.p24 = type { i64, i64, i64 }

@h = internal global i64 0, align 8
@V32 = internal constant [37 x i32] [i32 0, i32 1, i32 -1, i32 2, i32 -2, i32 3, i32 -3, i32 7, i32 -7, i32 8, i32 -8, i32 9, i32 -9, i32 15, i32 -15, i32 16, i32 -16, i32 17, i32 -17, i32 1023, i32 -1023, i32 1024, i32 -1024, i32 2047, i32 -2047, i32 2048, i32 -2048, i32 4097, i32 -4097, i32 123456789, i32 -123456789, i32 2147483647, i32 -2147483648, i32 2147483646, i32 -2147483647, i32 1073741824, i32 -1073741824], align 4
@.str = private unnamed_addr constant [13 x i8] c"s32 %016llx\0A\00", align 1
@.str.1 = private unnamed_addr constant [13 x i8] c"u32 %016llx\0A\00", align 1
@V64 = internal constant [29 x i64] [i64 0, i64 1, i64 -1, i64 2, i64 -2, i64 3, i64 -3, i64 7, i64 -7, i64 8, i64 -8, i64 15, i64 -15, i64 16, i64 -16, i64 4095, i64 -4095, i64 4096, i64 -4096, i64 123456789012345, i64 -123456789012345, i64 9223372036854775807, i64 -9223372036854775808, i64 9223372036854775806, i64 -9223372036854775807, i64 4611686018427387904, i64 -4611686018427387904, i64 2147483648, i64 -2147483649], align 8
@.str.2 = private unnamed_addr constant [13 x i8] c"s64 %016llx\0A\00", align 1
@.str.3 = private unnamed_addr constant [13 x i8] c"u64 %016llx\0A\00", align 1
@.str.4 = private unnamed_addr constant [15 x i8] c"other %016llx\0A\00", align 1
@.str.5 = private unnamed_addr constant [13 x i8] c"m32 %016llx\0A\00", align 1
@.str.6 = private unnamed_addr constant [13 x i8] c"m64 %016llx\0A\00", align 1
@a16 = internal global [40 x %struct.p16] zeroinitializer, align 8
@a24 = internal global [40 x %struct.p24] zeroinitializer, align 8
@.str.7 = private unnamed_addr constant [13 x i8] c"ptr %016llx\0A\00", align 1

; Function Attrs: nounwind
define dso_local signext i32 @main() #0 {
  %1 = alloca i32, align 4
  %2 = alloca i32, align 4
  %3 = alloca i32, align 4
  %4 = alloca i32, align 4
  %5 = alloca i32, align 4
  %6 = alloca i32, align 4
  %7 = alloca i32, align 4
  %8 = alloca i32, align 4
  %9 = alloca i32, align 4
  %10 = alloca i32, align 4
  %11 = alloca i32, align 4
  %12 = alloca i32, align 4
  %13 = alloca i32, align 4
  %14 = alloca i32, align 4
  %15 = alloca i32, align 4
  %16 = alloca i32, align 4
  %17 = alloca i32, align 4
  %18 = alloca i32, align 4
  %19 = alloca i32, align 4
  %20 = alloca i32, align 4
  %21 = alloca i32, align 4
  %22 = alloca i32, align 4
  %23 = alloca i32, align 4
  %24 = alloca i32, align 4
  %25 = alloca i32, align 4
  %26 = alloca i32, align 4
  %27 = alloca i32, align 4
  %28 = alloca i32, align 4
  %29 = alloca i32, align 4
  %30 = alloca i32, align 4
  %31 = alloca i32, align 4
  %32 = alloca i32, align 4
  %33 = alloca i32, align 4
  %34 = alloca i32, align 4
  %35 = alloca i32, align 4
  %36 = alloca i32, align 4
  %37 = alloca i32, align 4
  %38 = alloca i32, align 4
  %39 = alloca i64, align 8
  %40 = alloca i32, align 4
  %41 = alloca i64, align 8
  %42 = alloca i32, align 4
  %43 = alloca i64, align 8
  %44 = alloca i32, align 4
  %45 = alloca i64, align 8
  %46 = alloca i32, align 4
  %47 = alloca i64, align 8
  %48 = alloca i32, align 4
  %49 = alloca i64, align 8
  %50 = alloca i32, align 4
  %51 = alloca i64, align 8
  %52 = alloca i32, align 4
  %53 = alloca i64, align 8
  %54 = alloca i32, align 4
  %55 = alloca i64, align 8
  %56 = alloca i32, align 4
  %57 = alloca i64, align 8
  %58 = alloca i32, align 4
  %59 = alloca i64, align 8
  %60 = alloca i32, align 4
  %61 = alloca i64, align 8
  %62 = alloca i32, align 4
  %63 = alloca i64, align 8
  %64 = alloca i32, align 4
  %65 = alloca i64, align 8
  %66 = alloca i32, align 4
  %67 = alloca i64, align 8
  %68 = alloca i32, align 4
  %69 = alloca i32, align 4
  %70 = alloca i32, align 4
  %71 = alloca i32, align 4
  %72 = alloca i32, align 4
  %73 = alloca i32, align 4
  %74 = alloca i32, align 4
  %75 = alloca i32, align 4
  %76 = alloca i32, align 4
  %77 = alloca i64, align 8
  %78 = alloca i32, align 4
  %79 = alloca i64, align 8
  %80 = alloca i32, align 4
  %81 = alloca i32, align 4
  %82 = alloca i32, align 4
  %83 = alloca i32, align 4
  %84 = alloca i32, align 4
  %85 = alloca i32, align 4
  %86 = alloca i32, align 4
  %87 = alloca i32, align 4
  %88 = alloca i32, align 4
  %89 = alloca i32, align 4
  %90 = alloca i32, align 4
  %91 = alloca i32, align 4
  %92 = alloca i32, align 4
  %93 = alloca i32, align 4
  %94 = alloca i32, align 4
  %95 = alloca i32, align 4
  %96 = alloca i32, align 4
  %97 = alloca i32, align 4
  %98 = alloca i32, align 4
  %99 = alloca i32, align 4
  %100 = alloca i32, align 4
  %101 = alloca i32, align 4
  %102 = alloca i32, align 4
  %103 = alloca i32, align 4
  %104 = alloca i32, align 4
  %105 = alloca i32, align 4
  %106 = alloca i32, align 4
  %107 = alloca i32, align 4
  store i32 0, ptr %1, align 4
  store i64 -3750763034362895579, ptr @h, align 8, !tbaa !11
  br label %108

108:                                              ; preds = %0
  call void @llvm.lifetime.start.p0(ptr %2) #3
  store i32 0, ptr %2, align 4, !tbaa !13
  br label %109

109:                                              ; preds = %124, %108
  %110 = load i32, ptr %2, align 4, !tbaa !13
  %111 = icmp slt i32 %110, 37
  br i1 %111, label %113, label %112

112:                                              ; preds = %109
  call void @llvm.lifetime.end.p0(ptr %2) #3
  br label %127

113:                                              ; preds = %109
  call void @llvm.lifetime.start.p0(ptr %3) #3
  %114 = load i32, ptr %2, align 4, !tbaa !13
  %115 = sext i32 %114 to i64
  %116 = getelementptr inbounds [37 x i32], ptr @V32, i64 0, i64 %115
  %117 = load i32, ptr %116, align 4, !tbaa !13
  store i32 %117, ptr %3, align 4, !tbaa !13
  %118 = load i32, ptr %3, align 4, !tbaa !13
  %119 = sdiv i32 %118, 1
  %120 = zext i32 %119 to i64
  call void @mix(i64 noundef %120)
  %121 = load i32, ptr %3, align 4, !tbaa !13
  %122 = srem i32 %121, 1
  %123 = zext i32 %122 to i64
  call void @mix(i64 noundef %123)
  call void @llvm.lifetime.end.p0(ptr %3) #3
  br label %124

124:                                              ; preds = %113
  %125 = load i32, ptr %2, align 4, !tbaa !13
  %126 = add nsw i32 %125, 1
  store i32 %126, ptr %2, align 4, !tbaa !13
  br label %109, !llvm.loop !14

127:                                              ; preds = %112
  br label %128

128:                                              ; preds = %127
  br label %129

129:                                              ; preds = %128
  call void @llvm.lifetime.start.p0(ptr %4) #3
  store i32 0, ptr %4, align 4, !tbaa !13
  br label %130

130:                                              ; preds = %145, %129
  %131 = load i32, ptr %4, align 4, !tbaa !13
  %132 = icmp slt i32 %131, 37
  br i1 %132, label %134, label %133

133:                                              ; preds = %130
  call void @llvm.lifetime.end.p0(ptr %4) #3
  br label %148

134:                                              ; preds = %130
  call void @llvm.lifetime.start.p0(ptr %5) #3
  %135 = load i32, ptr %4, align 4, !tbaa !13
  %136 = sext i32 %135 to i64
  %137 = getelementptr inbounds [37 x i32], ptr @V32, i64 0, i64 %136
  %138 = load i32, ptr %137, align 4, !tbaa !13
  store i32 %138, ptr %5, align 4, !tbaa !13
  %139 = load i32, ptr %5, align 4, !tbaa !13
  %140 = sdiv i32 %139, 2
  %141 = zext i32 %140 to i64
  call void @mix(i64 noundef %141)
  %142 = load i32, ptr %5, align 4, !tbaa !13
  %143 = srem i32 %142, 2
  %144 = zext i32 %143 to i64
  call void @mix(i64 noundef %144)
  call void @llvm.lifetime.end.p0(ptr %5) #3
  br label %145

145:                                              ; preds = %134
  %146 = load i32, ptr %4, align 4, !tbaa !13
  %147 = add nsw i32 %146, 1
  store i32 %147, ptr %4, align 4, !tbaa !13
  br label %130, !llvm.loop !17

148:                                              ; preds = %133
  br label %149

149:                                              ; preds = %148
  br label %150

150:                                              ; preds = %149
  call void @llvm.lifetime.start.p0(ptr %6) #3
  store i32 0, ptr %6, align 4, !tbaa !13
  br label %151

151:                                              ; preds = %166, %150
  %152 = load i32, ptr %6, align 4, !tbaa !13
  %153 = icmp slt i32 %152, 37
  br i1 %153, label %155, label %154

154:                                              ; preds = %151
  call void @llvm.lifetime.end.p0(ptr %6) #3
  br label %169

155:                                              ; preds = %151
  call void @llvm.lifetime.start.p0(ptr %7) #3
  %156 = load i32, ptr %6, align 4, !tbaa !13
  %157 = sext i32 %156 to i64
  %158 = getelementptr inbounds [37 x i32], ptr @V32, i64 0, i64 %157
  %159 = load i32, ptr %158, align 4, !tbaa !13
  store i32 %159, ptr %7, align 4, !tbaa !13
  %160 = load i32, ptr %7, align 4, !tbaa !13
  %161 = sdiv i32 %160, 4
  %162 = zext i32 %161 to i64
  call void @mix(i64 noundef %162)
  %163 = load i32, ptr %7, align 4, !tbaa !13
  %164 = srem i32 %163, 4
  %165 = zext i32 %164 to i64
  call void @mix(i64 noundef %165)
  call void @llvm.lifetime.end.p0(ptr %7) #3
  br label %166

166:                                              ; preds = %155
  %167 = load i32, ptr %6, align 4, !tbaa !13
  %168 = add nsw i32 %167, 1
  store i32 %168, ptr %6, align 4, !tbaa !13
  br label %151, !llvm.loop !18

169:                                              ; preds = %154
  br label %170

170:                                              ; preds = %169
  br label %171

171:                                              ; preds = %170
  call void @llvm.lifetime.start.p0(ptr %8) #3
  store i32 0, ptr %8, align 4, !tbaa !13
  br label %172

172:                                              ; preds = %187, %171
  %173 = load i32, ptr %8, align 4, !tbaa !13
  %174 = icmp slt i32 %173, 37
  br i1 %174, label %176, label %175

175:                                              ; preds = %172
  call void @llvm.lifetime.end.p0(ptr %8) #3
  br label %190

176:                                              ; preds = %172
  call void @llvm.lifetime.start.p0(ptr %9) #3
  %177 = load i32, ptr %8, align 4, !tbaa !13
  %178 = sext i32 %177 to i64
  %179 = getelementptr inbounds [37 x i32], ptr @V32, i64 0, i64 %178
  %180 = load i32, ptr %179, align 4, !tbaa !13
  store i32 %180, ptr %9, align 4, !tbaa !13
  %181 = load i32, ptr %9, align 4, !tbaa !13
  %182 = sdiv i32 %181, 8
  %183 = zext i32 %182 to i64
  call void @mix(i64 noundef %183)
  %184 = load i32, ptr %9, align 4, !tbaa !13
  %185 = srem i32 %184, 8
  %186 = zext i32 %185 to i64
  call void @mix(i64 noundef %186)
  call void @llvm.lifetime.end.p0(ptr %9) #3
  br label %187

187:                                              ; preds = %176
  %188 = load i32, ptr %8, align 4, !tbaa !13
  %189 = add nsw i32 %188, 1
  store i32 %189, ptr %8, align 4, !tbaa !13
  br label %172, !llvm.loop !19

190:                                              ; preds = %175
  br label %191

191:                                              ; preds = %190
  br label %192

192:                                              ; preds = %191
  call void @llvm.lifetime.start.p0(ptr %10) #3
  store i32 0, ptr %10, align 4, !tbaa !13
  br label %193

193:                                              ; preds = %208, %192
  %194 = load i32, ptr %10, align 4, !tbaa !13
  %195 = icmp slt i32 %194, 37
  br i1 %195, label %197, label %196

196:                                              ; preds = %193
  call void @llvm.lifetime.end.p0(ptr %10) #3
  br label %211

197:                                              ; preds = %193
  call void @llvm.lifetime.start.p0(ptr %11) #3
  %198 = load i32, ptr %10, align 4, !tbaa !13
  %199 = sext i32 %198 to i64
  %200 = getelementptr inbounds [37 x i32], ptr @V32, i64 0, i64 %199
  %201 = load i32, ptr %200, align 4, !tbaa !13
  store i32 %201, ptr %11, align 4, !tbaa !13
  %202 = load i32, ptr %11, align 4, !tbaa !13
  %203 = sdiv i32 %202, 16
  %204 = zext i32 %203 to i64
  call void @mix(i64 noundef %204)
  %205 = load i32, ptr %11, align 4, !tbaa !13
  %206 = srem i32 %205, 16
  %207 = zext i32 %206 to i64
  call void @mix(i64 noundef %207)
  call void @llvm.lifetime.end.p0(ptr %11) #3
  br label %208

208:                                              ; preds = %197
  %209 = load i32, ptr %10, align 4, !tbaa !13
  %210 = add nsw i32 %209, 1
  store i32 %210, ptr %10, align 4, !tbaa !13
  br label %193, !llvm.loop !20

211:                                              ; preds = %196
  br label %212

212:                                              ; preds = %211
  br label %213

213:                                              ; preds = %212
  call void @llvm.lifetime.start.p0(ptr %12) #3
  store i32 0, ptr %12, align 4, !tbaa !13
  br label %214

214:                                              ; preds = %229, %213
  %215 = load i32, ptr %12, align 4, !tbaa !13
  %216 = icmp slt i32 %215, 37
  br i1 %216, label %218, label %217

217:                                              ; preds = %214
  call void @llvm.lifetime.end.p0(ptr %12) #3
  br label %232

218:                                              ; preds = %214
  call void @llvm.lifetime.start.p0(ptr %13) #3
  %219 = load i32, ptr %12, align 4, !tbaa !13
  %220 = sext i32 %219 to i64
  %221 = getelementptr inbounds [37 x i32], ptr @V32, i64 0, i64 %220
  %222 = load i32, ptr %221, align 4, !tbaa !13
  store i32 %222, ptr %13, align 4, !tbaa !13
  %223 = load i32, ptr %13, align 4, !tbaa !13
  %224 = sdiv i32 %223, 1024
  %225 = zext i32 %224 to i64
  call void @mix(i64 noundef %225)
  %226 = load i32, ptr %13, align 4, !tbaa !13
  %227 = srem i32 %226, 1024
  %228 = zext i32 %227 to i64
  call void @mix(i64 noundef %228)
  call void @llvm.lifetime.end.p0(ptr %13) #3
  br label %229

229:                                              ; preds = %218
  %230 = load i32, ptr %12, align 4, !tbaa !13
  %231 = add nsw i32 %230, 1
  store i32 %231, ptr %12, align 4, !tbaa !13
  br label %214, !llvm.loop !21

232:                                              ; preds = %217
  br label %233

233:                                              ; preds = %232
  br label %234

234:                                              ; preds = %233
  call void @llvm.lifetime.start.p0(ptr %14) #3
  store i32 0, ptr %14, align 4, !tbaa !13
  br label %235

235:                                              ; preds = %250, %234
  %236 = load i32, ptr %14, align 4, !tbaa !13
  %237 = icmp slt i32 %236, 37
  br i1 %237, label %239, label %238

238:                                              ; preds = %235
  call void @llvm.lifetime.end.p0(ptr %14) #3
  br label %253

239:                                              ; preds = %235
  call void @llvm.lifetime.start.p0(ptr %15) #3
  %240 = load i32, ptr %14, align 4, !tbaa !13
  %241 = sext i32 %240 to i64
  %242 = getelementptr inbounds [37 x i32], ptr @V32, i64 0, i64 %241
  %243 = load i32, ptr %242, align 4, !tbaa !13
  store i32 %243, ptr %15, align 4, !tbaa !13
  %244 = load i32, ptr %15, align 4, !tbaa !13
  %245 = sdiv i32 %244, 2048
  %246 = zext i32 %245 to i64
  call void @mix(i64 noundef %246)
  %247 = load i32, ptr %15, align 4, !tbaa !13
  %248 = srem i32 %247, 2048
  %249 = zext i32 %248 to i64
  call void @mix(i64 noundef %249)
  call void @llvm.lifetime.end.p0(ptr %15) #3
  br label %250

250:                                              ; preds = %239
  %251 = load i32, ptr %14, align 4, !tbaa !13
  %252 = add nsw i32 %251, 1
  store i32 %252, ptr %14, align 4, !tbaa !13
  br label %235, !llvm.loop !22

253:                                              ; preds = %238
  br label %254

254:                                              ; preds = %253
  br label %255

255:                                              ; preds = %254
  call void @llvm.lifetime.start.p0(ptr %16) #3
  store i32 0, ptr %16, align 4, !tbaa !13
  br label %256

256:                                              ; preds = %271, %255
  %257 = load i32, ptr %16, align 4, !tbaa !13
  %258 = icmp slt i32 %257, 37
  br i1 %258, label %260, label %259

259:                                              ; preds = %256
  call void @llvm.lifetime.end.p0(ptr %16) #3
  br label %274

260:                                              ; preds = %256
  call void @llvm.lifetime.start.p0(ptr %17) #3
  %261 = load i32, ptr %16, align 4, !tbaa !13
  %262 = sext i32 %261 to i64
  %263 = getelementptr inbounds [37 x i32], ptr @V32, i64 0, i64 %262
  %264 = load i32, ptr %263, align 4, !tbaa !13
  store i32 %264, ptr %17, align 4, !tbaa !13
  %265 = load i32, ptr %17, align 4, !tbaa !13
  %266 = sdiv i32 %265, 4096
  %267 = zext i32 %266 to i64
  call void @mix(i64 noundef %267)
  %268 = load i32, ptr %17, align 4, !tbaa !13
  %269 = srem i32 %268, 4096
  %270 = zext i32 %269 to i64
  call void @mix(i64 noundef %270)
  call void @llvm.lifetime.end.p0(ptr %17) #3
  br label %271

271:                                              ; preds = %260
  %272 = load i32, ptr %16, align 4, !tbaa !13
  %273 = add nsw i32 %272, 1
  store i32 %273, ptr %16, align 4, !tbaa !13
  br label %256, !llvm.loop !23

274:                                              ; preds = %259
  br label %275

275:                                              ; preds = %274
  br label %276

276:                                              ; preds = %275
  call void @llvm.lifetime.start.p0(ptr %18) #3
  store i32 0, ptr %18, align 4, !tbaa !13
  br label %277

277:                                              ; preds = %292, %276
  %278 = load i32, ptr %18, align 4, !tbaa !13
  %279 = icmp slt i32 %278, 37
  br i1 %279, label %281, label %280

280:                                              ; preds = %277
  call void @llvm.lifetime.end.p0(ptr %18) #3
  br label %295

281:                                              ; preds = %277
  call void @llvm.lifetime.start.p0(ptr %19) #3
  %282 = load i32, ptr %18, align 4, !tbaa !13
  %283 = sext i32 %282 to i64
  %284 = getelementptr inbounds [37 x i32], ptr @V32, i64 0, i64 %283
  %285 = load i32, ptr %284, align 4, !tbaa !13
  store i32 %285, ptr %19, align 4, !tbaa !13
  %286 = load i32, ptr %19, align 4, !tbaa !13
  %287 = sdiv i32 %286, 1073741824
  %288 = zext i32 %287 to i64
  call void @mix(i64 noundef %288)
  %289 = load i32, ptr %19, align 4, !tbaa !13
  %290 = srem i32 %289, 1073741824
  %291 = zext i32 %290 to i64
  call void @mix(i64 noundef %291)
  call void @llvm.lifetime.end.p0(ptr %19) #3
  br label %292

292:                                              ; preds = %281
  %293 = load i32, ptr %18, align 4, !tbaa !13
  %294 = add nsw i32 %293, 1
  store i32 %294, ptr %18, align 4, !tbaa !13
  br label %277, !llvm.loop !24

295:                                              ; preds = %280
  br label %296

296:                                              ; preds = %295
  %297 = load i64, ptr @h, align 8, !tbaa !11
  %298 = call signext i32 (ptr, ...) @printf(ptr noundef @.str, i64 noundef %297)
  br label %299

299:                                              ; preds = %296
  call void @llvm.lifetime.start.p0(ptr %20) #3
  store i32 0, ptr %20, align 4, !tbaa !13
  br label %300

300:                                              ; preds = %315, %299
  %301 = load i32, ptr %20, align 4, !tbaa !13
  %302 = icmp slt i32 %301, 37
  br i1 %302, label %304, label %303

303:                                              ; preds = %300
  call void @llvm.lifetime.end.p0(ptr %20) #3
  br label %318

304:                                              ; preds = %300
  call void @llvm.lifetime.start.p0(ptr %21) #3
  %305 = load i32, ptr %20, align 4, !tbaa !13
  %306 = sext i32 %305 to i64
  %307 = getelementptr inbounds [37 x i32], ptr @V32, i64 0, i64 %306
  %308 = load i32, ptr %307, align 4, !tbaa !13
  store i32 %308, ptr %21, align 4, !tbaa !13
  %309 = load i32, ptr %21, align 4, !tbaa !13
  %310 = udiv i32 %309, 1
  %311 = zext i32 %310 to i64
  call void @mix(i64 noundef %311)
  %312 = load i32, ptr %21, align 4, !tbaa !13
  %313 = urem i32 %312, 1
  %314 = zext i32 %313 to i64
  call void @mix(i64 noundef %314)
  call void @llvm.lifetime.end.p0(ptr %21) #3
  br label %315

315:                                              ; preds = %304
  %316 = load i32, ptr %20, align 4, !tbaa !13
  %317 = add nsw i32 %316, 1
  store i32 %317, ptr %20, align 4, !tbaa !13
  br label %300, !llvm.loop !25

318:                                              ; preds = %303
  br label %319

319:                                              ; preds = %318
  br label %320

320:                                              ; preds = %319
  call void @llvm.lifetime.start.p0(ptr %22) #3
  store i32 0, ptr %22, align 4, !tbaa !13
  br label %321

321:                                              ; preds = %336, %320
  %322 = load i32, ptr %22, align 4, !tbaa !13
  %323 = icmp slt i32 %322, 37
  br i1 %323, label %325, label %324

324:                                              ; preds = %321
  call void @llvm.lifetime.end.p0(ptr %22) #3
  br label %339

325:                                              ; preds = %321
  call void @llvm.lifetime.start.p0(ptr %23) #3
  %326 = load i32, ptr %22, align 4, !tbaa !13
  %327 = sext i32 %326 to i64
  %328 = getelementptr inbounds [37 x i32], ptr @V32, i64 0, i64 %327
  %329 = load i32, ptr %328, align 4, !tbaa !13
  store i32 %329, ptr %23, align 4, !tbaa !13
  %330 = load i32, ptr %23, align 4, !tbaa !13
  %331 = udiv i32 %330, 2
  %332 = zext i32 %331 to i64
  call void @mix(i64 noundef %332)
  %333 = load i32, ptr %23, align 4, !tbaa !13
  %334 = urem i32 %333, 2
  %335 = zext i32 %334 to i64
  call void @mix(i64 noundef %335)
  call void @llvm.lifetime.end.p0(ptr %23) #3
  br label %336

336:                                              ; preds = %325
  %337 = load i32, ptr %22, align 4, !tbaa !13
  %338 = add nsw i32 %337, 1
  store i32 %338, ptr %22, align 4, !tbaa !13
  br label %321, !llvm.loop !26

339:                                              ; preds = %324
  br label %340

340:                                              ; preds = %339
  br label %341

341:                                              ; preds = %340
  call void @llvm.lifetime.start.p0(ptr %24) #3
  store i32 0, ptr %24, align 4, !tbaa !13
  br label %342

342:                                              ; preds = %357, %341
  %343 = load i32, ptr %24, align 4, !tbaa !13
  %344 = icmp slt i32 %343, 37
  br i1 %344, label %346, label %345

345:                                              ; preds = %342
  call void @llvm.lifetime.end.p0(ptr %24) #3
  br label %360

346:                                              ; preds = %342
  call void @llvm.lifetime.start.p0(ptr %25) #3
  %347 = load i32, ptr %24, align 4, !tbaa !13
  %348 = sext i32 %347 to i64
  %349 = getelementptr inbounds [37 x i32], ptr @V32, i64 0, i64 %348
  %350 = load i32, ptr %349, align 4, !tbaa !13
  store i32 %350, ptr %25, align 4, !tbaa !13
  %351 = load i32, ptr %25, align 4, !tbaa !13
  %352 = udiv i32 %351, 4
  %353 = zext i32 %352 to i64
  call void @mix(i64 noundef %353)
  %354 = load i32, ptr %25, align 4, !tbaa !13
  %355 = urem i32 %354, 4
  %356 = zext i32 %355 to i64
  call void @mix(i64 noundef %356)
  call void @llvm.lifetime.end.p0(ptr %25) #3
  br label %357

357:                                              ; preds = %346
  %358 = load i32, ptr %24, align 4, !tbaa !13
  %359 = add nsw i32 %358, 1
  store i32 %359, ptr %24, align 4, !tbaa !13
  br label %342, !llvm.loop !27

360:                                              ; preds = %345
  br label %361

361:                                              ; preds = %360
  br label %362

362:                                              ; preds = %361
  call void @llvm.lifetime.start.p0(ptr %26) #3
  store i32 0, ptr %26, align 4, !tbaa !13
  br label %363

363:                                              ; preds = %378, %362
  %364 = load i32, ptr %26, align 4, !tbaa !13
  %365 = icmp slt i32 %364, 37
  br i1 %365, label %367, label %366

366:                                              ; preds = %363
  call void @llvm.lifetime.end.p0(ptr %26) #3
  br label %381

367:                                              ; preds = %363
  call void @llvm.lifetime.start.p0(ptr %27) #3
  %368 = load i32, ptr %26, align 4, !tbaa !13
  %369 = sext i32 %368 to i64
  %370 = getelementptr inbounds [37 x i32], ptr @V32, i64 0, i64 %369
  %371 = load i32, ptr %370, align 4, !tbaa !13
  store i32 %371, ptr %27, align 4, !tbaa !13
  %372 = load i32, ptr %27, align 4, !tbaa !13
  %373 = udiv i32 %372, 8
  %374 = zext i32 %373 to i64
  call void @mix(i64 noundef %374)
  %375 = load i32, ptr %27, align 4, !tbaa !13
  %376 = urem i32 %375, 8
  %377 = zext i32 %376 to i64
  call void @mix(i64 noundef %377)
  call void @llvm.lifetime.end.p0(ptr %27) #3
  br label %378

378:                                              ; preds = %367
  %379 = load i32, ptr %26, align 4, !tbaa !13
  %380 = add nsw i32 %379, 1
  store i32 %380, ptr %26, align 4, !tbaa !13
  br label %363, !llvm.loop !28

381:                                              ; preds = %366
  br label %382

382:                                              ; preds = %381
  br label %383

383:                                              ; preds = %382
  call void @llvm.lifetime.start.p0(ptr %28) #3
  store i32 0, ptr %28, align 4, !tbaa !13
  br label %384

384:                                              ; preds = %399, %383
  %385 = load i32, ptr %28, align 4, !tbaa !13
  %386 = icmp slt i32 %385, 37
  br i1 %386, label %388, label %387

387:                                              ; preds = %384
  call void @llvm.lifetime.end.p0(ptr %28) #3
  br label %402

388:                                              ; preds = %384
  call void @llvm.lifetime.start.p0(ptr %29) #3
  %389 = load i32, ptr %28, align 4, !tbaa !13
  %390 = sext i32 %389 to i64
  %391 = getelementptr inbounds [37 x i32], ptr @V32, i64 0, i64 %390
  %392 = load i32, ptr %391, align 4, !tbaa !13
  store i32 %392, ptr %29, align 4, !tbaa !13
  %393 = load i32, ptr %29, align 4, !tbaa !13
  %394 = udiv i32 %393, 16
  %395 = zext i32 %394 to i64
  call void @mix(i64 noundef %395)
  %396 = load i32, ptr %29, align 4, !tbaa !13
  %397 = urem i32 %396, 16
  %398 = zext i32 %397 to i64
  call void @mix(i64 noundef %398)
  call void @llvm.lifetime.end.p0(ptr %29) #3
  br label %399

399:                                              ; preds = %388
  %400 = load i32, ptr %28, align 4, !tbaa !13
  %401 = add nsw i32 %400, 1
  store i32 %401, ptr %28, align 4, !tbaa !13
  br label %384, !llvm.loop !29

402:                                              ; preds = %387
  br label %403

403:                                              ; preds = %402
  br label %404

404:                                              ; preds = %403
  call void @llvm.lifetime.start.p0(ptr %30) #3
  store i32 0, ptr %30, align 4, !tbaa !13
  br label %405

405:                                              ; preds = %420, %404
  %406 = load i32, ptr %30, align 4, !tbaa !13
  %407 = icmp slt i32 %406, 37
  br i1 %407, label %409, label %408

408:                                              ; preds = %405
  call void @llvm.lifetime.end.p0(ptr %30) #3
  br label %423

409:                                              ; preds = %405
  call void @llvm.lifetime.start.p0(ptr %31) #3
  %410 = load i32, ptr %30, align 4, !tbaa !13
  %411 = sext i32 %410 to i64
  %412 = getelementptr inbounds [37 x i32], ptr @V32, i64 0, i64 %411
  %413 = load i32, ptr %412, align 4, !tbaa !13
  store i32 %413, ptr %31, align 4, !tbaa !13
  %414 = load i32, ptr %31, align 4, !tbaa !13
  %415 = udiv i32 %414, 1024
  %416 = zext i32 %415 to i64
  call void @mix(i64 noundef %416)
  %417 = load i32, ptr %31, align 4, !tbaa !13
  %418 = urem i32 %417, 1024
  %419 = zext i32 %418 to i64
  call void @mix(i64 noundef %419)
  call void @llvm.lifetime.end.p0(ptr %31) #3
  br label %420

420:                                              ; preds = %409
  %421 = load i32, ptr %30, align 4, !tbaa !13
  %422 = add nsw i32 %421, 1
  store i32 %422, ptr %30, align 4, !tbaa !13
  br label %405, !llvm.loop !30

423:                                              ; preds = %408
  br label %424

424:                                              ; preds = %423
  br label %425

425:                                              ; preds = %424
  call void @llvm.lifetime.start.p0(ptr %32) #3
  store i32 0, ptr %32, align 4, !tbaa !13
  br label %426

426:                                              ; preds = %441, %425
  %427 = load i32, ptr %32, align 4, !tbaa !13
  %428 = icmp slt i32 %427, 37
  br i1 %428, label %430, label %429

429:                                              ; preds = %426
  call void @llvm.lifetime.end.p0(ptr %32) #3
  br label %444

430:                                              ; preds = %426
  call void @llvm.lifetime.start.p0(ptr %33) #3
  %431 = load i32, ptr %32, align 4, !tbaa !13
  %432 = sext i32 %431 to i64
  %433 = getelementptr inbounds [37 x i32], ptr @V32, i64 0, i64 %432
  %434 = load i32, ptr %433, align 4, !tbaa !13
  store i32 %434, ptr %33, align 4, !tbaa !13
  %435 = load i32, ptr %33, align 4, !tbaa !13
  %436 = udiv i32 %435, 2048
  %437 = zext i32 %436 to i64
  call void @mix(i64 noundef %437)
  %438 = load i32, ptr %33, align 4, !tbaa !13
  %439 = urem i32 %438, 2048
  %440 = zext i32 %439 to i64
  call void @mix(i64 noundef %440)
  call void @llvm.lifetime.end.p0(ptr %33) #3
  br label %441

441:                                              ; preds = %430
  %442 = load i32, ptr %32, align 4, !tbaa !13
  %443 = add nsw i32 %442, 1
  store i32 %443, ptr %32, align 4, !tbaa !13
  br label %426, !llvm.loop !31

444:                                              ; preds = %429
  br label %445

445:                                              ; preds = %444
  br label %446

446:                                              ; preds = %445
  call void @llvm.lifetime.start.p0(ptr %34) #3
  store i32 0, ptr %34, align 4, !tbaa !13
  br label %447

447:                                              ; preds = %462, %446
  %448 = load i32, ptr %34, align 4, !tbaa !13
  %449 = icmp slt i32 %448, 37
  br i1 %449, label %451, label %450

450:                                              ; preds = %447
  call void @llvm.lifetime.end.p0(ptr %34) #3
  br label %465

451:                                              ; preds = %447
  call void @llvm.lifetime.start.p0(ptr %35) #3
  %452 = load i32, ptr %34, align 4, !tbaa !13
  %453 = sext i32 %452 to i64
  %454 = getelementptr inbounds [37 x i32], ptr @V32, i64 0, i64 %453
  %455 = load i32, ptr %454, align 4, !tbaa !13
  store i32 %455, ptr %35, align 4, !tbaa !13
  %456 = load i32, ptr %35, align 4, !tbaa !13
  %457 = udiv i32 %456, 4096
  %458 = zext i32 %457 to i64
  call void @mix(i64 noundef %458)
  %459 = load i32, ptr %35, align 4, !tbaa !13
  %460 = urem i32 %459, 4096
  %461 = zext i32 %460 to i64
  call void @mix(i64 noundef %461)
  call void @llvm.lifetime.end.p0(ptr %35) #3
  br label %462

462:                                              ; preds = %451
  %463 = load i32, ptr %34, align 4, !tbaa !13
  %464 = add nsw i32 %463, 1
  store i32 %464, ptr %34, align 4, !tbaa !13
  br label %447, !llvm.loop !32

465:                                              ; preds = %450
  br label %466

466:                                              ; preds = %465
  br label %467

467:                                              ; preds = %466
  call void @llvm.lifetime.start.p0(ptr %36) #3
  store i32 0, ptr %36, align 4, !tbaa !13
  br label %468

468:                                              ; preds = %483, %467
  %469 = load i32, ptr %36, align 4, !tbaa !13
  %470 = icmp slt i32 %469, 37
  br i1 %470, label %472, label %471

471:                                              ; preds = %468
  call void @llvm.lifetime.end.p0(ptr %36) #3
  br label %486

472:                                              ; preds = %468
  call void @llvm.lifetime.start.p0(ptr %37) #3
  %473 = load i32, ptr %36, align 4, !tbaa !13
  %474 = sext i32 %473 to i64
  %475 = getelementptr inbounds [37 x i32], ptr @V32, i64 0, i64 %474
  %476 = load i32, ptr %475, align 4, !tbaa !13
  store i32 %476, ptr %37, align 4, !tbaa !13
  %477 = load i32, ptr %37, align 4, !tbaa !13
  %478 = udiv i32 %477, -2147483648
  %479 = zext i32 %478 to i64
  call void @mix(i64 noundef %479)
  %480 = load i32, ptr %37, align 4, !tbaa !13
  %481 = urem i32 %480, -2147483648
  %482 = zext i32 %481 to i64
  call void @mix(i64 noundef %482)
  call void @llvm.lifetime.end.p0(ptr %37) #3
  br label %483

483:                                              ; preds = %472
  %484 = load i32, ptr %36, align 4, !tbaa !13
  %485 = add nsw i32 %484, 1
  store i32 %485, ptr %36, align 4, !tbaa !13
  br label %468, !llvm.loop !33

486:                                              ; preds = %471
  br label %487

487:                                              ; preds = %486
  %488 = load i64, ptr @h, align 8, !tbaa !11
  %489 = call signext i32 (ptr, ...) @printf(ptr noundef @.str.1, i64 noundef %488)
  br label %490

490:                                              ; preds = %487
  call void @llvm.lifetime.start.p0(ptr %38) #3
  store i32 0, ptr %38, align 4, !tbaa !13
  br label %491

491:                                              ; preds = %504, %490
  %492 = load i32, ptr %38, align 4, !tbaa !13
  %493 = icmp slt i32 %492, 29
  br i1 %493, label %495, label %494

494:                                              ; preds = %491
  call void @llvm.lifetime.end.p0(ptr %38) #3
  br label %507

495:                                              ; preds = %491
  call void @llvm.lifetime.start.p0(ptr %39) #3
  %496 = load i32, ptr %38, align 4, !tbaa !13
  %497 = sext i32 %496 to i64
  %498 = getelementptr inbounds [29 x i64], ptr @V64, i64 0, i64 %497
  %499 = load i64, ptr %498, align 8, !tbaa !11
  store i64 %499, ptr %39, align 8, !tbaa !11
  %500 = load i64, ptr %39, align 8, !tbaa !11
  %501 = sdiv i64 %500, 1
  call void @mix(i64 noundef %501)
  %502 = load i64, ptr %39, align 8, !tbaa !11
  %503 = srem i64 %502, 1
  call void @mix(i64 noundef %503)
  call void @llvm.lifetime.end.p0(ptr %39) #3
  br label %504

504:                                              ; preds = %495
  %505 = load i32, ptr %38, align 4, !tbaa !13
  %506 = add nsw i32 %505, 1
  store i32 %506, ptr %38, align 4, !tbaa !13
  br label %491, !llvm.loop !34

507:                                              ; preds = %494
  br label %508

508:                                              ; preds = %507
  br label %509

509:                                              ; preds = %508
  call void @llvm.lifetime.start.p0(ptr %40) #3
  store i32 0, ptr %40, align 4, !tbaa !13
  br label %510

510:                                              ; preds = %523, %509
  %511 = load i32, ptr %40, align 4, !tbaa !13
  %512 = icmp slt i32 %511, 29
  br i1 %512, label %514, label %513

513:                                              ; preds = %510
  call void @llvm.lifetime.end.p0(ptr %40) #3
  br label %526

514:                                              ; preds = %510
  call void @llvm.lifetime.start.p0(ptr %41) #3
  %515 = load i32, ptr %40, align 4, !tbaa !13
  %516 = sext i32 %515 to i64
  %517 = getelementptr inbounds [29 x i64], ptr @V64, i64 0, i64 %516
  %518 = load i64, ptr %517, align 8, !tbaa !11
  store i64 %518, ptr %41, align 8, !tbaa !11
  %519 = load i64, ptr %41, align 8, !tbaa !11
  %520 = sdiv i64 %519, 2
  call void @mix(i64 noundef %520)
  %521 = load i64, ptr %41, align 8, !tbaa !11
  %522 = srem i64 %521, 2
  call void @mix(i64 noundef %522)
  call void @llvm.lifetime.end.p0(ptr %41) #3
  br label %523

523:                                              ; preds = %514
  %524 = load i32, ptr %40, align 4, !tbaa !13
  %525 = add nsw i32 %524, 1
  store i32 %525, ptr %40, align 4, !tbaa !13
  br label %510, !llvm.loop !35

526:                                              ; preds = %513
  br label %527

527:                                              ; preds = %526
  br label %528

528:                                              ; preds = %527
  call void @llvm.lifetime.start.p0(ptr %42) #3
  store i32 0, ptr %42, align 4, !tbaa !13
  br label %529

529:                                              ; preds = %542, %528
  %530 = load i32, ptr %42, align 4, !tbaa !13
  %531 = icmp slt i32 %530, 29
  br i1 %531, label %533, label %532

532:                                              ; preds = %529
  call void @llvm.lifetime.end.p0(ptr %42) #3
  br label %545

533:                                              ; preds = %529
  call void @llvm.lifetime.start.p0(ptr %43) #3
  %534 = load i32, ptr %42, align 4, !tbaa !13
  %535 = sext i32 %534 to i64
  %536 = getelementptr inbounds [29 x i64], ptr @V64, i64 0, i64 %535
  %537 = load i64, ptr %536, align 8, !tbaa !11
  store i64 %537, ptr %43, align 8, !tbaa !11
  %538 = load i64, ptr %43, align 8, !tbaa !11
  %539 = sdiv i64 %538, 4
  call void @mix(i64 noundef %539)
  %540 = load i64, ptr %43, align 8, !tbaa !11
  %541 = srem i64 %540, 4
  call void @mix(i64 noundef %541)
  call void @llvm.lifetime.end.p0(ptr %43) #3
  br label %542

542:                                              ; preds = %533
  %543 = load i32, ptr %42, align 4, !tbaa !13
  %544 = add nsw i32 %543, 1
  store i32 %544, ptr %42, align 4, !tbaa !13
  br label %529, !llvm.loop !36

545:                                              ; preds = %532
  br label %546

546:                                              ; preds = %545
  br label %547

547:                                              ; preds = %546
  call void @llvm.lifetime.start.p0(ptr %44) #3
  store i32 0, ptr %44, align 4, !tbaa !13
  br label %548

548:                                              ; preds = %561, %547
  %549 = load i32, ptr %44, align 4, !tbaa !13
  %550 = icmp slt i32 %549, 29
  br i1 %550, label %552, label %551

551:                                              ; preds = %548
  call void @llvm.lifetime.end.p0(ptr %44) #3
  br label %564

552:                                              ; preds = %548
  call void @llvm.lifetime.start.p0(ptr %45) #3
  %553 = load i32, ptr %44, align 4, !tbaa !13
  %554 = sext i32 %553 to i64
  %555 = getelementptr inbounds [29 x i64], ptr @V64, i64 0, i64 %554
  %556 = load i64, ptr %555, align 8, !tbaa !11
  store i64 %556, ptr %45, align 8, !tbaa !11
  %557 = load i64, ptr %45, align 8, !tbaa !11
  %558 = sdiv i64 %557, 16
  call void @mix(i64 noundef %558)
  %559 = load i64, ptr %45, align 8, !tbaa !11
  %560 = srem i64 %559, 16
  call void @mix(i64 noundef %560)
  call void @llvm.lifetime.end.p0(ptr %45) #3
  br label %561

561:                                              ; preds = %552
  %562 = load i32, ptr %44, align 4, !tbaa !13
  %563 = add nsw i32 %562, 1
  store i32 %563, ptr %44, align 4, !tbaa !13
  br label %548, !llvm.loop !37

564:                                              ; preds = %551
  br label %565

565:                                              ; preds = %564
  br label %566

566:                                              ; preds = %565
  call void @llvm.lifetime.start.p0(ptr %46) #3
  store i32 0, ptr %46, align 4, !tbaa !13
  br label %567

567:                                              ; preds = %580, %566
  %568 = load i32, ptr %46, align 4, !tbaa !13
  %569 = icmp slt i32 %568, 29
  br i1 %569, label %571, label %570

570:                                              ; preds = %567
  call void @llvm.lifetime.end.p0(ptr %46) #3
  br label %583

571:                                              ; preds = %567
  call void @llvm.lifetime.start.p0(ptr %47) #3
  %572 = load i32, ptr %46, align 4, !tbaa !13
  %573 = sext i32 %572 to i64
  %574 = getelementptr inbounds [29 x i64], ptr @V64, i64 0, i64 %573
  %575 = load i64, ptr %574, align 8, !tbaa !11
  store i64 %575, ptr %47, align 8, !tbaa !11
  %576 = load i64, ptr %47, align 8, !tbaa !11
  %577 = sdiv i64 %576, 2048
  call void @mix(i64 noundef %577)
  %578 = load i64, ptr %47, align 8, !tbaa !11
  %579 = srem i64 %578, 2048
  call void @mix(i64 noundef %579)
  call void @llvm.lifetime.end.p0(ptr %47) #3
  br label %580

580:                                              ; preds = %571
  %581 = load i32, ptr %46, align 4, !tbaa !13
  %582 = add nsw i32 %581, 1
  store i32 %582, ptr %46, align 4, !tbaa !13
  br label %567, !llvm.loop !38

583:                                              ; preds = %570
  br label %584

584:                                              ; preds = %583
  br label %585

585:                                              ; preds = %584
  call void @llvm.lifetime.start.p0(ptr %48) #3
  store i32 0, ptr %48, align 4, !tbaa !13
  br label %586

586:                                              ; preds = %599, %585
  %587 = load i32, ptr %48, align 4, !tbaa !13
  %588 = icmp slt i32 %587, 29
  br i1 %588, label %590, label %589

589:                                              ; preds = %586
  call void @llvm.lifetime.end.p0(ptr %48) #3
  br label %602

590:                                              ; preds = %586
  call void @llvm.lifetime.start.p0(ptr %49) #3
  %591 = load i32, ptr %48, align 4, !tbaa !13
  %592 = sext i32 %591 to i64
  %593 = getelementptr inbounds [29 x i64], ptr @V64, i64 0, i64 %592
  %594 = load i64, ptr %593, align 8, !tbaa !11
  store i64 %594, ptr %49, align 8, !tbaa !11
  %595 = load i64, ptr %49, align 8, !tbaa !11
  %596 = sdiv i64 %595, 4096
  call void @mix(i64 noundef %596)
  %597 = load i64, ptr %49, align 8, !tbaa !11
  %598 = srem i64 %597, 4096
  call void @mix(i64 noundef %598)
  call void @llvm.lifetime.end.p0(ptr %49) #3
  br label %599

599:                                              ; preds = %590
  %600 = load i32, ptr %48, align 4, !tbaa !13
  %601 = add nsw i32 %600, 1
  store i32 %601, ptr %48, align 4, !tbaa !13
  br label %586, !llvm.loop !39

602:                                              ; preds = %589
  br label %603

603:                                              ; preds = %602
  br label %604

604:                                              ; preds = %603
  call void @llvm.lifetime.start.p0(ptr %50) #3
  store i32 0, ptr %50, align 4, !tbaa !13
  br label %605

605:                                              ; preds = %618, %604
  %606 = load i32, ptr %50, align 4, !tbaa !13
  %607 = icmp slt i32 %606, 29
  br i1 %607, label %609, label %608

608:                                              ; preds = %605
  call void @llvm.lifetime.end.p0(ptr %50) #3
  br label %621

609:                                              ; preds = %605
  call void @llvm.lifetime.start.p0(ptr %51) #3
  %610 = load i32, ptr %50, align 4, !tbaa !13
  %611 = sext i32 %610 to i64
  %612 = getelementptr inbounds [29 x i64], ptr @V64, i64 0, i64 %611
  %613 = load i64, ptr %612, align 8, !tbaa !11
  store i64 %613, ptr %51, align 8, !tbaa !11
  %614 = load i64, ptr %51, align 8, !tbaa !11
  %615 = sdiv i64 %614, 4294967296
  call void @mix(i64 noundef %615)
  %616 = load i64, ptr %51, align 8, !tbaa !11
  %617 = srem i64 %616, 4294967296
  call void @mix(i64 noundef %617)
  call void @llvm.lifetime.end.p0(ptr %51) #3
  br label %618

618:                                              ; preds = %609
  %619 = load i32, ptr %50, align 4, !tbaa !13
  %620 = add nsw i32 %619, 1
  store i32 %620, ptr %50, align 4, !tbaa !13
  br label %605, !llvm.loop !40

621:                                              ; preds = %608
  br label %622

622:                                              ; preds = %621
  br label %623

623:                                              ; preds = %622
  call void @llvm.lifetime.start.p0(ptr %52) #3
  store i32 0, ptr %52, align 4, !tbaa !13
  br label %624

624:                                              ; preds = %637, %623
  %625 = load i32, ptr %52, align 4, !tbaa !13
  %626 = icmp slt i32 %625, 29
  br i1 %626, label %628, label %627

627:                                              ; preds = %624
  call void @llvm.lifetime.end.p0(ptr %52) #3
  br label %640

628:                                              ; preds = %624
  call void @llvm.lifetime.start.p0(ptr %53) #3
  %629 = load i32, ptr %52, align 4, !tbaa !13
  %630 = sext i32 %629 to i64
  %631 = getelementptr inbounds [29 x i64], ptr @V64, i64 0, i64 %630
  %632 = load i64, ptr %631, align 8, !tbaa !11
  store i64 %632, ptr %53, align 8, !tbaa !11
  %633 = load i64, ptr %53, align 8, !tbaa !11
  %634 = sdiv i64 %633, 4611686018427387904
  call void @mix(i64 noundef %634)
  %635 = load i64, ptr %53, align 8, !tbaa !11
  %636 = srem i64 %635, 4611686018427387904
  call void @mix(i64 noundef %636)
  call void @llvm.lifetime.end.p0(ptr %53) #3
  br label %637

637:                                              ; preds = %628
  %638 = load i32, ptr %52, align 4, !tbaa !13
  %639 = add nsw i32 %638, 1
  store i32 %639, ptr %52, align 4, !tbaa !13
  br label %624, !llvm.loop !41

640:                                              ; preds = %627
  br label %641

641:                                              ; preds = %640
  %642 = load i64, ptr @h, align 8, !tbaa !11
  %643 = call signext i32 (ptr, ...) @printf(ptr noundef @.str.2, i64 noundef %642)
  br label %644

644:                                              ; preds = %641
  call void @llvm.lifetime.start.p0(ptr %54) #3
  store i32 0, ptr %54, align 4, !tbaa !13
  br label %645

645:                                              ; preds = %658, %644
  %646 = load i32, ptr %54, align 4, !tbaa !13
  %647 = icmp slt i32 %646, 29
  br i1 %647, label %649, label %648

648:                                              ; preds = %645
  call void @llvm.lifetime.end.p0(ptr %54) #3
  br label %661

649:                                              ; preds = %645
  call void @llvm.lifetime.start.p0(ptr %55) #3
  %650 = load i32, ptr %54, align 4, !tbaa !13
  %651 = sext i32 %650 to i64
  %652 = getelementptr inbounds [29 x i64], ptr @V64, i64 0, i64 %651
  %653 = load i64, ptr %652, align 8, !tbaa !11
  store i64 %653, ptr %55, align 8, !tbaa !11
  %654 = load i64, ptr %55, align 8, !tbaa !11
  %655 = udiv i64 %654, 1
  call void @mix(i64 noundef %655)
  %656 = load i64, ptr %55, align 8, !tbaa !11
  %657 = urem i64 %656, 1
  call void @mix(i64 noundef %657)
  call void @llvm.lifetime.end.p0(ptr %55) #3
  br label %658

658:                                              ; preds = %649
  %659 = load i32, ptr %54, align 4, !tbaa !13
  %660 = add nsw i32 %659, 1
  store i32 %660, ptr %54, align 4, !tbaa !13
  br label %645, !llvm.loop !42

661:                                              ; preds = %648
  br label %662

662:                                              ; preds = %661
  br label %663

663:                                              ; preds = %662
  call void @llvm.lifetime.start.p0(ptr %56) #3
  store i32 0, ptr %56, align 4, !tbaa !13
  br label %664

664:                                              ; preds = %677, %663
  %665 = load i32, ptr %56, align 4, !tbaa !13
  %666 = icmp slt i32 %665, 29
  br i1 %666, label %668, label %667

667:                                              ; preds = %664
  call void @llvm.lifetime.end.p0(ptr %56) #3
  br label %680

668:                                              ; preds = %664
  call void @llvm.lifetime.start.p0(ptr %57) #3
  %669 = load i32, ptr %56, align 4, !tbaa !13
  %670 = sext i32 %669 to i64
  %671 = getelementptr inbounds [29 x i64], ptr @V64, i64 0, i64 %670
  %672 = load i64, ptr %671, align 8, !tbaa !11
  store i64 %672, ptr %57, align 8, !tbaa !11
  %673 = load i64, ptr %57, align 8, !tbaa !11
  %674 = udiv i64 %673, 2
  call void @mix(i64 noundef %674)
  %675 = load i64, ptr %57, align 8, !tbaa !11
  %676 = urem i64 %675, 2
  call void @mix(i64 noundef %676)
  call void @llvm.lifetime.end.p0(ptr %57) #3
  br label %677

677:                                              ; preds = %668
  %678 = load i32, ptr %56, align 4, !tbaa !13
  %679 = add nsw i32 %678, 1
  store i32 %679, ptr %56, align 4, !tbaa !13
  br label %664, !llvm.loop !43

680:                                              ; preds = %667
  br label %681

681:                                              ; preds = %680
  br label %682

682:                                              ; preds = %681
  call void @llvm.lifetime.start.p0(ptr %58) #3
  store i32 0, ptr %58, align 4, !tbaa !13
  br label %683

683:                                              ; preds = %696, %682
  %684 = load i32, ptr %58, align 4, !tbaa !13
  %685 = icmp slt i32 %684, 29
  br i1 %685, label %687, label %686

686:                                              ; preds = %683
  call void @llvm.lifetime.end.p0(ptr %58) #3
  br label %699

687:                                              ; preds = %683
  call void @llvm.lifetime.start.p0(ptr %59) #3
  %688 = load i32, ptr %58, align 4, !tbaa !13
  %689 = sext i32 %688 to i64
  %690 = getelementptr inbounds [29 x i64], ptr @V64, i64 0, i64 %689
  %691 = load i64, ptr %690, align 8, !tbaa !11
  store i64 %691, ptr %59, align 8, !tbaa !11
  %692 = load i64, ptr %59, align 8, !tbaa !11
  %693 = udiv i64 %692, 8
  call void @mix(i64 noundef %693)
  %694 = load i64, ptr %59, align 8, !tbaa !11
  %695 = urem i64 %694, 8
  call void @mix(i64 noundef %695)
  call void @llvm.lifetime.end.p0(ptr %59) #3
  br label %696

696:                                              ; preds = %687
  %697 = load i32, ptr %58, align 4, !tbaa !13
  %698 = add nsw i32 %697, 1
  store i32 %698, ptr %58, align 4, !tbaa !13
  br label %683, !llvm.loop !44

699:                                              ; preds = %686
  br label %700

700:                                              ; preds = %699
  br label %701

701:                                              ; preds = %700
  call void @llvm.lifetime.start.p0(ptr %60) #3
  store i32 0, ptr %60, align 4, !tbaa !13
  br label %702

702:                                              ; preds = %715, %701
  %703 = load i32, ptr %60, align 4, !tbaa !13
  %704 = icmp slt i32 %703, 29
  br i1 %704, label %706, label %705

705:                                              ; preds = %702
  call void @llvm.lifetime.end.p0(ptr %60) #3
  br label %718

706:                                              ; preds = %702
  call void @llvm.lifetime.start.p0(ptr %61) #3
  %707 = load i32, ptr %60, align 4, !tbaa !13
  %708 = sext i32 %707 to i64
  %709 = getelementptr inbounds [29 x i64], ptr @V64, i64 0, i64 %708
  %710 = load i64, ptr %709, align 8, !tbaa !11
  store i64 %710, ptr %61, align 8, !tbaa !11
  %711 = load i64, ptr %61, align 8, !tbaa !11
  %712 = udiv i64 %711, 2048
  call void @mix(i64 noundef %712)
  %713 = load i64, ptr %61, align 8, !tbaa !11
  %714 = urem i64 %713, 2048
  call void @mix(i64 noundef %714)
  call void @llvm.lifetime.end.p0(ptr %61) #3
  br label %715

715:                                              ; preds = %706
  %716 = load i32, ptr %60, align 4, !tbaa !13
  %717 = add nsw i32 %716, 1
  store i32 %717, ptr %60, align 4, !tbaa !13
  br label %702, !llvm.loop !45

718:                                              ; preds = %705
  br label %719

719:                                              ; preds = %718
  br label %720

720:                                              ; preds = %719
  call void @llvm.lifetime.start.p0(ptr %62) #3
  store i32 0, ptr %62, align 4, !tbaa !13
  br label %721

721:                                              ; preds = %734, %720
  %722 = load i32, ptr %62, align 4, !tbaa !13
  %723 = icmp slt i32 %722, 29
  br i1 %723, label %725, label %724

724:                                              ; preds = %721
  call void @llvm.lifetime.end.p0(ptr %62) #3
  br label %737

725:                                              ; preds = %721
  call void @llvm.lifetime.start.p0(ptr %63) #3
  %726 = load i32, ptr %62, align 4, !tbaa !13
  %727 = sext i32 %726 to i64
  %728 = getelementptr inbounds [29 x i64], ptr @V64, i64 0, i64 %727
  %729 = load i64, ptr %728, align 8, !tbaa !11
  store i64 %729, ptr %63, align 8, !tbaa !11
  %730 = load i64, ptr %63, align 8, !tbaa !11
  %731 = udiv i64 %730, 4096
  call void @mix(i64 noundef %731)
  %732 = load i64, ptr %63, align 8, !tbaa !11
  %733 = urem i64 %732, 4096
  call void @mix(i64 noundef %733)
  call void @llvm.lifetime.end.p0(ptr %63) #3
  br label %734

734:                                              ; preds = %725
  %735 = load i32, ptr %62, align 4, !tbaa !13
  %736 = add nsw i32 %735, 1
  store i32 %736, ptr %62, align 4, !tbaa !13
  br label %721, !llvm.loop !46

737:                                              ; preds = %724
  br label %738

738:                                              ; preds = %737
  br label %739

739:                                              ; preds = %738
  call void @llvm.lifetime.start.p0(ptr %64) #3
  store i32 0, ptr %64, align 4, !tbaa !13
  br label %740

740:                                              ; preds = %753, %739
  %741 = load i32, ptr %64, align 4, !tbaa !13
  %742 = icmp slt i32 %741, 29
  br i1 %742, label %744, label %743

743:                                              ; preds = %740
  call void @llvm.lifetime.end.p0(ptr %64) #3
  br label %756

744:                                              ; preds = %740
  call void @llvm.lifetime.start.p0(ptr %65) #3
  %745 = load i32, ptr %64, align 4, !tbaa !13
  %746 = sext i32 %745 to i64
  %747 = getelementptr inbounds [29 x i64], ptr @V64, i64 0, i64 %746
  %748 = load i64, ptr %747, align 8, !tbaa !11
  store i64 %748, ptr %65, align 8, !tbaa !11
  %749 = load i64, ptr %65, align 8, !tbaa !11
  %750 = udiv i64 %749, 4294967296
  call void @mix(i64 noundef %750)
  %751 = load i64, ptr %65, align 8, !tbaa !11
  %752 = urem i64 %751, 4294967296
  call void @mix(i64 noundef %752)
  call void @llvm.lifetime.end.p0(ptr %65) #3
  br label %753

753:                                              ; preds = %744
  %754 = load i32, ptr %64, align 4, !tbaa !13
  %755 = add nsw i32 %754, 1
  store i32 %755, ptr %64, align 4, !tbaa !13
  br label %740, !llvm.loop !47

756:                                              ; preds = %743
  br label %757

757:                                              ; preds = %756
  br label %758

758:                                              ; preds = %757
  call void @llvm.lifetime.start.p0(ptr %66) #3
  store i32 0, ptr %66, align 4, !tbaa !13
  br label %759

759:                                              ; preds = %772, %758
  %760 = load i32, ptr %66, align 4, !tbaa !13
  %761 = icmp slt i32 %760, 29
  br i1 %761, label %763, label %762

762:                                              ; preds = %759
  call void @llvm.lifetime.end.p0(ptr %66) #3
  br label %775

763:                                              ; preds = %759
  call void @llvm.lifetime.start.p0(ptr %67) #3
  %764 = load i32, ptr %66, align 4, !tbaa !13
  %765 = sext i32 %764 to i64
  %766 = getelementptr inbounds [29 x i64], ptr @V64, i64 0, i64 %765
  %767 = load i64, ptr %766, align 8, !tbaa !11
  store i64 %767, ptr %67, align 8, !tbaa !11
  %768 = load i64, ptr %67, align 8, !tbaa !11
  %769 = udiv i64 %768, -9223372036854775808
  call void @mix(i64 noundef %769)
  %770 = load i64, ptr %67, align 8, !tbaa !11
  %771 = urem i64 %770, -9223372036854775808
  call void @mix(i64 noundef %771)
  call void @llvm.lifetime.end.p0(ptr %67) #3
  br label %772

772:                                              ; preds = %763
  %773 = load i32, ptr %66, align 4, !tbaa !13
  %774 = add nsw i32 %773, 1
  store i32 %774, ptr %66, align 4, !tbaa !13
  br label %759, !llvm.loop !48

775:                                              ; preds = %762
  br label %776

776:                                              ; preds = %775
  %777 = load i64, ptr @h, align 8, !tbaa !11
  %778 = call signext i32 (ptr, ...) @printf(ptr noundef @.str.3, i64 noundef %777)
  br label %779

779:                                              ; preds = %776
  call void @llvm.lifetime.start.p0(ptr %68) #3
  store i32 0, ptr %68, align 4, !tbaa !13
  br label %780

780:                                              ; preds = %795, %779
  %781 = load i32, ptr %68, align 4, !tbaa !13
  %782 = icmp slt i32 %781, 37
  br i1 %782, label %784, label %783

783:                                              ; preds = %780
  call void @llvm.lifetime.end.p0(ptr %68) #3
  br label %798

784:                                              ; preds = %780
  call void @llvm.lifetime.start.p0(ptr %69) #3
  %785 = load i32, ptr %68, align 4, !tbaa !13
  %786 = sext i32 %785 to i64
  %787 = getelementptr inbounds [37 x i32], ptr @V32, i64 0, i64 %786
  %788 = load i32, ptr %787, align 4, !tbaa !13
  store i32 %788, ptr %69, align 4, !tbaa !13
  %789 = load i32, ptr %69, align 4, !tbaa !13
  %790 = sdiv i32 %789, 3
  %791 = zext i32 %790 to i64
  call void @mix(i64 noundef %791)
  %792 = load i32, ptr %69, align 4, !tbaa !13
  %793 = srem i32 %792, 3
  %794 = zext i32 %793 to i64
  call void @mix(i64 noundef %794)
  call void @llvm.lifetime.end.p0(ptr %69) #3
  br label %795

795:                                              ; preds = %784
  %796 = load i32, ptr %68, align 4, !tbaa !13
  %797 = add nsw i32 %796, 1
  store i32 %797, ptr %68, align 4, !tbaa !13
  br label %780, !llvm.loop !49

798:                                              ; preds = %783
  br label %799

799:                                              ; preds = %798
  br label %800

800:                                              ; preds = %799
  call void @llvm.lifetime.start.p0(ptr %70) #3
  store i32 0, ptr %70, align 4, !tbaa !13
  br label %801

801:                                              ; preds = %816, %800
  %802 = load i32, ptr %70, align 4, !tbaa !13
  %803 = icmp slt i32 %802, 37
  br i1 %803, label %805, label %804

804:                                              ; preds = %801
  call void @llvm.lifetime.end.p0(ptr %70) #3
  br label %819

805:                                              ; preds = %801
  call void @llvm.lifetime.start.p0(ptr %71) #3
  %806 = load i32, ptr %70, align 4, !tbaa !13
  %807 = sext i32 %806 to i64
  %808 = getelementptr inbounds [37 x i32], ptr @V32, i64 0, i64 %807
  %809 = load i32, ptr %808, align 4, !tbaa !13
  store i32 %809, ptr %71, align 4, !tbaa !13
  %810 = load i32, ptr %71, align 4, !tbaa !13
  %811 = sdiv i32 %810, -4
  %812 = zext i32 %811 to i64
  call void @mix(i64 noundef %812)
  %813 = load i32, ptr %71, align 4, !tbaa !13
  %814 = srem i32 %813, -4
  %815 = zext i32 %814 to i64
  call void @mix(i64 noundef %815)
  call void @llvm.lifetime.end.p0(ptr %71) #3
  br label %816

816:                                              ; preds = %805
  %817 = load i32, ptr %70, align 4, !tbaa !13
  %818 = add nsw i32 %817, 1
  store i32 %818, ptr %70, align 4, !tbaa !13
  br label %801, !llvm.loop !50

819:                                              ; preds = %804
  br label %820

820:                                              ; preds = %819
  br label %821

821:                                              ; preds = %820
  call void @llvm.lifetime.start.p0(ptr %72) #3
  store i32 0, ptr %72, align 4, !tbaa !13
  br label %822

822:                                              ; preds = %837, %821
  %823 = load i32, ptr %72, align 4, !tbaa !13
  %824 = icmp slt i32 %823, 37
  br i1 %824, label %826, label %825

825:                                              ; preds = %822
  call void @llvm.lifetime.end.p0(ptr %72) #3
  br label %840

826:                                              ; preds = %822
  call void @llvm.lifetime.start.p0(ptr %73) #3
  %827 = load i32, ptr %72, align 4, !tbaa !13
  %828 = sext i32 %827 to i64
  %829 = getelementptr inbounds [37 x i32], ptr @V32, i64 0, i64 %828
  %830 = load i32, ptr %829, align 4, !tbaa !13
  store i32 %830, ptr %73, align 4, !tbaa !13
  %831 = load i32, ptr %73, align 4, !tbaa !13
  %832 = sdiv i32 %831, -1
  %833 = zext i32 %832 to i64
  call void @mix(i64 noundef %833)
  %834 = load i32, ptr %73, align 4, !tbaa !13
  %835 = srem i32 %834, -1
  %836 = zext i32 %835 to i64
  call void @mix(i64 noundef %836)
  call void @llvm.lifetime.end.p0(ptr %73) #3
  br label %837

837:                                              ; preds = %826
  %838 = load i32, ptr %72, align 4, !tbaa !13
  %839 = add nsw i32 %838, 1
  store i32 %839, ptr %72, align 4, !tbaa !13
  br label %822, !llvm.loop !51

840:                                              ; preds = %825
  br label %841

841:                                              ; preds = %840
  br label %842

842:                                              ; preds = %841
  call void @llvm.lifetime.start.p0(ptr %74) #3
  store i32 0, ptr %74, align 4, !tbaa !13
  br label %843

843:                                              ; preds = %858, %842
  %844 = load i32, ptr %74, align 4, !tbaa !13
  %845 = icmp slt i32 %844, 37
  br i1 %845, label %847, label %846

846:                                              ; preds = %843
  call void @llvm.lifetime.end.p0(ptr %74) #3
  br label %861

847:                                              ; preds = %843
  call void @llvm.lifetime.start.p0(ptr %75) #3
  %848 = load i32, ptr %74, align 4, !tbaa !13
  %849 = sext i32 %848 to i64
  %850 = getelementptr inbounds [37 x i32], ptr @V32, i64 0, i64 %849
  %851 = load i32, ptr %850, align 4, !tbaa !13
  store i32 %851, ptr %75, align 4, !tbaa !13
  %852 = load i32, ptr %75, align 4, !tbaa !13
  %853 = udiv i32 %852, 10
  %854 = zext i32 %853 to i64
  call void @mix(i64 noundef %854)
  %855 = load i32, ptr %75, align 4, !tbaa !13
  %856 = urem i32 %855, 10
  %857 = zext i32 %856 to i64
  call void @mix(i64 noundef %857)
  call void @llvm.lifetime.end.p0(ptr %75) #3
  br label %858

858:                                              ; preds = %847
  %859 = load i32, ptr %74, align 4, !tbaa !13
  %860 = add nsw i32 %859, 1
  store i32 %860, ptr %74, align 4, !tbaa !13
  br label %843, !llvm.loop !52

861:                                              ; preds = %846
  br label %862

862:                                              ; preds = %861
  br label %863

863:                                              ; preds = %862
  call void @llvm.lifetime.start.p0(ptr %76) #3
  store i32 0, ptr %76, align 4, !tbaa !13
  br label %864

864:                                              ; preds = %877, %863
  %865 = load i32, ptr %76, align 4, !tbaa !13
  %866 = icmp slt i32 %865, 29
  br i1 %866, label %868, label %867

867:                                              ; preds = %864
  call void @llvm.lifetime.end.p0(ptr %76) #3
  br label %880

868:                                              ; preds = %864
  call void @llvm.lifetime.start.p0(ptr %77) #3
  %869 = load i32, ptr %76, align 4, !tbaa !13
  %870 = sext i32 %869 to i64
  %871 = getelementptr inbounds [29 x i64], ptr @V64, i64 0, i64 %870
  %872 = load i64, ptr %871, align 8, !tbaa !11
  store i64 %872, ptr %77, align 8, !tbaa !11
  %873 = load i64, ptr %77, align 8, !tbaa !11
  %874 = sdiv i64 %873, -8
  call void @mix(i64 noundef %874)
  %875 = load i64, ptr %77, align 8, !tbaa !11
  %876 = srem i64 %875, -8
  call void @mix(i64 noundef %876)
  call void @llvm.lifetime.end.p0(ptr %77) #3
  br label %877

877:                                              ; preds = %868
  %878 = load i32, ptr %76, align 4, !tbaa !13
  %879 = add nsw i32 %878, 1
  store i32 %879, ptr %76, align 4, !tbaa !13
  br label %864, !llvm.loop !53

880:                                              ; preds = %867
  br label %881

881:                                              ; preds = %880
  br label %882

882:                                              ; preds = %881
  call void @llvm.lifetime.start.p0(ptr %78) #3
  store i32 0, ptr %78, align 4, !tbaa !13
  br label %883

883:                                              ; preds = %896, %882
  %884 = load i32, ptr %78, align 4, !tbaa !13
  %885 = icmp slt i32 %884, 29
  br i1 %885, label %887, label %886

886:                                              ; preds = %883
  call void @llvm.lifetime.end.p0(ptr %78) #3
  br label %899

887:                                              ; preds = %883
  call void @llvm.lifetime.start.p0(ptr %79) #3
  %888 = load i32, ptr %78, align 4, !tbaa !13
  %889 = sext i32 %888 to i64
  %890 = getelementptr inbounds [29 x i64], ptr @V64, i64 0, i64 %889
  %891 = load i64, ptr %890, align 8, !tbaa !11
  store i64 %891, ptr %79, align 8, !tbaa !11
  %892 = load i64, ptr %79, align 8, !tbaa !11
  %893 = udiv i64 %892, 1000
  call void @mix(i64 noundef %893)
  %894 = load i64, ptr %79, align 8, !tbaa !11
  %895 = urem i64 %894, 1000
  call void @mix(i64 noundef %895)
  call void @llvm.lifetime.end.p0(ptr %79) #3
  br label %896

896:                                              ; preds = %887
  %897 = load i32, ptr %78, align 4, !tbaa !13
  %898 = add nsw i32 %897, 1
  store i32 %898, ptr %78, align 4, !tbaa !13
  br label %883, !llvm.loop !54

899:                                              ; preds = %886
  br label %900

900:                                              ; preds = %899
  %901 = load i64, ptr @h, align 8, !tbaa !11
  %902 = call signext i32 (ptr, ...) @printf(ptr noundef @.str.4, i64 noundef %901)
  br label %903

903:                                              ; preds = %900
  call void @llvm.lifetime.start.p0(ptr %80) #3
  store i32 0, ptr %80, align 4, !tbaa !13
  br label %904

904:                                              ; preds = %921, %903
  %905 = load i32, ptr %80, align 4, !tbaa !13
  %906 = icmp slt i32 %905, 37
  br i1 %906, label %908, label %907

907:                                              ; preds = %904
  call void @llvm.lifetime.end.p0(ptr %80) #3
  br label %924

908:                                              ; preds = %904
  %909 = load i32, ptr %80, align 4, !tbaa !13
  %910 = sext i32 %909 to i64
  %911 = getelementptr inbounds [37 x i32], ptr @V32, i64 0, i64 %910
  %912 = load i32, ptr %911, align 4, !tbaa !13
  %913 = mul nsw i32 %912, 3
  %914 = zext i32 %913 to i64
  call void @mix(i64 noundef %914)
  %915 = load i32, ptr %80, align 4, !tbaa !13
  %916 = sext i32 %915 to i64
  %917 = getelementptr inbounds [37 x i32], ptr @V32, i64 0, i64 %916
  %918 = load i32, ptr %917, align 4, !tbaa !13
  %919 = mul i32 %918, 3
  %920 = zext i32 %919 to i64
  call void @mix(i64 noundef %920)
  br label %921

921:                                              ; preds = %908
  %922 = load i32, ptr %80, align 4, !tbaa !13
  %923 = add nsw i32 %922, 1
  store i32 %923, ptr %80, align 4, !tbaa !13
  br label %904, !llvm.loop !55

924:                                              ; preds = %907
  br label %925

925:                                              ; preds = %924
  br label %926

926:                                              ; preds = %925
  call void @llvm.lifetime.start.p0(ptr %81) #3
  store i32 0, ptr %81, align 4, !tbaa !13
  br label %927

927:                                              ; preds = %944, %926
  %928 = load i32, ptr %81, align 4, !tbaa !13
  %929 = icmp slt i32 %928, 37
  br i1 %929, label %931, label %930

930:                                              ; preds = %927
  call void @llvm.lifetime.end.p0(ptr %81) #3
  br label %947

931:                                              ; preds = %927
  %932 = load i32, ptr %81, align 4, !tbaa !13
  %933 = sext i32 %932 to i64
  %934 = getelementptr inbounds [37 x i32], ptr @V32, i64 0, i64 %933
  %935 = load i32, ptr %934, align 4, !tbaa !13
  %936 = mul nsw i32 %935, 5
  %937 = zext i32 %936 to i64
  call void @mix(i64 noundef %937)
  %938 = load i32, ptr %81, align 4, !tbaa !13
  %939 = sext i32 %938 to i64
  %940 = getelementptr inbounds [37 x i32], ptr @V32, i64 0, i64 %939
  %941 = load i32, ptr %940, align 4, !tbaa !13
  %942 = mul i32 %941, 5
  %943 = zext i32 %942 to i64
  call void @mix(i64 noundef %943)
  br label %944

944:                                              ; preds = %931
  %945 = load i32, ptr %81, align 4, !tbaa !13
  %946 = add nsw i32 %945, 1
  store i32 %946, ptr %81, align 4, !tbaa !13
  br label %927, !llvm.loop !56

947:                                              ; preds = %930
  br label %948

948:                                              ; preds = %947
  br label %949

949:                                              ; preds = %948
  call void @llvm.lifetime.start.p0(ptr %82) #3
  store i32 0, ptr %82, align 4, !tbaa !13
  br label %950

950:                                              ; preds = %967, %949
  %951 = load i32, ptr %82, align 4, !tbaa !13
  %952 = icmp slt i32 %951, 37
  br i1 %952, label %954, label %953

953:                                              ; preds = %950
  call void @llvm.lifetime.end.p0(ptr %82) #3
  br label %970

954:                                              ; preds = %950
  %955 = load i32, ptr %82, align 4, !tbaa !13
  %956 = sext i32 %955 to i64
  %957 = getelementptr inbounds [37 x i32], ptr @V32, i64 0, i64 %956
  %958 = load i32, ptr %957, align 4, !tbaa !13
  %959 = mul nsw i32 %958, 6
  %960 = zext i32 %959 to i64
  call void @mix(i64 noundef %960)
  %961 = load i32, ptr %82, align 4, !tbaa !13
  %962 = sext i32 %961 to i64
  %963 = getelementptr inbounds [37 x i32], ptr @V32, i64 0, i64 %962
  %964 = load i32, ptr %963, align 4, !tbaa !13
  %965 = mul i32 %964, 6
  %966 = zext i32 %965 to i64
  call void @mix(i64 noundef %966)
  br label %967

967:                                              ; preds = %954
  %968 = load i32, ptr %82, align 4, !tbaa !13
  %969 = add nsw i32 %968, 1
  store i32 %969, ptr %82, align 4, !tbaa !13
  br label %950, !llvm.loop !57

970:                                              ; preds = %953
  br label %971

971:                                              ; preds = %970
  br label %972

972:                                              ; preds = %971
  call void @llvm.lifetime.start.p0(ptr %83) #3
  store i32 0, ptr %83, align 4, !tbaa !13
  br label %973

973:                                              ; preds = %990, %972
  %974 = load i32, ptr %83, align 4, !tbaa !13
  %975 = icmp slt i32 %974, 37
  br i1 %975, label %977, label %976

976:                                              ; preds = %973
  call void @llvm.lifetime.end.p0(ptr %83) #3
  br label %993

977:                                              ; preds = %973
  %978 = load i32, ptr %83, align 4, !tbaa !13
  %979 = sext i32 %978 to i64
  %980 = getelementptr inbounds [37 x i32], ptr @V32, i64 0, i64 %979
  %981 = load i32, ptr %980, align 4, !tbaa !13
  %982 = mul nsw i32 %981, 7
  %983 = zext i32 %982 to i64
  call void @mix(i64 noundef %983)
  %984 = load i32, ptr %83, align 4, !tbaa !13
  %985 = sext i32 %984 to i64
  %986 = getelementptr inbounds [37 x i32], ptr @V32, i64 0, i64 %985
  %987 = load i32, ptr %986, align 4, !tbaa !13
  %988 = mul i32 %987, 7
  %989 = zext i32 %988 to i64
  call void @mix(i64 noundef %989)
  br label %990

990:                                              ; preds = %977
  %991 = load i32, ptr %83, align 4, !tbaa !13
  %992 = add nsw i32 %991, 1
  store i32 %992, ptr %83, align 4, !tbaa !13
  br label %973, !llvm.loop !58

993:                                              ; preds = %976
  br label %994

994:                                              ; preds = %993
  br label %995

995:                                              ; preds = %994
  call void @llvm.lifetime.start.p0(ptr %84) #3
  store i32 0, ptr %84, align 4, !tbaa !13
  br label %996

996:                                              ; preds = %1013, %995
  %997 = load i32, ptr %84, align 4, !tbaa !13
  %998 = icmp slt i32 %997, 37
  br i1 %998, label %1000, label %999

999:                                              ; preds = %996
  call void @llvm.lifetime.end.p0(ptr %84) #3
  br label %1016

1000:                                             ; preds = %996
  %1001 = load i32, ptr %84, align 4, !tbaa !13
  %1002 = sext i32 %1001 to i64
  %1003 = getelementptr inbounds [37 x i32], ptr @V32, i64 0, i64 %1002
  %1004 = load i32, ptr %1003, align 4, !tbaa !13
  %1005 = mul nsw i32 %1004, 9
  %1006 = zext i32 %1005 to i64
  call void @mix(i64 noundef %1006)
  %1007 = load i32, ptr %84, align 4, !tbaa !13
  %1008 = sext i32 %1007 to i64
  %1009 = getelementptr inbounds [37 x i32], ptr @V32, i64 0, i64 %1008
  %1010 = load i32, ptr %1009, align 4, !tbaa !13
  %1011 = mul i32 %1010, 9
  %1012 = zext i32 %1011 to i64
  call void @mix(i64 noundef %1012)
  br label %1013

1013:                                             ; preds = %1000
  %1014 = load i32, ptr %84, align 4, !tbaa !13
  %1015 = add nsw i32 %1014, 1
  store i32 %1015, ptr %84, align 4, !tbaa !13
  br label %996, !llvm.loop !59

1016:                                             ; preds = %999
  br label %1017

1017:                                             ; preds = %1016
  br label %1018

1018:                                             ; preds = %1017
  call void @llvm.lifetime.start.p0(ptr %85) #3
  store i32 0, ptr %85, align 4, !tbaa !13
  br label %1019

1019:                                             ; preds = %1036, %1018
  %1020 = load i32, ptr %85, align 4, !tbaa !13
  %1021 = icmp slt i32 %1020, 37
  br i1 %1021, label %1023, label %1022

1022:                                             ; preds = %1019
  call void @llvm.lifetime.end.p0(ptr %85) #3
  br label %1039

1023:                                             ; preds = %1019
  %1024 = load i32, ptr %85, align 4, !tbaa !13
  %1025 = sext i32 %1024 to i64
  %1026 = getelementptr inbounds [37 x i32], ptr @V32, i64 0, i64 %1025
  %1027 = load i32, ptr %1026, align 4, !tbaa !13
  %1028 = mul nsw i32 %1027, 10
  %1029 = zext i32 %1028 to i64
  call void @mix(i64 noundef %1029)
  %1030 = load i32, ptr %85, align 4, !tbaa !13
  %1031 = sext i32 %1030 to i64
  %1032 = getelementptr inbounds [37 x i32], ptr @V32, i64 0, i64 %1031
  %1033 = load i32, ptr %1032, align 4, !tbaa !13
  %1034 = mul i32 %1033, 10
  %1035 = zext i32 %1034 to i64
  call void @mix(i64 noundef %1035)
  br label %1036

1036:                                             ; preds = %1023
  %1037 = load i32, ptr %85, align 4, !tbaa !13
  %1038 = add nsw i32 %1037, 1
  store i32 %1038, ptr %85, align 4, !tbaa !13
  br label %1019, !llvm.loop !60

1039:                                             ; preds = %1022
  br label %1040

1040:                                             ; preds = %1039
  br label %1041

1041:                                             ; preds = %1040
  call void @llvm.lifetime.start.p0(ptr %86) #3
  store i32 0, ptr %86, align 4, !tbaa !13
  br label %1042

1042:                                             ; preds = %1059, %1041
  %1043 = load i32, ptr %86, align 4, !tbaa !13
  %1044 = icmp slt i32 %1043, 37
  br i1 %1044, label %1046, label %1045

1045:                                             ; preds = %1042
  call void @llvm.lifetime.end.p0(ptr %86) #3
  br label %1062

1046:                                             ; preds = %1042
  %1047 = load i32, ptr %86, align 4, !tbaa !13
  %1048 = sext i32 %1047 to i64
  %1049 = getelementptr inbounds [37 x i32], ptr @V32, i64 0, i64 %1048
  %1050 = load i32, ptr %1049, align 4, !tbaa !13
  %1051 = mul nsw i32 %1050, 12
  %1052 = zext i32 %1051 to i64
  call void @mix(i64 noundef %1052)
  %1053 = load i32, ptr %86, align 4, !tbaa !13
  %1054 = sext i32 %1053 to i64
  %1055 = getelementptr inbounds [37 x i32], ptr @V32, i64 0, i64 %1054
  %1056 = load i32, ptr %1055, align 4, !tbaa !13
  %1057 = mul i32 %1056, 12
  %1058 = zext i32 %1057 to i64
  call void @mix(i64 noundef %1058)
  br label %1059

1059:                                             ; preds = %1046
  %1060 = load i32, ptr %86, align 4, !tbaa !13
  %1061 = add nsw i32 %1060, 1
  store i32 %1061, ptr %86, align 4, !tbaa !13
  br label %1042, !llvm.loop !61

1062:                                             ; preds = %1045
  br label %1063

1063:                                             ; preds = %1062
  br label %1064

1064:                                             ; preds = %1063
  call void @llvm.lifetime.start.p0(ptr %87) #3
  store i32 0, ptr %87, align 4, !tbaa !13
  br label %1065

1065:                                             ; preds = %1082, %1064
  %1066 = load i32, ptr %87, align 4, !tbaa !13
  %1067 = icmp slt i32 %1066, 37
  br i1 %1067, label %1069, label %1068

1068:                                             ; preds = %1065
  call void @llvm.lifetime.end.p0(ptr %87) #3
  br label %1085

1069:                                             ; preds = %1065
  %1070 = load i32, ptr %87, align 4, !tbaa !13
  %1071 = sext i32 %1070 to i64
  %1072 = getelementptr inbounds [37 x i32], ptr @V32, i64 0, i64 %1071
  %1073 = load i32, ptr %1072, align 4, !tbaa !13
  %1074 = mul nsw i32 %1073, 15
  %1075 = zext i32 %1074 to i64
  call void @mix(i64 noundef %1075)
  %1076 = load i32, ptr %87, align 4, !tbaa !13
  %1077 = sext i32 %1076 to i64
  %1078 = getelementptr inbounds [37 x i32], ptr @V32, i64 0, i64 %1077
  %1079 = load i32, ptr %1078, align 4, !tbaa !13
  %1080 = mul i32 %1079, 15
  %1081 = zext i32 %1080 to i64
  call void @mix(i64 noundef %1081)
  br label %1082

1082:                                             ; preds = %1069
  %1083 = load i32, ptr %87, align 4, !tbaa !13
  %1084 = add nsw i32 %1083, 1
  store i32 %1084, ptr %87, align 4, !tbaa !13
  br label %1065, !llvm.loop !62

1085:                                             ; preds = %1068
  br label %1086

1086:                                             ; preds = %1085
  br label %1087

1087:                                             ; preds = %1086
  call void @llvm.lifetime.start.p0(ptr %88) #3
  store i32 0, ptr %88, align 4, !tbaa !13
  br label %1088

1088:                                             ; preds = %1105, %1087
  %1089 = load i32, ptr %88, align 4, !tbaa !13
  %1090 = icmp slt i32 %1089, 37
  br i1 %1090, label %1092, label %1091

1091:                                             ; preds = %1088
  call void @llvm.lifetime.end.p0(ptr %88) #3
  br label %1108

1092:                                             ; preds = %1088
  %1093 = load i32, ptr %88, align 4, !tbaa !13
  %1094 = sext i32 %1093 to i64
  %1095 = getelementptr inbounds [37 x i32], ptr @V32, i64 0, i64 %1094
  %1096 = load i32, ptr %1095, align 4, !tbaa !13
  %1097 = mul nsw i32 %1096, 24
  %1098 = zext i32 %1097 to i64
  call void @mix(i64 noundef %1098)
  %1099 = load i32, ptr %88, align 4, !tbaa !13
  %1100 = sext i32 %1099 to i64
  %1101 = getelementptr inbounds [37 x i32], ptr @V32, i64 0, i64 %1100
  %1102 = load i32, ptr %1101, align 4, !tbaa !13
  %1103 = mul i32 %1102, 24
  %1104 = zext i32 %1103 to i64
  call void @mix(i64 noundef %1104)
  br label %1105

1105:                                             ; preds = %1092
  %1106 = load i32, ptr %88, align 4, !tbaa !13
  %1107 = add nsw i32 %1106, 1
  store i32 %1107, ptr %88, align 4, !tbaa !13
  br label %1088, !llvm.loop !63

1108:                                             ; preds = %1091
  br label %1109

1109:                                             ; preds = %1108
  br label %1110

1110:                                             ; preds = %1109
  call void @llvm.lifetime.start.p0(ptr %89) #3
  store i32 0, ptr %89, align 4, !tbaa !13
  br label %1111

1111:                                             ; preds = %1128, %1110
  %1112 = load i32, ptr %89, align 4, !tbaa !13
  %1113 = icmp slt i32 %1112, 37
  br i1 %1113, label %1115, label %1114

1114:                                             ; preds = %1111
  call void @llvm.lifetime.end.p0(ptr %89) #3
  br label %1131

1115:                                             ; preds = %1111
  %1116 = load i32, ptr %89, align 4, !tbaa !13
  %1117 = sext i32 %1116 to i64
  %1118 = getelementptr inbounds [37 x i32], ptr @V32, i64 0, i64 %1117
  %1119 = load i32, ptr %1118, align 4, !tbaa !13
  %1120 = mul nsw i32 %1119, 40
  %1121 = zext i32 %1120 to i64
  call void @mix(i64 noundef %1121)
  %1122 = load i32, ptr %89, align 4, !tbaa !13
  %1123 = sext i32 %1122 to i64
  %1124 = getelementptr inbounds [37 x i32], ptr @V32, i64 0, i64 %1123
  %1125 = load i32, ptr %1124, align 4, !tbaa !13
  %1126 = mul i32 %1125, 40
  %1127 = zext i32 %1126 to i64
  call void @mix(i64 noundef %1127)
  br label %1128

1128:                                             ; preds = %1115
  %1129 = load i32, ptr %89, align 4, !tbaa !13
  %1130 = add nsw i32 %1129, 1
  store i32 %1130, ptr %89, align 4, !tbaa !13
  br label %1111, !llvm.loop !64

1131:                                             ; preds = %1114
  br label %1132

1132:                                             ; preds = %1131
  br label %1133

1133:                                             ; preds = %1132
  call void @llvm.lifetime.start.p0(ptr %90) #3
  store i32 0, ptr %90, align 4, !tbaa !13
  br label %1134

1134:                                             ; preds = %1151, %1133
  %1135 = load i32, ptr %90, align 4, !tbaa !13
  %1136 = icmp slt i32 %1135, 37
  br i1 %1136, label %1138, label %1137

1137:                                             ; preds = %1134
  call void @llvm.lifetime.end.p0(ptr %90) #3
  br label %1154

1138:                                             ; preds = %1134
  %1139 = load i32, ptr %90, align 4, !tbaa !13
  %1140 = sext i32 %1139 to i64
  %1141 = getelementptr inbounds [37 x i32], ptr @V32, i64 0, i64 %1140
  %1142 = load i32, ptr %1141, align 4, !tbaa !13
  %1143 = mul nsw i32 %1142, 63
  %1144 = zext i32 %1143 to i64
  call void @mix(i64 noundef %1144)
  %1145 = load i32, ptr %90, align 4, !tbaa !13
  %1146 = sext i32 %1145 to i64
  %1147 = getelementptr inbounds [37 x i32], ptr @V32, i64 0, i64 %1146
  %1148 = load i32, ptr %1147, align 4, !tbaa !13
  %1149 = mul i32 %1148, 63
  %1150 = zext i32 %1149 to i64
  call void @mix(i64 noundef %1150)
  br label %1151

1151:                                             ; preds = %1138
  %1152 = load i32, ptr %90, align 4, !tbaa !13
  %1153 = add nsw i32 %1152, 1
  store i32 %1153, ptr %90, align 4, !tbaa !13
  br label %1134, !llvm.loop !65

1154:                                             ; preds = %1137
  br label %1155

1155:                                             ; preds = %1154
  br label %1156

1156:                                             ; preds = %1155
  call void @llvm.lifetime.start.p0(ptr %91) #3
  store i32 0, ptr %91, align 4, !tbaa !13
  br label %1157

1157:                                             ; preds = %1174, %1156
  %1158 = load i32, ptr %91, align 4, !tbaa !13
  %1159 = icmp slt i32 %1158, 37
  br i1 %1159, label %1161, label %1160

1160:                                             ; preds = %1157
  call void @llvm.lifetime.end.p0(ptr %91) #3
  br label %1177

1161:                                             ; preds = %1157
  %1162 = load i32, ptr %91, align 4, !tbaa !13
  %1163 = sext i32 %1162 to i64
  %1164 = getelementptr inbounds [37 x i32], ptr @V32, i64 0, i64 %1163
  %1165 = load i32, ptr %1164, align 4, !tbaa !13
  %1166 = mul nsw i32 %1165, 65
  %1167 = zext i32 %1166 to i64
  call void @mix(i64 noundef %1167)
  %1168 = load i32, ptr %91, align 4, !tbaa !13
  %1169 = sext i32 %1168 to i64
  %1170 = getelementptr inbounds [37 x i32], ptr @V32, i64 0, i64 %1169
  %1171 = load i32, ptr %1170, align 4, !tbaa !13
  %1172 = mul i32 %1171, 65
  %1173 = zext i32 %1172 to i64
  call void @mix(i64 noundef %1173)
  br label %1174

1174:                                             ; preds = %1161
  %1175 = load i32, ptr %91, align 4, !tbaa !13
  %1176 = add nsw i32 %1175, 1
  store i32 %1176, ptr %91, align 4, !tbaa !13
  br label %1157, !llvm.loop !66

1177:                                             ; preds = %1160
  br label %1178

1178:                                             ; preds = %1177
  br label %1179

1179:                                             ; preds = %1178
  call void @llvm.lifetime.start.p0(ptr %92) #3
  store i32 0, ptr %92, align 4, !tbaa !13
  br label %1180

1180:                                             ; preds = %1197, %1179
  %1181 = load i32, ptr %92, align 4, !tbaa !13
  %1182 = icmp slt i32 %1181, 37
  br i1 %1182, label %1184, label %1183

1183:                                             ; preds = %1180
  call void @llvm.lifetime.end.p0(ptr %92) #3
  br label %1200

1184:                                             ; preds = %1180
  %1185 = load i32, ptr %92, align 4, !tbaa !13
  %1186 = sext i32 %1185 to i64
  %1187 = getelementptr inbounds [37 x i32], ptr @V32, i64 0, i64 %1186
  %1188 = load i32, ptr %1187, align 4, !tbaa !13
  %1189 = mul nsw i32 %1188, 1000
  %1190 = zext i32 %1189 to i64
  call void @mix(i64 noundef %1190)
  %1191 = load i32, ptr %92, align 4, !tbaa !13
  %1192 = sext i32 %1191 to i64
  %1193 = getelementptr inbounds [37 x i32], ptr @V32, i64 0, i64 %1192
  %1194 = load i32, ptr %1193, align 4, !tbaa !13
  %1195 = mul i32 %1194, 1000
  %1196 = zext i32 %1195 to i64
  call void @mix(i64 noundef %1196)
  br label %1197

1197:                                             ; preds = %1184
  %1198 = load i32, ptr %92, align 4, !tbaa !13
  %1199 = add nsw i32 %1198, 1
  store i32 %1199, ptr %92, align 4, !tbaa !13
  br label %1180, !llvm.loop !67

1200:                                             ; preds = %1183
  br label %1201

1201:                                             ; preds = %1200
  br label %1202

1202:                                             ; preds = %1201
  call void @llvm.lifetime.start.p0(ptr %93) #3
  store i32 0, ptr %93, align 4, !tbaa !13
  br label %1203

1203:                                             ; preds = %1220, %1202
  %1204 = load i32, ptr %93, align 4, !tbaa !13
  %1205 = icmp slt i32 %1204, 37
  br i1 %1205, label %1207, label %1206

1206:                                             ; preds = %1203
  call void @llvm.lifetime.end.p0(ptr %93) #3
  br label %1223

1207:                                             ; preds = %1203
  %1208 = load i32, ptr %93, align 4, !tbaa !13
  %1209 = sext i32 %1208 to i64
  %1210 = getelementptr inbounds [37 x i32], ptr @V32, i64 0, i64 %1209
  %1211 = load i32, ptr %1210, align 4, !tbaa !13
  %1212 = mul nsw i32 %1211, -3
  %1213 = zext i32 %1212 to i64
  call void @mix(i64 noundef %1213)
  %1214 = load i32, ptr %93, align 4, !tbaa !13
  %1215 = sext i32 %1214 to i64
  %1216 = getelementptr inbounds [37 x i32], ptr @V32, i64 0, i64 %1215
  %1217 = load i32, ptr %1216, align 4, !tbaa !13
  %1218 = mul i32 %1217, -3
  %1219 = zext i32 %1218 to i64
  call void @mix(i64 noundef %1219)
  br label %1220

1220:                                             ; preds = %1207
  %1221 = load i32, ptr %93, align 4, !tbaa !13
  %1222 = add nsw i32 %1221, 1
  store i32 %1222, ptr %93, align 4, !tbaa !13
  br label %1203, !llvm.loop !68

1223:                                             ; preds = %1206
  br label %1224

1224:                                             ; preds = %1223
  %1225 = load i64, ptr @h, align 8, !tbaa !11
  %1226 = call signext i32 (ptr, ...) @printf(ptr noundef @.str.5, i64 noundef %1225)
  br label %1227

1227:                                             ; preds = %1224
  call void @llvm.lifetime.start.p0(ptr %94) #3
  store i32 0, ptr %94, align 4, !tbaa !13
  br label %1228

1228:                                             ; preds = %1238, %1227
  %1229 = load i32, ptr %94, align 4, !tbaa !13
  %1230 = icmp slt i32 %1229, 29
  br i1 %1230, label %1232, label %1231

1231:                                             ; preds = %1228
  call void @llvm.lifetime.end.p0(ptr %94) #3
  br label %1241

1232:                                             ; preds = %1228
  %1233 = load i32, ptr %94, align 4, !tbaa !13
  %1234 = sext i32 %1233 to i64
  %1235 = getelementptr inbounds [29 x i64], ptr @V64, i64 0, i64 %1234
  %1236 = load i64, ptr %1235, align 8, !tbaa !11
  %1237 = mul i64 %1236, 3
  call void @mix(i64 noundef %1237)
  br label %1238

1238:                                             ; preds = %1232
  %1239 = load i32, ptr %94, align 4, !tbaa !13
  %1240 = add nsw i32 %1239, 1
  store i32 %1240, ptr %94, align 4, !tbaa !13
  br label %1228, !llvm.loop !69

1241:                                             ; preds = %1231
  br label %1242

1242:                                             ; preds = %1241
  br label %1243

1243:                                             ; preds = %1242
  call void @llvm.lifetime.start.p0(ptr %95) #3
  store i32 0, ptr %95, align 4, !tbaa !13
  br label %1244

1244:                                             ; preds = %1254, %1243
  %1245 = load i32, ptr %95, align 4, !tbaa !13
  %1246 = icmp slt i32 %1245, 29
  br i1 %1246, label %1248, label %1247

1247:                                             ; preds = %1244
  call void @llvm.lifetime.end.p0(ptr %95) #3
  br label %1257

1248:                                             ; preds = %1244
  %1249 = load i32, ptr %95, align 4, !tbaa !13
  %1250 = sext i32 %1249 to i64
  %1251 = getelementptr inbounds [29 x i64], ptr @V64, i64 0, i64 %1250
  %1252 = load i64, ptr %1251, align 8, !tbaa !11
  %1253 = mul i64 %1252, 5
  call void @mix(i64 noundef %1253)
  br label %1254

1254:                                             ; preds = %1248
  %1255 = load i32, ptr %95, align 4, !tbaa !13
  %1256 = add nsw i32 %1255, 1
  store i32 %1256, ptr %95, align 4, !tbaa !13
  br label %1244, !llvm.loop !70

1257:                                             ; preds = %1247
  br label %1258

1258:                                             ; preds = %1257
  br label %1259

1259:                                             ; preds = %1258
  call void @llvm.lifetime.start.p0(ptr %96) #3
  store i32 0, ptr %96, align 4, !tbaa !13
  br label %1260

1260:                                             ; preds = %1270, %1259
  %1261 = load i32, ptr %96, align 4, !tbaa !13
  %1262 = icmp slt i32 %1261, 29
  br i1 %1262, label %1264, label %1263

1263:                                             ; preds = %1260
  call void @llvm.lifetime.end.p0(ptr %96) #3
  br label %1273

1264:                                             ; preds = %1260
  %1265 = load i32, ptr %96, align 4, !tbaa !13
  %1266 = sext i32 %1265 to i64
  %1267 = getelementptr inbounds [29 x i64], ptr @V64, i64 0, i64 %1266
  %1268 = load i64, ptr %1267, align 8, !tbaa !11
  %1269 = mul i64 %1268, 7
  call void @mix(i64 noundef %1269)
  br label %1270

1270:                                             ; preds = %1264
  %1271 = load i32, ptr %96, align 4, !tbaa !13
  %1272 = add nsw i32 %1271, 1
  store i32 %1272, ptr %96, align 4, !tbaa !13
  br label %1260, !llvm.loop !71

1273:                                             ; preds = %1263
  br label %1274

1274:                                             ; preds = %1273
  br label %1275

1275:                                             ; preds = %1274
  call void @llvm.lifetime.start.p0(ptr %97) #3
  store i32 0, ptr %97, align 4, !tbaa !13
  br label %1276

1276:                                             ; preds = %1286, %1275
  %1277 = load i32, ptr %97, align 4, !tbaa !13
  %1278 = icmp slt i32 %1277, 29
  br i1 %1278, label %1280, label %1279

1279:                                             ; preds = %1276
  call void @llvm.lifetime.end.p0(ptr %97) #3
  br label %1289

1280:                                             ; preds = %1276
  %1281 = load i32, ptr %97, align 4, !tbaa !13
  %1282 = sext i32 %1281 to i64
  %1283 = getelementptr inbounds [29 x i64], ptr @V64, i64 0, i64 %1282
  %1284 = load i64, ptr %1283, align 8, !tbaa !11
  %1285 = mul i64 %1284, 24
  call void @mix(i64 noundef %1285)
  br label %1286

1286:                                             ; preds = %1280
  %1287 = load i32, ptr %97, align 4, !tbaa !13
  %1288 = add nsw i32 %1287, 1
  store i32 %1288, ptr %97, align 4, !tbaa !13
  br label %1276, !llvm.loop !72

1289:                                             ; preds = %1279
  br label %1290

1290:                                             ; preds = %1289
  br label %1291

1291:                                             ; preds = %1290
  call void @llvm.lifetime.start.p0(ptr %98) #3
  store i32 0, ptr %98, align 4, !tbaa !13
  br label %1292

1292:                                             ; preds = %1302, %1291
  %1293 = load i32, ptr %98, align 4, !tbaa !13
  %1294 = icmp slt i32 %1293, 29
  br i1 %1294, label %1296, label %1295

1295:                                             ; preds = %1292
  call void @llvm.lifetime.end.p0(ptr %98) #3
  br label %1305

1296:                                             ; preds = %1292
  %1297 = load i32, ptr %98, align 4, !tbaa !13
  %1298 = sext i32 %1297 to i64
  %1299 = getelementptr inbounds [29 x i64], ptr @V64, i64 0, i64 %1298
  %1300 = load i64, ptr %1299, align 8, !tbaa !11
  %1301 = mul i64 %1300, 40
  call void @mix(i64 noundef %1301)
  br label %1302

1302:                                             ; preds = %1296
  %1303 = load i32, ptr %98, align 4, !tbaa !13
  %1304 = add nsw i32 %1303, 1
  store i32 %1304, ptr %98, align 4, !tbaa !13
  br label %1292, !llvm.loop !73

1305:                                             ; preds = %1295
  br label %1306

1306:                                             ; preds = %1305
  br label %1307

1307:                                             ; preds = %1306
  call void @llvm.lifetime.start.p0(ptr %99) #3
  store i32 0, ptr %99, align 4, !tbaa !13
  br label %1308

1308:                                             ; preds = %1318, %1307
  %1309 = load i32, ptr %99, align 4, !tbaa !13
  %1310 = icmp slt i32 %1309, 29
  br i1 %1310, label %1312, label %1311

1311:                                             ; preds = %1308
  call void @llvm.lifetime.end.p0(ptr %99) #3
  br label %1321

1312:                                             ; preds = %1308
  %1313 = load i32, ptr %99, align 4, !tbaa !13
  %1314 = sext i32 %1313 to i64
  %1315 = getelementptr inbounds [29 x i64], ptr @V64, i64 0, i64 %1314
  %1316 = load i64, ptr %1315, align 8, !tbaa !11
  %1317 = mul i64 %1316, 96
  call void @mix(i64 noundef %1317)
  br label %1318

1318:                                             ; preds = %1312
  %1319 = load i32, ptr %99, align 4, !tbaa !13
  %1320 = add nsw i32 %1319, 1
  store i32 %1320, ptr %99, align 4, !tbaa !13
  br label %1308, !llvm.loop !74

1321:                                             ; preds = %1311
  br label %1322

1322:                                             ; preds = %1321
  br label %1323

1323:                                             ; preds = %1322
  call void @llvm.lifetime.start.p0(ptr %100) #3
  store i32 0, ptr %100, align 4, !tbaa !13
  br label %1324

1324:                                             ; preds = %1334, %1323
  %1325 = load i32, ptr %100, align 4, !tbaa !13
  %1326 = icmp slt i32 %1325, 29
  br i1 %1326, label %1328, label %1327

1327:                                             ; preds = %1324
  call void @llvm.lifetime.end.p0(ptr %100) #3
  br label %1337

1328:                                             ; preds = %1324
  %1329 = load i32, ptr %100, align 4, !tbaa !13
  %1330 = sext i32 %1329 to i64
  %1331 = getelementptr inbounds [29 x i64], ptr @V64, i64 0, i64 %1330
  %1332 = load i64, ptr %1331, align 8, !tbaa !11
  %1333 = mul i64 %1332, 255
  call void @mix(i64 noundef %1333)
  br label %1334

1334:                                             ; preds = %1328
  %1335 = load i32, ptr %100, align 4, !tbaa !13
  %1336 = add nsw i32 %1335, 1
  store i32 %1336, ptr %100, align 4, !tbaa !13
  br label %1324, !llvm.loop !75

1337:                                             ; preds = %1327
  br label %1338

1338:                                             ; preds = %1337
  br label %1339

1339:                                             ; preds = %1338
  call void @llvm.lifetime.start.p0(ptr %101) #3
  store i32 0, ptr %101, align 4, !tbaa !13
  br label %1340

1340:                                             ; preds = %1350, %1339
  %1341 = load i32, ptr %101, align 4, !tbaa !13
  %1342 = icmp slt i32 %1341, 29
  br i1 %1342, label %1344, label %1343

1343:                                             ; preds = %1340
  call void @llvm.lifetime.end.p0(ptr %101) #3
  br label %1353

1344:                                             ; preds = %1340
  %1345 = load i32, ptr %101, align 4, !tbaa !13
  %1346 = sext i32 %1345 to i64
  %1347 = getelementptr inbounds [29 x i64], ptr @V64, i64 0, i64 %1346
  %1348 = load i64, ptr %1347, align 8, !tbaa !11
  %1349 = mul i64 %1348, 257
  call void @mix(i64 noundef %1349)
  br label %1350

1350:                                             ; preds = %1344
  %1351 = load i32, ptr %101, align 4, !tbaa !13
  %1352 = add nsw i32 %1351, 1
  store i32 %1352, ptr %101, align 4, !tbaa !13
  br label %1340, !llvm.loop !76

1353:                                             ; preds = %1343
  br label %1354

1354:                                             ; preds = %1353
  br label %1355

1355:                                             ; preds = %1354
  call void @llvm.lifetime.start.p0(ptr %102) #3
  store i32 0, ptr %102, align 4, !tbaa !13
  br label %1356

1356:                                             ; preds = %1366, %1355
  %1357 = load i32, ptr %102, align 4, !tbaa !13
  %1358 = icmp slt i32 %1357, 29
  br i1 %1358, label %1360, label %1359

1359:                                             ; preds = %1356
  call void @llvm.lifetime.end.p0(ptr %102) #3
  br label %1369

1360:                                             ; preds = %1356
  %1361 = load i32, ptr %102, align 4, !tbaa !13
  %1362 = sext i32 %1361 to i64
  %1363 = getelementptr inbounds [29 x i64], ptr @V64, i64 0, i64 %1362
  %1364 = load i64, ptr %1363, align 8, !tbaa !11
  %1365 = mul i64 %1364, 1000
  call void @mix(i64 noundef %1365)
  br label %1366

1366:                                             ; preds = %1360
  %1367 = load i32, ptr %102, align 4, !tbaa !13
  %1368 = add nsw i32 %1367, 1
  store i32 %1368, ptr %102, align 4, !tbaa !13
  br label %1356, !llvm.loop !77

1369:                                             ; preds = %1359
  br label %1370

1370:                                             ; preds = %1369
  br label %1371

1371:                                             ; preds = %1370
  call void @llvm.lifetime.start.p0(ptr %103) #3
  store i32 0, ptr %103, align 4, !tbaa !13
  br label %1372

1372:                                             ; preds = %1382, %1371
  %1373 = load i32, ptr %103, align 4, !tbaa !13
  %1374 = icmp slt i32 %1373, 29
  br i1 %1374, label %1376, label %1375

1375:                                             ; preds = %1372
  call void @llvm.lifetime.end.p0(ptr %103) #3
  br label %1385

1376:                                             ; preds = %1372
  %1377 = load i32, ptr %103, align 4, !tbaa !13
  %1378 = sext i32 %1377 to i64
  %1379 = getelementptr inbounds [29 x i64], ptr @V64, i64 0, i64 %1378
  %1380 = load i64, ptr %1379, align 8, !tbaa !11
  %1381 = mul i64 %1380, 2147483647
  call void @mix(i64 noundef %1381)
  br label %1382

1382:                                             ; preds = %1376
  %1383 = load i32, ptr %103, align 4, !tbaa !13
  %1384 = add nsw i32 %1383, 1
  store i32 %1384, ptr %103, align 4, !tbaa !13
  br label %1372, !llvm.loop !78

1385:                                             ; preds = %1375
  br label %1386

1386:                                             ; preds = %1385
  br label %1387

1387:                                             ; preds = %1386
  call void @llvm.lifetime.start.p0(ptr %104) #3
  store i32 0, ptr %104, align 4, !tbaa !13
  br label %1388

1388:                                             ; preds = %1398, %1387
  %1389 = load i32, ptr %104, align 4, !tbaa !13
  %1390 = icmp slt i32 %1389, 29
  br i1 %1390, label %1392, label %1391

1391:                                             ; preds = %1388
  call void @llvm.lifetime.end.p0(ptr %104) #3
  br label %1401

1392:                                             ; preds = %1388
  %1393 = load i32, ptr %104, align 4, !tbaa !13
  %1394 = sext i32 %1393 to i64
  %1395 = getelementptr inbounds [29 x i64], ptr @V64, i64 0, i64 %1394
  %1396 = load i64, ptr %1395, align 8, !tbaa !11
  %1397 = mul i64 %1396, -5
  call void @mix(i64 noundef %1397)
  br label %1398

1398:                                             ; preds = %1392
  %1399 = load i32, ptr %104, align 4, !tbaa !13
  %1400 = add nsw i32 %1399, 1
  store i32 %1400, ptr %104, align 4, !tbaa !13
  br label %1388, !llvm.loop !79

1401:                                             ; preds = %1391
  br label %1402

1402:                                             ; preds = %1401
  %1403 = load i64, ptr @h, align 8, !tbaa !11
  %1404 = call signext i32 (ptr, ...) @printf(ptr noundef @.str.6, i64 noundef %1403)
  call void @llvm.lifetime.start.p0(ptr %105) #3
  store i32 0, ptr %105, align 4, !tbaa !13
  br label %1405

1405:                                             ; preds = %1439, %1402
  %1406 = load i32, ptr %105, align 4, !tbaa !13
  %1407 = icmp slt i32 %1406, 40
  br i1 %1407, label %1409, label %1408

1408:                                             ; preds = %1405
  store i32 322, ptr %106, align 4
  call void @llvm.lifetime.end.p0(ptr %105) #3
  br label %1442

1409:                                             ; preds = %1405
  call void @llvm.lifetime.start.p0(ptr %107) #3
  store i32 0, ptr %107, align 4, !tbaa !13
  br label %1410

1410:                                             ; preds = %1435, %1409
  %1411 = load i32, ptr %107, align 4, !tbaa !13
  %1412 = icmp slt i32 %1411, 40
  br i1 %1412, label %1414, label %1413

1413:                                             ; preds = %1410
  store i32 325, ptr %106, align 4
  call void @llvm.lifetime.end.p0(ptr %107) #3
  br label %1438

1414:                                             ; preds = %1410
  %1415 = load i32, ptr %105, align 4, !tbaa !13
  %1416 = sext i32 %1415 to i64
  %1417 = getelementptr inbounds [40 x %struct.p16], ptr @a16, i64 0, i64 %1416
  %1418 = load i32, ptr %107, align 4, !tbaa !13
  %1419 = sext i32 %1418 to i64
  %1420 = getelementptr inbounds [40 x %struct.p16], ptr @a16, i64 0, i64 %1419
  %1421 = ptrtoint ptr %1417 to i64
  %1422 = ptrtoint ptr %1420 to i64
  %1423 = sub i64 %1421, %1422
  %1424 = sdiv exact i64 %1423, 16
  call void @mix(i64 noundef %1424)
  %1425 = load i32, ptr %105, align 4, !tbaa !13
  %1426 = sext i32 %1425 to i64
  %1427 = getelementptr inbounds [40 x %struct.p24], ptr @a24, i64 0, i64 %1426
  %1428 = load i32, ptr %107, align 4, !tbaa !13
  %1429 = sext i32 %1428 to i64
  %1430 = getelementptr inbounds [40 x %struct.p24], ptr @a24, i64 0, i64 %1429
  %1431 = ptrtoint ptr %1427 to i64
  %1432 = ptrtoint ptr %1430 to i64
  %1433 = sub i64 %1431, %1432
  %1434 = sdiv exact i64 %1433, 24
  call void @mix(i64 noundef %1434)
  br label %1435

1435:                                             ; preds = %1414
  %1436 = load i32, ptr %107, align 4, !tbaa !13
  %1437 = add nsw i32 %1436, 7
  store i32 %1437, ptr %107, align 4, !tbaa !13
  br label %1410, !llvm.loop !80

1438:                                             ; preds = %1413
  br label %1439

1439:                                             ; preds = %1438
  %1440 = load i32, ptr %105, align 4, !tbaa !13
  %1441 = add nsw i32 %1440, 1
  store i32 %1441, ptr %105, align 4, !tbaa !13
  br label %1405, !llvm.loop !81

1442:                                             ; preds = %1408
  %1443 = load i64, ptr @h, align 8, !tbaa !11
  %1444 = call signext i32 (ptr, ...) @printf(ptr noundef @.str.7, i64 noundef %1443)
  ret i32 0
}

; Function Attrs: nocallback nofree nosync nounwind willreturn memory(argmem: readwrite)
declare void @llvm.lifetime.start.p0(ptr captures(none)) #1

; Function Attrs: nounwind
define internal void @mix(i64 noundef %0) #0 {
  %2 = alloca i64, align 8
  store i64 %0, ptr %2, align 8, !tbaa !11
  %3 = load i64, ptr @h, align 8, !tbaa !11
  %4 = load i64, ptr %2, align 8, !tbaa !11
  %5 = xor i64 %3, %4
  %6 = mul i64 %5, 1099511628211
  store i64 %6, ptr @h, align 8, !tbaa !11
  ret void
}

; Function Attrs: nocallback nofree nosync nounwind willreturn memory(argmem: readwrite)
declare void @llvm.lifetime.end.p0(ptr captures(none)) #1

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
!13 = !{!8, !8, i64 0}
!14 = distinct !{!14, !15, !16}
!15 = !{!"llvm.loop.mustprogress"}
!16 = !{!"llvm.loop.unroll.disable"}
!17 = distinct !{!17, !15, !16}
!18 = distinct !{!18, !15, !16}
!19 = distinct !{!19, !15, !16}
!20 = distinct !{!20, !15, !16}
!21 = distinct !{!21, !15, !16}
!22 = distinct !{!22, !15, !16}
!23 = distinct !{!23, !15, !16}
!24 = distinct !{!24, !15, !16}
!25 = distinct !{!25, !15, !16}
!26 = distinct !{!26, !15, !16}
!27 = distinct !{!27, !15, !16}
!28 = distinct !{!28, !15, !16}
!29 = distinct !{!29, !15, !16}
!30 = distinct !{!30, !15, !16}
!31 = distinct !{!31, !15, !16}
!32 = distinct !{!32, !15, !16}
!33 = distinct !{!33, !15, !16}
!34 = distinct !{!34, !15, !16}
!35 = distinct !{!35, !15, !16}
!36 = distinct !{!36, !15, !16}
!37 = distinct !{!37, !15, !16}
!38 = distinct !{!38, !15, !16}
!39 = distinct !{!39, !15, !16}
!40 = distinct !{!40, !15, !16}
!41 = distinct !{!41, !15, !16}
!42 = distinct !{!42, !15, !16}
!43 = distinct !{!43, !15, !16}
!44 = distinct !{!44, !15, !16}
!45 = distinct !{!45, !15, !16}
!46 = distinct !{!46, !15, !16}
!47 = distinct !{!47, !15, !16}
!48 = distinct !{!48, !15, !16}
!49 = distinct !{!49, !15, !16}
!50 = distinct !{!50, !15, !16}
!51 = distinct !{!51, !15, !16}
!52 = distinct !{!52, !15, !16}
!53 = distinct !{!53, !15, !16}
!54 = distinct !{!54, !15, !16}
!55 = distinct !{!55, !15, !16}
!56 = distinct !{!56, !15, !16}
!57 = distinct !{!57, !15, !16}
!58 = distinct !{!58, !15, !16}
!59 = distinct !{!59, !15, !16}
!60 = distinct !{!60, !15, !16}
!61 = distinct !{!61, !15, !16}
!62 = distinct !{!62, !15, !16}
!63 = distinct !{!63, !15, !16}
!64 = distinct !{!64, !15, !16}
!65 = distinct !{!65, !15, !16}
!66 = distinct !{!66, !15, !16}
!67 = distinct !{!67, !15, !16}
!68 = distinct !{!68, !15, !16}
!69 = distinct !{!69, !15, !16}
!70 = distinct !{!70, !15, !16}
!71 = distinct !{!71, !15, !16}
!72 = distinct !{!72, !15, !16}
!73 = distinct !{!73, !15, !16}
!74 = distinct !{!74, !15, !16}
!75 = distinct !{!75, !15, !16}
!76 = distinct !{!76, !15, !16}
!77 = distinct !{!77, !15, !16}
!78 = distinct !{!78, !15, !16}
!79 = distinct !{!79, !15, !16}
!80 = distinct !{!80, !15, !16}
!81 = distinct !{!81, !15, !16}
