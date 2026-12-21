from pathlib import Path
import sys
from group_tests import extract

source = Path(sys.argv[1]).read_text()
loop, sort = extract(source)
here = Path(__file__).parent
root = Path("semantic")
(root / "src").mkdir(parents=True)
(root / "Cargo.toml").write_text("""[package]
name = "semantic"
version = "0.1.0"
edition = "2024"
[dependencies]
native_vm = { package = "leanvm-native-vm", path = "../upstream/formal/Bridge/rustc_vm/vm" }
[workspace]
""")
rs = (here / "semantic513.rs.in").read_text().replace("@LOOP@", loop).replace("@SORT@", sort)
(root / "src/main.rs").write_text(rs)
