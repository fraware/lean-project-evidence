// Appended only to the disposable research checkout; the private production
// predicate body is byte-for-byte unchanged. No unsafe API or raw-pointer use.
#[inline(never)]
pub fn research_raw_admission(words: &[u64]) -> bool {
    is_valid_encoding_of_a_leanisa_program(words)
}
