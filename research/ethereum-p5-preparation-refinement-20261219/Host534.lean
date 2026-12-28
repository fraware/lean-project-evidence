import Bridge.VmAsm.Statement.FunctionsX64
namespace Platform534
open NativeRustcX64 VmAsm.Statement.X64
set_option maxHeartbeats 8000000
set_option maxRecDepth 8192

abbrev Functions := List (String × Program)
def join (fs : Functions) : Program := fs.flatMap Prod.snd
def offset (fs : Functions) (i : Nat) := (join (fs.take i)).length

theorem embedded (fs : Functions) (i : Nat) (h : i < fs.length) :
    fs[i].2.IsInfixAt (join fs) (offset fs i) := by
  induction fs generalizing i with
  | nil => simp at h
  | cons f fs ih =>
    cases i with
    | zero =>
      simp [List.IsInfixAt,offset,join]
    | succ i =>
      have prior := ih i (by simpa using h)
      simp only [List.IsInfixAt,offset,join,List.take_succ_cons,List.flatMap_cons,
        List.length_append,List.getElem_cons_succ,← List.drop_drop,List.drop_left] at *
      exact prior

def fits (prog : Program) (l : Layout) : Bool :=
  decide ((l.apply prog).sizeBefore prog.length < 2 ^ 64)

def host (prog : Program) (l : Layout) (slots : Label → Int64)
    (ok : fits prog l = true) : Host where
  prog := prog
  layout := l
  gotSlot := slots
  addr_determines_offset := by
    intro j k eq
    have lim : (l.apply prog).sizeBefore prog.length < 2 ^ 64 := of_decide_eq_true ok
    have bound (i : Nat) : (l.apply prog).sizeBefore i < 2 ^ 64 := by
      by_cases h : i ≤ prog.length
      · exact Nat.lt_of_le_of_lt ((l.apply prog).sizeBefore_mono h) lim
      · have len : (l.apply prog).program.length = prog.length := by simp [Kraken.Layout.apply]
        unfold Kraken.Executable.sizeBefore at *
        rw [List.take_of_length_le (by omega)] at lim ⊢
        exact lim
    unfold Kraken.Executable.addrOf at eq
    have e := congrArg (fun x : Int64 => x.toBitVec.toNat) (Int64.add_left_cancel eq)
    simpa [BitVec.toNat_ofNat,Nat.mod_eq_of_lt (bound j),Nat.mod_eq_of_lt (bound k)] using e

def labels (p f : Program) (k : Nat) : Bool :=
  (List.finRange f.length).all fun j =>
    match f[j.val] with
    | .label l => decide (p.findIdx? (· = .label l) = some (k+j.val))
    | _ => true

def audit (fs : Functions) : Bool :=
  (List.finRange fs.length).all fun i => labels (join fs) fs[i.val].2 (offset fs i)

theorem placed (l : Layout) (slots : Label → Int64)
    (fit : fits (join vmFunctions) l = true) (checked : audit vmFunctions = true) :
    @AllPlaced (host (join vmFunctions) l slots fit) := by
  letI : Host := host (join vmFunctions) l slots fit
  intro i hi
  refine ⟨offset vmFunctions i,embedded vmFunctions i hi,?_⟩
  intro j hj
  have one := List.all_eq_true.mp checked ⟨i,hi⟩ (by simp)
  have good := List.all_eq_true.mp one ⟨j,hj⟩ (by simp)
  simp only [Fin.val_mk] at good
  cases e : vmFunctions[i].2[j] <;> simp [e,labelFirst] at good ⊢
  exact good

def unitLayout : Layout := { start := 0, instrSize := fun _ => 1, instrSize_pos := by simp }
#print axioms host
#print axioms placed
#eval (vmFunctions.length,(join vmFunctions).length,fits (join vmFunctions) unitLayout,audit vmFunctions)
end Platform534
