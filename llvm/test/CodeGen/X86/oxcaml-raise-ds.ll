; RUN: llc < %s -mtriple=x86_64-unknown-linux-gnu -relocation-model=pic | FileCheck %s

; A raise passes the domain state pointer to the handler in R14, where OCaml
; code (native code in particular) expects it. Here R14 is free for other
; values before the raise, so the raise must put the domain state back there.

target triple = "x86_64-unknown-linux-gnu"

declare void @caml_oxcaml_personality()
declare void @llvm.x86.oxcaml.raise.notrace.p1(i64, i64, ptr addrspace(1), i64)
declare i64 @c(i64)
declare void @use(i64, i64, i64, i64, i64)
declare oxcamlcc { i64, i64 } @h(i64, i64, ptr addrspace(1))

define oxcamlcc { i64, i64 } @raise_ds(i64 %ds, i64 %young, i64 %a) personality ptr @caml_oxcaml_personality {
; CHECK-LABEL: raise_ds:
; CHECK:         callq use@PLT
; CHECK:         callq use@PLT
; CHECK:         movq {{.*}}, %r14
; CHECK-NOT:     , %r14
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
  %v1 = call i64 @c(i64 1)
  %v2 = call i64 @c(i64 %v1)
  %v3 = call i64 @c(i64 %v2)
  %v4 = call i64 @c(i64 %v3)
  %v5 = call i64 @c(i64 %v4)
  %v6 = call i64 @c(i64 %v5)
  call void @use(i64 %v1, i64 %v2, i64 %v3, i64 %v4, i64 %v5)
  call void @use(i64 %v6, i64 %v2, i64 %v3, i64 %v4, i64 %v5)
  %exn = inttoptr i64 %v6 to ptr addrspace(1)
  invoke void @llvm.x86.oxcaml.raise.notrace.p1(i64 %ds, i64 %young, ptr addrspace(1) %exn, i64 16) [ "oxcaml-trap"(ptr %trap) ]
          to label %normal unwind label %pad

normal:
  unreachable

pad:
  %lp = landingpad { ptr addrspace(1), i64 }
          cleanup
  %e = extractvalue { ptr addrspace(1), i64 } %lp, 0
  %y = extractvalue { ptr addrspace(1), i64 } %lp, 1
  %r = call oxcamlcc { i64, i64 } @h(i64 %ds, i64 %y, ptr addrspace(1) %e)
  ret { i64, i64 } %r
}
