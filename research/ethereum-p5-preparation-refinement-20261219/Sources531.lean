import Origin530
namespace Sources531
open Machine530
set_option maxHeartbeats 4000000
set_option maxRecDepth 8192

-- No global timestamp, modification rank or source identifier is recorded.
inductive Kind where
  | load
  | cas (expected desired : Nat) (won : Bool)
  | swap (desired : Nat)
  deriving Repr, DecidableEq

structure Obs where
  tid : Nat
  seen : Nat
  kind : Kind
  deriving Repr, DecidableEq

def instruction (o : Obs) (id : Nat) : Primitive :=
  match o.kind with
  | .load => .load id
  | .cas a b won => .cas a b won id
  | .swap b => .swap b

def reads (s : State) (o : Obs) (id : Nat) : Bool :=
  match o.kind with
  | .swap _ => id == 0 && s.val s.tip == o.seen
  | _ => (resolve s id).map s.val == some o.seen

-- The zero token denotes initialization for loads and CAS. Swaps have
-- an implicit immediate predecessor, so use a single dummy choice for them.
def expand (s : State) (clock : Nat) : List Obs → List (List Input)
  | [] => [[]]
  | o :: os => (List.range clock).flatMap fun id =>
      if reads s o id then
        let p := instruction o id
        match tick s clock o.tid p with
        | none => []
        | some z => (expand z (clock+1) os).map ((clock,o.tid,p) :: ·)
      else []

inductive Compatible : State → Nat → List Obs → List Input → Prop where
  | nil (s t) : Compatible s t [] []
  | next {s z t o os id tail} : id < t → reads s o id = true →
      tick s t o.tid (instruction o id) = some z →
      Compatible z (t+1) os tail →
      Compatible s t (o :: os) ((t,o.tid,instruction o id) :: tail)

theorem exactSources (s : State) (t : Nat) (os : List Obs) (xs : List Input) :
    xs ∈ expand s t os ↔ Compatible s t os xs := by
  induction os generalizing s t xs with
  | nil =>
    constructor
    · intro h
      have eq : xs = [] := by simpa [expand] using h
      subst xs
      exact .nil _ _
    · intro h
      cases h
      simp [expand]
  | cons o os ih =>
    rw [expand,List.mem_flatMap]
    constructor
    · rintro ⟨id,hi,h⟩
      by_cases good : reads s o id = true
      · rw [ite_eq_left good] at h
        cases step : tick s t o.tid (instruction o id) with
        | none => simp [step] at h
        | some z =>
          simp only [step,List.mem_map] at h
          obtain ⟨tail,mem,rfl⟩ := h
          exact .next (List.mem_range.mp hi) good step ((ih _ _ _).mp mem)
      · simp [good] at h
    · intro h
      cases h with
      | @next _ z _ _ _ id tail hi good step rest =>
        refine ⟨id,List.mem_range.mpr hi,?_⟩
        simp only [good,↓reduceIte,step,List.mem_map]
        exact ⟨tail,(ih _ _ _).mpr rest,rfl⟩

theorem runs {s : State} {t : Nat} {os : List Obs} {xs : List Input}
    (h : Compatible s t os xs) : ∃ z, Origin530.exec s xs = some z := by
  induction h with
  | nil s t => exact ⟨s,rfl⟩
  | next _ _ step _ ih =>
    obtain ⟨q,hq⟩ := ih
    exact ⟨q,by simpa [Origin530.exec,step] using hq⟩

-- A merge keeps the order within each thread and consumes every occurrence.
inductive Merge : List Obs → List Obs → List Obs → Prop where
  | nil : Merge [] [] []
  | left {a l r z} : Merge l r z → Merge (a::l) r (a::z)
  | right {a l r z} : Merge l r z → Merge l (a::r) (a::z)

def shuffles : Nat → List Obs → List Obs → List (List Obs)
  | 0, l, r => match l,r with
    | [],[] => [[]]
    | _,_ => []
  | n+1, l, r =>
    (match l with
     | [] => []
     | a::ls => (shuffles n ls r).map (a :: ·)) ++
    (match r with
     | [] => []
     | a::rs => (shuffles n l rs).map (a :: ·))

theorem allMerges {l r z : List Obs} (h : Merge l r z) :
    z ∈ shuffles (l.length+r.length) l r := by
  induction h with
  | nil => simp [shuffles]
  | @left a l r z _ ih =>
    rw [List.length_cons,Nat.succ_add,shuffles.eq_def]
    exact List.mem_append.mpr (.inl (List.mem_map.mpr ⟨z,ih,rfl⟩))
  | @right a l r z _ ih =>
    rw [List.length_cons,Nat.add_succ,shuffles.eq_def]
    exact List.mem_append.mpr (.inr (List.mem_map.mpr ⟨z,ih,rfl⟩))

theorem onlyMerges {l r z : List Obs} {n : Nat} (h : z ∈ shuffles n l r) :
    Merge l r z := by
  induction n generalizing l r z with
  | zero =>
    cases l <;> cases r <;> simp [shuffles] at h
    subst z
    exact .nil
  | succ n ih =>
    rw [shuffles.eq_def] at h
    rcases List.mem_append.mp h with left | right
    · cases l with
      | nil => contradiction
      | cons a ls =>
        obtain ⟨tail,mem,rfl⟩ := List.mem_map.mp left
        exact .left (ih mem)
    · cases r with
      | nil => contradiction
      | cons a rs =>
        obtain ⟨tail,mem,rfl⟩ := List.mem_map.mp right
        exact .right (ih mem)

def reconstruct (l r : List Obs) :=
  (shuffles (l.length+r.length) l r).flatMap (expand empty 1)

theorem exactSearch (l r : List Obs) (xs : List Input) :
    xs ∈ reconstruct l r ↔ ∃ z, Merge l r z ∧ Compatible empty 1 z xs := by
  rw [reconstruct,List.mem_flatMap]
  exact ⟨fun ⟨z,m,h⟩ => ⟨z,onlyMerges m,(exactSources _ _ _ _).mp h⟩,
    fun ⟨z,m,h⟩ => ⟨z,allMerges m,(exactSources _ _ _ _).mpr h⟩⟩

theorem accepted {l r : List Obs} {xs : List Input} (h : xs ∈ reconstruct l r) :
    ∃ z, Machine530.run xs = some z ∧
      Visibility528.Execution (z.rows.map (Translate529.emit z.val)) := by
  obtain ⟨_,_,path⟩ := (exactSearch l r xs).mp h
  obtain ⟨z,hz⟩ := runs path
  exact ⟨z,hz,projection z⟩

def retry : List Obs := [⟨5,3,.cas 3 1 true⟩,⟨5,1,.swap 2⟩,⟨5,2,.cas 2 1 true⟩,⟨5,1,.swap 0⟩]
def lastLoad (xs : List Input) := xs.filterMap fun i =>
  match i.2.2 with
  | .load id => some id
  | _ => none

theorem ambiguity :
    (expand empty 1 (retry ++ [⟨6,1,.load⟩])).map lastLoad = [[1],[3]] ∧
    (reconstruct retry [⟨6,0,.load⟩,⟨6,1,.load⟩]).isEmpty = true := by
  decide +kernel

#print axioms exactSources
#print axioms runs
#print axioms allMerges
#print axioms onlyMerges
#print axioms exactSearch
#print axioms accepted
#print axioms ambiguity
end Sources531
