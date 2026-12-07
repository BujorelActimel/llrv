; ModuleID = 'tests/ll/c/meminline.c'
source_filename = "tests/ll/c/meminline.c"
target datalayout = "e-m:e-p:64:64-i64:64-i128:128-n32:64-S128"
target triple = "riscv64-unknown-linux-musl"

%struct.s3 = type { [3 x i8] }
%struct.s12 = type { i32, i32, i32 }
%struct.s24 = type { i64, i16, i64 }

@buf = internal global [64 x i8] zeroinitializer, align 16
@.str = private unnamed_addr constant [20 x i8] c"cpy %2d %d %d %08x\0A\00", align 1
@.str.1 = private unnamed_addr constant [21 x i8] c"move %2d %d %d %08x\0A\00", align 1
@.str.2 = private unnamed_addr constant [17 x i8] c"set %2d %d %08x\0A\00", align 1
@__const.main.a3 = private unnamed_addr constant %struct.s3 { [3 x i8] c"\01\02\03" }, align 1
@__const.main.a12 = private unnamed_addr constant %struct.s12 { i32 1, i32 2, i32 3 }, align 4
@__const.main.a24 = private unnamed_addr constant { i64, i16, [6 x i8], i64 } { i64 1, i16 2, [6 x i8] zeroinitializer, i64 3 }, align 8
@.str.3 = private unnamed_addr constant [26 x i8] c"structs %d %d %ld %d %ld\0A\00", align 1

; Function Attrs: nounwind
define dso_local signext i32 @main(i32 noundef signext %0, ptr noundef %1) #0 {
  %3 = alloca i32, align 4
  %4 = alloca i32, align 4
  %5 = alloca ptr, align 8
  %6 = alloca %struct.s3, align 1
  %7 = alloca %struct.s3, align 1
  %8 = alloca %struct.s12, align 4
  %9 = alloca %struct.s12, align 4
  %10 = alloca %struct.s24, align 8
  %11 = alloca %struct.s24, align 8
  store i32 0, ptr %3, align 4
  store i32 %0, ptr %4, align 4, !tbaa !11
  store ptr %1, ptr %5, align 8, !tbaa !12
  %12 = load ptr, ptr %5, align 8, !tbaa !12
  br label %13

13:                                               ; preds = %2
  call void @fill()
  call void @llvm.memcpy.p0.p0.i64(ptr align 16 getelementptr inbounds nuw (i8, ptr @buf, i64 32), ptr align 16 @buf, i64 1, i1 false)
  %14 = call signext i32 @sum()
  %15 = call signext i32 (ptr, ...) @printf(ptr noundef @.str, i32 noundef signext 1, i32 noundef signext 32, i32 noundef signext 0, i32 noundef signext %14)
  br label %16

16:                                               ; preds = %13
  br label %17

17:                                               ; preds = %16
  call void @fill()
  call void @llvm.memcpy.p0.p0.i64(ptr align 16 getelementptr inbounds nuw (i8, ptr @buf, i64 32), ptr align 16 @buf, i64 2, i1 false)
  %18 = call signext i32 @sum()
  %19 = call signext i32 (ptr, ...) @printf(ptr noundef @.str, i32 noundef signext 2, i32 noundef signext 32, i32 noundef signext 0, i32 noundef signext %18)
  br label %20

20:                                               ; preds = %17
  br label %21

21:                                               ; preds = %20
  call void @fill()
  call void @llvm.memcpy.p0.p0.i64(ptr align 16 getelementptr inbounds nuw (i8, ptr @buf, i64 32), ptr align 16 @buf, i64 3, i1 false)
  %22 = call signext i32 @sum()
  %23 = call signext i32 (ptr, ...) @printf(ptr noundef @.str, i32 noundef signext 3, i32 noundef signext 32, i32 noundef signext 0, i32 noundef signext %22)
  br label %24

24:                                               ; preds = %21
  br label %25

25:                                               ; preds = %24
  call void @fill()
  call void @llvm.memcpy.p0.p0.i64(ptr align 16 getelementptr inbounds nuw (i8, ptr @buf, i64 32), ptr align 16 @buf, i64 4, i1 false)
  %26 = call signext i32 @sum()
  %27 = call signext i32 (ptr, ...) @printf(ptr noundef @.str, i32 noundef signext 4, i32 noundef signext 32, i32 noundef signext 0, i32 noundef signext %26)
  br label %28

28:                                               ; preds = %25
  br label %29

29:                                               ; preds = %28
  call void @fill()
  call void @llvm.memcpy.p0.p0.i64(ptr align 16 getelementptr inbounds nuw (i8, ptr @buf, i64 32), ptr align 16 @buf, i64 5, i1 false)
  %30 = call signext i32 @sum()
  %31 = call signext i32 (ptr, ...) @printf(ptr noundef @.str, i32 noundef signext 5, i32 noundef signext 32, i32 noundef signext 0, i32 noundef signext %30)
  br label %32

32:                                               ; preds = %29
  br label %33

33:                                               ; preds = %32
  call void @fill()
  call void @llvm.memcpy.p0.p0.i64(ptr align 16 getelementptr inbounds nuw (i8, ptr @buf, i64 32), ptr align 16 @buf, i64 6, i1 false)
  %34 = call signext i32 @sum()
  %35 = call signext i32 (ptr, ...) @printf(ptr noundef @.str, i32 noundef signext 6, i32 noundef signext 32, i32 noundef signext 0, i32 noundef signext %34)
  br label %36

36:                                               ; preds = %33
  br label %37

37:                                               ; preds = %36
  call void @fill()
  call void @llvm.memcpy.p0.p0.i64(ptr align 16 getelementptr inbounds nuw (i8, ptr @buf, i64 32), ptr align 16 @buf, i64 7, i1 false)
  %38 = call signext i32 @sum()
  %39 = call signext i32 (ptr, ...) @printf(ptr noundef @.str, i32 noundef signext 7, i32 noundef signext 32, i32 noundef signext 0, i32 noundef signext %38)
  br label %40

40:                                               ; preds = %37
  br label %41

41:                                               ; preds = %40
  call void @fill()
  call void @llvm.memcpy.p0.p0.i64(ptr align 16 getelementptr inbounds nuw (i8, ptr @buf, i64 32), ptr align 16 @buf, i64 8, i1 false)
  %42 = call signext i32 @sum()
  %43 = call signext i32 (ptr, ...) @printf(ptr noundef @.str, i32 noundef signext 8, i32 noundef signext 32, i32 noundef signext 0, i32 noundef signext %42)
  br label %44

44:                                               ; preds = %41
  br label %45

45:                                               ; preds = %44
  call void @fill()
  call void @llvm.memcpy.p0.p0.i64(ptr align 16 getelementptr inbounds nuw (i8, ptr @buf, i64 32), ptr align 16 @buf, i64 9, i1 false)
  %46 = call signext i32 @sum()
  %47 = call signext i32 (ptr, ...) @printf(ptr noundef @.str, i32 noundef signext 9, i32 noundef signext 32, i32 noundef signext 0, i32 noundef signext %46)
  br label %48

48:                                               ; preds = %45
  br label %49

49:                                               ; preds = %48
  call void @fill()
  call void @llvm.memcpy.p0.p0.i64(ptr align 16 getelementptr inbounds nuw (i8, ptr @buf, i64 32), ptr align 16 @buf, i64 12, i1 false)
  %50 = call signext i32 @sum()
  %51 = call signext i32 (ptr, ...) @printf(ptr noundef @.str, i32 noundef signext 12, i32 noundef signext 32, i32 noundef signext 0, i32 noundef signext %50)
  br label %52

52:                                               ; preds = %49
  br label %53

53:                                               ; preds = %52
  call void @fill()
  call void @llvm.memcpy.p0.p0.i64(ptr align 16 getelementptr inbounds nuw (i8, ptr @buf, i64 32), ptr align 16 @buf, i64 15, i1 false)
  %54 = call signext i32 @sum()
  %55 = call signext i32 (ptr, ...) @printf(ptr noundef @.str, i32 noundef signext 15, i32 noundef signext 32, i32 noundef signext 0, i32 noundef signext %54)
  br label %56

56:                                               ; preds = %53
  br label %57

57:                                               ; preds = %56
  call void @fill()
  call void @llvm.memcpy.p0.p0.i64(ptr align 16 getelementptr inbounds nuw (i8, ptr @buf, i64 32), ptr align 16 @buf, i64 16, i1 false)
  %58 = call signext i32 @sum()
  %59 = call signext i32 (ptr, ...) @printf(ptr noundef @.str, i32 noundef signext 16, i32 noundef signext 32, i32 noundef signext 0, i32 noundef signext %58)
  br label %60

60:                                               ; preds = %57
  br label %61

61:                                               ; preds = %60
  call void @fill()
  call void @llvm.memcpy.p0.p0.i64(ptr align 16 getelementptr inbounds nuw (i8, ptr @buf, i64 32), ptr align 16 @buf, i64 17, i1 false)
  %62 = call signext i32 @sum()
  %63 = call signext i32 (ptr, ...) @printf(ptr noundef @.str, i32 noundef signext 17, i32 noundef signext 32, i32 noundef signext 0, i32 noundef signext %62)
  br label %64

64:                                               ; preds = %61
  br label %65

65:                                               ; preds = %64
  call void @fill()
  call void @llvm.memcpy.p0.p0.i64(ptr align 16 getelementptr inbounds nuw (i8, ptr @buf, i64 32), ptr align 16 @buf, i64 20, i1 false)
  %66 = call signext i32 @sum()
  %67 = call signext i32 (ptr, ...) @printf(ptr noundef @.str, i32 noundef signext 20, i32 noundef signext 32, i32 noundef signext 0, i32 noundef signext %66)
  br label %68

68:                                               ; preds = %65
  br label %69

69:                                               ; preds = %68
  call void @fill()
  call void @llvm.memcpy.p0.p0.i64(ptr align 1 getelementptr inbounds nuw (i8, ptr @buf, i64 33), ptr align 2 getelementptr inbounds nuw (i8, ptr @buf, i64 2), i64 1, i1 false)
  %70 = call signext i32 @sum()
  %71 = call signext i32 (ptr, ...) @printf(ptr noundef @.str, i32 noundef signext 1, i32 noundef signext 33, i32 noundef signext 2, i32 noundef signext %70)
  br label %72

72:                                               ; preds = %69
  br label %73

73:                                               ; preds = %72
  call void @fill()
  call void @llvm.memcpy.p0.p0.i64(ptr align 1 getelementptr inbounds nuw (i8, ptr @buf, i64 33), ptr align 2 getelementptr inbounds nuw (i8, ptr @buf, i64 2), i64 2, i1 false)
  %74 = call signext i32 @sum()
  %75 = call signext i32 (ptr, ...) @printf(ptr noundef @.str, i32 noundef signext 2, i32 noundef signext 33, i32 noundef signext 2, i32 noundef signext %74)
  br label %76

76:                                               ; preds = %73
  br label %77

77:                                               ; preds = %76
  call void @fill()
  call void @llvm.memcpy.p0.p0.i64(ptr align 1 getelementptr inbounds nuw (i8, ptr @buf, i64 33), ptr align 2 getelementptr inbounds nuw (i8, ptr @buf, i64 2), i64 3, i1 false)
  %78 = call signext i32 @sum()
  %79 = call signext i32 (ptr, ...) @printf(ptr noundef @.str, i32 noundef signext 3, i32 noundef signext 33, i32 noundef signext 2, i32 noundef signext %78)
  br label %80

80:                                               ; preds = %77
  br label %81

81:                                               ; preds = %80
  call void @fill()
  call void @llvm.memcpy.p0.p0.i64(ptr align 1 getelementptr inbounds nuw (i8, ptr @buf, i64 33), ptr align 2 getelementptr inbounds nuw (i8, ptr @buf, i64 2), i64 4, i1 false)
  %82 = call signext i32 @sum()
  %83 = call signext i32 (ptr, ...) @printf(ptr noundef @.str, i32 noundef signext 4, i32 noundef signext 33, i32 noundef signext 2, i32 noundef signext %82)
  br label %84

84:                                               ; preds = %81
  br label %85

85:                                               ; preds = %84
  call void @fill()
  call void @llvm.memcpy.p0.p0.i64(ptr align 1 getelementptr inbounds nuw (i8, ptr @buf, i64 33), ptr align 2 getelementptr inbounds nuw (i8, ptr @buf, i64 2), i64 5, i1 false)
  %86 = call signext i32 @sum()
  %87 = call signext i32 (ptr, ...) @printf(ptr noundef @.str, i32 noundef signext 5, i32 noundef signext 33, i32 noundef signext 2, i32 noundef signext %86)
  br label %88

88:                                               ; preds = %85
  br label %89

89:                                               ; preds = %88
  call void @fill()
  call void @llvm.memcpy.p0.p0.i64(ptr align 1 getelementptr inbounds nuw (i8, ptr @buf, i64 33), ptr align 2 getelementptr inbounds nuw (i8, ptr @buf, i64 2), i64 6, i1 false)
  %90 = call signext i32 @sum()
  %91 = call signext i32 (ptr, ...) @printf(ptr noundef @.str, i32 noundef signext 6, i32 noundef signext 33, i32 noundef signext 2, i32 noundef signext %90)
  br label %92

92:                                               ; preds = %89
  br label %93

93:                                               ; preds = %92
  call void @fill()
  call void @llvm.memcpy.p0.p0.i64(ptr align 1 getelementptr inbounds nuw (i8, ptr @buf, i64 33), ptr align 2 getelementptr inbounds nuw (i8, ptr @buf, i64 2), i64 7, i1 false)
  %94 = call signext i32 @sum()
  %95 = call signext i32 (ptr, ...) @printf(ptr noundef @.str, i32 noundef signext 7, i32 noundef signext 33, i32 noundef signext 2, i32 noundef signext %94)
  br label %96

96:                                               ; preds = %93
  br label %97

97:                                               ; preds = %96
  call void @fill()
  call void @llvm.memcpy.p0.p0.i64(ptr align 1 getelementptr inbounds nuw (i8, ptr @buf, i64 33), ptr align 2 getelementptr inbounds nuw (i8, ptr @buf, i64 2), i64 8, i1 false)
  %98 = call signext i32 @sum()
  %99 = call signext i32 (ptr, ...) @printf(ptr noundef @.str, i32 noundef signext 8, i32 noundef signext 33, i32 noundef signext 2, i32 noundef signext %98)
  br label %100

100:                                              ; preds = %97
  br label %101

101:                                              ; preds = %100
  call void @fill()
  call void @llvm.memcpy.p0.p0.i64(ptr align 1 getelementptr inbounds nuw (i8, ptr @buf, i64 33), ptr align 2 getelementptr inbounds nuw (i8, ptr @buf, i64 2), i64 9, i1 false)
  %102 = call signext i32 @sum()
  %103 = call signext i32 (ptr, ...) @printf(ptr noundef @.str, i32 noundef signext 9, i32 noundef signext 33, i32 noundef signext 2, i32 noundef signext %102)
  br label %104

104:                                              ; preds = %101
  br label %105

105:                                              ; preds = %104
  call void @fill()
  call void @llvm.memcpy.p0.p0.i64(ptr align 1 getelementptr inbounds nuw (i8, ptr @buf, i64 33), ptr align 2 getelementptr inbounds nuw (i8, ptr @buf, i64 2), i64 12, i1 false)
  %106 = call signext i32 @sum()
  %107 = call signext i32 (ptr, ...) @printf(ptr noundef @.str, i32 noundef signext 12, i32 noundef signext 33, i32 noundef signext 2, i32 noundef signext %106)
  br label %108

108:                                              ; preds = %105
  br label %109

109:                                              ; preds = %108
  call void @fill()
  call void @llvm.memcpy.p0.p0.i64(ptr align 1 getelementptr inbounds nuw (i8, ptr @buf, i64 33), ptr align 2 getelementptr inbounds nuw (i8, ptr @buf, i64 2), i64 15, i1 false)
  %110 = call signext i32 @sum()
  %111 = call signext i32 (ptr, ...) @printf(ptr noundef @.str, i32 noundef signext 15, i32 noundef signext 33, i32 noundef signext 2, i32 noundef signext %110)
  br label %112

112:                                              ; preds = %109
  br label %113

113:                                              ; preds = %112
  call void @fill()
  call void @llvm.memcpy.p0.p0.i64(ptr align 1 getelementptr inbounds nuw (i8, ptr @buf, i64 33), ptr align 2 getelementptr inbounds nuw (i8, ptr @buf, i64 2), i64 16, i1 false)
  %114 = call signext i32 @sum()
  %115 = call signext i32 (ptr, ...) @printf(ptr noundef @.str, i32 noundef signext 16, i32 noundef signext 33, i32 noundef signext 2, i32 noundef signext %114)
  br label %116

116:                                              ; preds = %113
  br label %117

117:                                              ; preds = %116
  call void @fill()
  call void @llvm.memcpy.p0.p0.i64(ptr align 1 getelementptr inbounds nuw (i8, ptr @buf, i64 33), ptr align 2 getelementptr inbounds nuw (i8, ptr @buf, i64 2), i64 17, i1 false)
  %118 = call signext i32 @sum()
  %119 = call signext i32 (ptr, ...) @printf(ptr noundef @.str, i32 noundef signext 17, i32 noundef signext 33, i32 noundef signext 2, i32 noundef signext %118)
  br label %120

120:                                              ; preds = %117
  br label %121

121:                                              ; preds = %120
  call void @fill()
  call void @llvm.memcpy.p0.p0.i64(ptr align 1 getelementptr inbounds nuw (i8, ptr @buf, i64 33), ptr align 2 getelementptr inbounds nuw (i8, ptr @buf, i64 2), i64 20, i1 false)
  %122 = call signext i32 @sum()
  %123 = call signext i32 (ptr, ...) @printf(ptr noundef @.str, i32 noundef signext 20, i32 noundef signext 33, i32 noundef signext 2, i32 noundef signext %122)
  br label %124

124:                                              ; preds = %121
  br label %125

125:                                              ; preds = %124
  call void @fill()
  call void @llvm.memcpy.p0.p0.i64(ptr align 4 getelementptr inbounds nuw (i8, ptr @buf, i64 36), ptr align 4 getelementptr inbounds nuw (i8, ptr @buf, i64 4), i64 1, i1 false)
  %126 = call signext i32 @sum()
  %127 = call signext i32 (ptr, ...) @printf(ptr noundef @.str, i32 noundef signext 1, i32 noundef signext 36, i32 noundef signext 4, i32 noundef signext %126)
  br label %128

128:                                              ; preds = %125
  br label %129

129:                                              ; preds = %128
  call void @fill()
  call void @llvm.memcpy.p0.p0.i64(ptr align 4 getelementptr inbounds nuw (i8, ptr @buf, i64 36), ptr align 4 getelementptr inbounds nuw (i8, ptr @buf, i64 4), i64 2, i1 false)
  %130 = call signext i32 @sum()
  %131 = call signext i32 (ptr, ...) @printf(ptr noundef @.str, i32 noundef signext 2, i32 noundef signext 36, i32 noundef signext 4, i32 noundef signext %130)
  br label %132

132:                                              ; preds = %129
  br label %133

133:                                              ; preds = %132
  call void @fill()
  call void @llvm.memcpy.p0.p0.i64(ptr align 4 getelementptr inbounds nuw (i8, ptr @buf, i64 36), ptr align 4 getelementptr inbounds nuw (i8, ptr @buf, i64 4), i64 3, i1 false)
  %134 = call signext i32 @sum()
  %135 = call signext i32 (ptr, ...) @printf(ptr noundef @.str, i32 noundef signext 3, i32 noundef signext 36, i32 noundef signext 4, i32 noundef signext %134)
  br label %136

136:                                              ; preds = %133
  br label %137

137:                                              ; preds = %136
  call void @fill()
  call void @llvm.memcpy.p0.p0.i64(ptr align 4 getelementptr inbounds nuw (i8, ptr @buf, i64 36), ptr align 4 getelementptr inbounds nuw (i8, ptr @buf, i64 4), i64 4, i1 false)
  %138 = call signext i32 @sum()
  %139 = call signext i32 (ptr, ...) @printf(ptr noundef @.str, i32 noundef signext 4, i32 noundef signext 36, i32 noundef signext 4, i32 noundef signext %138)
  br label %140

140:                                              ; preds = %137
  br label %141

141:                                              ; preds = %140
  call void @fill()
  call void @llvm.memcpy.p0.p0.i64(ptr align 4 getelementptr inbounds nuw (i8, ptr @buf, i64 36), ptr align 4 getelementptr inbounds nuw (i8, ptr @buf, i64 4), i64 5, i1 false)
  %142 = call signext i32 @sum()
  %143 = call signext i32 (ptr, ...) @printf(ptr noundef @.str, i32 noundef signext 5, i32 noundef signext 36, i32 noundef signext 4, i32 noundef signext %142)
  br label %144

144:                                              ; preds = %141
  br label %145

145:                                              ; preds = %144
  call void @fill()
  call void @llvm.memcpy.p0.p0.i64(ptr align 4 getelementptr inbounds nuw (i8, ptr @buf, i64 36), ptr align 4 getelementptr inbounds nuw (i8, ptr @buf, i64 4), i64 6, i1 false)
  %146 = call signext i32 @sum()
  %147 = call signext i32 (ptr, ...) @printf(ptr noundef @.str, i32 noundef signext 6, i32 noundef signext 36, i32 noundef signext 4, i32 noundef signext %146)
  br label %148

148:                                              ; preds = %145
  br label %149

149:                                              ; preds = %148
  call void @fill()
  call void @llvm.memcpy.p0.p0.i64(ptr align 4 getelementptr inbounds nuw (i8, ptr @buf, i64 36), ptr align 4 getelementptr inbounds nuw (i8, ptr @buf, i64 4), i64 7, i1 false)
  %150 = call signext i32 @sum()
  %151 = call signext i32 (ptr, ...) @printf(ptr noundef @.str, i32 noundef signext 7, i32 noundef signext 36, i32 noundef signext 4, i32 noundef signext %150)
  br label %152

152:                                              ; preds = %149
  br label %153

153:                                              ; preds = %152
  call void @fill()
  call void @llvm.memcpy.p0.p0.i64(ptr align 4 getelementptr inbounds nuw (i8, ptr @buf, i64 36), ptr align 4 getelementptr inbounds nuw (i8, ptr @buf, i64 4), i64 8, i1 false)
  %154 = call signext i32 @sum()
  %155 = call signext i32 (ptr, ...) @printf(ptr noundef @.str, i32 noundef signext 8, i32 noundef signext 36, i32 noundef signext 4, i32 noundef signext %154)
  br label %156

156:                                              ; preds = %153
  br label %157

157:                                              ; preds = %156
  call void @fill()
  call void @llvm.memcpy.p0.p0.i64(ptr align 4 getelementptr inbounds nuw (i8, ptr @buf, i64 36), ptr align 4 getelementptr inbounds nuw (i8, ptr @buf, i64 4), i64 9, i1 false)
  %158 = call signext i32 @sum()
  %159 = call signext i32 (ptr, ...) @printf(ptr noundef @.str, i32 noundef signext 9, i32 noundef signext 36, i32 noundef signext 4, i32 noundef signext %158)
  br label %160

160:                                              ; preds = %157
  br label %161

161:                                              ; preds = %160
  call void @fill()
  call void @llvm.memcpy.p0.p0.i64(ptr align 4 getelementptr inbounds nuw (i8, ptr @buf, i64 36), ptr align 4 getelementptr inbounds nuw (i8, ptr @buf, i64 4), i64 12, i1 false)
  %162 = call signext i32 @sum()
  %163 = call signext i32 (ptr, ...) @printf(ptr noundef @.str, i32 noundef signext 12, i32 noundef signext 36, i32 noundef signext 4, i32 noundef signext %162)
  br label %164

164:                                              ; preds = %161
  br label %165

165:                                              ; preds = %164
  call void @fill()
  call void @llvm.memcpy.p0.p0.i64(ptr align 4 getelementptr inbounds nuw (i8, ptr @buf, i64 36), ptr align 4 getelementptr inbounds nuw (i8, ptr @buf, i64 4), i64 15, i1 false)
  %166 = call signext i32 @sum()
  %167 = call signext i32 (ptr, ...) @printf(ptr noundef @.str, i32 noundef signext 15, i32 noundef signext 36, i32 noundef signext 4, i32 noundef signext %166)
  br label %168

168:                                              ; preds = %165
  br label %169

169:                                              ; preds = %168
  call void @fill()
  call void @llvm.memcpy.p0.p0.i64(ptr align 4 getelementptr inbounds nuw (i8, ptr @buf, i64 36), ptr align 4 getelementptr inbounds nuw (i8, ptr @buf, i64 4), i64 16, i1 false)
  %170 = call signext i32 @sum()
  %171 = call signext i32 (ptr, ...) @printf(ptr noundef @.str, i32 noundef signext 16, i32 noundef signext 36, i32 noundef signext 4, i32 noundef signext %170)
  br label %172

172:                                              ; preds = %169
  br label %173

173:                                              ; preds = %172
  call void @fill()
  call void @llvm.memcpy.p0.p0.i64(ptr align 4 getelementptr inbounds nuw (i8, ptr @buf, i64 36), ptr align 4 getelementptr inbounds nuw (i8, ptr @buf, i64 4), i64 17, i1 false)
  %174 = call signext i32 @sum()
  %175 = call signext i32 (ptr, ...) @printf(ptr noundef @.str, i32 noundef signext 17, i32 noundef signext 36, i32 noundef signext 4, i32 noundef signext %174)
  br label %176

176:                                              ; preds = %173
  br label %177

177:                                              ; preds = %176
  call void @fill()
  call void @llvm.memcpy.p0.p0.i64(ptr align 4 getelementptr inbounds nuw (i8, ptr @buf, i64 36), ptr align 4 getelementptr inbounds nuw (i8, ptr @buf, i64 4), i64 20, i1 false)
  %178 = call signext i32 @sum()
  %179 = call signext i32 (ptr, ...) @printf(ptr noundef @.str, i32 noundef signext 20, i32 noundef signext 36, i32 noundef signext 4, i32 noundef signext %178)
  br label %180

180:                                              ; preds = %177
  br label %181

181:                                              ; preds = %180
  call void @fill()
  call void @llvm.memmove.p0.p0.i64(ptr align 1 getelementptr inbounds nuw (i8, ptr @buf, i64 1), ptr align 16 @buf, i64 1, i1 false)
  %182 = call signext i32 @sum()
  %183 = call signext i32 (ptr, ...) @printf(ptr noundef @.str.1, i32 noundef signext 1, i32 noundef signext 1, i32 noundef signext 0, i32 noundef signext %182)
  br label %184

184:                                              ; preds = %181
  br label %185

185:                                              ; preds = %184
  call void @fill()
  call void @llvm.memmove.p0.p0.i64(ptr align 1 getelementptr inbounds nuw (i8, ptr @buf, i64 1), ptr align 16 @buf, i64 2, i1 false)
  %186 = call signext i32 @sum()
  %187 = call signext i32 (ptr, ...) @printf(ptr noundef @.str.1, i32 noundef signext 2, i32 noundef signext 1, i32 noundef signext 0, i32 noundef signext %186)
  br label %188

188:                                              ; preds = %185
  br label %189

189:                                              ; preds = %188
  call void @fill()
  call void @llvm.memmove.p0.p0.i64(ptr align 1 getelementptr inbounds nuw (i8, ptr @buf, i64 1), ptr align 16 @buf, i64 3, i1 false)
  %190 = call signext i32 @sum()
  %191 = call signext i32 (ptr, ...) @printf(ptr noundef @.str.1, i32 noundef signext 3, i32 noundef signext 1, i32 noundef signext 0, i32 noundef signext %190)
  br label %192

192:                                              ; preds = %189
  br label %193

193:                                              ; preds = %192
  call void @fill()
  call void @llvm.memmove.p0.p0.i64(ptr align 1 getelementptr inbounds nuw (i8, ptr @buf, i64 1), ptr align 16 @buf, i64 4, i1 false)
  %194 = call signext i32 @sum()
  %195 = call signext i32 (ptr, ...) @printf(ptr noundef @.str.1, i32 noundef signext 4, i32 noundef signext 1, i32 noundef signext 0, i32 noundef signext %194)
  br label %196

196:                                              ; preds = %193
  br label %197

197:                                              ; preds = %196
  call void @fill()
  call void @llvm.memmove.p0.p0.i64(ptr align 1 getelementptr inbounds nuw (i8, ptr @buf, i64 1), ptr align 16 @buf, i64 5, i1 false)
  %198 = call signext i32 @sum()
  %199 = call signext i32 (ptr, ...) @printf(ptr noundef @.str.1, i32 noundef signext 5, i32 noundef signext 1, i32 noundef signext 0, i32 noundef signext %198)
  br label %200

200:                                              ; preds = %197
  br label %201

201:                                              ; preds = %200
  call void @fill()
  call void @llvm.memmove.p0.p0.i64(ptr align 1 getelementptr inbounds nuw (i8, ptr @buf, i64 1), ptr align 16 @buf, i64 6, i1 false)
  %202 = call signext i32 @sum()
  %203 = call signext i32 (ptr, ...) @printf(ptr noundef @.str.1, i32 noundef signext 6, i32 noundef signext 1, i32 noundef signext 0, i32 noundef signext %202)
  br label %204

204:                                              ; preds = %201
  br label %205

205:                                              ; preds = %204
  call void @fill()
  call void @llvm.memmove.p0.p0.i64(ptr align 1 getelementptr inbounds nuw (i8, ptr @buf, i64 1), ptr align 16 @buf, i64 7, i1 false)
  %206 = call signext i32 @sum()
  %207 = call signext i32 (ptr, ...) @printf(ptr noundef @.str.1, i32 noundef signext 7, i32 noundef signext 1, i32 noundef signext 0, i32 noundef signext %206)
  br label %208

208:                                              ; preds = %205
  br label %209

209:                                              ; preds = %208
  call void @fill()
  call void @llvm.memmove.p0.p0.i64(ptr align 1 getelementptr inbounds nuw (i8, ptr @buf, i64 1), ptr align 16 @buf, i64 8, i1 false)
  %210 = call signext i32 @sum()
  %211 = call signext i32 (ptr, ...) @printf(ptr noundef @.str.1, i32 noundef signext 8, i32 noundef signext 1, i32 noundef signext 0, i32 noundef signext %210)
  br label %212

212:                                              ; preds = %209
  br label %213

213:                                              ; preds = %212
  call void @fill()
  call void @llvm.memmove.p0.p0.i64(ptr align 1 getelementptr inbounds nuw (i8, ptr @buf, i64 1), ptr align 16 @buf, i64 9, i1 false)
  %214 = call signext i32 @sum()
  %215 = call signext i32 (ptr, ...) @printf(ptr noundef @.str.1, i32 noundef signext 9, i32 noundef signext 1, i32 noundef signext 0, i32 noundef signext %214)
  br label %216

216:                                              ; preds = %213
  br label %217

217:                                              ; preds = %216
  call void @fill()
  call void @llvm.memmove.p0.p0.i64(ptr align 1 getelementptr inbounds nuw (i8, ptr @buf, i64 1), ptr align 16 @buf, i64 12, i1 false)
  %218 = call signext i32 @sum()
  %219 = call signext i32 (ptr, ...) @printf(ptr noundef @.str.1, i32 noundef signext 12, i32 noundef signext 1, i32 noundef signext 0, i32 noundef signext %218)
  br label %220

220:                                              ; preds = %217
  br label %221

221:                                              ; preds = %220
  call void @fill()
  call void @llvm.memmove.p0.p0.i64(ptr align 1 getelementptr inbounds nuw (i8, ptr @buf, i64 1), ptr align 16 @buf, i64 15, i1 false)
  %222 = call signext i32 @sum()
  %223 = call signext i32 (ptr, ...) @printf(ptr noundef @.str.1, i32 noundef signext 15, i32 noundef signext 1, i32 noundef signext 0, i32 noundef signext %222)
  br label %224

224:                                              ; preds = %221
  br label %225

225:                                              ; preds = %224
  call void @fill()
  call void @llvm.memmove.p0.p0.i64(ptr align 1 getelementptr inbounds nuw (i8, ptr @buf, i64 1), ptr align 16 @buf, i64 16, i1 false)
  %226 = call signext i32 @sum()
  %227 = call signext i32 (ptr, ...) @printf(ptr noundef @.str.1, i32 noundef signext 16, i32 noundef signext 1, i32 noundef signext 0, i32 noundef signext %226)
  br label %228

228:                                              ; preds = %225
  br label %229

229:                                              ; preds = %228
  call void @fill()
  call void @llvm.memmove.p0.p0.i64(ptr align 1 getelementptr inbounds nuw (i8, ptr @buf, i64 1), ptr align 16 @buf, i64 17, i1 false)
  %230 = call signext i32 @sum()
  %231 = call signext i32 (ptr, ...) @printf(ptr noundef @.str.1, i32 noundef signext 17, i32 noundef signext 1, i32 noundef signext 0, i32 noundef signext %230)
  br label %232

232:                                              ; preds = %229
  br label %233

233:                                              ; preds = %232
  call void @fill()
  call void @llvm.memmove.p0.p0.i64(ptr align 1 getelementptr inbounds nuw (i8, ptr @buf, i64 1), ptr align 16 @buf, i64 20, i1 false)
  %234 = call signext i32 @sum()
  %235 = call signext i32 (ptr, ...) @printf(ptr noundef @.str.1, i32 noundef signext 20, i32 noundef signext 1, i32 noundef signext 0, i32 noundef signext %234)
  br label %236

236:                                              ; preds = %233
  br label %237

237:                                              ; preds = %236
  call void @fill()
  call void @llvm.memmove.p0.p0.i64(ptr align 16 @buf, ptr align 1 getelementptr inbounds nuw (i8, ptr @buf, i64 3), i64 1, i1 false)
  %238 = call signext i32 @sum()
  %239 = call signext i32 (ptr, ...) @printf(ptr noundef @.str.1, i32 noundef signext 1, i32 noundef signext 0, i32 noundef signext 3, i32 noundef signext %238)
  br label %240

240:                                              ; preds = %237
  br label %241

241:                                              ; preds = %240
  call void @fill()
  call void @llvm.memmove.p0.p0.i64(ptr align 16 @buf, ptr align 1 getelementptr inbounds nuw (i8, ptr @buf, i64 3), i64 2, i1 false)
  %242 = call signext i32 @sum()
  %243 = call signext i32 (ptr, ...) @printf(ptr noundef @.str.1, i32 noundef signext 2, i32 noundef signext 0, i32 noundef signext 3, i32 noundef signext %242)
  br label %244

244:                                              ; preds = %241
  br label %245

245:                                              ; preds = %244
  call void @fill()
  call void @llvm.memmove.p0.p0.i64(ptr align 16 @buf, ptr align 1 getelementptr inbounds nuw (i8, ptr @buf, i64 3), i64 3, i1 false)
  %246 = call signext i32 @sum()
  %247 = call signext i32 (ptr, ...) @printf(ptr noundef @.str.1, i32 noundef signext 3, i32 noundef signext 0, i32 noundef signext 3, i32 noundef signext %246)
  br label %248

248:                                              ; preds = %245
  br label %249

249:                                              ; preds = %248
  call void @fill()
  call void @llvm.memmove.p0.p0.i64(ptr align 16 @buf, ptr align 1 getelementptr inbounds nuw (i8, ptr @buf, i64 3), i64 4, i1 false)
  %250 = call signext i32 @sum()
  %251 = call signext i32 (ptr, ...) @printf(ptr noundef @.str.1, i32 noundef signext 4, i32 noundef signext 0, i32 noundef signext 3, i32 noundef signext %250)
  br label %252

252:                                              ; preds = %249
  br label %253

253:                                              ; preds = %252
  call void @fill()
  call void @llvm.memmove.p0.p0.i64(ptr align 16 @buf, ptr align 1 getelementptr inbounds nuw (i8, ptr @buf, i64 3), i64 5, i1 false)
  %254 = call signext i32 @sum()
  %255 = call signext i32 (ptr, ...) @printf(ptr noundef @.str.1, i32 noundef signext 5, i32 noundef signext 0, i32 noundef signext 3, i32 noundef signext %254)
  br label %256

256:                                              ; preds = %253
  br label %257

257:                                              ; preds = %256
  call void @fill()
  call void @llvm.memmove.p0.p0.i64(ptr align 16 @buf, ptr align 1 getelementptr inbounds nuw (i8, ptr @buf, i64 3), i64 6, i1 false)
  %258 = call signext i32 @sum()
  %259 = call signext i32 (ptr, ...) @printf(ptr noundef @.str.1, i32 noundef signext 6, i32 noundef signext 0, i32 noundef signext 3, i32 noundef signext %258)
  br label %260

260:                                              ; preds = %257
  br label %261

261:                                              ; preds = %260
  call void @fill()
  call void @llvm.memmove.p0.p0.i64(ptr align 16 @buf, ptr align 1 getelementptr inbounds nuw (i8, ptr @buf, i64 3), i64 7, i1 false)
  %262 = call signext i32 @sum()
  %263 = call signext i32 (ptr, ...) @printf(ptr noundef @.str.1, i32 noundef signext 7, i32 noundef signext 0, i32 noundef signext 3, i32 noundef signext %262)
  br label %264

264:                                              ; preds = %261
  br label %265

265:                                              ; preds = %264
  call void @fill()
  call void @llvm.memmove.p0.p0.i64(ptr align 16 @buf, ptr align 1 getelementptr inbounds nuw (i8, ptr @buf, i64 3), i64 8, i1 false)
  %266 = call signext i32 @sum()
  %267 = call signext i32 (ptr, ...) @printf(ptr noundef @.str.1, i32 noundef signext 8, i32 noundef signext 0, i32 noundef signext 3, i32 noundef signext %266)
  br label %268

268:                                              ; preds = %265
  br label %269

269:                                              ; preds = %268
  call void @fill()
  call void @llvm.memmove.p0.p0.i64(ptr align 16 @buf, ptr align 1 getelementptr inbounds nuw (i8, ptr @buf, i64 3), i64 9, i1 false)
  %270 = call signext i32 @sum()
  %271 = call signext i32 (ptr, ...) @printf(ptr noundef @.str.1, i32 noundef signext 9, i32 noundef signext 0, i32 noundef signext 3, i32 noundef signext %270)
  br label %272

272:                                              ; preds = %269
  br label %273

273:                                              ; preds = %272
  call void @fill()
  call void @llvm.memmove.p0.p0.i64(ptr align 16 @buf, ptr align 1 getelementptr inbounds nuw (i8, ptr @buf, i64 3), i64 12, i1 false)
  %274 = call signext i32 @sum()
  %275 = call signext i32 (ptr, ...) @printf(ptr noundef @.str.1, i32 noundef signext 12, i32 noundef signext 0, i32 noundef signext 3, i32 noundef signext %274)
  br label %276

276:                                              ; preds = %273
  br label %277

277:                                              ; preds = %276
  call void @fill()
  call void @llvm.memmove.p0.p0.i64(ptr align 16 @buf, ptr align 1 getelementptr inbounds nuw (i8, ptr @buf, i64 3), i64 15, i1 false)
  %278 = call signext i32 @sum()
  %279 = call signext i32 (ptr, ...) @printf(ptr noundef @.str.1, i32 noundef signext 15, i32 noundef signext 0, i32 noundef signext 3, i32 noundef signext %278)
  br label %280

280:                                              ; preds = %277
  br label %281

281:                                              ; preds = %280
  call void @fill()
  call void @llvm.memmove.p0.p0.i64(ptr align 16 @buf, ptr align 1 getelementptr inbounds nuw (i8, ptr @buf, i64 3), i64 16, i1 false)
  %282 = call signext i32 @sum()
  %283 = call signext i32 (ptr, ...) @printf(ptr noundef @.str.1, i32 noundef signext 16, i32 noundef signext 0, i32 noundef signext 3, i32 noundef signext %282)
  br label %284

284:                                              ; preds = %281
  br label %285

285:                                              ; preds = %284
  call void @fill()
  call void @llvm.memmove.p0.p0.i64(ptr align 16 @buf, ptr align 1 getelementptr inbounds nuw (i8, ptr @buf, i64 3), i64 17, i1 false)
  %286 = call signext i32 @sum()
  %287 = call signext i32 (ptr, ...) @printf(ptr noundef @.str.1, i32 noundef signext 17, i32 noundef signext 0, i32 noundef signext 3, i32 noundef signext %286)
  br label %288

288:                                              ; preds = %285
  br label %289

289:                                              ; preds = %288
  call void @fill()
  call void @llvm.memmove.p0.p0.i64(ptr align 16 @buf, ptr align 1 getelementptr inbounds nuw (i8, ptr @buf, i64 3), i64 20, i1 false)
  %290 = call signext i32 @sum()
  %291 = call signext i32 (ptr, ...) @printf(ptr noundef @.str.1, i32 noundef signext 20, i32 noundef signext 0, i32 noundef signext 3, i32 noundef signext %290)
  br label %292

292:                                              ; preds = %289
  br label %293

293:                                              ; preds = %292
  call void @fill()
  call void @llvm.memmove.p0.p0.i64(ptr align 8 getelementptr inbounds nuw (i8, ptr @buf, i64 8), ptr align 16 getelementptr inbounds nuw (i8, ptr @buf, i64 16), i64 1, i1 false)
  %294 = call signext i32 @sum()
  %295 = call signext i32 (ptr, ...) @printf(ptr noundef @.str.1, i32 noundef signext 1, i32 noundef signext 8, i32 noundef signext 16, i32 noundef signext %294)
  br label %296

296:                                              ; preds = %293
  br label %297

297:                                              ; preds = %296
  call void @fill()
  call void @llvm.memmove.p0.p0.i64(ptr align 8 getelementptr inbounds nuw (i8, ptr @buf, i64 8), ptr align 16 getelementptr inbounds nuw (i8, ptr @buf, i64 16), i64 2, i1 false)
  %298 = call signext i32 @sum()
  %299 = call signext i32 (ptr, ...) @printf(ptr noundef @.str.1, i32 noundef signext 2, i32 noundef signext 8, i32 noundef signext 16, i32 noundef signext %298)
  br label %300

300:                                              ; preds = %297
  br label %301

301:                                              ; preds = %300
  call void @fill()
  call void @llvm.memmove.p0.p0.i64(ptr align 8 getelementptr inbounds nuw (i8, ptr @buf, i64 8), ptr align 16 getelementptr inbounds nuw (i8, ptr @buf, i64 16), i64 3, i1 false)
  %302 = call signext i32 @sum()
  %303 = call signext i32 (ptr, ...) @printf(ptr noundef @.str.1, i32 noundef signext 3, i32 noundef signext 8, i32 noundef signext 16, i32 noundef signext %302)
  br label %304

304:                                              ; preds = %301
  br label %305

305:                                              ; preds = %304
  call void @fill()
  call void @llvm.memmove.p0.p0.i64(ptr align 8 getelementptr inbounds nuw (i8, ptr @buf, i64 8), ptr align 16 getelementptr inbounds nuw (i8, ptr @buf, i64 16), i64 4, i1 false)
  %306 = call signext i32 @sum()
  %307 = call signext i32 (ptr, ...) @printf(ptr noundef @.str.1, i32 noundef signext 4, i32 noundef signext 8, i32 noundef signext 16, i32 noundef signext %306)
  br label %308

308:                                              ; preds = %305
  br label %309

309:                                              ; preds = %308
  call void @fill()
  call void @llvm.memmove.p0.p0.i64(ptr align 8 getelementptr inbounds nuw (i8, ptr @buf, i64 8), ptr align 16 getelementptr inbounds nuw (i8, ptr @buf, i64 16), i64 5, i1 false)
  %310 = call signext i32 @sum()
  %311 = call signext i32 (ptr, ...) @printf(ptr noundef @.str.1, i32 noundef signext 5, i32 noundef signext 8, i32 noundef signext 16, i32 noundef signext %310)
  br label %312

312:                                              ; preds = %309
  br label %313

313:                                              ; preds = %312
  call void @fill()
  call void @llvm.memmove.p0.p0.i64(ptr align 8 getelementptr inbounds nuw (i8, ptr @buf, i64 8), ptr align 16 getelementptr inbounds nuw (i8, ptr @buf, i64 16), i64 6, i1 false)
  %314 = call signext i32 @sum()
  %315 = call signext i32 (ptr, ...) @printf(ptr noundef @.str.1, i32 noundef signext 6, i32 noundef signext 8, i32 noundef signext 16, i32 noundef signext %314)
  br label %316

316:                                              ; preds = %313
  br label %317

317:                                              ; preds = %316
  call void @fill()
  call void @llvm.memmove.p0.p0.i64(ptr align 8 getelementptr inbounds nuw (i8, ptr @buf, i64 8), ptr align 16 getelementptr inbounds nuw (i8, ptr @buf, i64 16), i64 7, i1 false)
  %318 = call signext i32 @sum()
  %319 = call signext i32 (ptr, ...) @printf(ptr noundef @.str.1, i32 noundef signext 7, i32 noundef signext 8, i32 noundef signext 16, i32 noundef signext %318)
  br label %320

320:                                              ; preds = %317
  br label %321

321:                                              ; preds = %320
  call void @fill()
  call void @llvm.memmove.p0.p0.i64(ptr align 8 getelementptr inbounds nuw (i8, ptr @buf, i64 8), ptr align 16 getelementptr inbounds nuw (i8, ptr @buf, i64 16), i64 8, i1 false)
  %322 = call signext i32 @sum()
  %323 = call signext i32 (ptr, ...) @printf(ptr noundef @.str.1, i32 noundef signext 8, i32 noundef signext 8, i32 noundef signext 16, i32 noundef signext %322)
  br label %324

324:                                              ; preds = %321
  br label %325

325:                                              ; preds = %324
  call void @fill()
  call void @llvm.memmove.p0.p0.i64(ptr align 8 getelementptr inbounds nuw (i8, ptr @buf, i64 8), ptr align 16 getelementptr inbounds nuw (i8, ptr @buf, i64 16), i64 9, i1 false)
  %326 = call signext i32 @sum()
  %327 = call signext i32 (ptr, ...) @printf(ptr noundef @.str.1, i32 noundef signext 9, i32 noundef signext 8, i32 noundef signext 16, i32 noundef signext %326)
  br label %328

328:                                              ; preds = %325
  br label %329

329:                                              ; preds = %328
  call void @fill()
  call void @llvm.memmove.p0.p0.i64(ptr align 8 getelementptr inbounds nuw (i8, ptr @buf, i64 8), ptr align 16 getelementptr inbounds nuw (i8, ptr @buf, i64 16), i64 12, i1 false)
  %330 = call signext i32 @sum()
  %331 = call signext i32 (ptr, ...) @printf(ptr noundef @.str.1, i32 noundef signext 12, i32 noundef signext 8, i32 noundef signext 16, i32 noundef signext %330)
  br label %332

332:                                              ; preds = %329
  br label %333

333:                                              ; preds = %332
  call void @fill()
  call void @llvm.memmove.p0.p0.i64(ptr align 8 getelementptr inbounds nuw (i8, ptr @buf, i64 8), ptr align 16 getelementptr inbounds nuw (i8, ptr @buf, i64 16), i64 15, i1 false)
  %334 = call signext i32 @sum()
  %335 = call signext i32 (ptr, ...) @printf(ptr noundef @.str.1, i32 noundef signext 15, i32 noundef signext 8, i32 noundef signext 16, i32 noundef signext %334)
  br label %336

336:                                              ; preds = %333
  br label %337

337:                                              ; preds = %336
  call void @fill()
  call void @llvm.memmove.p0.p0.i64(ptr align 8 getelementptr inbounds nuw (i8, ptr @buf, i64 8), ptr align 16 getelementptr inbounds nuw (i8, ptr @buf, i64 16), i64 16, i1 false)
  %338 = call signext i32 @sum()
  %339 = call signext i32 (ptr, ...) @printf(ptr noundef @.str.1, i32 noundef signext 16, i32 noundef signext 8, i32 noundef signext 16, i32 noundef signext %338)
  br label %340

340:                                              ; preds = %337
  br label %341

341:                                              ; preds = %340
  call void @fill()
  call void @llvm.memmove.p0.p0.i64(ptr align 8 getelementptr inbounds nuw (i8, ptr @buf, i64 8), ptr align 16 getelementptr inbounds nuw (i8, ptr @buf, i64 16), i64 17, i1 false)
  %342 = call signext i32 @sum()
  %343 = call signext i32 (ptr, ...) @printf(ptr noundef @.str.1, i32 noundef signext 17, i32 noundef signext 8, i32 noundef signext 16, i32 noundef signext %342)
  br label %344

344:                                              ; preds = %341
  br label %345

345:                                              ; preds = %344
  call void @fill()
  call void @llvm.memmove.p0.p0.i64(ptr align 8 getelementptr inbounds nuw (i8, ptr @buf, i64 8), ptr align 16 getelementptr inbounds nuw (i8, ptr @buf, i64 16), i64 20, i1 false)
  %346 = call signext i32 @sum()
  %347 = call signext i32 (ptr, ...) @printf(ptr noundef @.str.1, i32 noundef signext 20, i32 noundef signext 8, i32 noundef signext 16, i32 noundef signext %346)
  br label %348

348:                                              ; preds = %345
  br label %349

349:                                              ; preds = %348
  call void @fill()
  call void @llvm.memset.p0.i64(ptr align 16 @buf, i8 0, i64 1, i1 false)
  %350 = call signext i32 @sum()
  %351 = call signext i32 (ptr, ...) @printf(ptr noundef @.str.2, i32 noundef signext 1, i32 noundef signext 0, i32 noundef signext %350)
  br label %352

352:                                              ; preds = %349
  br label %353

353:                                              ; preds = %352
  call void @fill()
  call void @llvm.memset.p0.i64(ptr align 16 @buf, i8 0, i64 2, i1 false)
  %354 = call signext i32 @sum()
  %355 = call signext i32 (ptr, ...) @printf(ptr noundef @.str.2, i32 noundef signext 2, i32 noundef signext 0, i32 noundef signext %354)
  br label %356

356:                                              ; preds = %353
  br label %357

357:                                              ; preds = %356
  call void @fill()
  call void @llvm.memset.p0.i64(ptr align 16 @buf, i8 0, i64 3, i1 false)
  %358 = call signext i32 @sum()
  %359 = call signext i32 (ptr, ...) @printf(ptr noundef @.str.2, i32 noundef signext 3, i32 noundef signext 0, i32 noundef signext %358)
  br label %360

360:                                              ; preds = %357
  br label %361

361:                                              ; preds = %360
  call void @fill()
  call void @llvm.memset.p0.i64(ptr align 16 @buf, i8 0, i64 4, i1 false)
  %362 = call signext i32 @sum()
  %363 = call signext i32 (ptr, ...) @printf(ptr noundef @.str.2, i32 noundef signext 4, i32 noundef signext 0, i32 noundef signext %362)
  br label %364

364:                                              ; preds = %361
  br label %365

365:                                              ; preds = %364
  call void @fill()
  call void @llvm.memset.p0.i64(ptr align 16 @buf, i8 0, i64 5, i1 false)
  %366 = call signext i32 @sum()
  %367 = call signext i32 (ptr, ...) @printf(ptr noundef @.str.2, i32 noundef signext 5, i32 noundef signext 0, i32 noundef signext %366)
  br label %368

368:                                              ; preds = %365
  br label %369

369:                                              ; preds = %368
  call void @fill()
  call void @llvm.memset.p0.i64(ptr align 16 @buf, i8 0, i64 6, i1 false)
  %370 = call signext i32 @sum()
  %371 = call signext i32 (ptr, ...) @printf(ptr noundef @.str.2, i32 noundef signext 6, i32 noundef signext 0, i32 noundef signext %370)
  br label %372

372:                                              ; preds = %369
  br label %373

373:                                              ; preds = %372
  call void @fill()
  call void @llvm.memset.p0.i64(ptr align 16 @buf, i8 0, i64 7, i1 false)
  %374 = call signext i32 @sum()
  %375 = call signext i32 (ptr, ...) @printf(ptr noundef @.str.2, i32 noundef signext 7, i32 noundef signext 0, i32 noundef signext %374)
  br label %376

376:                                              ; preds = %373
  br label %377

377:                                              ; preds = %376
  call void @fill()
  call void @llvm.memset.p0.i64(ptr align 16 @buf, i8 0, i64 8, i1 false)
  %378 = call signext i32 @sum()
  %379 = call signext i32 (ptr, ...) @printf(ptr noundef @.str.2, i32 noundef signext 8, i32 noundef signext 0, i32 noundef signext %378)
  br label %380

380:                                              ; preds = %377
  br label %381

381:                                              ; preds = %380
  call void @fill()
  call void @llvm.memset.p0.i64(ptr align 16 @buf, i8 0, i64 9, i1 false)
  %382 = call signext i32 @sum()
  %383 = call signext i32 (ptr, ...) @printf(ptr noundef @.str.2, i32 noundef signext 9, i32 noundef signext 0, i32 noundef signext %382)
  br label %384

384:                                              ; preds = %381
  br label %385

385:                                              ; preds = %384
  call void @fill()
  call void @llvm.memset.p0.i64(ptr align 16 @buf, i8 0, i64 12, i1 false)
  %386 = call signext i32 @sum()
  %387 = call signext i32 (ptr, ...) @printf(ptr noundef @.str.2, i32 noundef signext 12, i32 noundef signext 0, i32 noundef signext %386)
  br label %388

388:                                              ; preds = %385
  br label %389

389:                                              ; preds = %388
  call void @fill()
  call void @llvm.memset.p0.i64(ptr align 16 @buf, i8 0, i64 15, i1 false)
  %390 = call signext i32 @sum()
  %391 = call signext i32 (ptr, ...) @printf(ptr noundef @.str.2, i32 noundef signext 15, i32 noundef signext 0, i32 noundef signext %390)
  br label %392

392:                                              ; preds = %389
  br label %393

393:                                              ; preds = %392
  call void @fill()
  call void @llvm.memset.p0.i64(ptr align 16 @buf, i8 0, i64 16, i1 false)
  %394 = call signext i32 @sum()
  %395 = call signext i32 (ptr, ...) @printf(ptr noundef @.str.2, i32 noundef signext 16, i32 noundef signext 0, i32 noundef signext %394)
  br label %396

396:                                              ; preds = %393
  br label %397

397:                                              ; preds = %396
  call void @fill()
  call void @llvm.memset.p0.i64(ptr align 16 @buf, i8 0, i64 17, i1 false)
  %398 = call signext i32 @sum()
  %399 = call signext i32 (ptr, ...) @printf(ptr noundef @.str.2, i32 noundef signext 17, i32 noundef signext 0, i32 noundef signext %398)
  br label %400

400:                                              ; preds = %397
  br label %401

401:                                              ; preds = %400
  call void @fill()
  call void @llvm.memset.p0.i64(ptr align 16 @buf, i8 0, i64 20, i1 false)
  %402 = call signext i32 @sum()
  %403 = call signext i32 (ptr, ...) @printf(ptr noundef @.str.2, i32 noundef signext 20, i32 noundef signext 0, i32 noundef signext %402)
  br label %404

404:                                              ; preds = %401
  br label %405

405:                                              ; preds = %404
  call void @fill()
  call void @llvm.memset.p0.i64(ptr align 1 getelementptr inbounds nuw (i8, ptr @buf, i64 5), i8 -85, i64 1, i1 false)
  %406 = call signext i32 @sum()
  %407 = call signext i32 (ptr, ...) @printf(ptr noundef @.str.2, i32 noundef signext 1, i32 noundef signext 5, i32 noundef signext %406)
  br label %408

408:                                              ; preds = %405
  br label %409

409:                                              ; preds = %408
  call void @fill()
  call void @llvm.memset.p0.i64(ptr align 1 getelementptr inbounds nuw (i8, ptr @buf, i64 5), i8 -85, i64 2, i1 false)
  %410 = call signext i32 @sum()
  %411 = call signext i32 (ptr, ...) @printf(ptr noundef @.str.2, i32 noundef signext 2, i32 noundef signext 5, i32 noundef signext %410)
  br label %412

412:                                              ; preds = %409
  br label %413

413:                                              ; preds = %412
  call void @fill()
  call void @llvm.memset.p0.i64(ptr align 1 getelementptr inbounds nuw (i8, ptr @buf, i64 5), i8 -85, i64 3, i1 false)
  %414 = call signext i32 @sum()
  %415 = call signext i32 (ptr, ...) @printf(ptr noundef @.str.2, i32 noundef signext 3, i32 noundef signext 5, i32 noundef signext %414)
  br label %416

416:                                              ; preds = %413
  br label %417

417:                                              ; preds = %416
  call void @fill()
  call void @llvm.memset.p0.i64(ptr align 1 getelementptr inbounds nuw (i8, ptr @buf, i64 5), i8 -85, i64 4, i1 false)
  %418 = call signext i32 @sum()
  %419 = call signext i32 (ptr, ...) @printf(ptr noundef @.str.2, i32 noundef signext 4, i32 noundef signext 5, i32 noundef signext %418)
  br label %420

420:                                              ; preds = %417
  br label %421

421:                                              ; preds = %420
  call void @fill()
  call void @llvm.memset.p0.i64(ptr align 1 getelementptr inbounds nuw (i8, ptr @buf, i64 5), i8 -85, i64 5, i1 false)
  %422 = call signext i32 @sum()
  %423 = call signext i32 (ptr, ...) @printf(ptr noundef @.str.2, i32 noundef signext 5, i32 noundef signext 5, i32 noundef signext %422)
  br label %424

424:                                              ; preds = %421
  br label %425

425:                                              ; preds = %424
  call void @fill()
  call void @llvm.memset.p0.i64(ptr align 1 getelementptr inbounds nuw (i8, ptr @buf, i64 5), i8 -85, i64 6, i1 false)
  %426 = call signext i32 @sum()
  %427 = call signext i32 (ptr, ...) @printf(ptr noundef @.str.2, i32 noundef signext 6, i32 noundef signext 5, i32 noundef signext %426)
  br label %428

428:                                              ; preds = %425
  br label %429

429:                                              ; preds = %428
  call void @fill()
  call void @llvm.memset.p0.i64(ptr align 1 getelementptr inbounds nuw (i8, ptr @buf, i64 5), i8 -85, i64 7, i1 false)
  %430 = call signext i32 @sum()
  %431 = call signext i32 (ptr, ...) @printf(ptr noundef @.str.2, i32 noundef signext 7, i32 noundef signext 5, i32 noundef signext %430)
  br label %432

432:                                              ; preds = %429
  br label %433

433:                                              ; preds = %432
  call void @fill()
  call void @llvm.memset.p0.i64(ptr align 1 getelementptr inbounds nuw (i8, ptr @buf, i64 5), i8 -85, i64 8, i1 false)
  %434 = call signext i32 @sum()
  %435 = call signext i32 (ptr, ...) @printf(ptr noundef @.str.2, i32 noundef signext 8, i32 noundef signext 5, i32 noundef signext %434)
  br label %436

436:                                              ; preds = %433
  br label %437

437:                                              ; preds = %436
  call void @fill()
  call void @llvm.memset.p0.i64(ptr align 1 getelementptr inbounds nuw (i8, ptr @buf, i64 5), i8 -85, i64 9, i1 false)
  %438 = call signext i32 @sum()
  %439 = call signext i32 (ptr, ...) @printf(ptr noundef @.str.2, i32 noundef signext 9, i32 noundef signext 5, i32 noundef signext %438)
  br label %440

440:                                              ; preds = %437
  br label %441

441:                                              ; preds = %440
  call void @fill()
  call void @llvm.memset.p0.i64(ptr align 1 getelementptr inbounds nuw (i8, ptr @buf, i64 5), i8 -85, i64 12, i1 false)
  %442 = call signext i32 @sum()
  %443 = call signext i32 (ptr, ...) @printf(ptr noundef @.str.2, i32 noundef signext 12, i32 noundef signext 5, i32 noundef signext %442)
  br label %444

444:                                              ; preds = %441
  br label %445

445:                                              ; preds = %444
  call void @fill()
  call void @llvm.memset.p0.i64(ptr align 1 getelementptr inbounds nuw (i8, ptr @buf, i64 5), i8 -85, i64 15, i1 false)
  %446 = call signext i32 @sum()
  %447 = call signext i32 (ptr, ...) @printf(ptr noundef @.str.2, i32 noundef signext 15, i32 noundef signext 5, i32 noundef signext %446)
  br label %448

448:                                              ; preds = %445
  br label %449

449:                                              ; preds = %448
  call void @fill()
  call void @llvm.memset.p0.i64(ptr align 1 getelementptr inbounds nuw (i8, ptr @buf, i64 5), i8 -85, i64 16, i1 false)
  %450 = call signext i32 @sum()
  %451 = call signext i32 (ptr, ...) @printf(ptr noundef @.str.2, i32 noundef signext 16, i32 noundef signext 5, i32 noundef signext %450)
  br label %452

452:                                              ; preds = %449
  br label %453

453:                                              ; preds = %452
  call void @fill()
  call void @llvm.memset.p0.i64(ptr align 1 getelementptr inbounds nuw (i8, ptr @buf, i64 5), i8 -85, i64 17, i1 false)
  %454 = call signext i32 @sum()
  %455 = call signext i32 (ptr, ...) @printf(ptr noundef @.str.2, i32 noundef signext 17, i32 noundef signext 5, i32 noundef signext %454)
  br label %456

456:                                              ; preds = %453
  br label %457

457:                                              ; preds = %456
  call void @fill()
  call void @llvm.memset.p0.i64(ptr align 1 getelementptr inbounds nuw (i8, ptr @buf, i64 5), i8 -85, i64 20, i1 false)
  %458 = call signext i32 @sum()
  %459 = call signext i32 (ptr, ...) @printf(ptr noundef @.str.2, i32 noundef signext 20, i32 noundef signext 5, i32 noundef signext %458)
  br label %460

460:                                              ; preds = %457
  br label %461

461:                                              ; preds = %460
  call void @fill()
  %462 = load i32, ptr %4, align 4, !tbaa !11
  %463 = add nsw i32 %462, 64
  %464 = trunc i32 %463 to i8
  call void @llvm.memset.p0.i64(ptr align 8 getelementptr inbounds nuw (i8, ptr @buf, i64 8), i8 %464, i64 1, i1 false)
  %465 = call signext i32 @sum()
  %466 = call signext i32 (ptr, ...) @printf(ptr noundef @.str.2, i32 noundef signext 1, i32 noundef signext 8, i32 noundef signext %465)
  br label %467

467:                                              ; preds = %461
  br label %468

468:                                              ; preds = %467
  call void @fill()
  %469 = load i32, ptr %4, align 4, !tbaa !11
  %470 = add nsw i32 %469, 64
  %471 = trunc i32 %470 to i8
  call void @llvm.memset.p0.i64(ptr align 8 getelementptr inbounds nuw (i8, ptr @buf, i64 8), i8 %471, i64 2, i1 false)
  %472 = call signext i32 @sum()
  %473 = call signext i32 (ptr, ...) @printf(ptr noundef @.str.2, i32 noundef signext 2, i32 noundef signext 8, i32 noundef signext %472)
  br label %474

474:                                              ; preds = %468
  br label %475

475:                                              ; preds = %474
  call void @fill()
  %476 = load i32, ptr %4, align 4, !tbaa !11
  %477 = add nsw i32 %476, 64
  %478 = trunc i32 %477 to i8
  call void @llvm.memset.p0.i64(ptr align 8 getelementptr inbounds nuw (i8, ptr @buf, i64 8), i8 %478, i64 3, i1 false)
  %479 = call signext i32 @sum()
  %480 = call signext i32 (ptr, ...) @printf(ptr noundef @.str.2, i32 noundef signext 3, i32 noundef signext 8, i32 noundef signext %479)
  br label %481

481:                                              ; preds = %475
  br label %482

482:                                              ; preds = %481
  call void @fill()
  %483 = load i32, ptr %4, align 4, !tbaa !11
  %484 = add nsw i32 %483, 64
  %485 = trunc i32 %484 to i8
  call void @llvm.memset.p0.i64(ptr align 8 getelementptr inbounds nuw (i8, ptr @buf, i64 8), i8 %485, i64 4, i1 false)
  %486 = call signext i32 @sum()
  %487 = call signext i32 (ptr, ...) @printf(ptr noundef @.str.2, i32 noundef signext 4, i32 noundef signext 8, i32 noundef signext %486)
  br label %488

488:                                              ; preds = %482
  br label %489

489:                                              ; preds = %488
  call void @fill()
  %490 = load i32, ptr %4, align 4, !tbaa !11
  %491 = add nsw i32 %490, 64
  %492 = trunc i32 %491 to i8
  call void @llvm.memset.p0.i64(ptr align 8 getelementptr inbounds nuw (i8, ptr @buf, i64 8), i8 %492, i64 5, i1 false)
  %493 = call signext i32 @sum()
  %494 = call signext i32 (ptr, ...) @printf(ptr noundef @.str.2, i32 noundef signext 5, i32 noundef signext 8, i32 noundef signext %493)
  br label %495

495:                                              ; preds = %489
  br label %496

496:                                              ; preds = %495
  call void @fill()
  %497 = load i32, ptr %4, align 4, !tbaa !11
  %498 = add nsw i32 %497, 64
  %499 = trunc i32 %498 to i8
  call void @llvm.memset.p0.i64(ptr align 8 getelementptr inbounds nuw (i8, ptr @buf, i64 8), i8 %499, i64 6, i1 false)
  %500 = call signext i32 @sum()
  %501 = call signext i32 (ptr, ...) @printf(ptr noundef @.str.2, i32 noundef signext 6, i32 noundef signext 8, i32 noundef signext %500)
  br label %502

502:                                              ; preds = %496
  br label %503

503:                                              ; preds = %502
  call void @fill()
  %504 = load i32, ptr %4, align 4, !tbaa !11
  %505 = add nsw i32 %504, 64
  %506 = trunc i32 %505 to i8
  call void @llvm.memset.p0.i64(ptr align 8 getelementptr inbounds nuw (i8, ptr @buf, i64 8), i8 %506, i64 7, i1 false)
  %507 = call signext i32 @sum()
  %508 = call signext i32 (ptr, ...) @printf(ptr noundef @.str.2, i32 noundef signext 7, i32 noundef signext 8, i32 noundef signext %507)
  br label %509

509:                                              ; preds = %503
  br label %510

510:                                              ; preds = %509
  call void @fill()
  %511 = load i32, ptr %4, align 4, !tbaa !11
  %512 = add nsw i32 %511, 64
  %513 = trunc i32 %512 to i8
  call void @llvm.memset.p0.i64(ptr align 8 getelementptr inbounds nuw (i8, ptr @buf, i64 8), i8 %513, i64 8, i1 false)
  %514 = call signext i32 @sum()
  %515 = call signext i32 (ptr, ...) @printf(ptr noundef @.str.2, i32 noundef signext 8, i32 noundef signext 8, i32 noundef signext %514)
  br label %516

516:                                              ; preds = %510
  br label %517

517:                                              ; preds = %516
  call void @fill()
  %518 = load i32, ptr %4, align 4, !tbaa !11
  %519 = add nsw i32 %518, 64
  %520 = trunc i32 %519 to i8
  call void @llvm.memset.p0.i64(ptr align 8 getelementptr inbounds nuw (i8, ptr @buf, i64 8), i8 %520, i64 9, i1 false)
  %521 = call signext i32 @sum()
  %522 = call signext i32 (ptr, ...) @printf(ptr noundef @.str.2, i32 noundef signext 9, i32 noundef signext 8, i32 noundef signext %521)
  br label %523

523:                                              ; preds = %517
  br label %524

524:                                              ; preds = %523
  call void @fill()
  %525 = load i32, ptr %4, align 4, !tbaa !11
  %526 = add nsw i32 %525, 64
  %527 = trunc i32 %526 to i8
  call void @llvm.memset.p0.i64(ptr align 8 getelementptr inbounds nuw (i8, ptr @buf, i64 8), i8 %527, i64 12, i1 false)
  %528 = call signext i32 @sum()
  %529 = call signext i32 (ptr, ...) @printf(ptr noundef @.str.2, i32 noundef signext 12, i32 noundef signext 8, i32 noundef signext %528)
  br label %530

530:                                              ; preds = %524
  br label %531

531:                                              ; preds = %530
  call void @fill()
  %532 = load i32, ptr %4, align 4, !tbaa !11
  %533 = add nsw i32 %532, 64
  %534 = trunc i32 %533 to i8
  call void @llvm.memset.p0.i64(ptr align 8 getelementptr inbounds nuw (i8, ptr @buf, i64 8), i8 %534, i64 15, i1 false)
  %535 = call signext i32 @sum()
  %536 = call signext i32 (ptr, ...) @printf(ptr noundef @.str.2, i32 noundef signext 15, i32 noundef signext 8, i32 noundef signext %535)
  br label %537

537:                                              ; preds = %531
  br label %538

538:                                              ; preds = %537
  call void @fill()
  %539 = load i32, ptr %4, align 4, !tbaa !11
  %540 = add nsw i32 %539, 64
  %541 = trunc i32 %540 to i8
  call void @llvm.memset.p0.i64(ptr align 8 getelementptr inbounds nuw (i8, ptr @buf, i64 8), i8 %541, i64 16, i1 false)
  %542 = call signext i32 @sum()
  %543 = call signext i32 (ptr, ...) @printf(ptr noundef @.str.2, i32 noundef signext 16, i32 noundef signext 8, i32 noundef signext %542)
  br label %544

544:                                              ; preds = %538
  br label %545

545:                                              ; preds = %544
  call void @fill()
  %546 = load i32, ptr %4, align 4, !tbaa !11
  %547 = add nsw i32 %546, 64
  %548 = trunc i32 %547 to i8
  call void @llvm.memset.p0.i64(ptr align 8 getelementptr inbounds nuw (i8, ptr @buf, i64 8), i8 %548, i64 17, i1 false)
  %549 = call signext i32 @sum()
  %550 = call signext i32 (ptr, ...) @printf(ptr noundef @.str.2, i32 noundef signext 17, i32 noundef signext 8, i32 noundef signext %549)
  br label %551

551:                                              ; preds = %545
  br label %552

552:                                              ; preds = %551
  call void @fill()
  %553 = load i32, ptr %4, align 4, !tbaa !11
  %554 = add nsw i32 %553, 64
  %555 = trunc i32 %554 to i8
  call void @llvm.memset.p0.i64(ptr align 8 getelementptr inbounds nuw (i8, ptr @buf, i64 8), i8 %555, i64 20, i1 false)
  %556 = call signext i32 @sum()
  %557 = call signext i32 (ptr, ...) @printf(ptr noundef @.str.2, i32 noundef signext 20, i32 noundef signext 8, i32 noundef signext %556)
  br label %558

558:                                              ; preds = %552
  call void @llvm.lifetime.start.p0(ptr %6) #4
  call void @llvm.memcpy.p0.p0.i64(ptr align 1 %6, ptr align 1 @__const.main.a3, i64 3, i1 false)
  call void @llvm.lifetime.start.p0(ptr %7) #4
  call void @llvm.lifetime.start.p0(ptr %8) #4
  call void @llvm.memcpy.p0.p0.i64(ptr align 4 %8, ptr align 4 @__const.main.a12, i64 12, i1 false)
  call void @llvm.lifetime.start.p0(ptr %9) #4
  call void @llvm.lifetime.start.p0(ptr %10) #4
  call void @llvm.memcpy.p0.p0.i64(ptr align 8 %10, ptr align 8 @__const.main.a24, i64 24, i1 false)
  call void @llvm.lifetime.start.p0(ptr %11) #4
  call void @llvm.memcpy.p0.p0.i64(ptr align 1 %7, ptr align 1 %6, i64 3, i1 false), !tbaa.struct !16
  call void @llvm.memcpy.p0.p0.i64(ptr align 4 %9, ptr align 4 %8, i64 12, i1 false), !tbaa.struct !18
  call void @llvm.memcpy.p0.p0.i64(ptr align 8 %11, ptr align 8 %10, i64 24, i1 false), !tbaa.struct !19
  %559 = getelementptr inbounds nuw %struct.s3, ptr %7, i32 0, i32 0
  %560 = getelementptr inbounds [3 x i8], ptr %559, i64 0, i64 2
  %561 = load i8, ptr %560, align 1, !tbaa !17
  %562 = zext i8 %561 to i32
  %563 = getelementptr inbounds nuw %struct.s12, ptr %9, i32 0, i32 2
  %564 = load i32, ptr %563, align 4, !tbaa !24
  %565 = getelementptr inbounds nuw %struct.s24, ptr %11, i32 0, i32 0
  %566 = load i64, ptr %565, align 8, !tbaa !26
  %567 = getelementptr inbounds nuw %struct.s24, ptr %11, i32 0, i32 1
  %568 = load i16, ptr %567, align 8, !tbaa !28
  %569 = sext i16 %568 to i32
  %570 = getelementptr inbounds nuw %struct.s24, ptr %11, i32 0, i32 2
  %571 = load i64, ptr %570, align 8, !tbaa !29
  %572 = call signext i32 (ptr, ...) @printf(ptr noundef @.str.3, i32 noundef signext %562, i32 noundef signext %564, i64 noundef %566, i32 noundef signext %569, i64 noundef %571)
  call void @llvm.lifetime.end.p0(ptr %11) #4
  call void @llvm.lifetime.end.p0(ptr %10) #4
  call void @llvm.lifetime.end.p0(ptr %9) #4
  call void @llvm.lifetime.end.p0(ptr %8) #4
  call void @llvm.lifetime.end.p0(ptr %7) #4
  call void @llvm.lifetime.end.p0(ptr %6) #4
  ret i32 0
}

; Function Attrs: nounwind
define internal void @fill() #0 {
  %1 = alloca i32, align 4
  call void @llvm.lifetime.start.p0(ptr %1) #4
  store i32 0, ptr %1, align 4, !tbaa !11
  br label %2

2:                                                ; preds = %14, %0
  %3 = load i32, ptr %1, align 4, !tbaa !11
  %4 = icmp slt i32 %3, 64
  br i1 %4, label %6, label %5

5:                                                ; preds = %2
  call void @llvm.lifetime.end.p0(ptr %1) #4
  br label %17

6:                                                ; preds = %2
  %7 = load i32, ptr %1, align 4, !tbaa !11
  %8 = mul nsw i32 %7, 7
  %9 = add nsw i32 %8, 3
  %10 = trunc i32 %9 to i8
  %11 = load i32, ptr %1, align 4, !tbaa !11
  %12 = sext i32 %11 to i64
  %13 = getelementptr inbounds [64 x i8], ptr @buf, i64 0, i64 %12
  store i8 %10, ptr %13, align 1, !tbaa !17
  br label %14

14:                                               ; preds = %6
  %15 = load i32, ptr %1, align 4, !tbaa !11
  %16 = add nsw i32 %15, 1
  store i32 %16, ptr %1, align 4, !tbaa !11
  br label %2, !llvm.loop !30

17:                                               ; preds = %5
  ret void
}

; Function Attrs: nocallback nofree nosync nounwind willreturn memory(argmem: readwrite)
declare void @llvm.memcpy.p0.p0.i64(ptr noalias writeonly captures(none), ptr noalias readonly captures(none), i64, i1 immarg) #1

declare dso_local signext i32 @printf(ptr noundef, ...) #2

; Function Attrs: nounwind
define internal signext i32 @sum() #0 {
  %1 = alloca i32, align 4
  %2 = alloca i32, align 4
  call void @llvm.lifetime.start.p0(ptr %1) #4
  store i32 0, ptr %1, align 4, !tbaa !11
  call void @llvm.lifetime.start.p0(ptr %2) #4
  store i32 0, ptr %2, align 4, !tbaa !11
  br label %3

3:                                                ; preds = %16, %0
  %4 = load i32, ptr %2, align 4, !tbaa !11
  %5 = icmp slt i32 %4, 64
  br i1 %5, label %7, label %6

6:                                                ; preds = %3
  call void @llvm.lifetime.end.p0(ptr %2) #4
  br label %19

7:                                                ; preds = %3
  %8 = load i32, ptr %1, align 4, !tbaa !11
  %9 = mul i32 %8, 31
  %10 = load i32, ptr %2, align 4, !tbaa !11
  %11 = sext i32 %10 to i64
  %12 = getelementptr inbounds [64 x i8], ptr @buf, i64 0, i64 %11
  %13 = load i8, ptr %12, align 1, !tbaa !17
  %14 = zext i8 %13 to i32
  %15 = add i32 %9, %14
  store i32 %15, ptr %1, align 4, !tbaa !11
  br label %16

16:                                               ; preds = %7
  %17 = load i32, ptr %2, align 4, !tbaa !11
  %18 = add nsw i32 %17, 1
  store i32 %18, ptr %2, align 4, !tbaa !11
  br label %3, !llvm.loop !33

19:                                               ; preds = %6
  %20 = load i32, ptr %1, align 4, !tbaa !11
  call void @llvm.lifetime.end.p0(ptr %1) #4
  ret i32 %20
}

; Function Attrs: nocallback nofree nosync nounwind willreturn memory(argmem: readwrite)
declare void @llvm.memmove.p0.p0.i64(ptr writeonly captures(none), ptr readonly captures(none), i64, i1 immarg) #1

; Function Attrs: nocallback nofree nosync nounwind willreturn memory(argmem: write)
declare void @llvm.memset.p0.i64(ptr writeonly captures(none), i8, i64, i1 immarg) #3

; Function Attrs: nocallback nofree nosync nounwind willreturn memory(argmem: readwrite)
declare void @llvm.lifetime.start.p0(ptr captures(none)) #1

; Function Attrs: nocallback nofree nosync nounwind willreturn memory(argmem: readwrite)
declare void @llvm.lifetime.end.p0(ptr captures(none)) #1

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
!12 = !{!13, !13, i64 0}
!13 = !{!"p2 omnipotent char", !14, i64 0}
!14 = !{!"any p2 pointer", !15, i64 0}
!15 = !{!"any pointer", !9, i64 0}
!16 = !{i64 0, i64 3, !17}
!17 = !{!9, !9, i64 0}
!18 = !{i64 0, i64 4, !11, i64 4, i64 4, !11, i64 8, i64 4, !11}
!19 = !{i64 0, i64 8, !20, i64 8, i64 2, !22, i64 16, i64 8, !20}
!20 = !{!21, !21, i64 0}
!21 = !{!"long", !9, i64 0}
!22 = !{!23, !23, i64 0}
!23 = !{!"short", !9, i64 0}
!24 = !{!25, !8, i64 8}
!25 = !{!"s12", !8, i64 0, !8, i64 4, !8, i64 8}
!26 = !{!27, !21, i64 0}
!27 = !{!"s24", !21, i64 0, !23, i64 8, !21, i64 16}
!28 = !{!27, !23, i64 8}
!29 = !{!27, !21, i64 16}
!30 = distinct !{!30, !31, !32}
!31 = !{!"llvm.loop.mustprogress"}
!32 = !{!"llvm.loop.unroll.disable"}
!33 = distinct !{!33, !31, !32}
