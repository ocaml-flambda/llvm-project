; RUN: opt -passes=rewrite-statepoints-for-gc -S < %s | llc -mtriple=x86_64-unknown-linux-gnu | FileCheck %s
; RUN: sed 's/i32 1, !"oxcaml_short_frametables", i32 1/i32 1, !"oxcaml_short_frametables", i32 0/' %s \
; RUN:   | opt -passes=rewrite-statepoints-for-gc -S | llc -mtriple=x86_64-unknown-linux-gnu \
; RUN:   | FileCheck %s --check-prefix=LONG

; Frametables in the format expected by the OxCaml runtime.

target datalayout = "e-m:e-p270:32:32-p271:32:32-p272:64:64-i64:64-i128:128-f80:128-n8:16:32:64-S128-ni:1"

; The debuginfo records, which the OxCaml compiler emits after the frametable.
module asm "\09.pushsection .data"
module asm "\09.subsection 1"
module asm ".Lcaml_dbg7:"
module asm "\09.quad 0"
module asm "\09.popsection"

declare oxcamlcc { { i64, i64 }, { ptr addrspace(1) } } @callee(i64, i64, ptr addrspace(1))
declare oxcaml_alloccc { { i64, i64 }, {} } @caml_call_gc(i64, i64)

; %x is live across both calls, and must be described in the frametable. %y is
; dead after the second call, which owns it. The first call has a debuginfo
; record: its statepoint ID is one more than the index of its entry in
; !oxcaml.frame_info, shifted left.
define oxcamlcc { { i64, i64 }, { ptr addrspace(1) } } @live_across_call(i64 %ds, i64 %alloc, ptr addrspace(1) %x) gc "oxcaml" {
  %r = call oxcamlcc { { i64, i64 }, { ptr addrspace(1) } } @callee(i64 %ds, i64 %alloc, ptr addrspace(1) %x) "statepoint-id"="4"
  %ds2 = extractvalue { { i64, i64 }, { ptr addrspace(1) } } %r, 0, 0
  %alloc2 = extractvalue { { i64, i64 }, { ptr addrspace(1) } } %r, 0, 1
  %y = extractvalue { { i64, i64 }, { ptr addrspace(1) } } %r, 1, 0
  %r2 = call oxcamlcc { { i64, i64 }, { ptr addrspace(1) } } @callee(i64 %ds2, i64 %alloc2, ptr addrspace(1) %y) "statepoint-id"="0"
  %ds3 = extractvalue { { i64, i64 }, { ptr addrspace(1) } } %r2, 0, 0
  %alloc3 = extractvalue { { i64, i64 }, { ptr addrspace(1) } } %r2, 0, 1
  %res0 = insertvalue { { i64, i64 }, { ptr addrspace(1) } } poison, i64 %ds3, 0, 0
  %res1 = insertvalue { { i64, i64 }, { ptr addrspace(1) } } %res0, i64 %alloc3, 0, 1
  %res2 = insertvalue { { i64, i64 }, { ptr addrspace(1) } } %res1, ptr addrspace(1) %x, 1, 0
  ret { { i64, i64 }, { ptr addrspace(1) } } %res2
}

; A call to caml_call_gc for two combined allocations of 2 and 3 words, the
; first with a debuginfo record. The statepoint ID sets the bottom bit.
define oxcamlcc { { i64, i64 }, { ptr addrspace(1) } } @alloc(i64 %ds, i64 %alloc, ptr addrspace(1) %x) gc "oxcaml" {
  %r = call oxcaml_alloccc { { i64, i64 }, {} } @caml_call_gc(i64 %ds, i64 %alloc) "statepoint-id"="3"
  %ds2 = extractvalue { { i64, i64 }, {} } %r, 0, 0
  %alloc2 = extractvalue { { i64, i64 }, {} } %r, 0, 1
  %res0 = insertvalue { { i64, i64 }, { ptr addrspace(1) } } poison, i64 %ds2, 0, 0
  %res1 = insertvalue { { i64, i64 }, { ptr addrspace(1) } } %res0, i64 %alloc2, 0, 1
  %res2 = insertvalue { { i64, i64 }, { ptr addrspace(1) } } %res1, ptr addrspace(1) %x, 1, 0
  ret { { i64, i64 }, { ptr addrspace(1) } } %res2
}

; A poll calls caml_call_gc without allocating: the allocation bit is set, with
; no allocations, and no entry in !oxcaml.frame_info.
define oxcamlcc { { i64, i64 }, {} } @poll(i64 %ds, i64 %alloc) gc "oxcaml" {
  %r = call oxcaml_alloccc { { i64, i64 }, {} } @caml_call_gc(i64 %ds, i64 %alloc) "statepoint-id"="1"
  ret { { i64, i64 }, {} } %r
}

; With a frame pointer, LLVM describes the slot of %x relative to RBP, which
; points below the return address. The frametable still uses offsets from RSP.
define oxcamlcc { { i64, i64 }, { ptr addrspace(1) } } @frame_pointer(i64 %ds, i64 %alloc, ptr addrspace(1) %x) "frame-pointer"="all" gc "oxcaml" {
  %r = call oxcamlcc { { i64, i64 }, { ptr addrspace(1) } } @callee(i64 %ds, i64 %alloc, ptr addrspace(1) %x) "statepoint-id"="0"
  %ds2 = extractvalue { { i64, i64 }, { ptr addrspace(1) } } %r, 0, 0
  %alloc2 = extractvalue { { i64, i64 }, { ptr addrspace(1) } } %r, 0, 1
  %res0 = insertvalue { { i64, i64 }, { ptr addrspace(1) } } poison, i64 %ds2, 0, 0
  %res1 = insertvalue { { i64, i64 }, { ptr addrspace(1) } } %res0, i64 %alloc2, 0, 1
  %res2 = insertvalue { { i64, i64 }, { ptr addrspace(1) } } %res1, ptr addrspace(1) %x, 1, 0
  ret { { i64, i64 }, { ptr addrspace(1) } } %res2
}

!0 = !{ i32 1, !"oxcaml_code_begin", !"camlFoo__code_begin" }
!100 = !{ i32 1, !"oxcaml_code_end", !"camlFoo__code_end" }
!101 = !{ i32 1, !"oxcaml_data_begin", !"camlFoo__data_begin" }
!102 = !{ i32 1, !"oxcaml_data_end", !"camlFoo__data_end" }
!103 = !{ i32 1, !"oxcaml_frametable", !"camlFoo__frametable" }
!1 = !{ i32 1, !"oxcaml_short_frametables", i32 1 }
!llvm.module.flags = !{ !0, !1, !100, !101, !102, !103 }
!oxcaml.frame_info = !{ !2, !3 }
!2 = !{ i64 2, i64 2, i64 3, !".Lcaml_dbg7", i64 0 }
!3 = !{ i64 0, !".Lcaml_dbg7" }

; CHECK:       .globl camlFoo__code_begin
; CHECK-NEXT:  camlFoo__code_begin:
; CHECK:       .globl camlFoo__data_begin
; CHECK-NEXT:  camlFoo__data_begin:
; CHECK-LABEL: live_across_call:
; CHECK:         callq callee@PLT
; CHECK-NEXT:  [[RET0:.Ltmp[0-9]+]]:
; CHECK:         callq callee@PLT
; CHECK-NEXT:  [[RET1:.Ltmp[0-9]+]]:
; CHECK-LABEL: alloc:
; CHECK:         callq caml_call_gc@PLT
; CHECK-NEXT:  [[RET2:.Ltmp[0-9]+]]:
; CHECK-LABEL: poll:
; CHECK:         callq caml_call_gc@PLT
; CHECK-NEXT:  [[RET3:.Ltmp[0-9]+]]:
; CHECK-LABEL: frame_pointer:
; CHECK:         movq %rax, -8(%rbp)
; CHECK-NEXT:    callq callee@PLT
; CHECK-NEXT:  [[RET4:.Ltmp[0-9]+]]:

; Number of descriptors, then each descriptor: (escape byte in the short
; format), return address, frame size (with the debug and allocation bits),
; number of live slots, live slots, (allocation sizes), (debuginfo offsets).
; CHECK:       .globl camlFoo__frametable
; CHECK-NEXT:  camlFoo__frametable:
; CHECK-NEXT:    .quad 5
; CHECK-NEXT:    .byte 0
; CHECK-NEXT:  [[HERE0:.Ltmp[0-9]+]]:
; CHECK-NEXT:    .long [[RET0]]-[[HERE0]]
; CHECK-NEXT:    .short 17
; CHECK-NEXT:    .short 1
; CHECK-NEXT:    .short 0
; CHECK-NEXT:  [[DBG0:.Ltmp[0-9]+]]:
; CHECK-NEXT:    .long .Lcaml_dbg7-[[DBG0]]
; CHECK-NEXT:    .byte 0
; CHECK-NEXT:  [[HERE1:.Ltmp[0-9]+]]:
; CHECK-NEXT:    .long [[RET1]]-[[HERE1]]
; CHECK-NEXT:    .short 16
; CHECK-NEXT:    .short 1
; CHECK-NEXT:    .short 0
; CHECK-NEXT:    .byte 0
; CHECK-NEXT:  [[HERE2:.Ltmp[0-9]+]]:
; CHECK-NEXT:    .long [[RET2]]-[[HERE2]]
; CHECK-NEXT:    .short 19
; CHECK-NEXT:    .short 1
; CHECK-NEXT:    .short 0
; CHECK-NEXT:    .byte 2
; CHECK-NEXT:    .byte 0
; CHECK-NEXT:    .byte 1
; CHECK-NEXT:  [[DBG1:.Ltmp[0-9]+]]:
; CHECK-NEXT:    .long .Lcaml_dbg7-[[DBG1]]
; CHECK-NEXT:    .long 0
; CHECK-NEXT:    .byte 0
; CHECK-NEXT:  [[HERE3:.Ltmp[0-9]+]]:
; CHECK-NEXT:    .long [[RET3]]-[[HERE3]]
; CHECK-NEXT:    .short 18
; CHECK-NEXT:    .short 0
; CHECK-NEXT:    .byte 0
; CHECK-NEXT:    .byte 0
; CHECK-NEXT:  [[HERE4:.Ltmp[0-9]+]]:
; CHECK-NEXT:    .long [[RET4]]-[[HERE4]]
; CHECK-NEXT:    .short 32
; CHECK-NEXT:    .short 1
; CHECK-NEXT:    .short 8
; CHECK:       .globl camlFoo__code_end
; CHECK-NEXT:  camlFoo__code_end:
; CHECK:       .globl camlFoo__data_end
; CHECK-NEXT:  camlFoo__data_end:

; Without the short format, descriptors are aligned and have no escape byte.
; LONG:        camlFoo__frametable:
; LONG-NEXT:     .quad 5
; LONG-NEXT:   .Ltmp{{[0-9]+}}:
; LONG-NEXT:     .long .Ltmp{{[0-9]+}}-.Ltmp{{[0-9]+}}
; LONG-NEXT:     .short 17
; LONG-NEXT:     .short 1
; LONG-NEXT:     .short 0
; LONG-NEXT:   .Ltmp{{[0-9]+}}:
; LONG-NEXT:     .long .Lcaml_dbg7-.Ltmp{{[0-9]+}}
; LONG-NEXT:     .p2align 3, 0x0
