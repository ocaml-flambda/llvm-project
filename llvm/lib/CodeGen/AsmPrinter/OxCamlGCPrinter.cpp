//===- OxCamlGCPrinter.cpp - OxCaml frametable emitter --------------------===//
//
// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// See https://llvm.org/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
//===----------------------------------------------------------------------===//
//
// This file implements printing the assembly code for an OxCaml frametable.
//
//===----------------------------------------------------------------------===//

#include "llvm/ADT/STLExtras.h"
#include "llvm/ADT/SetVector.h"
#include "llvm/ADT/SmallString.h"
#include "llvm/ADT/Twine.h"
#include "llvm/CodeGen/AsmPrinter.h"
#include "llvm/CodeGen/GCMetadata.h"
#include "llvm/CodeGen/GCMetadataPrinter.h"
#include "llvm/CodeGen/StackMaps.h"
#include "llvm/IR/BuiltinGCs.h"
#include "llvm/IR/CallingConv.h"
#include "llvm/IR/Constants.h"
#include "llvm/IR/DataLayout.h"
#include "llvm/IR/Function.h"
#include "llvm/IR/Mangler.h"
#include "llvm/IR/Metadata.h"
#include "llvm/IR/Module.h"
#include "llvm/IR/Statepoint.h"
#include "llvm/MC/MCContext.h"
#include "llvm/MC/MCDirectives.h"
#include "llvm/MC/MCStreamer.h"
#include "llvm/Support/ErrorHandling.h"
#include "llvm/Target/TargetLoweringObjectFile.h"
#include <cctype>
#include <cstddef>
#include <cstdint>
#include <string>

using namespace llvm;

namespace {

class OxCamlGCMetadataPrinter : public GCMetadataPrinter {
  // Set in [beginAssembly]. [emitStackMaps] needs it for the module flags.
  const Module *M = nullptr;

public:
  void beginAssembly(Module &M, GCModuleInfo &Info, AsmPrinter &AP) override;
  void finishAssembly(Module &M, GCModuleInfo &Info, AsmPrinter &AP) override;
  bool emitStackMaps(StackMaps &SM, AsmPrinter &AP) override;
};

} // end anonymous namespace

static GCMetadataPrinterRegistry::Add<OxCamlGCMetadataPrinter>
    Y("oxcaml", "OxCaml frametable printer");

void llvm::linkOxCamlGCPrinter() {}

// The name of the module's symbol [Id] (e.g. "frametable"), given by the
// compiler as the module flag "oxcaml_<Id>" (e.g. "camlFoo__frametable").
static StringRef camlGlobalSymName(const Module &M, StringRef Id) {
  std::string Flag = ("oxcaml_" + Id).str();
  if (auto *Str = dyn_cast_or_null<MDString>(M.getModuleFlag(Flag)))
    return Str->getString();

  report_fatal_error("[OxCamlGCPrinter] symbol not provided: module flag " +
                     Twine(Flag));
}

static void emitCamlGlobal(const Module &M, MCStreamer &OS, StringRef Id) {
  StringRef SymName = camlGlobalSymName(M, Id);

  SmallString<128> TmpStr;
  Mangler::getNameWithPrefix(TmpStr, SymName, M.getDataLayout());

  MCSymbol *Sym = OS.getContext().getOrCreateSymbol(TmpStr);

  OS.emitSymbolAttribute(Sym, MCSA_Global);
  OS.emitLabel(Sym);
}

void OxCamlGCMetadataPrinter::beginAssembly(Module &M, GCModuleInfo &Info,
                                            AsmPrinter &AP) {
  this->M = &M;
  AP.OutStreamer->switchSection(AP.getObjFileLowering().getTextSection());
  emitCamlGlobal(M, *(AP.OutStreamer), "code_begin");

  AP.OutStreamer->switchSection(AP.getObjFileLowering().getDataSection());
  emitCamlGlobal(M, *(AP.OutStreamer), "data_begin");
}

void OxCamlGCMetadataPrinter::finishAssembly(Module &M, GCModuleInfo &Info,
                                             AsmPrinter &AP) {
  AP.OutStreamer->switchSection(AP.getObjFileLowering().getTextSection());
  emitCamlGlobal(M, *(AP.OutStreamer), "code_end");

  AP.OutStreamer->switchSection(AP.getObjFileLowering().getDataSection());
  emitCamlGlobal(M, *(AP.OutStreamer), "data_end");
}

// Statepoint IDs of calls to caml_call_gc have their least significant bit
// set. Their other bits are zero if the frame descriptor carries nothing but
// live offsets, and otherwise one more than the index of the descriptor's
// information in the module's [oxcaml.frame_info] metadata. Note that although
// [StackMaps] keeps IDs as 64-bit integers, they are truncated to 32 bits.
//
// Each entry of [oxcaml.frame_info] is the number of blocks allocated by the
// call, their lengths in words, then the symbols of the debuginfo records of
// the call, which the module's inline assembly defines: one per block for
// calls to caml_call_gc (0 for blocks without one), or one for other calls.
// There are no debuginfo records if the descriptor's debug flag is clear.
namespace {
struct FrameInfo {
  bool HasAlloc = false;
  SmallVector<uint64_t, 4> AllocLengths;
  SmallVector<MCSymbol *, 4> Debuginfos; // nullptr for blocks without one
};
} // end anonymous namespace

static FrameInfo getFrameInfo(const Module &M, MCContext &Ctx, uint64_t ID) {
  FrameInfo FI;
  // The LLVM IR emitted from OxCaml always sets the statepoint ID of calls.
  if (ID == StatepointDirectives::DefaultStatepointID)
    return FI;
  FI.HasAlloc = ID & 1;
  uint64_t Index = ID >> 1;
  if (Index == 0)
    return FI;
  NamedMDNode *Infos = M.getNamedMetadata("oxcaml.frame_info");
  if (!Infos || Index - 1 >= Infos->getNumOperands())
    report_fatal_error("[OxCamlGCPrinter] no frame information for ID " +
                       Twine(ID));
  MDNode *Info = Infos->getOperand(Index - 1);
  auto *NumBlocks =
      Info->getNumOperands() == 0
          ? nullptr
          : mdconst::dyn_extract<ConstantInt>(Info->getOperand(0));
  if (!NumBlocks || NumBlocks->getZExtValue() >= Info->getNumOperands())
    report_fatal_error("[OxCamlGCPrinter] invalid frame information for ID " +
                       Twine(ID));
  unsigned NumAllocs = NumBlocks->getZExtValue();
  if (NumAllocs > 255)
    report_fatal_error("[OxCamlGCPrinter] too many allocations: " +
                       Twine(NumAllocs));
  if (NumAllocs > 0 && !FI.HasAlloc)
    report_fatal_error("[OxCamlGCPrinter] allocations without caml_call_gc");
  for (unsigned I = 1; I <= NumAllocs; ++I) {
    auto *Length = mdconst::dyn_extract<ConstantInt>(Info->getOperand(I));
    if (!Length || Length->getZExtValue() < 2 || Length->getZExtValue() > 257)
      report_fatal_error("[OxCamlGCPrinter] invalid allocation length");
    FI.AllocLengths.push_back(Length->getZExtValue());
  }
  for (unsigned I = 1 + NumAllocs; I < Info->getNumOperands(); ++I) {
    const MDOperand &Op = Info->getOperand(I);
    if (auto *Name = dyn_cast<MDString>(Op))
      FI.Debuginfos.push_back(Ctx.getOrCreateSymbol(Name->getString()));
    else if (auto *Zero = mdconst::dyn_extract<ConstantInt>(Op);
             Zero && Zero->isZero() && FI.HasAlloc)
      FI.Debuginfos.push_back(nullptr);
    else
      report_fatal_error("[OxCamlGCPrinter] invalid debuginfo for ID " +
                         Twine(ID));
  }
  size_t ExpectedDebuginfos = FI.HasAlloc ? NumAllocs : 1;
  if (!FI.Debuginfos.empty() && FI.Debuginfos.size() != ExpectedDebuginfos)
    report_fatal_error("[OxCamlGCPrinter] wrong number of debuginfos for ID " +
                       Twine(ID));
  return FI;
}

static const int DebugMask = 1;
static const int AllocMask = 2;
static const int FrameSizeReservedMask = 3; // Debug + Alloc

// Set by the OxCaml compiler when its runtime expects the short frametable
// format (runtime/caml/frame_descriptors.h): each descriptor is preceded by a
// delta byte, and descriptors are not padded. This printer only emits escaped
// descriptors (delta 0), which have the classic layout.
static bool moduleUsesShortFrametables(const Module &M) {
  Metadata *MD = M.getModuleFlag("oxcaml_short_frametables");
  if (auto *CAM = dyn_cast_or_null<ConstantAsMetadata>(MD))
    if (auto *CI = dyn_cast<ConstantInt>(CAM->getValue()))
      return !CI->isZero();
  return false;
}

// A descriptor whose frame data, live count or any live offset reaches the
// threshold uses the long format, with 32-bit fields after a marker. The
// threshold is the marker unless the module sets a lower one (the OxCaml
// compiler's -debug-long-frames-threshold), and long descriptors are an error
// if the module forbids them (-no-long-frames).
static const uint64_t LongFrameMarker = 0x7FFF;
// The largest value of a field of a long descriptor, as in the OxCaml
// compiler.
static const uint64_t LongFrameMax = 0x3FFFFFFF;

static uint64_t getIntModuleFlag(const Module &M, StringRef Name,
                                 uint64_t Default) {
  Metadata *MD = M.getModuleFlag(Name);
  if (auto *CAM = dyn_cast_or_null<ConstantAsMetadata>(MD))
    if (auto *CI = dyn_cast<ConstantInt>(CAM->getValue()))
      return CI->getZExtValue();
  return Default;
}

// DWARF numbers of the registers that stack locations are relative to.
static const unsigned DwarfRBP = 6;
static const unsigned DwarfRSP = 7;

// Live GC pointers in stack slots are encoded as their offset from the stack
// pointer at the call. A slot can hold several GC pointers (e.g. a vector of
// them, created by the SLP vectorizer), each of which is a root.
//
// Live GC pointers in registers are encoded as [(index << 1) | 1], like those
// of the native backend. [index] is the position of the register in the
// [gc_regs] bucket (see SAVE_ALL_REGS in the runtime's amd64.S). Only
// [caml_call_gc] saves the registers there, so they are only accepted when
// [RegistersAreSaved]. At other calls, the GC strategy makes every live GC
// pointer spill to the stack.
static void addLiveOffsets(const StackMaps::Location &Loc, uint64_t FrameSize,
                           unsigned PtrSize, bool RegistersAreSaved,
                           SetVector<uint32_t> &LiveOfs) {
  // Instruction selection can fold GC pointers to constants (e.g. tagged
  // integers), which are not in the heap and never move.
  if (Loc.Type == StackMaps::Location::Constant ||
      Loc.Type == StackMaps::Location::ConstantIndex)
    return;
  if (Loc.Type == StackMaps::Location::Register && RegistersAreSaved) {
    // Indexed by DWARF register number. RSP, R14 and R15 are not saved.
    static const int GcRegsIndex[16] = {/*rax*/ 0,  /*rdx*/ 4,  /*rcx*/ 5,
                                        /*rbx*/ 1,  /*rsi*/ 3,  /*rdi*/ 2,
                                        /*rbp*/ 12, /*rsp*/ -1, /*r8*/ 6,
                                        /*r9*/ 7,   /*r10*/ 10, /*r11*/ 11,
                                        /*r12*/ 8,  /*r13*/ 9,  /*r14*/ -1,
                                        /*r15*/ -1};
    if (Loc.Size != PtrSize || Loc.Reg >= 16 || GcRegsIndex[Loc.Reg] < 0)
      report_fatal_error("[OxCamlGCPrinter] GC pointer in DWARF register " +
                         Twine(Loc.Reg));
    LiveOfs.insert((GcRegsIndex[Loc.Reg] << 1) | 1);
    return;
  }
  if (Loc.Type != StackMaps::Location::Indirect)
    report_fatal_error("[OxCamlGCPrinter] GC pointer not in a stack slot");
  if (Loc.Size == 0 || Loc.Size % PtrSize != 0)
    report_fatal_error("[OxCamlGCPrinter] unexpected live location size: " +
                       Twine(Loc.Size));
  int64_t Offset = Loc.Offset;
  switch (Loc.Reg) {
  case DwarfRSP:
    break;
  case DwarfRBP:
    // The frame pointer points to its saved value, below the return address.
    Offset += FrameSize - PtrSize /* return address */ - PtrSize /* RBP */;
    break;
  default:
    report_fatal_error("[OxCamlGCPrinter] stack slot relative to DWARF "
                       "register " +
                       Twine(Loc.Reg));
  }
  if (Offset < 0 || uint64_t(Offset) + Loc.Size - PtrSize > LongFrameMax)
    report_fatal_error("[OxCamlGCPrinter] stack offset out of range: " +
                       Twine(Offset));
  for (unsigned I = 0; I < Loc.Size; I += PtrSize)
    LiveOfs.insert(Offset + I);
}

bool OxCamlGCMetadataPrinter::emitStackMaps(StackMaps &SM, AsmPrinter &AP) {
  const Module &M = *this->M;
  MCStreamer &OS = *AP.OutStreamer;
  unsigned PtrSize =
      M.getDataLayout().getPointerSize(); // Can only be 8 for now
  bool ShortFrametables = moduleUsesShortFrametables(M);
  uint64_t LongThreshold =
      getIntModuleFlag(M, "oxcaml_long_frames_threshold", LongFrameMarker);
  if (LongThreshold == 0 || LongThreshold > LongFrameMarker)
    report_fatal_error("[OxCamlGCPrinter] invalid long frames threshold: " +
                       Twine(LongThreshold));
  bool NoLongFrames = getIntModuleFlag(M, "oxcaml_no_long_frames", 0) != 0;

  OS.switchSection(AP.getObjFileLowering().getDataSection());

  emitCamlGlobal(M, OS, "frametable");

  // Number of records
  OS.emitInt64(SM.getCSInfos().size());

  // Call sites are recorded in function order, [RecordCount] at a time.
  auto CSIt = SM.getCSInfos().begin();
  for (const auto &[FnSym, FnInfo] : SM.getFnInfos())
    for (uint64_t I = 0; I < FnInfo.RecordCount; ++I, ++CSIt) {
      if (CSIt == SM.getCSInfos().end())
        report_fatal_error("[OxCamlGCPrinter] missing call site records");
      const StackMaps::CallsiteInfo &CSI = *CSIt;
      // The classic layout of runtime/caml/frame_descriptors.h, preceded by
      // FRAME_DELTA_ESCAPE in the short format.
      if (ShortFrametables)
        OS.emitInt8(0);

      // retaddr_rel, relative to the label at the return address that
      // [CSOffsetExpr] subtracts the function's symbol from. Going through
      // the function's symbol would make the assembler relocate against it,
      // which the dynamic linker may resolve to another definition (e.g. of
      // caml_curry functions, in both a program and its plugins).
      auto *CSOffset = dyn_cast<MCBinaryExpr>(CSI.CSOffsetExpr);
      if (!CSOffset || CSOffset->getOpcode() != MCBinaryExpr::Sub ||
          !isa<MCSymbolRefExpr>(CSOffset->getLHS()))
        report_fatal_error("[OxCamlGCPrinter] unexpected call site offset");
      MCSymbol *Here = OS.getContext().createTempSymbol();
      OS.emitLabel(Here);
      OS.emitValue(MCBinaryExpr::createSub(
                       CSOffset->getLHS(),
                       MCSymbolRefExpr::create(Here, OS.getContext()),
                       OS.getContext()),
                   4);

      if (FnInfo.StackSize == UINT64_MAX)
        report_fatal_error("[OxCamlGCPrinter] frame size is not static");
      uint64_t FrameSize = FnInfo.StackSize + PtrSize; // Return address

      FrameInfo FI = getFrameInfo(M, OS.getContext(), CSI.ID);
      if (FrameSize & FrameSizeReservedMask)
        report_fatal_error(
            "[OxCamlGCPrinter] frame size has bottom bits set: " +
            Twine(FrameSize));
      uint64_t FrameData = FrameSize;
      if (!FI.Debuginfos.empty())
        FrameData |= DebugMask;
      if (FI.HasAlloc)
        FrameData |= AllocMask;
      if (FrameData > LongFrameMax)
        report_fatal_error("[OxCamlGCPrinter] frame size out of range: " +
                           Twine(FrameSize));

      // Live slots: the statepoint locations are the calling convention, the
      // flags and the number of deopt arguments, then the deopt arguments, then
      // (base, derived) pairs. The GC strategy guarantees that base and derived
      // are the same, and that there are no GC allocas.
      const auto &Locs = CSI.Locations;
      if (Locs.size() < 3 || Locs[0].Type != StackMaps::Location::Constant ||
          Locs[2].Type != StackMaps::Location::Constant)
        report_fatal_error("[OxCamlGCPrinter] unexpected statepoint record");
      // FixupStatepointCallerSaved leaves GC pointers in registers across
      // calls with this convention, which only [caml_call_gc] has.
      bool RegistersAreSaved = Locs[0].Offset == CallingConv::OxCaml_Alloc;
      size_t FirstGCPtr = 3 + Locs[2].Offset;
      if (FirstGCPtr > Locs.size() || (Locs.size() - FirstGCPtr) % 2 != 0)
        report_fatal_error("[OxCamlGCPrinter] unexpected statepoint record");
      SetVector<uint32_t> LiveOfs;
      for (size_t I = FirstGCPtr; I < Locs.size(); I += 2) {
        const StackMaps::Location &Base = Locs[I], &Derived = Locs[I + 1];
        if (Base.Type != Derived.Type || Base.Reg != Derived.Reg ||
            Base.Offset != Derived.Offset)
          report_fatal_error("[OxCamlGCPrinter] derived pointer at statepoint");
        addLiveOffsets(Base, FrameSize, PtrSize, RegistersAreSaved, LiveOfs);
      }
      if (!CSI.LiveOuts.empty())
        report_fatal_error("[OxCamlGCPrinter] unexpected live-out registers");

      if (LiveOfs.size() > LongFrameMax)
        report_fatal_error("[OxCamlGCPrinter] live count out of range: " +
                           Twine(LiveOfs.size()));

      bool Long = FrameData >= LongThreshold ||
                  LiveOfs.size() >= LongThreshold ||
                  any_of(LiveOfs, [&](uint32_t Ofs) {
                    return Ofs >= LongThreshold;
                  });
      if (Long && NoLongFrames)
        report_fatal_error("[OxCamlGCPrinter] frame requires long frames, "
                           "which are disabled: frame size " +
                           Twine(FrameSize) + ", " + Twine(LiveOfs.size()) +
                           " live slots");
      // A long descriptor starts with the marker where the frame data would
      // be, and padding that keeps the frame data at a 4-byte offset from the
      // return address.
      if (Long) {
        OS.emitInt16(LongFrameMarker);
        OS.emitInt16(0);
      }
      auto EmitField = [&](uint64_t V) {
        if (Long)
          OS.emitInt32(V);
        else
          OS.emitInt16(V);
      };
      EmitField(FrameData);
      EmitField(LiveOfs.size());
      for (uint32_t Ofs : LiveOfs)
        EmitField(Ofs);

      // The number of blocks allocated by a call to the GC, and their lengths
      // minus 2 (the minimum length).
      if (FI.HasAlloc) {
        OS.emitInt8(FI.AllocLengths.size());
        for (uint64_t Length : FI.AllocLengths)
          OS.emitInt8(Length - 2);
      }

      // The offset of each debuginfo record from the word that refers to it.
      // The records follow the frametable (see the OxCaml compiler's LLVM
      // backend), so the offsets are positive, as the runtime expects.
      for (MCSymbol *Debuginfo : FI.Debuginfos) {
        if (!Debuginfo) {
          OS.emitInt32(0);
          continue;
        }
        MCSymbol *Word = OS.getContext().createTempSymbol();
        OS.emitLabel(Word);
        OS.emitValue(MCBinaryExpr::createSub(
                         MCSymbolRefExpr::create(Debuginfo, OS.getContext()),
                         MCSymbolRefExpr::create(Word, OS.getContext()),
                         OS.getContext()),
                     4);
      }

      if (!ShortFrametables)
        OS.emitValueToAlignment(Align(PtrSize));
    }
  if (CSIt != SM.getCSInfos().end())
    report_fatal_error("[OxCamlGCPrinter] call site records without function");

  OS.addBlankLine();
  return true;
}
