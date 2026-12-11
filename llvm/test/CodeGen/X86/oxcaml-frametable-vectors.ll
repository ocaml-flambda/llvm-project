; RUN: opt -passes=rewrite-statepoints-for-gc -S < %s | llc -mtriple=x86_64-unknown-linux-gnu -mattr=+avx2 | FileCheck %s

; A vector of GC pointers live across a call (as created by the SLP vectorizer
; from adjacent loads) is spilled to a single slot. Every element is a root.

target datalayout = "e-m:e-p270:32:32-p271:32:32-p272:64:64-i64:64-i128:128-f80:128-n8:16:32:64-S128-ni:1"

declare oxcamlcc { i64, i64 } @callee(i64, i64)

; CHECK-LABEL: camltest__frametable:
; CHECK-NEXT:    .quad 1
; CHECK-NEXT:  .Ltmp{{[0-9]+}}:
; CHECK-NEXT:    .long .Ltmp{{[0-9]+}}-.Ltmp{{[0-9]+}}
; CHECK-NEXT:    .short 48
; CHECK-NEXT:    .short 3
; CHECK-NEXT:    .short 8
; CHECK-NEXT:    .short 16
; CHECK-NEXT:    .short 24
define oxcamlcc { i64, i64 } @f(i64 %ds, i64 %alloc, ptr addrspace(1) %src, ptr addrspace(1) %dst) gc "oxcaml" {
  %v = load <2 x ptr addrspace(1)>, ptr addrspace(1) %src, align 8
  %r = call oxcamlcc { i64, i64 } @callee(i64 %ds, i64 %alloc) "statepoint-id"="0"
  store <2 x ptr addrspace(1)> %v, ptr addrspace(1) %dst, align 8
  ret { i64, i64 } %r
}

!llvm.module.flags = !{!0, !100, !101, !102, !103}
!0 = !{i32 1, !"oxcaml_code_begin", !"camltest__code_begin"}
!100 = !{i32 1, !"oxcaml_code_end", !"camltest__code_end"}
!101 = !{i32 1, !"oxcaml_data_begin", !"camltest__data_begin"}
!102 = !{i32 1, !"oxcaml_data_end", !"camltest__data_end"}
!103 = !{i32 1, !"oxcaml_frametable", !"camltest__frametable"}
