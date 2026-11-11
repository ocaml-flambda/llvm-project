; RUN: split-file %s %t
; RUN: not --crash llc < %t/no-trap.ll 2>&1 | FileCheck %s --check-prefix=NO-TRAP
; RUN: not --crash llc < %t/dynamic-frame.ll 2>&1 | FileCheck %s --check-prefix=DYNAMIC
; RUN: not --crash llc < %t/no-context.ll 2>&1 | FileCheck %s --check-prefix=NO-CONTEXT

;--- no-trap.ll
target triple = "x86_64-unknown-linux-gnu"

declare void @caml_oxcaml_personality()
declare oxcamlcc { i64, i64 } @f(i64, i64)

; NO-TRAP: OxCaml invoke without a trap bundle
define oxcamlcc { i64, i64 } @no_trap(i64 %ds, i64 %young) personality ptr @caml_oxcaml_personality {
  %res = invoke oxcamlcc { i64, i64 } @f(i64 %ds, i64 %young)
          to label %normal unwind label %pad

normal:
  ret { i64, i64 } %res

pad:
  %lp = landingpad { ptr addrspace(1), i64 }
          cleanup
  ret { i64, i64 } zeroinitializer
}

;--- dynamic-frame.ll
target triple = "x86_64-unknown-linux-gnu"

declare void @caml_oxcaml_personality()
declare oxcamlcc { i64, i64 } @f(i64, i64, ptr)

; DYNAMIC: OxCaml exception handlers require a static frame in 'dynamic_frame'
define oxcamlcc { i64, i64 } @dynamic_frame(i64 %ds, i64 %young, i64 %n) "frame-pointer"="all" personality ptr @caml_oxcaml_personality {
  %trap = alloca [2 x i64]
  %dynamic = alloca i8, i64 %n
  %res = invoke oxcamlcc { i64, i64 } @f(i64 %ds, i64 %young, ptr %dynamic) [ "oxcaml-trap"(ptr %trap) ]
          to label %normal unwind label %pad

normal:
  ret { i64, i64 } %res

pad:
  %lp = landingpad { ptr addrspace(1), i64 }
          cleanup
  ret { i64, i64 } zeroinitializer
}

;--- no-context.ll
target triple = "x86_64-unknown-linux-gnu"

declare i32 @__gxx_personality_v0(...)
declare void @f()

; Only landing pads of the OxCaml personality return a third value, the domain
; state pointer.
; NO-CONTEXT: landingpad returns three values, but the personality has no exception context register
define i64 @no_context() personality ptr @__gxx_personality_v0 {
  invoke void @f()
          to label %normal unwind label %pad

normal:
  ret i64 0

pad:
  %lp = landingpad { ptr, i32, i64 }
          cleanup
  %ctx = extractvalue { ptr, i32, i64 } %lp, 2
  ret i64 %ctx
}
