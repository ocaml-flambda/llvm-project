; RUN: opt -passes=rewrite-statepoints-for-gc -S < %s | not --crash llc -mtriple=x86_64-unknown-linux-gnu 2>&1 | FileCheck %s

; Realigning the stack puts the stack pointer at a dynamic distance from the
; return address, which frametables cannot describe.

target datalayout = "e-m:e-p270:32:32-p271:32:32-p272:64:64-i64:64-i128:128-f80:128-n8:16:32:64-S128-ni:1"

declare oxcamlcc { { i64, i64 }, {} } @callee(i64, i64, ptr)

; CHECK: [OxCaml] frametables cannot describe the statepoints of 'realign', whose stack pointer moves
define oxcamlcc { { i64, i64 }, {} } @realign(i64 %ds, i64 %alloc) gc "oxcaml" {
  %buf = alloca <8 x i64>, align 64
  %r = call oxcamlcc { { i64, i64 }, {} } @callee(i64 %ds, i64 %alloc, ptr %buf) "statepoint-id"="0"
  ret { { i64, i64 }, {} } %r
}

!llvm.module.flags = !{!0, !100, !101, !102, !103}
!0 = !{i32 1, !"oxcaml_code_begin", !"camltest__code_begin"}
!100 = !{i32 1, !"oxcaml_code_end", !"camltest__code_end"}
!101 = !{i32 1, !"oxcaml_data_begin", !"camltest__data_begin"}
!102 = !{i32 1, !"oxcaml_data_end", !"camltest__data_end"}
!103 = !{i32 1, !"oxcaml_frametable", !"camltest__frametable"}
