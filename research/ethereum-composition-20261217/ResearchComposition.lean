import ResearchMachine
import ResearchBytecode

set_option linter.concreteInstances false

namespace NativeRustcX64.Sym.FlagResearch

open LeanVM.Parameters LeanVM.Arithmetization LeanVM.Arithmetization.Research

/-- The two independently verified interfaces are definitionally identical. -/
theorem acceptedWord_eq_decoder (w : K) :
    acceptedWord w.lane.toBitVec = (keccakFlags? w).isSome :=
  flagImage_eq_decoder w

/-- Compose the symbolic verdict of the exact parsed compiler artifact
with the actual upstream formal decoder. -/
theorem body_decoder [Labels] (env : Env) :
    bodyVerdict env =
      some (if (keccakFlags? (K.ofBits (env.regs .rdi).toNat)).isSome then 1#64 else 0#64) := by
  rw [bodyVerdict_correct]
  have h := acceptedWord_eq_decoder (K.ofBits (env.regs .rdi).toNat)
  have he : (K.ofBits (env.regs .rdi).toNat).lane.toBitVec = env.regs .rdi := by
    apply BitVec.eq_of_toNat_eq
    simp [K.ofBits]
  rw [he] at h
  rw [h]

/-- Actual machine transition contract, with verdict expressed directly in
the upstream formal decoder rather than the finite accepted-word interface. -/
theorem flag_decoder_spec [Host] {k : Nat} (hp : Placed code k) :
    Spec (Host.addrOf k) (fun m => StackOk m 0)
      (fun m m' => m'.regs.get64 .rax =
        (if (keccakFlags? (K.ofBits (m.regs.get64 .rdi).toNat)).isSome then 1#64 else 0#64) ∧
        m'.dmem = m.dmem ∧ Saved m m') := by
  intro m hm
  have h := acceptedWord_eq_decoder (K.ofBits (m.regs.get64 .rdi).toNat)
  have he : (K.ofBits (m.regs.get64 .rdi).toNat).lane.toBitVec = m.regs.get64 .rdi := by
    apply BitVec.eq_of_toNat_eq
    simp [K.ofBits]
  rw [he] at h
  simpa only [h] using flag_spec hp m hm

end NativeRustcX64.Sym.FlagResearch

#print axioms NativeRustcX64.Sym.FlagResearch.acceptedWord_eq_decoder
#print axioms NativeRustcX64.Sym.FlagResearch.body_decoder
#print axioms NativeRustcX64.Sym.FlagResearch.flag_decoder_spec
