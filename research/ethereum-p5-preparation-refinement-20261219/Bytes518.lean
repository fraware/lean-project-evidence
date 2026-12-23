import Slots517
namespace P518
open P517

-- The zero-information case is uninitialized storage. An initialized
-- byte can also carry a pointer-origin fragment. No integer cast creates one.
structure Fragment where
  generation : Nat
  lane : Nat
abbrev Cell := Option (UInt8 × Option Fragment)
abbrev Image := Nat → Cell
abbrev Slot (w : Nat) := Fin w → Cell

structure Block where
  generation : Nat
  base : Nat
  size : Nat
  live : Bool
  readable : Bool
  exclusive : Bool
  data : Image

structure Ptr where
  generation : Nat
  offset : Nat

def Within (b : Block) (p : Ptr) (n align : Nat) :=
  b.live = true ∧ p.generation = b.generation ∧ p.offset + n ≤ b.size ∧
  0 < align ∧ (b.base + p.offset) % align = 0

def Permit (src dst : Block) (s d : Ptr) (n align : Nat) (disjoint : Bool) :=
  Within src s n align ∧ Within dst d n align ∧ src.readable = true ∧
  dst.exclusive = true ∧ (src.generation = dst.generation → src = dst) ∧
  (disjoint = true → src.generation ≠ dst.generation ∨
    s.offset + n ≤ d.offset ∨ d.offset + n ≤ s.offset)

-- The source is always the pre-state. Offsets are relative to the
-- respective allocation, including when both point into the same one.
def copyBytes (a b : Image) (s d n p : Nat) : Cell :=
  if d ≤ p ∧ p < d+n then a (s+(p-d)) else b p

def commit (src dst : Block) (s d : Ptr) (n align : Nat) (distinct : Bool)
    (_ : Permit src dst s d n align distinct) : Block :=
  {dst with data := copyBytes src.data dst.data s.offset d.offset n}

theorem frame {src dst s d n align distinct} (h : Permit src dst s d n align distinct)
    (p : Nat) (outside : p < d.offset ∨ d.offset + n ≤ p) :
    (commit src dst s d n align distinct h).data p = dst.data p := by
  simp only [commit,copyBytes]
  split <;> first | rfl | omega

theorem bitwise {src dst s d n align distinct} (h : Permit src dst s d n align distinct)
    (k : Nat) (hk : k < n) :
    (commit src dst s d n align distinct h).data (d.offset+k) = src.data (s.offset+k) := by
  simp [commit,copyBytes,hk]

def slots (w : Nat) (a : Image) (i : Nat) : Slot w := fun k => a (i*w+k.val)

theorem before {w i j : Nat} (k : Fin w) :
    i*w ≤ j*w + k.val ↔ i ≤ j := by
  constructor
  · intro h
    by_contra hn
    have e := Nat.mul_le_mul_right w (show j+1 ≤ i by omega)
    rw [Nat.succ_mul] at e
    omega
  · intro h
    have := Nat.mul_le_mul_right w h
    omega

-- Element-level law for an arbitrary byte width. This is the common
-- refinement point for ptr::copy and ptr::copy_nonoverlapping.
theorem transfer (w : Nat) (a b : Image) (s d n j : Nat) :
    slots w (copyBytes a b (s*w) (d*w) (n*w)) j =
      if d ≤ j ∧ j < d+n then slots w a (s+(j-d)) else slots w b j := by
  funext k
  unfold slots copyBytes
  have lo := before (i := d) (j := j) k
  have hi := before (i := d+n) (j := j) k
  rw [Nat.add_mul] at hi
  split_ifs with h g g
  · rw [Nat.add_mul,Nat.sub_mul]
    have := Nat.mul_le_mul_right w g.1
    exact congrArg a (by omega)
  · omega
  · omega
  · rfl

theorem overlap (w : Nat) (a : Image) {i n : Nat} (hi : i ≤ n) :
    slots w (copyBytes a a (i*w) ((i+1)*w) ((n-i)*w)) =
      moveRight (slots w a) n i := by
  funext j
  rw [transfer]
  unfold moveRight
  split_ifs <;> first | rfl | omega | exact congrArg (slots w a) (by omega)

theorem disjointCopy (w : Nat) (a b : Image) {s n : Nat} (hs : s ≤ n) :
    slots w (copyBytes a b (s*w) (0*w) ((n-s)*w)) =
      moveSuffix (slots w a) (slots w b) n s := by
  funext j
  rw [transfer]
  unfold moveSuffix
  split_ifs <;> first | rfl | omega

theorem insertOwners {b : Block} {n i w align : Nat} (hi : i ≤ n)
    (ok : Permit b b ⟨b.generation,i*w⟩ ⟨b.generation,(i+1)*w⟩ ((n-i)*w) align false)
    (v : Slot w) (live : Unique (slots w b.data) n)
    (fresh : ∀ j, j < n → slots w b.data j ≠ v) :
    Unique (fun j => if j = i then v else slots w (commit b b _ _ _ _ _ ok).data j) (n+1) := by
  change Unique (fun j => if j = i then v else
    slots w (copyBytes b.data b.data (i*w) ((i+1)*w) ((n-i)*w)) j) (n+1)
  rw [overlap w b.data hi]
  exact uniqueShift hi live fresh

#print axioms frame
#print axioms bitwise
#print axioms before
#print axioms transfer
#print axioms overlap
#print axioms disjointCopy
#print axioms insertOwners
end P518
