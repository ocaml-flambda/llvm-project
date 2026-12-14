; RUN: llc -mtriple=x86_64-unknown-linux-gnu < %s | FileCheck %s
; RUN: sed '/oxcaml_frametable/d; s/, !4 }/ }/' %s \
; RUN:   | not --crash llc -mtriple=x86_64-unknown-linux-gnu 2>&1 \
; RUN:   | FileCheck %s --check-prefix=MISSING

; The symbols that the frametable printer defines are given by the module flags
; "oxcaml_<name>", and used as they are: here, the symbols of a module Bar packed
; in Foo, whose names don't follow the "caml<module>__<name>" pattern.

target datalayout = "e-m:e-p270:32:32-p271:32:32-p272:64:64-i64:64-i128:128-f80:128-n8:16:32:64-S128-ni:1"

define oxcamlcc { { i64, i64 }, {} } @f(i64 %ds, i64 %alloc) gc "oxcaml" {
  %r0 = insertvalue { { i64, i64 }, {} } poison, i64 %ds, 0, 0
  %r1 = insertvalue { { i64, i64 }, {} } %r0, i64 %alloc, 0, 1
  ret { { i64, i64 }, {} } %r1
}

; CHECK:       .globl camlFoo__Bar__code_begin
; CHECK-NEXT:  camlFoo__Bar__code_begin:
; CHECK:       .globl camlFoo__Bar__data_begin
; CHECK-NEXT:  camlFoo__Bar__data_begin:
; CHECK:       .globl camlFoo__Bar__frametable
; CHECK-NEXT:  camlFoo__Bar__frametable:
; CHECK:       .globl camlFoo__Bar__code_end
; CHECK-NEXT:  camlFoo__Bar__code_end:
; CHECK:       .globl camlFoo__Bar__data_end
; CHECK-NEXT:  camlFoo__Bar__data_end:

; MISSING: [OxCamlGCPrinter] symbol not provided: module flag oxcaml_frametable

!0 = !{ i32 1, !"oxcaml_code_begin", !"camlFoo__Bar__code_begin" }
!1 = !{ i32 1, !"oxcaml_code_end", !"camlFoo__Bar__code_end" }
!2 = !{ i32 1, !"oxcaml_data_begin", !"camlFoo__Bar__data_begin" }
!3 = !{ i32 1, !"oxcaml_data_end", !"camlFoo__Bar__data_end" }
!4 = !{ i32 1, !"oxcaml_frametable", !"camlFoo__Bar__frametable" }
!5 = !{ i32 1, !"oxcaml_short_frametables", i32 1 }
!llvm.module.flags = !{ !0, !1, !2, !3, !5, !4 }
