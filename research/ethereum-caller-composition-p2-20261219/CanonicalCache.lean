import Bridge.NativeVm.Model.Program.Prepare

/-!
A *small abstract model* of one-time cache initialization and reuse.

This is not a refinement proof of Rust std::sync::OnceLock. Its purpose is
to isolate the precise caller-owned invariant that would have to be established
to connect a persistent prepared cache to the intended program.

The model assumes serialized atomic get-or-initialize with a canonical
program argument fixed across all calls and no external mutation of the cache.
The LLVM/Rust memory model, process forks, races, and full deployment
implementation are not modeled here.
-/

namespace P2CanonicalCache

inductive State where
  | empty
  | initialized (words : List UInt64)
  deriving Repr

/-- Cache state is either uninitialized or bound to the exact intended guest. -/
def Bound (guest : List UInt64) : State → Prop
  | .empty => True
  | .initialized words => words = NativeVm.Model.prepare guest

/-- Atomic initialization or observation of the existing prepared program. -/
def getOrInit (guest : List UInt64) : State → State × List UInt64
  | .empty =>
      let prepared := NativeVm.Model.prepare guest
      (.initialized prepared, prepared)
  | .initialized words => (.initialized words, words)

/-- Every returned cache image is exactly the canonical prepared guest,
    assuming the pre-state is already canonically bound. -/
theorem getOrInit_binding (guest : List UInt64) (state : State)
    (hBound : Bound guest state) :
    let (next, words) := getOrInit guest state
    Bound guest next ∧ words = NativeVm.Model.prepare guest := by
  cases state with
  | empty =>
      simp [getOrInit, Bound]
  | initialized old =>
      simpa [getOrInit, Bound] using And.intro hBound hBound

/-- A later call with the same canonical guest reuses its exact prepared words. -/
theorem initialized_is_stable (guest words : List UInt64)
    (hBound : Bound guest (.initialized words)) :
    getOrInit guest (.initialized words) = (.initialized words, words) ∧
      words = NativeVm.Model.prepare guest := by
  exact ⟨rfl, hBound⟩

/-- The non-vacuity condition for caller interoperability:
    a wrongly initialized cache cannot satisfy the binding invariant. -/
theorem wrong_cache_is_unbound (guest wrong : List UInt64)
    (hWrong : wrong ≠ NativeVm.Model.prepare guest) :
    ¬ Bound guest (.initialized wrong) := by
  simpa [Bound] using hWrong

/--
Two distinct prepared programs cannot both justify the same initialized cache.

This theorem explicitly assumes different *full prepared representations*;
no collision-resistance or injectivity of Keccak is asserted.
-/
theorem incompatible_guests_cannot_share
    (guestA guestB stored : List UInt64)
    (hDifferent :
      NativeVm.Model.prepare guestA ≠ NativeVm.Model.prepare guestB) :
    ¬ (Bound guestA (.initialized stored) ∧
        Bound guestB (.initialized stored)) := by
  intro ⟨hA, hB⟩
  exact hDifferent (hA.symm.trans hB)

end P2CanonicalCache

#print axioms P2CanonicalCache.getOrInit_binding
#print axioms P2CanonicalCache.initialized_is_stable
#print axioms P2CanonicalCache.wrong_cache_is_unbound
#print axioms P2CanonicalCache.incompatible_guests_cannot_share
