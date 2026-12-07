; RUN: split-file %s %t
; RUN: not opt -passes=rewrite-statepoints-for-gc -S < %t/typed.ll 2>&1 | FileCheck %s --check-prefix=TYPED
; RUN: not opt -passes=rewrite-statepoints-for-gc -S < %t/punned.ll 2>&1 | FileCheck %s --check-prefix=PUNNED
; RUN: not opt -passes=rewrite-statepoints-for-gc -S < %t/offset.ll 2>&1 | FileCheck %s --check-prefix=OFFSET
; RUN: not opt -passes=rewrite-statepoints-for-gc -S < %t/copied.ll 2>&1 | FileCheck %s --check-prefix=COPIED
; RUN: opt -passes=rewrite-statepoints-for-gc -S < %t/int.ll | FileCheck %s --check-prefix=INT

; The OxCaml GC strategy does not allow GC pointers held in allocas, since RS4GC
; would not relocate them.

;--- typed.ll
declare void @foo()

; TYPED: error: GC pointer held in an alloca in 'typed_slot' would not be relocated
define ptr addrspace(1) @typed_slot(ptr addrspace(1) %p) gc "oxcaml" {
  %slot = alloca ptr addrspace(1)
  store volatile ptr addrspace(1) %p, ptr %slot
  call void @foo()
  %q = load volatile ptr addrspace(1), ptr %slot
  ret ptr addrspace(1) %q
}

;--- punned.ll
declare void @foo()

; PUNNED: error: GC pointer held in an alloca in 'punned_slot' would not be relocated
define i64 @punned_slot(ptr addrspace(1) %p) gc "oxcaml" {
  %slot = alloca i64
  store ptr addrspace(1) %p, ptr %slot
  call void @foo()
  %q = load i64, ptr %slot
  ret i64 %q
}

;--- offset.ll
declare void @foo()

; OFFSET: error: GC pointer held in an alloca in 'offset_slot' would not be relocated
define i64 @offset_slot(ptr addrspace(1) %p) gc "oxcaml" {
  %buf = alloca [2 x i64]
  %slot = getelementptr i8, ptr %buf, i64 8
  store ptr addrspace(1) %p, ptr %slot
  call void @foo()
  %q = load i64, ptr %slot
  ret i64 %q
}

;--- copied.ll
declare void @foo()

; COPIED: error: GC pointer held in an alloca in 'copied_slot' would not be relocated
define i64 @copied_slot(ptr addrspace(1) %p) gc "oxcaml" {
  %buf = alloca [2 x i64]
  call void @llvm.memcpy.p0.p1.i64(ptr %buf, ptr addrspace(1) %p, i64 16, i1 false)
  call void @foo()
  %q = load i64, ptr %buf
  ret i64 %q
}

;--- int.ll
declare void @foo()

; INT-LABEL: define i64 @int_slot(
define i64 @int_slot(i64 %x) gc "oxcaml" {
  %slot = alloca i64
  store i64 %x, ptr %slot
  call void @foo()
  %q = load i64, ptr %slot
  ret i64 %q
}
