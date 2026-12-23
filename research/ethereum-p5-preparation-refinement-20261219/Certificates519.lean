import Simulation519
namespace P519
open P516 P517 P518

def pair (w r : Nat) (q : Option Nat) (mo : List Rmw) (a b : List Action) : Graph :=
  ⟨w,q,r,mo,fun i => if i = 1 then a else if i = 2 then b else []⟩

def checkPair (g : Graph) : Bool :=
  boundary g && aligned g 1 && aligned g 2 &&
  g.mo.all (fun a => a.tid == 1 || a.tid == 2)

theorem certify {w r : Nat} {q : Option Nat} {mo : List Rmw} {a b : List Action}
    (h : checkPair (pair w r q mo a b) = true) : Valid (pair w r q mo a b) := by
  let g := pair w r q mo a b
  change checkPair g = true at h
  simp only [checkPair,Bool.and_eq_true_iff,List.all_eq_true] at h
  refine ⟨h.1.1.1,?_⟩
  intro u
  by_cases e : u = 1
  · subst u
    exact h.1.1.2
  by_cases k : u = 2
  · subst u
    exact h.1.2
  have empty : thread u g.mo = [] := by
    cases eq : thread u g.mo with
    | nil => rfl
    | cons x xs =>
      have mem : x ∈ thread u g.mo := by rw [eq]; exact List.mem_cons_self
      obtain ⟨hx,tid⟩ := List.mem_filter.mp mem
      have two := h.2 x hx
      simp at tid two
      omega
  have noneHere : g.events u = [] := by simp [g,pair,e,k]
  change aligned g u = true
  simp [aligned,empty,noneHere,mods,legal]

theorem reject {g : Graph} (h : (boundary g && aligned g 1 && aligned g 2) = false) :
    ¬ Valid g := by
  intro v
  rw [v.1,v.2 1,v.2 2] at h
  contradiction

#print axioms certify
#print axioms reject
end P519
