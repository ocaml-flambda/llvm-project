; RUN: opt -passes=rewrite-statepoints-for-gc -S < %s | FileCheck %s

; With the OxCaml GC strategy, the callee owns the arguments of a call: they are
; only live across it if the caller uses them after it.

declare void @f(ptr addrspace(1))

; CHECK-LABEL: define void @dead_arg(
; CHECK:         call token {{.*}} @llvm.experimental.gc.statepoint{{.*}}, ptr addrspace(1) %p, i32 0, i32 0){{ *$}}
define void @dead_arg(ptr addrspace(1) %p) gc "oxcaml" {
  call void @f(ptr addrspace(1) %p)
  ret void
}

; CHECK-LABEL: define ptr addrspace(1) @live_arg(
; CHECK:         call token {{.*}} @llvm.experimental.gc.statepoint{{.*}} [ "gc-live"(ptr addrspace(1) %p) ]
define ptr addrspace(1) @live_arg(ptr addrspace(1) %p) gc "oxcaml" {
  call void @f(ptr addrspace(1) %p)
  ret ptr addrspace(1) %p
}

; Other strategies keep the arguments live across the call.
; CHECK-LABEL: define void @dead_arg_example(
; CHECK:         call token {{.*}} @llvm.experimental.gc.statepoint{{.*}} [ "gc-live"(ptr addrspace(1) %p) ]
define void @dead_arg_example(ptr addrspace(1) %p) gc "statepoint-example" {
  call void @f(ptr addrspace(1) %p)
  ret void
}
