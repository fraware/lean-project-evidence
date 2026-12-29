"""Generate three single-edit negative controls from the passing seed proof."""
from pathlib import Path

source = Path("Expanded536.lean").read_text()
cases = {
    "Target": ("invoke NativeRustcVmX64.Vm.Memset.entryLabel", "invoke NativeRustcVmX64.Vm.Memcpy.entryLabel"),
    "Return": ("(k+b2Offset+b2.length)", "(k+b2Offset+b2.length+1)"),
    "Stack": ("rspOf m + 8#64 ∧ SeedPost m u.data", "rspOf m + 16#64 ∧ SeedPost m u.data"),
}
for name, (old, new) in cases.items():
    if source.count(old) != 1:
        raise ValueError(f"{name} anchor changed")
    Path(f"Bad{name}536.lean").write_text(source.replace(old, new))

# Preserve the count while transposing the last two transitions.
for name, module, old, new in [
    ("Order", "Expanded536", "(execute536 k a bytes m ++ return536 k)",
     "(return536 k ++ execute536 k a bytes m)"),
    ("Execution", "Generated536", "invoke NativeRustcVmX64.Vm.VerifyExecution.entryLabel",
     "invoke NativeRustcVmX64.Vm.Seed.entryLabel"),
    ("Verdict", "Outer536", "Fin a m0 (if Model.verify words pub bytes then 1 else 0)",
     "Fin a m0 (if Model.verify words pub bytes then 0 else 1)"),
]:
    source = Path(f"{module}.lean").read_text()
    if source.count(old) != 1:
        raise ValueError(f"{name} anchor changed")
    Path(f"Bad{name}536.lean").write_text(source.replace(old, new))
