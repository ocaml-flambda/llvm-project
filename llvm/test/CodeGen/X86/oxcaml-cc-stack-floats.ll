; RUN: llc -mtriple=x86_64-unknown-linux-gnu < %s | FileCheck %s

; Like in the native backend, floats are passed in XMM0-9 only: the others go
; on the stack.

declare oxcamlcc { { i64, i64 }, { double } } @callee(i64, i64, double, double, double, double, double, double, double, double, double, double, double, double)

; CHECK-LABEL: caller:
; CHECK-NOT:     xmm1{{[0-5]}}
; CHECK:         callq callee@PLT
define oxcamlcc { { i64, i64 }, { double } } @caller(i64 %ds, i64 %alloc, double %x) {
  %r = call oxcamlcc { { i64, i64 }, { double } } @callee(i64 %ds, i64 %alloc, double %x, double 1.0, double 2.0, double 3.0, double 4.0, double 5.0, double 6.0, double 7.0, double 8.0, double 9.0, double 10.0, double 11.0)
  ret { { i64, i64 }, { double } } %r
}

; CHECK-LABEL: eleventh:
; CHECK:         movsd 8(%rsp), %xmm0
define oxcamlcc { { i64, i64 }, { double } } @eleventh(i64 %ds, i64 %alloc, double %x0, double %x1, double %x2, double %x3, double %x4, double %x5, double %x6, double %x7, double %x8, double %x9, double %x10, double %x11) {
  %r0 = insertvalue { { i64, i64 }, { double } } poison, i64 %ds, 0, 0
  %r1 = insertvalue { { i64, i64 }, { double } } %r0, i64 %alloc, 0, 1
  %r2 = insertvalue { { i64, i64 }, { double } } %r1, double %x10, 1, 0
  ret { { i64, i64 }, { double } } %r2
}
