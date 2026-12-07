; RUN: split-file %s %t
; RUN: opt -passes=rewrite-statepoints-for-gc -S < %t/lower.ll | FileCheck %s --check-prefix=LOWER
; RUN: not opt -passes=rewrite-statepoints-for-gc -S < %t/ptrtoint.ll 2>&1 | FileCheck %s --check-prefix=PTRTOINT
; RUN: not opt -passes=rewrite-statepoints-for-gc -S < %t/addrspacecast.ll 2>&1 | FileCheck %s --check-prefix=ADDRSPACECAST
; RUN: not opt -passes=rewrite-statepoints-for-gc -S < %t/readonly.ll 2>&1 | FileCheck %s --check-prefix=READONLY
; RUN: opt -passes=rewrite-statepoints-for-gc -S < %t/defined.ll | FileCheck %s --check-prefix=DEFINED

; The OxCaml GC strategy takes the addresses of GC pointers with
; llvm.oxcaml.gc.ptrtoint, which RS4GC lowers once statepoints are explicit.

;--- lower.ll
declare void @foo()

; LOWER-LABEL: define i64 @lower(
; LOWER:         [[BEFORE:%.*]] = ptrtoint ptr addrspace(1) %p to i64
; LOWER:         call token {{.*}} @llvm.experimental.gc.statepoint
; LOWER-NEXT:    [[RELOCATED:%.*]] = call coldcc ptr addrspace(1) @llvm.experimental.gc.relocate
; LOWER-NEXT:    [[AFTER:%.*]] = ptrtoint ptr addrspace(1) [[RELOCATED]] to i64
; LOWER-NEXT:    [[SUM:%.*]] = add i64 [[BEFORE]], [[AFTER]]
define i64 @lower(ptr addrspace(1) %p) gc "oxcaml" {
  %before = call i64 @llvm.oxcaml.gc.ptrtoint(ptr addrspace(1) %p)
  call void @foo()
  %after = call i64 @llvm.oxcaml.gc.ptrtoint(ptr addrspace(1) %p)
  %sum = add i64 %before, %after
  ret i64 %sum
}

;--- ptrtoint.ll
declare void @foo()

; PTRTOINT: error: cast of a GC pointer in 'plain_ptrtoint' may be reused after it moves
define i64 @plain_ptrtoint(ptr addrspace(1) %p) gc "oxcaml" {
  %i = ptrtoint ptr addrspace(1) %p to i64
  call void @foo()
  ret i64 %i
}

;--- addrspacecast.ll
declare void @foo()

; ADDRSPACECAST: error: cast of a GC pointer in 'plain_addrspacecast' may be reused after it moves
define ptr @plain_addrspacecast(ptr addrspace(1) %p) gc "oxcaml" {
  %q = addrspacecast ptr addrspace(1) %p to ptr
  call void @foo()
  ret ptr %q
}

;--- readonly.ll
declare void @foo() memory(read)

; READONLY: error: call that may collect in 'readonly_call' does not write inaccessible memory
define void @readonly_call() gc "oxcaml" {
  call void @foo()
  ret void
}

;--- defined.ll
; A function defined in the module may be inferred not to write memory, if it
; does not collect: calls to it are not checked, even with another type.

define i64 @pure(i64 %x) memory(none) gc "oxcaml" {
  ret i64 %x
}

; DEFINED-LABEL: define void @call_pure(
define void @call_pure(ptr addrspace(1) %p) gc "oxcaml" {
  call i64 @pure(i64 0)
  call i64 @pure(ptr addrspace(1) %p)
  ret void
}
