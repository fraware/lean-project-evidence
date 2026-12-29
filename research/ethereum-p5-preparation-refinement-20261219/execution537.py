"""Generate a checkpoint-preserving specialization of pinned leanVM proofs."""
from pathlib import Path
import re

top = Path("NativeRustcVmX64/Top")
ns = "NativeRustcVmX64.Top.VerifyExecution"
def source(name):
    return (top / (name + ".lean")).read_text()

def once(s, old, new):
    if s.count(old) != 1:
        raise ValueError(f"{old!r} count {s.count(old)}")
    return s.replace(old, new)

print("""import NativeRustcVmX64.Top.Assembly
import NativeVm.Equiv.Stack
import NativeVm.Equiv.LayoutBuild
set_option linter.concreteInstances false
set_option maxHeartbeats 16000000
set_option maxRecDepth 16384
namespace NativeRustcVmX64.Top.VerifyExecution
open NativeRustcX64 NativeRustcX64.Sym NativeRustcVmX64.Vm.VerifyExecution NativeRustcVmX64.Transcript
open NativeRustcVmX64.Top NativeRustcVm.Transcript NativeVm.Model
open NativeRustcVm (Region)
variable [Host] {k : Nat}

def readOnly537 (ds : List Directive) : Bool :=
  (List.range (ds.length+1)).all fun i =>
    match exec (ds.take i) bodyS with
    | some (t,x) => t.mem.isEmpty && (match x with | .call _ => false | _ => true)
    | none => false

omit [Host] in
theorem readTests537 :
    [b3,b5,b7,b9,b11,b13,b15].all readOnly537 = true := by decide +kernel

def cuts537 (m : MachineData) (ds : List Directive) (u : MachineState) (p : Nat) : Prop :=
  ∀ i, i ≤ ds.length → ∃ t x, exec (ds.take i) bodyS = some (t,x) ∧
    Eventually (step1 Host.exe) (fun v =>
      PcOk (frameEnv m u.data 128 [] (fun _ ↦ 0) 0) x (Host.addrOf (p+(ds.take i).length)) v ∧
      v.data.dmem = u.data.dmem) u

theorem prefixes537 {a : Region} {m : MachineData} {u : MachineState}
    {ds : List Directive} {p : Nat} (geo : Geo a m) (inv : At m u.data)
    (pc : u.pc = Host.addrOf p) (place : ds.IsInfixAt Host.prog p)
    (mem : ds ∈ [b3,b5,b7,b9,b11,b13,b15]) : cuts537 m ds u p := by
  intro i hi
  have check := List.all_eq_true.mp (List.all_eq_true.mp readTests537 ds mem) i
    (List.mem_range.mpr (Nat.lt_succ_of_le hi))
  have sub : (ds.take i ++ ds.drop i).IsInfixAt Host.prog p := by
    rw [List.take_append_drop]; exact place
  obtain ⟨wf,hm⟩ := inv.env geo (ret := 0)
  cases eq : exec (ds.take i) bodyS with
  | none => simp [eq] at check
  | some z =>
    obtain ⟨t,x⟩ := z
    simp only [eq,Bool.and_eq_true,List.isEmpty_iff] at check
    refine ⟨t,x,rfl,exec_at sub.append.1 eq wf ?_ pc hm ?_⟩
    · intro l hx
      subst x
      exact False.elim (Bool.false_ne_true check.2)
    · intro v matchV pcV
      exact .done _ ⟨pcV,matchV.dmem_eq wf check.1⟩

def tests537 (k : Nat) (a : Region) (m : MachineData) (r : Option (Unit × TState)) :
    List (Nat × List Directive) → MachineState → Prop
  | [] => Done a m r
  | (j,ds) :: rest => fun u =>
    u.pc = Host.addrOf (k+j) ∧ At m u.data ∧
    cuts537 m ds u (k+j) ∧ ∃ ok, OkAl u.data ok ∧ Eventually (step1 Host.exe) (fun v =>
      At m v.data ∧ v.data.dmem = u.data.dmem ∧
      ((ok = false ∧ v.pc = Host.addrOf (k+b24Offset) ∧ r = none ∧
        Eventually (step1 Host.exe) (Done a m none) v) ∨
       (ok = true ∧ v.pc = Host.addrOf (k+j+ds.length) ∧
        Eventually (step1 Host.exe) (tests537 k a m r rest) v))) u

abbrev suffix537 (k : Nat) (xs : List (Nat × List Directive)) (a : Region) (m : MachineData)
    (r : Option (Unit × TState)) := tests537 k a m r xs

def first537 (k : Nat) (xs : List (Nat × List Directive)) (ok : Bool) (a : Region)
    (m : MachineData) (r : Option (Unit × TState)) (u : MachineState) : Prop :=
  At m u.data ∧
  ((ok = false ∧ u.pc = Host.addrOf (k+b24Offset) ∧ r = none ∧
    Eventually (step1 Host.exe) (Done a m none) u) ∨
   (ok = true ∧ u.pc = Host.addrOf (k+b2Offset) ∧
    Eventually (step1 Host.exe) (tests537 k a m r xs) u))

theorem eraseTests537 {a : Region} {m : MachineData} {r : Option (Unit × TState)}
    {xs : List (Nat × List Directive)} {u : MachineState}
    (h : Eventually (step1 Host.exe) (tests537 k a m r xs) u) :
    Eventually (step1 Host.exe) (Done a m r) u := by
  induction xs generalizing u with
  | nil => exact h
  | cons pair rest ih =>
    obtain ⟨j,len⟩ := pair
    refine Eventually.bind h fun v hv => ?_
    rw [tests537] at hv
    obtain ⟨_,_,_,_,_,afterTest⟩ := hv
    refine Eventually.bind afterTest fun w hw => ?_
    rcases hw.2.2 with ⟨_,_,eq,ret⟩ | ⟨_,_,next⟩
    · rw [eq]; exact ret
    · exact ih next

theorem eraseFirst537 {a : Region} {m : MachineData} {r : Option (Unit × TState)}
    {xs : List (Nat × List Directive)} {u : MachineState} {ok : Bool}
    (h : Eventually (step1 Host.exe) (first537 k xs ok a m r) u) :
    Eventually (step1 Host.exe) (Done a m r) u := by
  refine Eventually.bind h fun v hv => ?_
  rcases hv.2 with ⟨_,_,eq,ret⟩ | ⟨_,_,next⟩
  · rw [eq]; exact ret
  · exact eraseTests537 next
""")
flow = source("VerifyExecution/Flow")
sig = flow[flow.index("theorem branch ("):].split(" :=\n  branchAt")[0]
sig = sig.replace("theorem branch ", "theorem branch537 {rest : List (Nat × List Directive)} ")
sig = sig.replace("(Done a m0 R) st'", "(tests537 k a m0 R rest) st'")
sig = once(sig, "(Done a m0 R) st", "(tests537 k a m0 R ((j,b)::rest)) st")
body = flow[flow.index("theorem branchAt "):].split(" := by\n",1)[1].split("/--")[0]
body = once(body, "    rw [hnone rfl]", """    refine .done _ ⟨h',hd,Or.inl ⟨rfl,hpc'.trans (lbl_13 hp),hnone rfl,?_⟩⟩""")
body = once(body, "    exact cont st' rfl h' hd hkr hpc'", """    exact .done _ ⟨h',hd,Or.inr ⟨rfl,hpc',cont st' rfl h' hd hkr hpc'⟩⟩""")
print(sig + """ := by
  have hx := (exit_test b hb).1
  have hk := (exit_test b hb).2
  rw [tests537]
  refine .done _ ⟨hpc,h,prefixes537 g h hpc (infix_of hin hne hp) hb,ok,hok,?_⟩""")
print(body)
print("end " + ns)

def sites(i):
    return "[" + ",".join(f"(b{j}Offset,b{j})" for j in range(i,16,2)) + "]"

def rename(s):
    return re.sub(r"\b(call(?:Bus|Ood|Commit|Public|Claims|Tables|Keccak)|TablesCont|KeccakCont|readSizes)\b",r"\g<1>537",s)

for name, indices in dict(Bus=[9,7],Commit=[5,3],Public=[15,13],Claims=[11],
                          Tables=[9],Keccak=[15],Start=[3,1]).items():
    raw = source("VerifyExecution/"+name)
    s = raw[raw.index("namespace "+ns):].replace("public section","section").replace("@[expose] ","")
    if name == "Start":
        s = s[:s.index("/-- The public input")] + s[s.index("private theorem wordsAt_pubE"):]
        s = once(s,"| none => exact fail hp g h3 (hpc3.trans (lbl_13 hp))",
                 "| none => exact .done _ ⟨h3,Or.inl ⟨rfl,hpc3.trans (lbl_13 hp),rfl,fail hp g h3 (hpc3.trans (lbl_13 hp))⟩⟩")
        s = once(s,"    exact cont g h3", "    refine .done _ ⟨h3,Or.inr ⟨rfl,hpc,?_⟩⟩\n    exact cont g h3")
    for j in indices:
        if j==1:
            replacement = "first537 k "+sites(3)+" ((readAnnouncedSizes (progOf m0 (reg m0 .rsi) (reg m0 .rdx)).len.toNat).run s).isSome a m0"
        else:
            replacement = "suffix537 k "+sites(j)+" a m0"
        s = s.replace("Done a m0",replacement,1)
        s = s.replace(f"refine branch hp g b{j}_in_code",f"refine branch537 (rest := {sites(j+2)}) hp g b{j}_in_code")
    assert "Done a m0" not in s and "refine branch hp" not in s
    print(rename(s))

src = source("VerifyExecution")
s = src[src.index("namespace "+ns):].replace("public section","section")
s = s[:s.index("  · intro st h\n")]
s = s.replace("theorem verifyExecution_spec", "theorem explore537")
s = s[:s.index("    Spec (Labels.label NativeRustcVmX64.Vm.VerifyExecution.entryLabel)")] + """
    ∀ m0, VerifyExecutionPre a s m0 →
    Eventually (step1 Host.exe) (first537 k """+sites(3)+"""
      ((readAnnouncedSizes (progOf m0 (reg m0 .rsi) (reg m0 .rdx)).len.toNat).run s).isSome
      a m0 ((verifyExecution (progOf m0 (reg m0 .rsi) (reg m0 .rdx)) (pubE m0)).run s))
      ⟨m0, Labels.label NativeRustcVmX64.Vm.VerifyExecution.entryLabel⟩ := by
""" + s[s.index("  intro m0 hpre"):]
s = once(s,"refine Eventually.mono (readSizes hp hras hpre ?_) ?_","refine readSizes hp hras hpre ?_")
print(rename(s))
print("""end
open NativeRustcVmX64.Placement VmAsm.Statement.X64
theorem placed537 [Host] (hp : AllPlaced) :
    ∃ k, Placed code k ∧ ∀ (a : Region) (s : TState) (m0 : MachineData), VerifyExecutionPre a s m0 →
    Eventually (step1 Host.exe) (first537 k """+sites(3)+"""
      ((readAnnouncedSizes (progOf m0 (reg m0 .rsi) (reg m0 .rdx)).len.toNat).run s).isSome
      a m0 ((verifyExecution (progOf m0 (reg m0 .rsi) (reg m0 .rdx)) (pubE m0)).run s))
      ⟨m0, Labels.label NativeRustcVmX64.Vm.VerifyExecution.entryLabel⟩ := by
  refine ⟨_,placed_VerifyExecution hp,?_⟩
  exact explore537 (placed_VerifyExecution hp)""")
calls = source("Assembly/VerifyExecution").split("verifyExecution_spec (placed_VerifyExecution hP) ")[1].split("\n\nend")[0]
print("    "+calls.replace("hP","hp").replace("(","(Assembly."))
print("""
theorem recover537 [Host] (hp : AllPlaced) (a : Region) (s : TState) :
    Spec (Labels.label NativeRustcVmX64.Vm.VerifyExecution.entryLabel)
      (VerifyExecutionPre a s) (VerifyExecutionPost a s) := by
  obtain ⟨_,_,path⟩ := placed537 hp
  intro m0 hpre
  refine Eventually.mono (eraseFirst537 (path a s m0 hpre)) ?_
"""+src[src.index("  · intro st h\n"):].split("\nend")[0])
print("""#print axioms prefixes537
#print axioms branch537
#print axioms eraseTests537
#print axioms eraseFirst537
#print axioms explore537
#print axioms placed537
#print axioms recover537
end NativeRustcVmX64.Top.VerifyExecution""")
