; RUN: opt < %s -passes=rewrite-statepoints-for-gc -S | FileCheck %s

; The landing pads of a function are all turned into token ones when the first
; invoke with gc pointers live into its landing pad is rewritten. Invokes
; rewritten before then must not keep referring to their old landing pad.

declare void @f()
declare void @use(ptr, i32)
declare i32 @__gxx_personality_v0(...)

define ptr addrspace(1) @first_dead(ptr %p) gc "statepoint-example" personality ptr @__gxx_personality_v0 {
; CHECK-LABEL: define ptr addrspace(1) @first_dead(
; CHECK:       pad1:
; CHECK-NEXT:    landingpad token
; CHECK:       pad2:
; CHECK-NEXT:    landingpad token
; CHECK:         call coldcc ptr addrspace(1) @llvm.experimental.gc.relocate.p1(
entry:
  invoke void @f()
  to label %next unwind label %pad1

next:
  %obj = load ptr addrspace(1), ptr %p
  invoke void @f()
  to label %normal unwind label %pad2

normal:
  ret ptr addrspace(1) null

pad1:
  %lp1 = landingpad { ptr, i32 }
  cleanup
  %exn1 = extractvalue { ptr, i32 } %lp1, 0
  call void @use(ptr %exn1, i32 1) "gc-leaf-function"
  ret ptr addrspace(1) null

pad2:
  %lp2 = landingpad { ptr, i32 }
  cleanup
  %exn2 = extractvalue { ptr, i32 } %lp2, 0
  call void @use(ptr %exn2, i32 2) "gc-leaf-function"
  ret ptr addrspace(1) %obj
}
