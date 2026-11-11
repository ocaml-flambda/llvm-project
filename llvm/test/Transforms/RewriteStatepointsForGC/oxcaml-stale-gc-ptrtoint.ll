; RUN: split-file %s %t
; RUN: not opt -passes=rewrite-statepoints-for-gc -S < %t/add_after_call.ll 2>&1 | FileCheck %s --check-prefix=AFTER
; RUN: not opt -passes=rewrite-statepoints-for-gc -S < %t/add_before_call.ll 2>&1 | FileCheck %s --check-prefix=BEFORE
; RUN: not opt -passes=rewrite-statepoints-for-gc -S < %t/phi.ll 2>&1 | FileCheck %s --check-prefix=PHI
; RUN: not opt -passes=rewrite-statepoints-for-gc -S < %t/loop.ll 2>&1 | FileCheck %s --check-prefix=LOOP
; RUN: opt -passes=rewrite-statepoints-for-gc -S < %t/fresh.ll | FileCheck %s --check-prefix=FRESH
; RUN: opt -passes=rewrite-statepoints-for-gc -S < %t/gep.ll | FileCheck %s --check-prefix=GEP

; A GC pointer made with inttoptr from the result of llvm.oxcaml.gc.ptrtoint
; holds the address of the object at the point of the cast: if a call that may
; move the object runs in between, nothing relocates it. RS4GC reports these
; for the OxCaml GC strategy. The frontend uses llvm.oxcaml.gc.inttoptr, which
; the optimizer cannot move past such calls.

;--- add_after_call.ll
declare void @foo()

; The integer arithmetic after the call (e.g. sunk past it by InstCombine)
; AFTER: error: GC pointer in 'add_after_call' made from the address of an object before a call that may move it
define ptr addrspace(1) @add_after_call(ptr addrspace(1) %p) gc "oxcaml" {
  %i = call i64 @llvm.oxcaml.gc.ptrtoint(ptr addrspace(1) %p)
  call void @foo()
  %j = add i64 %i, -24
  %q = inttoptr i64 %j to ptr addrspace(1)
  ret ptr addrspace(1) %q
}

;--- add_before_call.ll
declare void @foo()

; BEFORE: error: GC pointer in 'add_before_call' made from the address of an object before a call that may move it
define ptr addrspace(1) @add_before_call(ptr addrspace(1) %p) gc "oxcaml" {
  %i = call i64 @llvm.oxcaml.gc.ptrtoint(ptr addrspace(1) %p)
  %j = add i64 %i, -24
  call void @foo()
  %q = inttoptr i64 %j to ptr addrspace(1)
  ret ptr addrspace(1) %q
}

;--- phi.ll
declare void @foo()

; Through a phi, with the call on one path only
; PHI: error: GC pointer in 'phi' made from the address of an object before a call that may move it
define ptr addrspace(1) @phi(ptr addrspace(1) %p, i1 %c) gc "oxcaml" {
entry:
  %i = call i64 @llvm.oxcaml.gc.ptrtoint(ptr addrspace(1) %p)
  br i1 %c, label %call, label %merge
call:
  call void @foo()
  br label %merge
merge:
  %j = phi i64 [ 8, %entry ], [ %i, %call ]
  %k = or i64 %j, 1
  %q = inttoptr i64 %k to ptr addrspace(1)
  ret ptr addrspace(1) %q
}

;--- loop.ll
declare void @foo()

; Around a loop: the integer from the previous iteration is used after the call
; LOOP: error: GC pointer in 'loop' made from the address of an object before a call that may move it
define void @loop(ptr addrspace(1) %p, i1 %c) gc "oxcaml" {
entry:
  br label %loop
loop:
  %prev = phi i64 [ 0, %entry ], [ %i, %loop ]
  %q = inttoptr i64 %prev to ptr addrspace(1)
  store i64 0, ptr addrspace(1) %q
  call void @foo()
  %i = call i64 @llvm.oxcaml.gc.ptrtoint(ptr addrspace(1) %p)
  call void @foo()
  br i1 %c, label %loop, label %exit
exit:
  ret void
}

;--- fresh.ll
declare void @foo()

; No call between the cast and the inttoptr, including around a loop where the
; address is taken again after each call
; FRESH-LABEL: define void @fresh(
; FRESH: inttoptr
define void @fresh(ptr addrspace(1) %p, i1 %c) gc "oxcaml" {
entry:
  br label %loop
loop:
  %i = call i64 @llvm.oxcaml.gc.ptrtoint(ptr addrspace(1) %p)
  %j = add i64 %i, 8
  %q = inttoptr i64 %j to ptr addrspace(1)
  store i64 0, ptr addrspace(1) %q
  call void @foo()
  br i1 %c, label %loop, label %exit
exit:
  ret void
}

; The address is not live across the call, which is on the other path
; FRESH-LABEL: define ptr addrspace(1) @phi_other_path(
; FRESH: inttoptr
define ptr addrspace(1) @phi_other_path(ptr addrspace(1) %p, i1 %c) gc "oxcaml" {
entry:
  %i = call i64 @llvm.oxcaml.gc.ptrtoint(ptr addrspace(1) %p)
  br i1 %c, label %call, label %merge
call:
  call void @foo()
  br label %merge
merge:
  %j = phi i64 [ %i, %entry ], [ 8, %call ]
  %q = inttoptr i64 %j to ptr addrspace(1)
  ret ptr addrspace(1) %q
}

; llvm.oxcaml.gc.inttoptr after the call: the frontend only converts an
; integer computed from a GC pointer after a call if it is an OCaml immediate
; (e.g. a tagged integer held in a value register)
; FRESH-LABEL: define ptr addrspace(1) @gc_inttoptr(
; FRESH: inttoptr i64 %j to ptr addrspace(1)
define ptr addrspace(1) @gc_inttoptr(ptr addrspace(1) %p) gc "oxcaml" {
  %i = call i64 @llvm.oxcaml.gc.ptrtoint(ptr addrspace(1) %p)
  call void @foo()
  %j = add i64 %i, 2
  %q = call ptr addrspace(1) @llvm.oxcaml.gc.inttoptr(i64 %j)
  ret ptr addrspace(1) %q
}

;--- gep.ll
declare void @foo()

; The same infix pointer as a GEP is recomputed from the relocated object
; GEP-LABEL: define ptr addrspace(1) @gep(
; GEP:         call token {{.*}} @llvm.experimental.gc.statepoint{{.*}} [ "gc-live"(ptr addrspace(1) %p) ]
; GEP-NEXT:    [[P_RELOCATED:%.*]] = call coldcc ptr addrspace(1) @llvm.experimental.gc.relocate.p1(
; GEP-NEXT:    [[Q:%.*]] = getelementptr i8, ptr addrspace(1) [[P_RELOCATED]], i64 -24
; GEP-NEXT:    ret ptr addrspace(1) [[Q]]
define ptr addrspace(1) @gep(ptr addrspace(1) %p) gc "oxcaml" {
  %q = getelementptr i8, ptr addrspace(1) %p, i64 -24
  call void @foo()
  ret ptr addrspace(1) %q
}
