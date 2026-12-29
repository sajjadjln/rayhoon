//! Run with cargo run --release --example search. Use the same C ABI as AppKit.
use rayhoon_core::{ray_add, ray_free, ray_new, ray_search};
use std::{ffi::CString, hint::black_box, time::Instant};

fn main() {
    let names = [
        "Calendar",
        "Calculator",
        "Visual Studio Code",
        "System Settings",
        "Café",
        "کتاب خانه",
        "Notes",
        "Safari",
        "工具箱",
        "QuickTime Player",
        "Mail",
        "Reminders",
    ];
    let queries = [
        "c",
        "ca",
        "cal",
        "caln",
        "calnedar",
        "s",
        "sa",
        "safa",
        "notes",
        "x",
        "qzz",
        "vsc",
        "cafe\u{301}",
        "كتاب",
        "工",
        "calnedar 12",
        "focus",
        "100*4",
        "alias",
        "zzzzzz",
    ]
    .map(|q| CString::new(q).unwrap());
    for size in [150, 10000, 100000] {
        let catalog = ray_new();
        let start = Instant::now();
        for i in 0..size {
            let name = CString::new(format!("{} {i}", names[i % names.len()])).unwrap();
            let alias = if i == 2 { c"alias" } else { c"" };
            unsafe { ray_add(catalog, name.as_ptr(), alias.as_ptr()) };
        }
        let build = start.elapsed().as_secs_f64() * 1e3;
        let mut times = Vec::new();
        let mut ids = [0; 32];
        let mut checksum = 0usize;
        for q in queries
            .iter()
            .cycle()
            .take(if size == 100000 { 400 } else { 4000 })
        {
            let start = Instant::now();
            let n = unsafe { ray_search(catalog, q.as_ptr(), ids.as_mut_ptr()) };
            black_box(&ids[..n]);
            times.push(start.elapsed().as_secs_f64() * 1e6);
            for &id in &ids[..n] {
                checksum = checksum.wrapping_mul(31).wrapping_add(id + 1);
            }
        }
        unsafe { ray_free(catalog) };
        times.sort_unstable_by(f64::total_cmp);
        let percentile = |p: usize| times[times.len() * p / 100 - 1];
        println!(
            "{size} build {build:.3} ms, search p50 {:.3} µs, p95 {:.3} µs, checksum {checksum}",
            percentile(50),
            percentile(95)
        );
    }
}
