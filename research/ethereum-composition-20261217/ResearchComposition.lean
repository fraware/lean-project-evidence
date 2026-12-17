import ResearchMachine
import ResearchBytecode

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

end NativeRustcX64.Sym.FlagResearch

#print axioms NativeRustcX64.Sym.FlagResearch.acceptedWord_eq_decoder
#print axioms NativeRustcX64.Sym.FlagResearch.body_decoder
