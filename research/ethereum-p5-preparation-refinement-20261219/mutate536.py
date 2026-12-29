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
