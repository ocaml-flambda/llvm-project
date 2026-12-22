; RUN: llc < %s -mtriple=x86_64-unknown-linux-gnu -relocation-model=pic | FileCheck %s

; A raise passes the allocation pointer to the handler in R15, like a call
; returning. Here the block allocated before the raise must stay allocated:
; R15 must be the decremented pointer at the raise, not the incoming one.

target triple = "x86_64-unknown-linux-gnu"

declare void @caml_oxcaml_personality()
declare void @llvm.x86.oxcaml.raise.notrace.p1(i64, i64, ptr addrspace(1), i64 immarg)
declare oxcamlcc { i64, i64 } @use(i64, i64, ptr addrspace(1))

define oxcamlcc { i64, i64 } @raise_after_alloc(i64 %ds, i64 %young) personality ptr @caml_oxcaml_personality {
; CHECK-LABEL: raise_after_alloc:
; CHECK:         leaq -24(%r15), [[YOUNG:%r[a-z0-9]+]]
; CHECK:         movq [[YOUNG]], %r15
; CHECK-NOT:     %r15
; CHECK:         movq 16(%r14), %rsp
; CHECK-NEXT:    popq 16(%r14)
; CHECK-NEXT:    popq %r11
; CHECK-NEXT:    jmpq *%r11
entry:
  %trap = alloca [2 x i64]
  %handler = inttoptr i64 %ds to ptr
  %head = getelementptr i8, ptr %handler, i64 16
  %prev = load i64, ptr %head
  store i64 %prev, ptr %trap
  store ptr %trap, ptr %head
  %young2 = add i64 %young, -24
  %hdr = inttoptr i64 %young2 to ptr addrspace(1)
  store i64 2048, ptr addrspace(1) %hdr
  %blk = getelementptr i8, ptr addrspace(1) %hdr, i64 8
  store i64 1, ptr addrspace(1) %blk
  invoke void @llvm.x86.oxcaml.raise.notrace.p1(i64 %ds, i64 %young2, ptr addrspace(1) %blk, i64 16) [ "oxcaml-trap"(ptr %trap) ]
          to label %normal unwind label %pad

normal:
  unreachable

pad:
  %lp = landingpad { ptr addrspace(1), i64 }
          cleanup
  %exn = extractvalue { ptr addrspace(1), i64 } %lp, 0
  %young3 = extractvalue { ptr addrspace(1), i64 } %lp, 1
  %res = call oxcamlcc { i64, i64 } @use(i64 %ds, i64 %young3, ptr addrspace(1) %exn)
  ret { i64, i64 } %res
}
