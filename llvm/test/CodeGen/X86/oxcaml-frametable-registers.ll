; RUN: opt -passes=rewrite-statepoints-for-gc -S < %s \
; RUN:   | llc -mtriple=x86_64-unknown-linux-gnu -max-registers-for-gc-values=1000 \
; RUN:   | FileCheck %s

; GC pointers stay in registers across calls to caml_call_gc, which saves the
; registers where the collector finds them. The frametable describes each one
; as (index << 1) | 1, where index is the position of the register in the
; gc_regs bucket of the runtime.

target datalayout = "e-m:e-p270:32:32-p271:32:32-p272:64:64-i64:64-i128:128-f80:128-n8:16:32:64-S128-ni:1"

declare oxcamlcc { { i64, i64 }, { ptr addrspace(1) } } @callee(i64, i64, ptr addrspace(1))
declare oxcaml_alloccc { { i64, i64 }, {} } @caml_call_gc(i64, i64)

; %x, %y and %z arrive in RAX, RBX and RDI, and are live across the call.
define oxcamlcc { { i64, i64 }, { ptr addrspace(1), ptr addrspace(1), ptr addrspace(1) } } @alloc(i64 %ds, i64 %alloc, ptr addrspace(1) %x, ptr addrspace(1) %y, ptr addrspace(1) %z) gc "oxcaml" {
; CHECK-LABEL: alloc:
; CHECK-NOT:     (%rsp)
; CHECK:         callq caml_call_gc@PLT
; CHECK-NEXT:  [[RET0:.Ltmp[0-9]+]]:
; CHECK-NOT:     (%rsp)
; CHECK:         retq
  %r = call oxcaml_alloccc { { i64, i64 }, {} } @caml_call_gc(i64 %ds, i64 %alloc) "statepoint-id"="1"
  %ds2 = extractvalue { { i64, i64 }, {} } %r, 0, 0
  %alloc2 = extractvalue { { i64, i64 }, {} } %r, 0, 1
  %res0 = insertvalue { { i64, i64 }, { ptr addrspace(1), ptr addrspace(1), ptr addrspace(1) } } poison, i64 %ds2, 0, 0
  %res1 = insertvalue { { i64, i64 }, { ptr addrspace(1), ptr addrspace(1), ptr addrspace(1) } } %res0, i64 %alloc2, 0, 1
  %res2 = insertvalue { { i64, i64 }, { ptr addrspace(1), ptr addrspace(1), ptr addrspace(1) } } %res1, ptr addrspace(1) %x, 1, 0
  %res3 = insertvalue { { i64, i64 }, { ptr addrspace(1), ptr addrspace(1), ptr addrspace(1) } } %res2, ptr addrspace(1) %y, 1, 1
  %res4 = insertvalue { { i64, i64 }, { ptr addrspace(1), ptr addrspace(1), ptr addrspace(1) } } %res3, ptr addrspace(1) %z, 1, 2
  ret { { i64, i64 }, { ptr addrspace(1), ptr addrspace(1), ptr addrspace(1) } } %res4
}

; Other calls do not save the registers: %x is spilled around the call to
; @callee, and stays in its stack slot across the call to caml_call_gc.
define oxcamlcc { { i64, i64 }, { ptr addrspace(1) } } @call_then_alloc(i64 %ds, i64 %alloc, ptr addrspace(1) %x) gc "oxcaml" {
; CHECK-LABEL: call_then_alloc:
; CHECK:         movq %rax, (%rsp)
; CHECK:         callq callee@PLT
; CHECK-NEXT:  [[RET1:.Ltmp[0-9]+]]:
; CHECK:         callq caml_call_gc@PLT
; CHECK-NEXT:  [[RET2:.Ltmp[0-9]+]]:
  %r = call oxcamlcc { { i64, i64 }, { ptr addrspace(1) } } @callee(i64 %ds, i64 %alloc, ptr addrspace(1) %x) "statepoint-id"="0"
  %ds2 = extractvalue { { i64, i64 }, { ptr addrspace(1) } } %r, 0, 0
  %alloc2 = extractvalue { { i64, i64 }, { ptr addrspace(1) } } %r, 0, 1
  %r2 = call oxcaml_alloccc { { i64, i64 }, {} } @caml_call_gc(i64 %ds2, i64 %alloc2) "statepoint-id"="1"
  %ds3 = extractvalue { { i64, i64 }, {} } %r2, 0, 0
  %alloc3 = extractvalue { { i64, i64 }, {} } %r2, 0, 1
  %res0 = insertvalue { { i64, i64 }, { ptr addrspace(1) } } poison, i64 %ds3, 0, 0
  %res1 = insertvalue { { i64, i64 }, { ptr addrspace(1) } } %res0, i64 %alloc3, 0, 1
  %res2 = insertvalue { { i64, i64 }, { ptr addrspace(1) } } %res1, ptr addrspace(1) %x, 1, 0
  ret { { i64, i64 }, { ptr addrspace(1) } } %res2
}

!0 = !{ i32 1, !"oxcaml_code_begin", !"camlFoo__code_begin" }
!1 = !{ i32 1, !"oxcaml_code_end", !"camlFoo__code_end" }
!2 = !{ i32 1, !"oxcaml_data_begin", !"camlFoo__data_begin" }
!3 = !{ i32 1, !"oxcaml_data_end", !"camlFoo__data_end" }
!4 = !{ i32 1, !"oxcaml_frametable", !"camlFoo__frametable" }
!5 = !{ i32 1, !"oxcaml_short_frametables", i32 0 }
!llvm.module.flags = !{ !0, !1, !2, !3, !4, !5 }

; Each descriptor: return address, frame size (with the allocation bit), number
; of live roots, live roots, (number of allocations).
; CHECK:       camlFoo__frametable:
; CHECK-NEXT:    .quad 3
; RAX, RBX and RDI are at indices 0, 1 and 2 of gc_regs.
; CHECK-NEXT:  [[HERE0:.Ltmp[0-9]+]]:
; CHECK-NEXT:    .long [[RET0]]-[[HERE0]]
; CHECK-NEXT:    .short 18
; CHECK-NEXT:    .short 3
; CHECK-NEXT:    .short 1
; CHECK-NEXT:    .short 3
; CHECK-NEXT:    .short 5
; CHECK-NEXT:    .byte 0
; CHECK-NEXT:    .p2align 3, 0x0
; CHECK-NEXT:  [[HERE1:.Ltmp[0-9]+]]:
; CHECK-NEXT:    .long [[RET1]]-[[HERE1]]
; CHECK-NEXT:    .short 16
; CHECK-NEXT:    .short 1
; CHECK-NEXT:    .short 0
; CHECK-NEXT:    .p2align 3, 0x0
; CHECK-NEXT:  [[HERE2:.Ltmp[0-9]+]]:
; CHECK-NEXT:    .long [[RET2]]-[[HERE2]]
; CHECK-NEXT:    .short 18
; CHECK-NEXT:    .short 1
; CHECK-NEXT:    .short 0
; CHECK-NEXT:    .byte 0
