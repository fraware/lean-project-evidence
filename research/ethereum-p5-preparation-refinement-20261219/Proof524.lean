import Program524
namespace P524
open P520 P523
set_option maxRecDepth 32768
set_option maxHeartbeats 64000000

def emptyBank : Bank := fun _ => none

def start (d : Bool) (a b c : Nat) :=
  exec (program d) {} {a := a, b := b, c := c} 128 (program d 0) {rows := [mark 6]}

def turn (d : Bool) (y m p : Nat) (won : Bool) :=
  exec (program d) {} {reply := y, mode := m, prior := p, won := won}
    128 (program d 101) headerState

def starts (d : Bool) :=
  words.all fun a => words.all fun b => words.all fun c =>
    decide ((start d a b c).eval emptyBank = some (entry d a b c))

def turns (d : Bool) :=
  words.all fun x => words.all fun y => [0,1,2].all fun m =>
    [1,5].all fun p => [true,false].all fun won =>
      decide ((turn d y m p won).eval (header x) = iteration d x y m p won)

#eval [starts false,starts true,turns false,turns true]
theorem startCheck (d : Bool) : starts d = true := by cases d <;> decide +kernel
theorem turnCheck (d : Bool) : turns d = true := by cases d <;> decide +kernel

end P524
