use crate::typo;
use nucleo_matcher::{Matcher, Utf32Str};
use std::{cmp::Reverse, collections::BinaryHeap};
use unicode_normalization::UnicodeNormalization;
pub type Row = (String, String, Vec<char>, String);
pub fn norm(s: &str) -> String {
    s.to_lowercase()
        .nfc()
        .collect::<String>()
        .replace('ي', "ی")
        .replace('ك', "ک")
}
pub const WORDS: [&str; 20] = [
    "Calendar",
    "Calculator",
    "Camera",
    "Visual Studio Code",
    "Voice Settings",
    "Café",
    "東京地図",
    "کتاب خانه",
    "📚 Notes",
    "C++ Tools",
    "Mail",
    "Open File",
    "Music",
    "Zoom",
    "Safari",
    "Photos",
    "System Preferences",
    "Network",
    "Terminal",
    "Activity Monitor",
];
pub fn fixture(n: usize) -> Vec<Row> {
    let words = WORDS;
    let data: Vec<_> = (0..n)
        .map(|i| {
            let w = words[i % words.len()];
            let title = norm(&if i < 20 {
                w.into()
            } else {
                format!(
                    "{} {} {} {}",
                    w,
                    words[(i * 13 + i / 20) % 20],
                    i,
                    if i % 101 == 0 {
                        "projects/archives/docs/".repeat(7)
                    } else {
                        String::new()
                    }
                )
            });
            let initials: String = title
                .split_whitespace()
                .filter_map(|x| x.chars().next())
                .collect();
            let chars = title.chars().collect::<Vec<_>>();
            (title, initials, chars, format!("@{i}"))
        })
        .collect();
    data
}
pub fn rank(
    test: &str,
    data: &[Row],
    method: usize,
    matcher: &mut Matcher,
) -> Vec<(Reverse<usize>, usize)> {
    let q = norm(test);
    let qc: Vec<_> = q.chars().collect();
    let mut strong = false;
    let mut best = BinaryHeap::with_capacity(33);
    for (id, (name, initials, chars, alias)) in data.iter().enumerate() {
        let score = if q == *alias {
            600000
        } else if q == *name {
            500000
        } else if name.starts_with(&q) {
            400000
        } else if initials == &q {
            300000
        } else if method != 1 {
            let mut it = chars.iter();
            if !qc.iter().all(|c| it.any(|v| v == c)) {
                continue;
            }
            100000
        } else {
            match matcher.fuzzy_match(
                if name.is_ascii() {
                    Utf32Str::Ascii(name.as_bytes())
                } else {
                    Utf32Str::Unicode(chars)
                },
                if q.is_ascii() {
                    Utf32Str::Ascii(q.as_bytes())
                } else {
                    Utf32Str::Unicode(&qc)
                },
            ) {
                Some(v) => 100000 + v as usize,
                None => continue,
            }
        };
        strong |= score >= 300000;
        let entry = (Reverse(score - name.len()), id);
        if best.len() < 32 {
            best.push(entry)
        } else if entry < *best.peek().unwrap() {
            *best.peek_mut().unwrap() = entry
        }
    }
    if method == 2 && !strong && (4..=48).contains(&qc.len()) && !q.starts_with('@') {
        let mut extra = BinaryHeap::with_capacity(33);
        for (id, (name, _, chars, _)) in data.iter().enumerate() {
            if let Some(score) = typo::recover(&qc, chars) {
                let entry = (Reverse(score - name.len()), id);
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
    let out = std::hint::black_box(best.into_sorted_vec());
    out
}
#[test]
fn precedence() {
    let mut m = Matcher::new(nucleo_matcher::Config::DEFAULT);
    let mut rows = fixture(1000);
    rows[17].3 = "calendar".into();
    for (q, id) in [
        ("calendar", 17),
        ("cal", 0),
        ("vsc", 3),
        ("كتاب", 7),
        ("calnedar", 0),
        ("cafe\u{301}", 5),
        ("📚", 8),
    ] {
        let out = rank(q, &rows, 2, &mut m);
        assert_eq!(out[0].1, id);
        assert_eq!(
            out.iter()
                .map(|e| e.1)
                .collect::<std::collections::HashSet<_>>()
                .len(),
            out.len()
        );
    }
    assert!(rank("@4x2", &rows, 2, &mut m).is_empty());
}
