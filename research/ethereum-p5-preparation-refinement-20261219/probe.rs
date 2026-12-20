use std::io::{self, BufRead};

fn main() -> io::Result<()> {
    for line in io::stdin().lock().lines() {
        let words = line?
            .split_ascii_whitespace()
            .map(str::parse::<u64>)
            .collect::<Result<Vec<_>, _>>()
            .map_err(|e| io::Error::new(io::ErrorKind::InvalidData, e))?;
        let prepared = native_vm::prepare(&words);
        println!("{}", prepared.iter().map(u64::to_string).collect::<Vec<_>>().join(" "));
    }
    Ok(())
}
