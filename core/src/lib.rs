mod typo;
use std::ffi::{CStr, c_char};
use std::{cmp::Reverse, collections::BinaryHeap};
use unicode_normalization::UnicodeNormalization;
pub type Row = (String, String, Vec<char>, String);
pub fn norm(s: &str) -> String {
    if s.is_ascii() {
        return s.to_ascii_lowercase();
    }
    s.to_lowercase()
        .nfc()
        .map(|c| match c {
            'ي' => 'ی',
            'ك' => 'ک',
            _ => c,
        })
        .collect()
}

// Keep a compact filter separate from the strings so misses only touch
// eight bytes per row. Collisions can only cause extra full comparisons.
fn mask(chars: impl Iterator<Item = char>) -> u64 {
    chars.fold(0, |bits, c| {
        let bit = if c.is_ascii_lowercase() {
            c as u32 - 96
        } else {
            c as u32
        };
        bits | 1_u64.wrapping_shl(bit)
    })
}

pub fn rank(test: &str, data: &[Row]) -> Vec<(Reverse<usize>, usize)> {
    search(test, data, None)
}

fn search(test: &str, data: &[Row], masks: Option<&[u64]>) -> Vec<(Reverse<usize>, usize)> {
    let q = norm(test);
    let qc: Vec<_> = q.chars().collect();
    let required = mask(qc.iter().copied());
    let mut strong = false;
    let mut best = BinaryHeap::with_capacity(33);
    for (id, (name, initials, chars, alias)) in data.iter().enumerate() {
        if masks.is_some_and(|m| required & !m[id] != 0) {
            continue;
        }
        let score: usize = if !q.is_empty() && q == *alias {
            600000
        } else if q == *name {
            500000
        } else if name.starts_with(&q) {
            400000
        } else if initials == &q {
            300000
        } else {
            let mut it = chars.iter();
            if qc.len() > chars.len() || !qc.iter().all(|c| it.any(|v| v == c)) {
                continue;
            }
            100000
        };
        strong |= score >= 300000;
        let entry = (Reverse(score - name.len().min(90000)), id);
        if best.len() < 32 {
            best.push(entry)
        } else if entry < *best.peek().unwrap() {
            *best.peek_mut().unwrap() = entry
        }
    }
    if !strong && (4..=48).contains(&qc.len()) && !q.starts_with('@') {
        let mut extra = BinaryHeap::with_capacity(33);
        for (id, (name, _, chars, _)) in data.iter().enumerate() {
            // A single edit can account for at most one absent scalar.
            if masks.is_some_and(|m| (required & !m[id]).count_ones() > 1) {
                continue;
            }
            if let Some(score) = typo::recover(&qc, chars) {
                let entry = (Reverse(score - name.len().min(90000)), id);
                if extra.len() < 32 {
                    extra.push(entry)
                } else if entry < *extra.peek().unwrap() {
                    *extra.peek_mut().unwrap() = entry
                }
            }
        }
        if !extra.is_empty() {
            best.retain(|v| !extra.iter().any(|e| e.1 == v.1));
            best.append(&mut extra);
            while best.len() > 32 {
                best.pop();
            }
        }
    }
    best.into_sorted_vec()
}
#[derive(Default)]
pub struct Catalog {
    rows: Vec<Row>,
    masks: Vec<u64>,
}
impl Catalog {
    fn add(&mut self, title: &str, alias: &str) {
        let title = norm(title);
        let initials = title
            .split_whitespace()
            .filter_map(|s| s.chars().next())
            .collect();
        let chars: Vec<_> = title.chars().collect();
        let alias = norm(alias);
        self.masks
            .push(mask(chars.iter().copied().chain(alias.chars())));
        self.rows.push((title, initials, chars, alias));
    }
    fn matches(&self, query: &str) -> Vec<(Reverse<usize>, usize)> {
        search(query, &self.rows, Some(&self.masks))
    }
}
#[unsafe(no_mangle)]
pub extern "C" fn ray_new() -> *mut Catalog {
    Box::into_raw(Box::default())
}
/// # Safety
/// Caller owns a live catalog exclusively. Both strings must be NUL terminated.
#[unsafe(no_mangle)]
pub unsafe extern "C" fn ray_add(c: *mut Catalog, title: *const c_char, alias: *const c_char) {
    unsafe {
        (*c).add(
            &CStr::from_ptr(title).to_string_lossy(),
            &CStr::from_ptr(alias).to_string_lossy(),
        )
    }
}
/// # Safety
/// Catalog is live, query NUL terminated, output holds at least 32 indices.
#[unsafe(no_mangle)]
pub unsafe extern "C" fn ray_search(c: *const Catalog, q: *const c_char, out: *mut usize) -> usize {
    let hits = unsafe { (*c).matches(&CStr::from_ptr(q).to_string_lossy()) };
    for (i, item) in hits.iter().enumerate() {
        unsafe { out.add(i).write(item.1) }
    }
    hits.len()
}
/// # Safety
/// Only release a live handle from ray_new once, after all searches finish.
#[unsafe(no_mangle)]
pub unsafe extern "C" fn ray_free(c: *mut Catalog) {
    unsafe { drop(Box::from_raw(c)) }
}
#[test]
fn ranking() {
    let mut c = Catalog::default();
    for (title, alias) in [
        ("Calendar", ""),
        ("Calculator", "math"),
        ("Visual Studio Code", "calendar"),
        ("کتاب خانه", ""),
        ("Café", ""),
    ] {
        c.add(title, alias)
    }
    for (q, id) in [
        ("calendar", 2),
        ("calnedar", 0),
        ("CALC", 1),
        ("vsc", 2),
        ("كتاب", 3),
        ("cafe\u{301}", 4),
        ("math", 1),
    ] {
        assert_eq!(c.matches(q)[0].1, id)
    }
    assert!(c.matches("zzzzzz").is_empty());
    for _ in 0..50 {
        c.add("Calendar", "")
    }
    assert_eq!(c.matches("calnedar").len(), 32);
}

#[test]
fn filter_preserves_scores_and_order() {
    let mut catalog = Catalog::default();
    let names = [
        "Calendar",
        "Calculator",
        "Café",
        "کتاب خانه",
        "🚀 Launch",
        "工具箱",
        "Visual Studio Code",
        "A Quick Note",
        "δΣ",
        "𝄞 Music",
        "under_score",
    ];
    let mut queries = vec![
        "",
        "x",
        "vsc",
        "zzz",
        "كتاب",
        "كِتاب",
        "cafe\u{301}",
        "calnedar 42",
        "🚀",
        "工",
        "具箱",
        "a quck",
        "aqn",
        "δς",
        "🪐",
        "𝄞",
        "@missing",
        "calenxar",
        "1234",
    ]
    .into_iter()
    .map(str::to_owned)
    .collect::<Vec<_>>();
    for i in 0..96 {
        for title in names {
            catalog.add(&format!("{title} {i}"), if i == 42 { "🪐" } else { "" });
        }
    }
    for title in names {
        for (i, c) in title.char_indices() {
            let tail = &title[i + c.len_utf8()..];
            let head = &title[..i];
            queries.extend([
                head.to_owned(),
                format!("{head}{tail}"),
                format!("{head}🐈{tail}"),
                format!("{head}x{tail} 42"),
                format!("{head}🌿{c}{tail}"),
            ]);
        }
    }
    for q in queries {
        assert_eq!(catalog.matches(&q), rank(&q, &catalog.rows), "query {q:?}");
    }
}
