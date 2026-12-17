use std::hint::black_box;
use verifier::research_raw_admission;
fn row_valid(row: &[u64;16]) -> bool {
    if row[..3] != [0;3] { return false; }
    match row[3] {
        1 | 2 | 16 => row[7..].iter().all(|&x| x == 0),
        4 => row[8..].iter().all(|&x| x == 0),
        8 => matches!((row[7],row[8]),(0,0)|(1,0)|(0,1)) && row[9..].iter().all(|&x| x==0),
        32 => {
            let w=row[14];
            let modes=(3..13).filter(|&b| w & (1u64<<b)!=0).count();
            row[15]==0 && w<8192 && modes==1 && (w&2==0 || w&8!=0) && (w&4==0 || w&1==0)
        },
        _ => false
    }
}
fn oracle(words: &[u64]) -> bool {
    let n=words.len()/16;
    if n==0 || n>1<<30 || words.len()!=16*n || n.count_ones()!=1 {return false;}
    (0..n).all(|pc| row_valid(&std::array::from_fn(|s| words[s*n+pc])))
}
fn main() {
    let mut tests=0;
    let mut accepted=0;
    let mut check=|w:&[u64]| {
        let expected=oracle(w);
        assert_eq!(research_raw_admission(black_box(w)),expected,"len={}",w.len());
        tests+=1;
        accepted+=usize::from(expected);
    };
    for len in 0..=1024 { check(&vec![0;len]); }
    for k in 0..=10 {
        let n=1usize<<k;
        let mut words=vec![0;16*n];
        for pc in 0..n {
            words[3*n+pc]=1<<(pc%6);
            if pc%6==5 { words[14*n+pc]=8; }
        }
        check(&words);
        for pc in 0..n {
            for s in 0..16 {
                let i=s*n+pc;
                let old=words[i];
                words[i]=u64::MAX;
                check(&words);
                words[i]=old;
            }
        }
        check(&words[..words.len()-1]);
        words.push(0);
        check(&words);
    }
    println!("PASS: raw admission calls {tests}, accepted {accepted}");
}
