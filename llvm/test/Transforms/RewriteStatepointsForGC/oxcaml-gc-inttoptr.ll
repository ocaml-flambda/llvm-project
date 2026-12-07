; RUN: split-file %s %t
; RUN: opt -passes=instcombine -S < %t/sink.ll | FileCheck %s --check-prefix=SINK
; RUN: opt -passes=rewrite-statepoints-for-gc -S < %t/lower.ll | FileCheck %s --check-prefix=LOWER
; RUN: opt -passes=rewrite-statepoints-for-gc -S < %t/const.ll | FileCheck %s --check-prefix=CONST

; The OxCaml GC strategy makes GC pointers from addresses with
; llvm.oxcaml.gc.inttoptr, which the optimizer cannot move after a call that
; may move the object, and which RS4GC treats as a base and lowers once
; statepoints are explicit.

;--- sink.ll
declare void @foo()

; A plain inttoptr is sunk into its use block, after the call: the address is
; then stale if the call moved the object.
; SINK-LABEL: define i64 @plain(
; SINK:         call void @foo()
; SINK:       use:
; SINK-NEXT:    [[Q:%.*]] = inttoptr i64 %i to ptr addrspace(1)
define i64 @plain(i64 %i, i1 %c) gc "oxcaml" {
entry:
  %q = inttoptr i64 %i to ptr addrspace(1)
  call void @foo()
  br i1 %c, label %use, label %exit
use:
  %v = load i64, ptr addrspace(1) %q
  ret i64 %v
exit:
  ret i64 0
}

; SINK-LABEL: define i64 @pinned(
; SINK:         [[Q:%.*]] = call ptr addrspace(1) @llvm.oxcaml.gc.inttoptr(i64 %i)
; SINK-NEXT:    call void @foo()
; SINK:       use:
; SINK-NEXT:    load i64, ptr addrspace(1) [[Q]]
define i64 @pinned(i64 %i, i1 %c) gc "oxcaml" {
entry:
  %q = call ptr addrspace(1) @llvm.oxcaml.gc.inttoptr(i64 %i)
  call void @foo()
  br i1 %c, label %use, label %exit
use:
  %v = load i64, ptr addrspace(1) %q
  ret i64 %v
exit:
  ret i64 0
}

;--- lower.ll
declare void @foo()

; LOWER-LABEL: define i64 @lower(
; LOWER-NOT:     call {{.*}} @llvm.oxcaml.gc.inttoptr
; LOWER:         [[Q:%.*]] = inttoptr i64 %i to ptr addrspace(1)
; LOWER-NEXT:    call token {{.*}} @llvm.experimental.gc.statepoint{{.*}} [ "gc-live"(ptr addrspace(1) [[Q]]) ]
; LOWER-NEXT:    [[RELOCATED:%.*]] = call coldcc ptr addrspace(1) @llvm.experimental.gc.relocate.p1(
; LOWER-NEXT:    load i64, ptr addrspace(1) [[RELOCATED]]
; LOWER-NEXT:    ret i64
define i64 @lower(i64 %i) gc "oxcaml" {
  %q = call ptr addrspace(1) @llvm.oxcaml.gc.inttoptr(i64 %i)
  call void @foo()
  %v = load i64, ptr addrspace(1) %q
  ret i64 %v
}

;--- const.ll
declare void @foo()
declare void @use(ptr addrspace(1))
declare i32 @personality(...)

; Constant addresses (immediates, static data) do not move: they are constants,
; not live values of statepoints. As an instruction live into a landing pad, the
; statepoint recorded the value as a constant while the landing pad read it
; from a copy scheduled after the call, which the exceptional path skips.
; CONST-LABEL: define void @const(
; CONST-NOT:     call {{.*}} @llvm.oxcaml.gc.inttoptr
; CONST:         invoke token {{.*}} @llvm.experimental.gc.statepoint{{.*}}(i64 2882400000, i32 0, ptr elementtype(void ()) @foo, i32 0, i32 0, i32 0, i32 0)
; CONST-NOT:     gc-live
; CONST:       pad:
; CONST-NEXT:    landingpad token
; CONST-NEXT:      cleanup
; CONST-NEXT:    call void @use(ptr addrspace(1) inttoptr (i64 1 to ptr addrspace(1)))
; CONST-NEXT:    call void @use(ptr addrspace(1) inttoptr (i64 3 to ptr addrspace(1)))
define void @const() gc "oxcaml" personality ptr @personality {
entry:
  %unit = call ptr addrspace(1) @llvm.oxcaml.gc.inttoptr(i64 1)
  %one = inttoptr i64 3 to ptr addrspace(1)
  invoke void @foo() to label %normal unwind label %pad
normal:
  ret void
pad:
  %lp = landingpad token cleanup
  call void @use(ptr addrspace(1) %unit) "gc-leaf-function"
  call void @use(ptr addrspace(1) %one) "gc-leaf-function"
  ret void
}
