import ResearchOptimizedLinkage
import ResearchBytecode

namespace NativeRustcX64.Sym.OptimizedFlagResearch

open LeanVM.Parameters LeanVM.Arithmetization LeanVM.Arithmetization.Research

theorem acceptedWord_eq_decoder (w : K) :
    acceptedWord w.lane.toBitVec = (keccakFlags? w).isSome :=
  flagImage_eq_decoder w

/-- Fixed artifact certificate under the explicitly extended POPCNT semantics.
No claim of a universal binary decoder or OS loader refinement is made. -/
theorem optimized_decoder_certificate :
    (matchFlagProgram linkedBytes).toOption = some linkedSizes ∧
    (∀ x : UInt64, StackOk (witnessState x) 0 ∧ retOf (witnessState x) = 0x8000) ∧
    @Spec linkedHost (@Host.addrOf linkedHost 0) (fun m => StackOk m 0)
      (fun m m' => m'.regs.get64 .rax =
        (if (keccakFlags? (K.ofBits (m.regs.get64 .rdi).toNat)).isSome then 1#64 else 0#64) ∧
        m'.dmem = m.dmem ∧ Saved m m') := by
  refine ⟨linked_match, fun x => ⟨witness_stack x, witness_return x⟩, ?_⟩
  intro m hm
  have h := acceptedWord_eq_decoder (K.ofBits (m.regs.get64 .rdi).toNat)
  have he : (K.ofBits (m.regs.get64 .rdi).toNat).lane.toBitVec = m.regs.get64 .rdi := by
    apply BitVec.eq_of_toNat_eq
    simp [K.ofBits]
  rw [he] at h
  simpa only [h] using concrete_flag_spec m hm

end NativeRustcX64.Sym.OptimizedFlagResearch

def main (args : List String) : IO Unit := NativeRustcX64.Sym.OptimizedFlagResearch.optimizedLinkageMain args

#print axioms NativeRustcX64.Sym.OptimizedFlagResearch.acceptedWord_eq_decoder
#print axioms NativeRustcX64.Sym.OptimizedFlagResearch.optimized_decoder_certificate
