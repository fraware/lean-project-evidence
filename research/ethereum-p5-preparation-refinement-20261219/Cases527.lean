import Publication527
namespace P527.Examples
open P520 P521 P522
set_option maxRecDepth 8192
set_option maxHeartbeats 8000000

def tag (n t : Nat) (src : Nat := 0) : Row := ⟨n,t,src,0,0,0,0,0,0⟩
def load (t src v : Nat) : Row := ⟨0,t,src,v,0,0,0,1,0⟩
def claim (t src v : Nat) : Row := ⟨2,t,src,v,v,1,src+1,1,1⟩
def release (t src v : Nat) : Row := ⟨3,t,src,1,0,v,src+1,2,0⟩
def prefixRows (t src v : Nat) :=
  [claim t src v,load t src v,load t src v,load t src v,tag 6 t]
def prior := release 7 1 2 :: prefixRows 7 0 3
def successRows := release 7 3 0 :: tag 4 7 :: (prefixRows 7 2 2 ++ prior)
def readerRows := load 19 4 0 :: tag 6 19 :: successRows
def rows := tag 6 21 :: readerRows
def useRow := tag 5 19 4

theorem positive :
    check false useRow rows = true ∧
    marks (useRow :: rows) = [⟨11,7⟩] ∧
    check true useRow (load 19 4 0 :: rows) = true := by
  decide +kernel

theorem negative :
    check false (tag 5 19 2) rows = false ∧
    check false (tag 5 21 4) rows = false ∧
    check false useRow (load 19 2 0 :: tag 6 19 :: successRows) = false ∧
    check false useRow ({load 19 4 0 with ord := 0} :: tag 6 19 :: successRows) = false ∧
    check false useRow (load 19 4 0 :: tag 6 19 :: release 7 3 0 ::
      tag 4 7 :: tag 4 7 :: (prefixRows 7 2 2 ++ prior)) = false := by
  decide +kernel

#print axioms positive
#print axioms negative
end P527.Examples
