import Bridge.Elf.X64.Spec.Got
namespace NativeRustcX64.Frame532
set_option maxHeartbeats 6000000
set_option maxRecDepth 8192

local instance (p : BitVec 64) (n : Nat) : Decidable (NoWrap p n) := by
  unfold NoWrap
  infer_instance

local instance (p : BitVec 64) (n : Nat) (q : BitVec 64) (k : Nat) :
    Decidable (Apart p n q k) := by
  unfold Apart
  infer_instance


namespace Entry0
def callers : List (BitVec 64 × Nat) := [(140736745957656#64,80),
   (140736731307520#64,189840),
   (140737182171136#64,8171680),
   (140736818311680#64,801568)]
def tables : List (BitVec 64 × Nat) := [(140737331640312#64,24),
   (140737331640336#64,24),
   (140737331640360#64,2304),
   (140737331642664#64,1728),
   (140737331644392#64,128),
   (140737331644520#64,192),
   (140737331644712#64,24),
   (140737331644736#64,128),
   (140737331644864#64,100),
   (140737331644968#64,2544),
   (140737331647512#64,240),
   (140737331647752#64,4896),
   (140737331652648#64,880),
   (140737331653528#64,880),
   (140737331654408#64,784),
   (140737331655192#64,193),
   (140737331655392#64,2880),
   (140737331658272#64,480),
   (140737331658752#64,11536),
   (140737331670288#64,35040),
   (140737331705328#64,210),
   (140737331705538#64,210)]
def areas := callers ++ tables

theorem separation :
    (∀ a ∈ areas, NoWrap a.1 a.2 ∧ Apart a.1 a.2 140736745938856#64 18776) ∧
    (∀ a ∈ callers, ∀ b ∈ tables, Apart a.1 a.2 b.1 b.2) := by
  decide +kernel

-- Mapping and the bindings from the observed process into Kraken are explicit.
def Realizes : Prop :=
  ∀ [Labels] (m : MachineData),
    rspOf m = 140736745957624#64 →
    Mapped m.dmem 140736745938856#64 18776 →
    gotAddr "memcpy" = 140737340916768#64 → gotAddr "memset" = 140737340916760#64 →
    (Labels.label "memcpy").toBitVec = 140737333456000#64 →
    (Labels.label "memset").toBitVec = 140737333456096#64 →
    BytesAt m.dmem 140737340916768#64 [128, 108, 196, 246, 255, 127, 0, 0] →
    BytesAt m.dmem 140737340916760#64 [224, 108, 196, 246, 255, 127, 0, 0] →
    StackOk m 18768 ∧ GotAt m 18768 areas ["memcpy","memset"]

theorem realize : Realizes := by
  intro labels m rsp map pc ps lc ls bc bs
  constructor
  · rw [StackOk,rsp]
    exact ⟨by decide +kernel,by decide +kernel,map⟩
  · constructor
    · intro l hl
      simp only [List.mem_cons,List.not_mem_nil,or_false] at hl
      rcases hl with rfl | rfl
      · rw [pc,lc,rsp]
        refine ⟨bc,?_,?_,?_⟩
        · unfold NoWrap; decide +kernel
        · unfold Apart; decide +kernel
        · decide +kernel
      · rw [ps,ls,rsp]
        refine ⟨bs,?_,?_,?_⟩
        · unfold NoWrap; decide +kernel
        · unfold Apart; decide +kernel
        · decide +kernel
    · apply List.pairwise_cons.mpr
      refine ⟨?_,by simp⟩
      intro l hl
      have eq : l = "memset" := by simpa using hl
      subst l
      rw [pc,ps]
      decide +kernel

#print axioms separation
#print axioms realize
end Entry0

namespace Entry1
def callers : List (BitVec 64 × Nat) := [(140736745957656#64,80),
   (140736731307520#64,189840),
   (140737182171136#64,8171680),
   (140736731560256#64,801568)]
def tables : List (BitVec 64 × Nat) := [(140737331640312#64,24),
   (140737331640336#64,24),
   (140737331640360#64,2304),
   (140737331642664#64,1728),
   (140737331644392#64,128),
   (140737331644520#64,192),
   (140737331644712#64,24),
   (140737331644736#64,128),
   (140737331644864#64,100),
   (140737331644968#64,2544),
   (140737331647512#64,240),
   (140737331647752#64,4896),
   (140737331652648#64,880),
   (140737331653528#64,880),
   (140737331654408#64,784),
   (140737331655192#64,193),
   (140737331655392#64,2880),
   (140737331658272#64,480),
   (140737331658752#64,11536),
   (140737331670288#64,35040),
   (140737331705328#64,210),
   (140737331705538#64,210)]
def areas := callers ++ tables

theorem separation :
    (∀ a ∈ areas, NoWrap a.1 a.2 ∧ Apart a.1 a.2 140736745938856#64 18776) ∧
    (∀ a ∈ callers, ∀ b ∈ tables, Apart a.1 a.2 b.1 b.2) := by
  decide +kernel

-- Mapping and the bindings from the observed process into Kraken are explicit.
def Realizes : Prop :=
  ∀ [Labels] (m : MachineData),
    rspOf m = 140736745957624#64 →
    Mapped m.dmem 140736745938856#64 18776 →
    gotAddr "memcpy" = 140737340916768#64 → gotAddr "memset" = 140737340916760#64 →
    (Labels.label "memcpy").toBitVec = 140737333456000#64 →
    (Labels.label "memset").toBitVec = 140737333456096#64 →
    BytesAt m.dmem 140737340916768#64 [128, 108, 196, 246, 255, 127, 0, 0] →
    BytesAt m.dmem 140737340916760#64 [224, 108, 196, 246, 255, 127, 0, 0] →
    StackOk m 18768 ∧ GotAt m 18768 areas ["memcpy","memset"]

theorem realize : Realizes := by
  intro labels m rsp map pc ps lc ls bc bs
  constructor
  · rw [StackOk,rsp]
    exact ⟨by decide +kernel,by decide +kernel,map⟩
  · constructor
    · intro l hl
      simp only [List.mem_cons,List.not_mem_nil,or_false] at hl
      rcases hl with rfl | rfl
      · rw [pc,lc,rsp]
        refine ⟨bc,?_,?_,?_⟩
        · unfold NoWrap; decide +kernel
        · unfold Apart; decide +kernel
        · decide +kernel
      · rw [ps,ls,rsp]
        refine ⟨bs,?_,?_,?_⟩
        · unfold NoWrap; decide +kernel
        · unfold Apart; decide +kernel
        · decide +kernel
    · apply List.pairwise_cons.mpr
      refine ⟨?_,by simp⟩
      intro l hl
      have eq : l = "memset" := by simpa using hl
      subst l
      rw [pc,ps]
      decide +kernel

#print axioms separation
#print axioms realize
end Entry1
end NativeRustcX64.Frame532
