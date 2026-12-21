include!("stages.rs");

fn main() {
    let mut domain: Vec<u64> = (0..256).collect();
    for x in [1u64 << 16, 1u64 << 32, 1u64 << 63] {
        domain.extend([x - 1, x, x + 1]);
    }
    domain.push(u64::MAX);
    let mut pairs = 0;
    for &a in &domain {
        for &b in &domain {
            let groups = collect(&[a, b]);
            assert!(valid(&groups, a, b));
            let out = emit(&groups);
            assert_eq!(out, contract(a, b));
            let original = native_vm::prepare(&[a, b]);
            assert_eq!(original[4], 2);
            assert_eq!(&original[5..], &out.data[..out.used]);
            pairs += 1;
        }
    }
    assert_eq!(pairs, 70756);
    println!("adapter and pinned native_vm matched {pairs} payloads");
}
