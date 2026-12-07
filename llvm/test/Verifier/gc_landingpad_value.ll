; RUN: not llvm-as -disable-output < %s 2>&1 | FileCheck %s

; CHECK: gc.landingpad.value must take the landingpad of its block

declare void @f()
declare i32 @__gxx_personality_v0(...)

define void @test() gc "statepoint-example" personality ptr @__gxx_personality_v0 {
entry:
  invoke void @f()
          to label %normal unwind label %pad

normal:
  ret void

pad:
  %lp = landingpad token
          cleanup
  br label %next

next:
  %value = call { ptr, i32 } @llvm.experimental.gc.landingpad.value.sl_p0i32s(token %lp)
  ret void
}

declare { ptr, i32 } @llvm.experimental.gc.landingpad.value.sl_p0i32s(token)
