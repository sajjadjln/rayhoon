use crate::search::*;
use nucleo_matcher::{Config, Matcher};
// Names never appear in the tuning set. Freeze before the first run.
const TITLES: &str = include_str!("../titles.txt");
pub fn run() {
    let mut rows = fixture(10000);
    let mut matcher = Matcher::new(Config::DEFAULT);
    let mut tasks = Vec::new();
    for (i, line) in TITLES.lines().enumerate() {
        let (lang, name) = line.split_once('|').unwrap();
        let id = i + 200;
        let normalized = norm(name);
        let chars: Vec<_> = normalized.chars().collect();
        let mid = chars.len() / 2;
        let mut deleted = chars.clone();
        deleted.remove(mid);
        let mut swapped = chars.clone();
        swapped.swap(mid - 1, mid);
        let mut changed = chars.clone();
        changed[mid] = match lang {
            "ja" => '京',
            "fa" => 'ز',
            _ => 'x',
        };
        let mut inserted = chars.clone();
        inserted.insert(mid, chars[mid]);
        let initials = normalized
            .split_whitespace()
            .filter_map(|s| s.chars().next())
            .collect();
        tasks.push((
            lang,
            id,
            [chars.clone(), deleted, swapped, changed, inserted],
        ));
        rows[id] = (normalized, initials, chars, format!("@{id}"));
    }
    assert_eq!(tasks.len(), 100);
    println!("language,id,kind,method,query,rank,keys");
    for (lang, id, variants) in tasks {
        for (k, v) in variants.into_iter().enumerate() {
            let query = v.iter().collect::<String>();
            for method in [0, 2] {
                let result = rank(&query, &rows, method, &mut matcher);
                let position = result.iter().position(|e| e.1 == id).map_or(0, |x| x + 1);
                let mut keys = 0;
                for i in 1..=v.len() {
                    if rank(
                        &v[..i].iter().collect::<String>(),
                        &rows,
                        method,
                        &mut matcher,
                    )
                    .first()
                    .is_some_and(|e| e.1 == id)
                    {
                        keys = i;
                        break;
                    }
                }
                println!(
                    "{lang},{id},{},{method},{query},{position},{keys}",
                    ["title", "missing", "swap", "substitute", "extra"][k]
                );
            }
        }
    }
}
