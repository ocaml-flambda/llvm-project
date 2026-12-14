; RUN: opt -passes=rewrite-statepoints-for-gc -S < %s | llc -mtriple=x86_64-unknown-linux-gnu | FileCheck %s

; GC pointers that only become constants during instruction selection (here
; tagged integers, which OCaml values share with heap pointers) are recorded
; as constant locations, small (@small) or in the constant pool (@large),
; rather than stack slots. Constants cannot point into the minor heap and are
; never moved, so they are not roots: only the stack slot of %live is
; recorded.

target datalayout = "e-m:e-p270:32:32-p271:32:32-p272:64:64-i64:64-i128:128-f80:128-n8:16:32:64-S128-ni:1"

declare oxcamlcc { i64, i64 } @callee(i64, i64)

; CHECK-LABEL: camltest__frametable:
; CHECK-NEXT:    .quad 2
; CHECK-NEXT:  .Ltmp{{[0-9]+}}:
; CHECK-NEXT:    .long .Ltmp{{[0-9]+}}-.Ltmp{{[0-9]+}}
; CHECK-NEXT:    .short 16
; CHECK-NEXT:    .short 1
; CHECK-NEXT:    .short 0
; CHECK:       .Ltmp{{[0-9]+}}:
; CHECK-NEXT:    .long .Ltmp{{[0-9]+}}-.Ltmp{{[0-9]+}}
; CHECK-NEXT:    .short 16
; CHECK-NEXT:    .short 1
; CHECK-NEXT:    .short 0
define oxcamlcc { i64, i64 } @small(i64 %ds, i64 %alloc, ptr addrspace(1) %live) gc "oxcaml" {
  %c = sdiv i64 3, 71
  %t = shl i64 %c, 1
  %tagged = or i64 %t, 1
  %imm = inttoptr i64 %tagged to ptr addrspace(1)
  %r = call oxcamlcc { i64, i64 } @callee(i64 %ds, i64 %alloc) "statepoint-id"="0"
  store ptr addrspace(1) %imm, ptr addrspace(1) %live, align 8
  ret { i64, i64 } %r
}

define oxcamlcc { i64, i64 } @large(i64 %ds, i64 %alloc, ptr addrspace(1) %live) gc "oxcaml" {
  %t = shl i64 -47072841564159, 1
  %tagged = or i64 %t, 1
  %imm = inttoptr i64 %tagged to ptr addrspace(1)
  %r = call oxcamlcc { i64, i64 } @callee(i64 %ds, i64 %alloc) "statepoint-id"="0"
  store ptr addrspace(1) %imm, ptr addrspace(1) %live, align 8
  ret { i64, i64 } %r
}

!llvm.module.flags = !{!0, !100, !101, !102, !103}
!0 = !{i32 1, !"oxcaml_code_begin", !"camltest__code_begin"}
!100 = !{i32 1, !"oxcaml_code_end", !"camltest__code_end"}
!101 = !{i32 1, !"oxcaml_data_begin", !"camltest__data_begin"}
!102 = !{i32 1, !"oxcaml_data_end", !"camltest__data_end"}
!103 = !{i32 1, !"oxcaml_frametable", !"camltest__frametable"}
