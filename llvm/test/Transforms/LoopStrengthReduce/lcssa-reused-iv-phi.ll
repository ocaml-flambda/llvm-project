; RUN: opt -S -passes='function(loop(loop-reduce))' < %s | FileCheck %s

; LSR on %inner2 expands the start of its IV, {2,+,1}<%inner1>, as a new IV phi
; of the sibling loop %inner1, and uses it in the preheader of %inner2. Both
; fixups of %inner2 use the IV phi of %inner2, so the second expansion reuses
; it and the expander no longer reports it as inserted. Its use of the IV of
; %inner1 must still go through an LCSSA phi.

target datalayout = "e-m:e-p270:32:32-p271:32:32-p272:64:64-i64:64-i128:128-f80:128-n8:16:32:64-S128"
target triple = "x86_64-unknown-linux-gnu"

; CHECK-LABEL: define void @reused_iv_phi(
; CHECK:       inner1:
; CHECK-NEXT:    %lsr.iv = phi i64 [ %lsr.iv.next, %inner1.latch ], [ 2, %outer ]
; CHECK:       inner2.preheader:
; CHECK-NEXT:    %lsr.iv.lcssa = phi i64 [ %lsr.iv, %inner1 ]
; CHECK:       inner2:
; CHECK-NEXT:    %lsr.iv1 = phi i64 [ %lsr.iv.next2, %inner2.latch ], [ %lsr.iv.lcssa, %inner2.preheader ]
define void @reused_iv_phi(i8 %s1, i8 %s2, i1 %c) {
entry:
  br label %outer

outer:
  br label %inner1

inner1:
  %i = phi i64 [ 0, %outer ], [ %i.next, %inner1.latch ]
  switch i8 %s1, label %inner2.preheader [
    i8 1, label %inner1.latch
    i8 0, label %inner1.latch
  ]

inner1.latch:
  %i.next = add i64 %i, 1
  br label %inner1

inner2.preheader:
  %base = add i64 %i, -1
  %start = add i64 %i, 2
  br label %inner2

inner2:
  %v = phi i64 [ %start, %inner2.preheader ], [ %v.next, %inner2.latch ]
  %j = phi i64 [ 3, %inner2.preheader ], [ %j.next, %inner2.latch ]
  switch i8 %s2, label %inner2.latch [
    i8 0, label %outer.latch
    i8 1, label %outer.latch
  ]

inner2.latch:
  %j.next = add i64 %j, 1
  %v.next = add i64 %base, %j.next
  br i1 %c, label %outer.latch, label %inner2

outer.latch:
  %r = phi i64 [ %v.next, %inner2.latch ], [ %v, %inner2 ], [ %v, %inner2 ]
  br label %outer
}
