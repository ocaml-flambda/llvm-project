; RUN: split-file %s %t
; RUN: llc -mtriple=x86_64-unknown-linux-gnu < %t/fits.ll | FileCheck %s
; RUN: not --crash llc -mtriple=x86_64-unknown-linux-gnu < %t/too-many.ll 2>&1 | FileCheck %s --check-prefix=TOO-MANY

; OxCaml musttail calls need not have the prototype of their caller. Callers
; pop the arguments they pass on the stack, so those of a musttail call are
; written over the ones its caller received, and must fit there.

;--- fits.ll
declare oxcamlcc { { i64, i64 }, { i64 } } @callee(i64, i64, i64, i64, i64, i64, i64, i64, i64, i64, i64, i64, i64)

; The caller received two arguments on the stack, and passes one.
define oxcamlcc { { i64, i64 }, { i64 } } @fits(i64 %ds, i64 %alloc, i64 %a0, i64 %a1, i64 %a2, i64 %a3, i64 %a4, i64 %a5, i64 %a6, i64 %a7, i64 %a8, i64 %a9, i64 %a10, i64 %a11) {
; CHECK-LABEL: fits:
; CHECK:       # %bb.0:
; CHECK-NEXT:    movq 16(%rsp), %r10
; CHECK-NEXT:    movq %r10, 8(%rsp)
; CHECK-NEXT:    jmp callee@PLT # TAILCALL
  %r = musttail call oxcamlcc { { i64, i64 }, { i64 } } @callee(i64 %ds, i64 %alloc, i64 %a0, i64 %a1, i64 %a2, i64 %a3, i64 %a4, i64 %a5, i64 %a6, i64 %a7, i64 %a8, i64 %a9, i64 %a11)
  ret { { i64, i64 }, { i64 } } %r
}

;--- too-many.ll
declare oxcamlcc { { i64, i64 }, { i64 } } @callee(i64, i64, i64, i64, i64, i64, i64, i64, i64, i64, i64, i64, i64)

; TOO-MANY: [OxCaml] musttail call in 'too_many' passes more arguments on the stack than its caller received
define oxcamlcc { { i64, i64 }, { i64 } } @too_many(i64 %ds, i64 %alloc, i64 %a) {
  %r = musttail call oxcamlcc { { i64, i64 }, { i64 } } @callee(i64 %ds, i64 %alloc, i64 %a, i64 %a, i64 %a, i64 %a, i64 %a, i64 %a, i64 %a, i64 %a, i64 %a, i64 %a, i64 %a)
  ret { { i64, i64 }, { i64 } } %r
}
