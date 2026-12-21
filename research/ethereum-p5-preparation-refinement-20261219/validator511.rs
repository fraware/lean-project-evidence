// Independent witness for a single call to the original collection loop.
// Sort individual occurrences by (key, position), then scan adjacent keys.
fn check_groups_511(block: &[u64], rows: &[(u64, alloc::vec::Vec<u64>)], sorted: bool) -> bool {
    use alloc::vec::Vec;
    if block.len() > 8192 { return false; }
    let mut occurrences: Vec<_> = (0..block.len())
        .filter_map(|i| (block[i] > 0).then_some((block[i], i as u64)))
        .collect();
    occurrences.sort_unstable();
    let mut expected: Vec<(u64, Vec<u64>)> = Vec::new();
    for (word, pos) in occurrences {
        if let Some((key, offsets)) = expected.last_mut() {
            if *key == word {
                offsets.push(pos);
                continue;
            }
        }
        expected.push((word, alloc::vec![pos]));
    }
    if sorted {
        expected.sort_unstable_by_key(|(k, v)| (v.len(), *k));
    }
    rows == expected.as_slice()
}
