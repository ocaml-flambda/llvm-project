; RUN: opt -S -passes='function(loop(loop-reduce))' < %s | FileCheck %s

; The start of the IV of %inner2 is %v, defined in its sibling loop %inner1 and
; reaching %inner2 through an LCSSA phi. SCEV looks through that phi, so LSR
; expands %v + 1 in the preheader of %inner2, outside %inner1: the use must go
; through an LCSSA phi again.

target datalayout = "e-m:e-p270:32:32-p271:32:32-p272:64:64-i64:64-i128:128-f80:128-n8:16:32:64-S128"
target triple = "x86_64-unknown-linux-gnu"

declare i64 @ext()

; CHECK-LABEL: define void @f(
; CHECK:       inner2.preheader:
; CHECK-NEXT:    [[LCSSA:%.*]] = phi i64 [ %v, %inner1 ]
; CHECK-NEXT:    {{%.*}} = add i64 [[LCSSA]], 1
define void @f(i1 %c1, i1 %c2, i1 %c3) {
entry:
  br label %outer

outer:
  br label %inner1

inner1:
  %v = call i64 @ext()
  br i1 %c1, label %inner1, label %inner2

inner2:
  %iv = phi i64 [ %iv.next, %inner2 ], [ %v, %inner1 ]
  %iv.next = add i64 %iv, 1
  %cmp = icmp ult i64 %iv.next, 100
  br i1 %c2, label %outer.latch, label %inner2

outer.latch:
  br i1 %c3, label %outer, label %exit

exit:
  ret void
}
