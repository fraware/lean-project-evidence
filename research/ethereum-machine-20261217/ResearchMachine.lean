import Elf.X64.Sym
import Bridge.Elf.Infix
import Kraken.X64.Parser
import Lean.Elab.Tactic.Omega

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


/-- The arithmetic expression extracted from the four symbolic blocks.
This is checked against the actual symbolic evaluation below. -/
def baselineArithmetic (x : BitVec 64) : BitVec 64 :=
  let a := (x >>> 5) - (96076792050570581#64 &&& (x >>> 6))
  let b := (a &&& 3689348814741910323#64) + ((a >>> 2) &&& 3689348814741910323#64)
  let c := (72340172838076673#64 * (1085102592571150095#64 &&& (b + (b >>> 4)))) >>> 56
  let modes := c.setWidth 32 +
    (((x.setWidth 32).setWidth 64 >>> 3).setWidth 32 &&& 1#32) +
    (if x[4] = true then 1#64 else 0#64).setWidth 32
  if x.setWidth 32 &&& 10#32 = 2#32 then 0#64
  else if x.ult 8191#64 = false ∧ x ≠ 8191#64 then 0#64
  else if modes = 1#32 then
    (0#64).replaceLow ((if ~~~x.setWidth 8 &&& 5#8 = 0#8 then 0#64 else 1#64).setWidth 8)
  else 0#64

theorem bodyVerdict_eq_arithmetic [Labels] (env : Env) :
    bodyVerdict env = some (baselineArithmetic (env.regs .rdi)) := by
  unfold bodyVerdict
  rw [r0_checked, r1_checked, r2_checked, r3_checked]
  simp [SState.reg, Reg64.idx, SBool.eval, Sym.eval, BinOp.apply, UnOp.apply,
    CmpOp.apply, low, ext, shiftCount, shiftMask, Width.bits, baselineArithmetic]

private theorem acceptedWord_high (x : BitVec 64) (h : 8192 ≤ x.toNat) :
    acceptedWord x = false := by
  have hne (n : Nat) (hn : n < 8192) : x ≠ BitVec.ofNat 64 n := by
    intro he
    have he' := congrArg BitVec.toNat he
    rw [BitVec.toNat_ofNat, Nat.mod_eq_of_lt (by omega : n < 2 ^ 64)] at he'
    omega
  simp [acceptedWord, show x ≠ 8#64 from hne 8 (by decide),
    show x ≠ 9#64 from hne 9 (by decide),
    show x ≠ 10#64 from hne 10 (by decide),
    show x ≠ 11#64 from hne 11 (by decide),
    show x ≠ 12#64 from hne 12 (by decide),
    show x ≠ 14#64 from hne 14 (by decide),
    show x ≠ 16#64 from hne 16 (by decide),
    show x ≠ 17#64 from hne 17 (by decide),
    show x ≠ 20#64 from hne 20 (by decide),
    show x ≠ 32#64 from hne 32 (by decide),
    show x ≠ 33#64 from hne 33 (by decide),
    show x ≠ 36#64 from hne 36 (by decide),
    show x ≠ 64#64 from hne 64 (by decide),
    show x ≠ 65#64 from hne 65 (by decide),
    show x ≠ 68#64 from hne 68 (by decide),
    show x ≠ 128#64 from hne 128 (by decide),
    show x ≠ 129#64 from hne 129 (by decide),
    show x ≠ 132#64 from hne 132 (by decide),
    show x ≠ 256#64 from hne 256 (by decide),
    show x ≠ 257#64 from hne 257 (by decide),
    show x ≠ 260#64 from hne 260 (by decide),
    show x ≠ 512#64 from hne 512 (by decide),
    show x ≠ 513#64 from hne 513 (by decide),
    show x ≠ 516#64 from hne 516 (by decide),
    show x ≠ 1024#64 from hne 1024 (by decide),
    show x ≠ 1025#64 from hne 1025 (by decide),
    show x ≠ 1028#64 from hne 1028 (by decide),
    show x ≠ 2048#64 from hne 2048 (by decide),
    show x ≠ 2049#64 from hne 2049 (by decide),
    show x ≠ 2052#64 from hne 2052 (by decide),
    show x ≠ 4096#64 from hne 4096 (by decide),
    show x ≠ 4097#64 from hne 4097 (by decide),
    show x ≠ 4100#64 from hne 4100 (by decide)]

private theorem baselineArithmetic_high (x : BitVec 64) (h : 8192 ≤ x.toNat) :
    baselineArithmetic x = 0#64 := by
  have hu : x.ult 8191#64 = false := by
    simp [BitVec.ult] <;> omega
  have hn : x ≠ 8191#64 := by
    intro he
    rw [he] at h
    change 8192 ≤ 8191 at h
    omega
  simp [baselineArithmetic, hu, hn]

private abbrev lowCase (lo hi : Nat) : Prop :=
  let x := BitVec.ofNat 64 (lo + 32 * hi)
  baselineArithmetic x = (if acceptedWord x then 1#64 else 0#64)

private theorem lowCase_0 : ∀ hi : Fin 256, lowCase 0 hi.val := by
  decide +kernel

private theorem lowCase_1 : ∀ hi : Fin 256, lowCase 1 hi.val := by
  decide +kernel

private theorem lowCase_2 : ∀ hi : Fin 256, lowCase 2 hi.val := by
  decide +kernel

private theorem lowCase_3 : ∀ hi : Fin 256, lowCase 3 hi.val := by
  decide +kernel

private theorem lowCase_4 : ∀ hi : Fin 256, lowCase 4 hi.val := by
  decide +kernel

private theorem lowCase_5 : ∀ hi : Fin 256, lowCase 5 hi.val := by
  decide +kernel

private theorem lowCase_6 : ∀ hi : Fin 256, lowCase 6 hi.val := by
  decide +kernel

private theorem lowCase_7 : ∀ hi : Fin 256, lowCase 7 hi.val := by
  decide +kernel

private theorem lowCase_8 : ∀ hi : Fin 256, lowCase 8 hi.val := by
  decide +kernel

private theorem lowCase_9 : ∀ hi : Fin 256, lowCase 9 hi.val := by
  decide +kernel

private theorem lowCase_10 : ∀ hi : Fin 256, lowCase 10 hi.val := by
  decide +kernel

private theorem lowCase_11 : ∀ hi : Fin 256, lowCase 11 hi.val := by
  decide +kernel

private theorem lowCase_12 : ∀ hi : Fin 256, lowCase 12 hi.val := by
  decide +kernel

private theorem lowCase_13 : ∀ hi : Fin 256, lowCase 13 hi.val := by
  decide +kernel

private theorem lowCase_14 : ∀ hi : Fin 256, lowCase 14 hi.val := by
  decide +kernel

private theorem lowCase_15 : ∀ hi : Fin 256, lowCase 15 hi.val := by
  decide +kernel

private theorem lowCase_16 : ∀ hi : Fin 256, lowCase 16 hi.val := by
  decide +kernel

private theorem lowCase_17 : ∀ hi : Fin 256, lowCase 17 hi.val := by
  decide +kernel

private theorem lowCase_18 : ∀ hi : Fin 256, lowCase 18 hi.val := by
  decide +kernel

private theorem lowCase_19 : ∀ hi : Fin 256, lowCase 19 hi.val := by
  decide +kernel

private theorem lowCase_20 : ∀ hi : Fin 256, lowCase 20 hi.val := by
  decide +kernel

private theorem lowCase_21 : ∀ hi : Fin 256, lowCase 21 hi.val := by
  decide +kernel

private theorem lowCase_22 : ∀ hi : Fin 256, lowCase 22 hi.val := by
  decide +kernel

private theorem lowCase_23 : ∀ hi : Fin 256, lowCase 23 hi.val := by
  decide +kernel

private theorem lowCase_24 : ∀ hi : Fin 256, lowCase 24 hi.val := by
  decide +kernel

private theorem lowCase_25 : ∀ hi : Fin 256, lowCase 25 hi.val := by
  decide +kernel

private theorem lowCase_26 : ∀ hi : Fin 256, lowCase 26 hi.val := by
  decide +kernel

private theorem lowCase_27 : ∀ hi : Fin 256, lowCase 27 hi.val := by
  decide +kernel

private theorem lowCase_28 : ∀ hi : Fin 256, lowCase 28 hi.val := by
  decide +kernel

private theorem lowCase_29 : ∀ hi : Fin 256, lowCase 29 hi.val := by
  decide +kernel

private theorem lowCase_30 : ∀ hi : Fin 256, lowCase 30 hi.val := by
  decide +kernel

private theorem lowCase_31 : ∀ hi : Fin 256, lowCase 31 hi.val := by
  decide +kernel

private theorem lowCase_all (lo : Fin 32) (hi : Fin 256) :
    lowCase lo.val hi.val := by
  have h : lo.val = 0 ∨ lo.val = 1 ∨ lo.val = 2 ∨ lo.val = 3 ∨ lo.val = 4 ∨ lo.val = 5 ∨ lo.val = 6 ∨ lo.val = 7 ∨ lo.val = 8 ∨ lo.val = 9 ∨ lo.val = 10 ∨ lo.val = 11 ∨ lo.val = 12 ∨ lo.val = 13 ∨ lo.val = 14 ∨ lo.val = 15 ∨ lo.val = 16 ∨ lo.val = 17 ∨ lo.val = 18 ∨ lo.val = 19 ∨ lo.val = 20 ∨ lo.val = 21 ∨ lo.val = 22 ∨ lo.val = 23 ∨ lo.val = 24 ∨ lo.val = 25 ∨ lo.val = 26 ∨ lo.val = 27 ∨ lo.val = 28 ∨ lo.val = 29 ∨ lo.val = 30 ∨ lo.val = 31 := by omega
  rcases h with h | h | h | h | h | h | h | h | h | h | h | h | h | h | h | h | h | h | h | h | h | h | h | h | h | h | h | h | h | h | h | h
  · rw [h]; exact lowCase_0 hi
  · rw [h]; exact lowCase_1 hi
  · rw [h]; exact lowCase_2 hi
  · rw [h]; exact lowCase_3 hi
  · rw [h]; exact lowCase_4 hi
  · rw [h]; exact lowCase_5 hi
  · rw [h]; exact lowCase_6 hi
  · rw [h]; exact lowCase_7 hi
  · rw [h]; exact lowCase_8 hi
  · rw [h]; exact lowCase_9 hi
  · rw [h]; exact lowCase_10 hi
  · rw [h]; exact lowCase_11 hi
  · rw [h]; exact lowCase_12 hi
  · rw [h]; exact lowCase_13 hi
  · rw [h]; exact lowCase_14 hi
  · rw [h]; exact lowCase_15 hi
  · rw [h]; exact lowCase_16 hi
  · rw [h]; exact lowCase_17 hi
  · rw [h]; exact lowCase_18 hi
  · rw [h]; exact lowCase_19 hi
  · rw [h]; exact lowCase_20 hi
  · rw [h]; exact lowCase_21 hi
  · rw [h]; exact lowCase_22 hi
  · rw [h]; exact lowCase_23 hi
  · rw [h]; exact lowCase_24 hi
  · rw [h]; exact lowCase_25 hi
  · rw [h]; exact lowCase_26 hi
  · rw [h]; exact lowCase_27 hi
  · rw [h]; exact lowCase_28 hi
  · rw [h]; exact lowCase_29 hi
  · rw [h]; exact lowCase_30 hi
  · rw [h]; exact lowCase_31 hi

/-- Kernel-only full-domain proof: 8192 closed low-bit cases, plus a
symbolic high-bit rejection argument. No native SAT-checker axiom. -/
theorem baselineArithmetic_correct (x : BitVec 64) :
    baselineArithmetic x = (if acceptedWord x then 1#64 else 0#64) := by
  by_cases h : x.toNat < 8192
  · let lo : Fin 32 := ⟨x.toNat % 32, Nat.mod_lt _ (by decide)⟩
    let hi : Fin 256 := ⟨x.toNat / 32, by omega⟩
    have hn : lo.val + 32 * hi.val = x.toNat := by
      dsimp [lo, hi]
      omega
    have hx : BitVec.ofNat 64 x.toNat = x := by
      apply BitVec.eq_of_toNat_eq
      rw [BitVec.toNat_ofNat, Nat.mod_eq_of_lt x.isLt]
    have hl := lowCase_all lo hi
    unfold lowCase at hl
    simpa only [hn, hx] using hl
  · have hh : 8192 ≤ x.toNat := by omega
    rw [baselineArithmetic_high x hh, acceptedWord_high x hh]
    rfl

/-- All input words, all initial register assignments, over the symbolic
semantics of the exact parsed function body. -/
theorem bodyVerdict_correct [Labels] (env : Env) :
    bodyVerdict env = some (if acceptedWord (env.regs .rdi) then 1#64 else 0#64) := by
  rw [bodyVerdict_eq_arithmetic, baselineArithmetic_correct]

/-- The placed code, including its single return instruction. -/
def code : List Directive := [b0, b1, b2, b3, retBlock].flatten

private theorem b0_in : b0.IsInfixAt code 0 :=
  List.isInfixAt_flatten_of (ls := [b0, b1, b2, b3, retBlock]) (i := 0) rfl rfl
private theorem b1_in : b1.IsInfixAt code 31 :=
  List.isInfixAt_flatten_of (ls := [b0, b1, b2, b3, retBlock]) (i := 1) rfl rfl
private theorem b2_in : b2.IsInfixAt code 33 :=
  List.isInfixAt_flatten_of (ls := [b0, b1, b2, b3, retBlock]) (i := 2) rfl rfl
private theorem b3_in : b3.IsInfixAt code 35 :=
  List.isInfixAt_flatten_of (ls := [b0, b1, b2, b3, retBlock]) (i := 3) rfl rfl
private theorem ret_in : retBlock.IsInfixAt code 38 :=
  List.isInfixAt_flatten_of (ls := [b0, b1, b2, b3, retBlock]) (i := 4) rfl rfl
private theorem ret_label : code[38]? = some (.label ".Ldone") := by decide +kernel

/-- State at the common return block, after the branch-selected verdict. -/
def AtDone [Host] (k : Nat) (m : MachineData) (st : MachineState) : Prop :=
  st.pc = Host.addrOf (k + 38) ∧
  st.data.regs.get64 .rax = (if acceptedWord (m.regs.get64 .rdi) then 1#64 else 0#64) ∧
  rspOf st.data = rspOf m ∧ st.data.dmem = m.dmem ∧ Saved m st.data

private theorem done_of_match [Host] {k : Nat} {m : MachineData} {S : SState}
    {st : MachineState} {v : Sym}
    (hm : Match (Env.ofMachine m []) S st.data)
    (hpc : st.pc = Host.addrOf (k + 38))
    (hrax : S.reg .rax = some v)
    (hv : v.eval (Env.ofMachine m []) =
      (if acceptedWord (m.regs.get64 .rdi) then 1#64 else 0#64))
    (hrsp : S.reg .rsp = some (.reg .rsp)) (hmem : S.mem = [])
    (hkeep : keeps initial S = true) :
    Eventually (step1 Host.exe) (AtDone k m) st := by
  refine .done _ ⟨hpc, (hm.regs .rax _ hrax).trans hv, hm.regs .rsp _ hrsp,
    hm.dmem_eq (Env.wf_nil m) hmem, ?_⟩
  exact Match.saved (match_nil m) hm (Env.wf_nil m) rfl hkeep

/-- All four control paths, using Kraken's transition relation and the
upstream executor soundness theorem, reach the common return block. -/
theorem body_machine [Host] {k : Nat} (hp : Placed code k) (m : MachineData) :
    Eventually (step1 Host.exe) (AtDone k m) ⟨m, Host.addrOf k⟩ := by
  let env := Env.ofMachine m []
  have hwf : env.WF := Env.wf_nil m
  have hm : Match env initial m := match_nil m
  have hlabel := hp.label ret_label
  have hv := bodyVerdict_correct env
  unfold bodyVerdict at hv
  rw [r0_checked, r1_checked, r2_checked, r3_checked] at hv
  simp [SState.reg, Reg64.idx] at hv
  refine exec_then (List.IsInfixAt.trans b0_in hp.1 (by decide)) r0_checked hwf
    (fun _ h => nomatch h) hm ?_
  intro st0 hm0 pc0
  simp only [PcOk] at pc0
  split at pc0
  · rename_i h0
    refine done_of_match hm0 (pc0.trans hlabel) rfl ?_ rfl rfl (by decide)
    rw [ite_eq_left h0] at hv
    exact hv
  · rename_i h0
    rw [ite_eq_right h0] at hv
    refine exec_at (List.IsInfixAt.trans b1_in hp.1 (by decide))
      (by have h := r1_checked; unfold r1 at h; rw [r0_checked] at h; exact h) hwf
      (by intro _ h; cases h) pc0 hm0 ?_
    intro st1 hm1 pc1
    simp only [PcOk] at pc1
    split at pc1
    · rename_i h1
      refine done_of_match hm1 (pc1.trans hlabel) rfl ?_ rfl rfl (by decide)
      rw [ite_eq_left h1] at hv
      exact hv
    · rename_i h1
      rw [ite_eq_right h1] at hv
      refine exec_at (List.IsInfixAt.trans b2_in hp.1 (by decide))
        (by have h := r2_checked; unfold r2 at h; rw [r1_checked] at h; exact h) hwf
        (by intro _ h; cases h) pc1 hm1 ?_
      intro st2 hm2 pc2
      simp only [PcOk] at pc2
      split at pc2
      · rename_i h2
        refine done_of_match hm2 (pc2.trans hlabel) rfl ?_ rfl rfl (by decide)
        rw [ite_eq_left h2] at hv
        exact hv
      · rename_i h2
        rw [ite_eq_right h2] at hv
        refine exec_at (List.IsInfixAt.trans b3_in hp.1 (by decide))
          (by have h := r3_checked; unfold r3 at h; rw [r2_checked] at h; exact h) hwf
          (by intro _ h; cases h) pc2 hm2 ?_
        intro st3 hm3 pc3
        refine done_of_match hm3 pc3 rfl ?_ rfl rfl (by decide)
        exact hv

/-- The return block reads exactly the eight bytes at entry RSP. -/
def returnInitial : SState := init [8] [(.rsp, .ptr 0 0)]
sym_block ret_checked := exec retBlock returnInitial

/-- Function contract over Kraken's x86-64 semantics: actual return address,
stack pointer, full RAX, unchanged data memory, and saved registers.
The RET proof follows upstream NativeRustcX64.Mem.ret_then. -/
theorem flag_spec [Host] {k : Nat} (hp : Placed code k) :
    Spec (Host.addrOf k) (fun m => StackOk m 0)
      (fun m m' => m'.regs.get64 .rax =
        (if acceptedWord (m.regs.get64 .rdi) then 1#64 else 0#64) ∧
        m'.dmem = m.dmem ∧ Saved m m') := by
  intro m hstk
  refine Eventually.bind (body_machine hp m) ?_
  intro st h
  obtain ⟨hpc, hrax, hsp, hmem, hsaved⟩ := h
  obtain ⟨-, hnw, hmap⟩ := hstk
  rw [show rspOf m - BitVec.ofNat 64 0 = rspOf m from BitVec.sub_zero _] at hmap
  let env := Env.ofMachine st.data [(rspOf m, 8)]
  have hwf : env.WF := Env.wf_of
    ⟨⟨fun i hi => by
        show (st.data.dmem.get? (rspOf m + _)).isSome = true
        rw [hmem]
        exact hmap i (by omega), by unfold NoWrap; exact hnw⟩,
      trivial⟩ (List.pairwise_singleton _ _)
  have hm : Match env returnInitial st.data := match_ofMachine ⟨rfl, trivial⟩
    ⟨show st.data.regs.get64 .rsp = (Sym.ptr 0 0).eval env by
      simp [Sym.eval, env]
      exact hsp, trivial⟩ trivial trivial trivial
  have hread := hm.read hwf (r := 0) (o := 0) (n := 8) rfl (by decide) (by decide)
  refine exec_at (List.IsInfixAt.trans ret_in hp.1 (by decide)) ret_checked hwf
    (fun _ h => nomatch h) hpc hm fun st' hm' hpc' =>
    .done _ ⟨?_, ?_, ?_, ?_, ?_⟩
  · simp only [PcOk] at hpc'
    rw [hpc']
    have hb : env.base 0 + BitVec.ofNat 64 0 = rspOf m := by simp [env]
    rw [hb, hmem] at hread
    exact (retOf_of_loadInt hread).symm
  · have h := hm'.regs .rsp _ rfl
    simp only [Sym.eval, env, Env.base_ofMachine_eq, List.getElem?_cons_zero,
      Option.map_some, Option.getD_some] at h
    exact h
  · exact (Match.reg_eq hm hm' rfl rfl).trans hrax
  · exact (hm'.dmem_eq hwf rfl).trans hmem
  · exact hsaved.trans (Match.saved hm hm' hwf rfl (by decide))

end NativeRustcX64.Sym.FlagResearch

#print axioms NativeRustcX64.Sym.FlagResearch.body_supported
#print axioms NativeRustcX64.Sym.FlagResearch.bodyVerdict_eq_arithmetic
#print axioms NativeRustcX64.Sym.FlagResearch.baselineArithmetic_correct
#print axioms NativeRustcX64.Sym.FlagResearch.bodyVerdict_correct
#print axioms NativeRustcX64.Sym.exec_sound
#print axioms NativeRustcX64.Sym.FlagResearch.body_machine
#print axioms NativeRustcX64.Sym.FlagResearch.flag_spec
