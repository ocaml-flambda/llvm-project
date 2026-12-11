; RUN: opt -passes=rewrite-statepoints-for-gc -S < %s | llc -mtriple=x86_64-unknown-linux-gnu | FileCheck %s

; Arguments beyond the registers are stored into the frame, which is reserved
; in the prologue: pushing them would make the frame bigger at the call than
; its descriptor says.

target datalayout = "e-m:e-p270:32:32-p271:32:32-p272:64:64-i64:64-i128:128-f80:128-n8:16:32:64-S128-ni:1"

declare oxcamlcc { { i64, i64 }, { i64 } } @callee(i64, i64, i64, i64, i64, i64, i64, i64, i64, i64, i64, i64, i64, i64, i64, i64, i64, i64, i64, i64)

; CHECK-LABEL: stack_args:
; CHECK:         subq $72, %rsp
; CHECK-NOT:     push
; CHECK:         callq callee@PLT
; CHECK-NEXT:  [[RET:.Ltmp[0-9]+]]:
; CHECK-NOT:     push
; CHECK-LABEL: camlFoo__frametable:
; CHECK:         .long [[RET]]-.Ltmp{{[0-9]+}}
; CHECK-NEXT:    .short 80
define oxcamlcc { { i64, i64 }, { i64 } } @stack_args(i64 %ds, i64 %alloc, i64 %x) gc "oxcaml" {
  %r = call oxcamlcc { { i64, i64 }, { i64 } } @callee(i64 %ds, i64 %alloc, i64 %x, i64 1, i64 2, i64 3, i64 4, i64 5, i64 6, i64 7, i64 8, i64 9, i64 10, i64 11, i64 12, i64 13, i64 14, i64 15, i64 16, i64 17) "statepoint-id"="0"
  ret { { i64, i64 }, { i64 } } %r
}

!0 = !{ i32 1, !"oxcaml_code_begin", !"camlFoo__code_begin" }
!100 = !{ i32 1, !"oxcaml_code_end", !"camlFoo__code_end" }
!101 = !{ i32 1, !"oxcaml_data_begin", !"camlFoo__data_begin" }
!102 = !{ i32 1, !"oxcaml_data_end", !"camlFoo__data_end" }
!103 = !{ i32 1, !"oxcaml_frametable", !"camlFoo__frametable" }
!1 = !{ i32 1, !"oxcaml_short_frametables", i32 1 }
!llvm.module.flags = !{ !0, !1, !100, !101, !102, !103 }
