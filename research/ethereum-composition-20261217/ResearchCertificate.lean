import ResearchComposition
import ResearchLinkage

namespace NativeRustcX64.Sym.FlagResearch

open LeanVM.Parameters LeanVM.Arithmetization

/-- Single machine-checked certificate for the exact compiler byte sequence.
The external file/loader identity and adequacy of the decoding semantics
remain explicit trusted boundaries. This does not claim whole-process correctness. -/
theorem linked_decoder_certificate :
    (matchFlagProgram linkedBytes).toOption = some linkedSizes ∧
    (∀ x : UInt64, StackOk (witnessState x) 0 ∧ retOf (witnessState x) = 0x8000) ∧
    @Spec linkedHost (@Host.addrOf linkedHost 0) (fun m => StackOk m 0)
      (fun m m' => m'.regs.get64 .rax =
        (if (keccakFlags? (K.ofBits (m.regs.get64 .rdi).toNat)).isSome then 1#64 else 0#64) ∧
        m'.dmem = m.dmem ∧ Saved m m') :=
  ⟨linked_match, fun x => ⟨witness_stack x, witness_return x⟩,
    @flag_decoder_spec linkedHost 0 linked_placed⟩

end NativeRustcX64.Sym.FlagResearch

#print axioms NativeRustcX64.Sym.FlagResearch.linked_decoder_certificate
