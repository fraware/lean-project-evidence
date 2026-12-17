import Elf.X64.Sym
import Kraken.X64.Parser
import Std.Tactic.BVDecide

/-! Exact baseline function body, split at its three conditional branches.
The text of every instruction is checked against the assembly source by CI;
the assembled section must match the pinned compiler bytes. The return
instruction and whole-program placement theorem are separate obligations. -/

namespace NativeRustcX64.Sym.FlagResearch

open Kraken.X64.Parser

set_option Elab.async false

def b0 : List Directive := [
  .instr ⸨instr| movq %rdi, %rax ⸩,
  .instr ⸨instr| shrq $5, %rax ⸩,
  .instr ⸨instr| movq %rdi, %rcx ⸩,
  .instr ⸨instr| shrq $6, %rcx ⸩,
  .instr ⸨instr| movabsq $0x155555555555555, %rdx ⸩,
  .instr ⸨instr| andq %rcx, %rdx ⸩,
  .instr ⸨instr| subq %rdx, %rax ⸩,
  .instr ⸨instr| movabsq $0x3333333333333333, %rcx ⸩,
  .instr ⸨instr| movq %rax, %rdx ⸩,
  .instr ⸨instr| andq %rcx, %rdx ⸩,
  .instr ⸨instr| shrq $2, %rax ⸩,
  .instr ⸨instr| andq %rcx, %rax ⸩,
  .instr ⸨instr| addq %rdx, %rax ⸩,
  .instr ⸨instr| movq %rax, %rcx ⸩,
  .instr ⸨instr| shrq $4, %rcx ⸩,
  .instr ⸨instr| addq %rax, %rcx ⸩,
  .instr ⸨instr| movabsq $0xf0f0f0f0f0f0f0f, %rax ⸩,
  .instr ⸨instr| andq %rcx, %rax ⸩,
  .instr ⸨instr| movabsq $0x101010101010101, %rdx ⸩,
  .instr ⸨instr| imulq %rax, %rdx ⸩,
  .instr ⸨instr| shrq $56, %rdx ⸩,
  .instr ⸨instr| movl %edi, %ecx ⸩,
  .instr ⸨instr| shrl $3, %ecx ⸩,
  .instr ⸨instr| andl $1, %ecx ⸩,
  .instr ⸨instr| btl $4, %edi ⸩,
  .instr ⸨instr| adcl %edx, %ecx ⸩,
  .instr ⸨instr| movl %edi, %edx ⸩,
  .instr ⸨instr| andl $10, %edx ⸩,
  .instr ⸨instr| xorl %eax, %eax ⸩,
  .instr ⸨instr| cmpl $2, %edx ⸩,
  .instr ⸨instr| je .Ldone ⸩]

def b1 : List Directive := [
  .instr ⸨instr| cmpq $8191, %rdi ⸩,
  .instr ⸨instr| ja .Ldone ⸩]

def b2 : List Directive := [
  .instr ⸨instr| cmpl $1, %ecx ⸩,
  .instr ⸨instr| jne .Ldone ⸩]

def b3 : List Directive := [
  .instr ⸨instr| notl %edi ⸩,
  .instr ⸨instr| testb $5, %dil ⸩,
  .instr ⸨instr| setne %al ⸩]

def retBlock : List Directive := [.label ".Ldone", .instr ⸨instr| retq ⸩]

def initial : SState := init []
def r0 : Option (SState × Exit) := exec b0 initial
def r1 : Option (SState × Exit) := do
  let (s, _) ← r0
  exec b1 s
def r2 : Option (SState × Exit) := do
  let (s, _) ← r1
  exec b2 s
def r3 : Option (SState × Exit) := do
  let (s, _) ← r2
  exec b3 s

sym_block r0_checked := r0
sym_block r1_checked := r1
sym_block r2_checked := r2
sym_block r3_checked := r3

def isCondToDone : Exit → Bool
  | .cond _ l => l == ".Ldone"
  | _ => false

/-- All four blocks execute symbolically and have exactly the expected exits. -/
theorem body_supported :
    (r0.map (fun x => isCondToDone x.2)) = some true ∧
    (r1.map (fun x => isCondToDone x.2)) = some true ∧
    (r2.map (fun x => isCondToDone x.2)) = some true ∧
    (r3.map Prod.snd) = some .fall := by
  rw [r0_checked, r1_checked, r2_checked, r3_checked]
  decide +kernel

/-- Branch-sensitive evaluation of the actual symbolic states. No fallback
verdict is supplied if an instruction, exit or result register is absent. -/
def bodyVerdict [Labels] (env : Env) : Option (BitVec 64) := do
  let (s0, .cond c0 _) ← r0 | none
  let (s1, .cond c1 _) ← r1 | none
  let (s2, .cond c2 _) ← r2 | none
  let (s3, .fall) ← r3 | none
  let a0 ← s0.reg .rax
  let a1 ← s1.reg .rax
  let a2 ← s2.reg .rax
  let a3 ← s3.reg .rax
  return if c0.eval env then a0.eval env
    else if c1.eval env then a1.eval env
    else if c2.eval env then a2.eval env
    else a3.eval env

/-- Independent finite image from the existing Rust/Lean flag campaign. -/
def acceptedWord (x : BitVec 64) : Bool :=
  (x == 8#64) ||
  (x == 9#64) ||
  (x == 10#64) ||
  (x == 11#64) ||
  (x == 12#64) ||
  (x == 14#64) ||
  (x == 16#64) ||
  (x == 17#64) ||
  (x == 20#64) ||
  (x == 32#64) ||
  (x == 33#64) ||
  (x == 36#64) ||
  (x == 64#64) ||
  (x == 65#64) ||
  (x == 68#64) ||
  (x == 128#64) ||
  (x == 129#64) ||
  (x == 132#64) ||
  (x == 256#64) ||
  (x == 257#64) ||
  (x == 260#64) ||
  (x == 512#64) ||
  (x == 513#64) ||
  (x == 516#64) ||
  (x == 1024#64) ||
  (x == 1025#64) ||
  (x == 1028#64) ||
  (x == 2048#64) ||
  (x == 2049#64) ||
  (x == 2052#64) ||
  (x == 4096#64) ||
  (x == 4097#64) ||
  (x == 4100#64)

/-- Candidate: the symbolically executed body produces the canonical verdict
in full RAX, for arbitrary initial register values and all 64-bit inputs. -/
theorem bodyVerdict_correct [Labels] (env : Env) :
    bodyVerdict env = some (if acceptedWord (env.regs .rdi) then 1#64 else 0#64) := by
  unfold bodyVerdict
  rw [r0_checked, r1_checked, r2_checked, r3_checked]
  simp [SState.reg, Reg64.idx, SBool.eval, Sym.eval, BinOp.apply, UnOp.apply,
    CmpOp.apply, low, ext, shiftCount, shiftMask, Width.bits, acceptedWord]
  simp only [BitVec.replaceLow, BitVec.drop]
  generalize env.regs .rdi = x
  bv_decide

end NativeRustcX64.Sym.FlagResearch

#print axioms NativeRustcX64.Sym.FlagResearch.body_supported
#print axioms NativeRustcX64.Sym.FlagResearch.bodyVerdict_correct
#print axioms NativeRustcX64.Sym.exec_sound
