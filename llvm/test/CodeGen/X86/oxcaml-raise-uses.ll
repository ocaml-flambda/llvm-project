; RUN: llc -mcpu=znver4 -stop-after=x86-pseudo < %s | FileCheck %s
; The expansion of OXCAML_RAISE_NOTRACE (before post-RA scheduling) must keep
; the pseudo's uses of RAX (the exception), R14 and R15 on the jump. Without
; them, the post-RA scheduler's anti-dependence breaking (on by default for
; CPUs whose model sets PostRAScheduler, e.g. -mcpu=znver*) treats RAX as dead
; after the exception is computed and reuses it, so handlers get garbage.
; CHECK: JMP64r $r11, {{.*}}implicit $rax
target datalayout = "e-m:e-p270:32:32-p271:32:32-p272:64:64-i64:64-i128:128-f80:128-n8:16:32:64-S128-ni:1"
target triple = "x86_64-unknown-linux-gnu"

declare void @llvm.x86.oxcaml.raise.notrace.p1(i64, i64, ptr addrspace(1), i64)

define oxcamlcc void @f(i64 %ds, i64 %alloc, ptr addrspace(1) %p, i64 %a, i64 %b) gc "oxcaml" {
  %exn = getelementptr i8, ptr addrspace(1) %p, i64 8
  %dsp = inttoptr i64 %ds to ptr
  %x = load i64, ptr %dsp
  %y = or i64 %a, %x
  %z = add i64 %y, %b
  %q = getelementptr i8, ptr addrspace(1) %p, i64 16
  store i64 %z, ptr addrspace(1) %q
  call void @llvm.x86.oxcaml.raise.notrace.p1(i64 %ds, i64 %alloc, ptr addrspace(1) %exn, i64 48)
  unreachable
}
