mod typo;
use nucleo_matcher::{Config, Matcher};
use std::{
    alloc::{GlobalAlloc, Layout, System},
    sync::atomic::{AtomicUsize, Ordering::Relaxed},
    time::Instant,
};

struct Count;
static CALLS: AtomicUsize = AtomicUsize::new(0);
static LIVE: AtomicUsize = AtomicUsize::new(0);
unsafe impl GlobalAlloc for Count {
    unsafe fn alloc(&self, l: Layout) -> *mut u8 {
        CALLS.fetch_add(1, Relaxed);
        LIVE.fetch_add(l.size(), Relaxed);
        unsafe { System.alloc(l) }
    }
    unsafe fn dealloc(&self, p: *mut u8, l: Layout) {
        LIVE.fetch_sub(l.size(), Relaxed);
        unsafe { System.dealloc(p, l) }
    }
}
#[global_allocator]
static A: Count = Count;
mod search;
use search::*;
mod holdout;
mod replay;
fn main() {
    if std::env::args().any(|a| a == "replay") {
        replay::run();
        return;
    }
    if std::env::args().any(|a| a == "holdout") {
        holdout::run();
        return;
    }
    let enabled = std::env::args().any(|a| a == "typo");
    let stress = std::env::args().any(|a| a == "stress");
    let validation = std::env::args().any(|a| a == "validate");
    let words = WORDS;
    let queries = [
        "cal",
        "calc",
        "ca",
        "vsc",
        "vs",
        "cafe\u{301}",
        "東京",
        "كتاب",
        "📚",
        "c++",
        "ml",
        "of",
        "mus",
        "zm",
        "saf",
        "ph",
        "sp",
        "net",
        "trm",
        "am",
        "clander",
        "zzzx",
        "a",
        "@42",
    ];
    println!("session,n,method,q,us,rank,allocs,heap");
    let mut seed = 47u64;
    for n in [1000, 10000, 100000] {
        if validation && n != 10000 {
            continue;
        }
        let before = LIVE.load(Relaxed);
        let data = fixture(n);
        let heap = LIVE.load(Relaxed) - before;
        let mut matcher = Matcher::new(Config::DEFAULT);
        for session in 1..=if validation { 1 } else { 3 } {
            for t in 0..if validation {
                500
            } else if n == 10000 {
                3336
            } else {
                144
            } {
                let qi = if validation { t } else { t % queries.len() };
                let id = 1000 + (t * 7919) % 8900;
                let test = if stress {
                    [
                        "calnedar",
                        "calculatr",
                        "camxra",
                        "visul studio code",
                        "voice setings",
                        "cafée",
                        "東亰地図",
                        "کتبا خانه",
                        "📚 ntes",
                        "c++ toosl",
                        "maill",
                        "opne file",
                        "musc",
                        "zom",
                        "safrai",
                        "phoos",
                        "system prefrences",
                        "netwrok",
                        "terminxl",
                        "activiy monitor",
                        "clander",
                        "zzzx",
                        "a",
                        "@42",
                    ][qi]
                        .to_owned()
                } else if validation {
                    let (name, _, _, alias) = &data[id];
                    match t % 5 {
                        0 => alias.clone(),
                        1 => name.trim().to_owned(),
                        2 => format!("{} {}", name.chars().next().unwrap(), id),
                        3 => format!("{} {}", words[id % 20], id),
                        _ => format!("{}x {}", words[id % 20], id),
                    }
                } else {
                    queries[qi].to_owned()
                };
                seed = seed.wrapping_mul(6364136223846793005).wrapping_add(1);
                for which in [seed >> 63, 1 - (seed >> 63)] {
                    let method = if enabled && which == 1 { 2 } else { which };
                    let calls = CALLS.load(Relaxed);
                    let start = Instant::now();
                    let out = rank(&test, &data, method as usize, &mut matcher);
                    let us = start.elapsed().as_secs_f64() * 1e6;
                    let alloc = CALLS.load(Relaxed) - calls;
                    let target = if validation {
                        id
                    } else {
                        match qi {
                            20 => 0,
                            23 => 42,
                            _ => qi,
                        }
                    };
                    let rank = out.iter().position(|v| v.1 == target).map_or(0, |x| x + 1);
                    if (validation && qi % 5 == 0) || (!validation && qi == 23) {
                        assert_eq!(rank, 1)
                    }
                    println!("{session},{n},{method},{qi},{us:.3},{rank},{alloc},{heap}");
                }
            }
        }
    }
}
