; RUN: opt -passes=rewrite-statepoints-for-gc -S < %s | FileCheck %s

; Nothing is live after a musttail call, and statepoints cannot be musttail:
; the call stays as it is.

declare ptr addrspace(1) @callee(ptr addrspace(1))

define ptr addrspace(1) @tail(ptr addrspace(1) %p) gc "statepoint-example" {
; CHECK-LABEL: @tail(
; CHECK-NEXT:    [[R:%.*]] = musttail call ptr addrspace(1) @callee(ptr addrspace(1) [[P:%.*]])
; CHECK-NEXT:    ret ptr addrspace(1) [[R]]
  %r = musttail call ptr addrspace(1) @callee(ptr addrspace(1) %p)
  ret ptr addrspace(1) %r
}
