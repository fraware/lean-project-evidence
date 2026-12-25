import Bound525
namespace P525
open P524

set_option maxRecDepth 16384
set_option maxHeartbeats 32000000
deriving instance DecidableEq for Arg
deriving instance DecidableEq for Bin
deriving instance DecidableEq for Op

-- Test the equality used by translation independently of the replay domain.
theorem wrongTargets :
    fastSource 113 ≠ [.invoke 900 ⟨129,114,126⟩] ∧
    fastSource 113 ≠ [.invoke 900 ⟨129,115,125⟩] ∧
    fastSource 113 ≠ [.invoke 700 ⟨129,114,125⟩] ∧
    fastSource 116 ≠ [.branch (.reg 109) [(0,121)] 118] ∧
    fastSource 125 ≠ [.dispose 200,.invoke 200 ⟨100,124,9999⟩] ∧
    fastSource 303 ≠ [.ret (.num 0)] ∧
    debugSource 125 ≠ [.set 104 (.reg 149),.jump 100] := by
  decide +kernel

theorem wrongOperands :
    fastSource 109 ≠ [.bin 114 .add (.num 1) (.reg 115),.set 118 (.reg 104),
      .set 119 (.num 1),.set 120 (.num 1),
      .cas 116 (.reg 114) (.reg 118) (.reg 119) (.reg 120),.jump 110] ∧
    fastSource 200 ≠ [.set 205 (.reg 150),.set 206 (.num 0),
      .swap 204 (.reg 205) (.reg 206),.jump 201] ∧
    debugSource 109 ≠ [.bin 116 .add (.num 1) (.reg 115),.jump 110] ∧
    debugSource 600 ≠ [.invoke 1100 ⟨602,601,9999⟩] := by
  decide +kernel

-- Erased-place and nonthrowing-drop examples. Pure control equivalence
-- would accept both substitutions. The spelling certificate rejects both.
theorem distinctSources :
    effects 100 109 (.mWordRef 17 1) = effects 100 109 (.mWordRef 17 2) ∧
    spell (.mWordRef 17 1) ≠ spell (.mWordRef 17 2) ∧
    effects 400 404 (.mDropCleanup 5 5 9) = effects 400 404 (.mDropCleanup 5 5 7) ∧
    spell (.mDropCleanup 5 5 9) ≠ spell (.mDropCleanup 5 5 7) := by
  decide +kernel

#print axioms wrongTargets
#print axioms wrongOperands
#print axioms distinctSources
end P525
