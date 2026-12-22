include!("split515.rs");
use std::collections::BTreeMap;
use std::io::{self, Write};

fn main() -> io::Result<()> {
    let mut out = io::BufWriter::new(io::stdout().lock());
    let mut promoted = Vec::new();
    for i in 0..=CAPACITY {
        let (p, side) = splitpoint(i);
        let post = match side {
            LeftOrRight::Left(j) => { assert_eq!(j,i); assert!(i <= p); p+1 }
            LeftOrRight::Right(j) => { assert_eq!(p+1+j,i); p }
        };
        promoted.push(post);
    }
    std::fs::write("SplitData515.lean",
        format!("def promoted515 : List Nat := {promoted:?}\n"))?;
    for mode in 0..4 {
        let mut map = BTreeMap::<u64, Vec<u64>>::new();
        for i in 0..512_u64 {
            let k = match mode {
                0 => i+1, 1 => 512-i, 2 => (i*197)%512+1, _ => (i*53)%173,
            };
            if k != 0 { map.entry(k).or_default().push(i); }
            for (key,positions) in &map { write!(out,"{key}{positions:?}")?; }
            writeln!(out)?;
        }
    }
    out.flush()
}
