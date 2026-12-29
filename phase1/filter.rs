#[no_mangle]
pub extern "C" fn matches(tag: u32, query: u32) -> bool {
    tag == query
}
