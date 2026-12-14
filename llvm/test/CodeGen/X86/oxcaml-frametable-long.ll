; RUN: opt -passes=rewrite-statepoints-for-gc -S < %s | llc -mtriple=x86_64-unknown-linux-gnu | FileCheck %s
; RUN: sed 's/, !103 }/, !103, !2 }/' %s | opt -passes=rewrite-statepoints-for-gc -S | llc -mtriple=x86_64-unknown-linux-gnu | FileCheck %s --check-prefix=THRESHOLD
; RUN: sed 's/, !103 }/, !103, !3 }/' %s | opt -passes=rewrite-statepoints-for-gc -S | not --crash llc -mtriple=x86_64-unknown-linux-gnu 2>&1 | FileCheck %s --check-prefix=NOLONG

; Descriptors whose frame data, live count or a live offset reaches 0x7FFF (or
; the threshold the module sets) use the long format: the marker 0x7FFF and
; padding, then 32-bit frame data, live count and live offsets. Without long
; frames, they are an error.

target datalayout = "e-m:e-p270:32:32-p271:32:32-p272:64:64-i64:64-i128:128-f80:128-n8:16:32:64-S128-ni:1"

declare oxcamlcc { { i64, i64 }, { i64 } } @callee(i64, i64, ptr)
declare oxcamlcc { { i64, i64 }, { i64 } } @callee_gc(i64, i64, ptr addrspace(1))
declare oxcamlcc { { i64, i64 }, {} } @caml_call_gc(i64, i64)

; CHECK-LABEL: camlFoo__frametable:
; CHECK-NEXT:    .quad 3
; big: long, as the frame is larger than 0x7FFF bytes.
; CHECK-NEXT:    .byte 0
; CHECK-NEXT:  .Ltmp{{[0-9]+}}:
; CHECK-NEXT:    .long .Ltmp{{[0-9]+}}-.Ltmp{{[0-9]+}}
; CHECK-NEXT:    .short 32767
; CHECK-NEXT:    .short 0
; CHECK-NEXT:    .long 40016
; CHECK-NEXT:    .long 0
; small: short.
; CHECK-NEXT:    .byte 0
; CHECK-NEXT:  .Ltmp{{[0-9]+}}:
; CHECK-NEXT:    .long .Ltmp{{[0-9]+}}-.Ltmp{{[0-9]+}}
; CHECK-NEXT:    .short 16
; CHECK-NEXT:    .short 1
; CHECK-NEXT:    .short 0
; alloc: short, with the allocation lengths after the live offsets.
; CHECK-NEXT:    .byte 0
; CHECK-NEXT:  .Ltmp{{[0-9]+}}:
; CHECK-NEXT:    .long .Ltmp{{[0-9]+}}-.Ltmp{{[0-9]+}}
; CHECK-NEXT:    .short 18
; CHECK-NEXT:    .short 1
; CHECK-NEXT:    .short 0
; CHECK-NEXT:    .byte 1
; CHECK-NEXT:    .byte 1

; THRESHOLD-LABEL: camlFoo__frametable:
; THRESHOLD-NEXT:    .quad 3
; THRESHOLD:         .short 32767
; THRESHOLD-NEXT:    .short 0
; THRESHOLD-NEXT:    .long 40016
; THRESHOLD-NEXT:    .long 0
; THRESHOLD:         .short 32767
; THRESHOLD-NEXT:    .short 0
; THRESHOLD-NEXT:    .long 16
; THRESHOLD-NEXT:    .long 1
; THRESHOLD-NEXT:    .long 0
; THRESHOLD:         .short 32767
; THRESHOLD-NEXT:    .short 0
; THRESHOLD-NEXT:    .long 18
; THRESHOLD-NEXT:    .long 1
; THRESHOLD-NEXT:    .long 0
; THRESHOLD-NEXT:    .byte 1
; THRESHOLD-NEXT:    .byte 1

; NOLONG: [OxCamlGCPrinter] frame requires long frames, which are disabled: frame size 40016, 0 live slots

define oxcamlcc { { i64, i64 }, {} } @big(i64 %ds, i64 %alloc) gc "oxcaml" {
  %buf = alloca [5000 x i64]
  %r = call oxcamlcc { { i64, i64 }, { i64 } } @callee(i64 %ds, i64 %alloc, ptr %buf) "statepoint-id"="0"
  %regs = extractvalue { { i64, i64 }, { i64 } } %r, 0
  %ret = insertvalue { { i64, i64 }, {} } poison, { i64, i64 } %regs, 0
  ret { { i64, i64 }, {} } %ret
}

define oxcamlcc { { i64, i64 }, { ptr addrspace(1) } } @small(i64 %ds, i64 %alloc, ptr addrspace(1) %x) gc "oxcaml" {
  %r = call oxcamlcc { { i64, i64 }, { i64 } } @callee_gc(i64 %ds, i64 %alloc, ptr addrspace(1) %x) "statepoint-id"="0"
  %regs = extractvalue { { i64, i64 }, { i64 } } %r, 0
  %ret0 = insertvalue { { i64, i64 }, { ptr addrspace(1) } } poison, { i64, i64 } %regs, 0
  %ret = insertvalue { { i64, i64 }, { ptr addrspace(1) } } %ret0, ptr addrspace(1) %x, 1, 0
  ret { { i64, i64 }, { ptr addrspace(1) } } %ret
}

define oxcamlcc { { i64, i64 }, { ptr addrspace(1) } } @alloc(i64 %ds, i64 %alloc, ptr addrspace(1) %x) gc "oxcaml" {
  %r = call oxcamlcc { { i64, i64 }, {} } @caml_call_gc(i64 %ds, i64 %alloc) "statepoint-id"="3"
  %regs = extractvalue { { i64, i64 }, {} } %r, 0
  %ret0 = insertvalue { { i64, i64 }, { ptr addrspace(1) } } poison, { i64, i64 } %regs, 0
  %ret = insertvalue { { i64, i64 }, { ptr addrspace(1) } } %ret0, ptr addrspace(1) %x, 1, 0
  ret { { i64, i64 }, { ptr addrspace(1) } } %ret
}

!0 = !{ i32 1, !"oxcaml_code_begin", !"camlFoo__code_begin" }
!100 = !{ i32 1, !"oxcaml_code_end", !"camlFoo__code_end" }
!101 = !{ i32 1, !"oxcaml_data_begin", !"camlFoo__data_begin" }
!102 = !{ i32 1, !"oxcaml_data_end", !"camlFoo__data_end" }
!103 = !{ i32 1, !"oxcaml_frametable", !"camlFoo__frametable" }
!1 = !{ i32 1, !"oxcaml_short_frametables", i32 1 }
!2 = !{ i32 1, !"oxcaml_long_frames_threshold", i32 16 }
!3 = !{ i32 1, !"oxcaml_no_long_frames", i32 1 }
!llvm.module.flags = !{ !0, !1, !100, !101, !102, !103 }
!oxcaml.frame_info = !{ !4 }
!4 = !{ i64 1, i64 3 }
