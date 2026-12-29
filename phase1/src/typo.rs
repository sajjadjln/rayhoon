// One scalar edit, with adjacent transposition. Caller normalizes to NFC.
pub fn near(a: &[char], b: &[char]) -> bool {
    if a.len().abs_diff(b.len()) > 1 {
        return false;
    }
    let Some(i) = a.iter().zip(b).position(|(x, y)| x != y) else {
        return true;
    };
    let (a, b) = (&a[i..], &b[i..]);
    match a.len().cmp(&b.len()) {
        std::cmp::Ordering::Less => a == &b[1..],
        std::cmp::Ordering::Greater => &a[1..] == b,
        _ => a[1..] == b[1..] || (a.len() > 1 && a[0] == b[1] && a[1] == b[0] && a[2..] == b[2..]),
    }
}
// Keep literal numeric qualifiers intact, including those after omitted words.
pub fn recover(q: &[char], name: &[char]) -> Option<usize> {
    let (mut stem, mut title) = (q, name);
    if q.last()?.is_ascii_digit() {
        let split = q.iter().rposition(|c| *c == ' ')?;
        let number = &q[split + 1..];
        if !number.iter().all(char::is_ascii_digit) {
            return None;
        }
        let pos = name
            .windows(number.len() + 1)
            .enumerate()
            .find(|(i, w)| {
                w[0] == ' ' && &w[1..] == number && name.get(i + w.len()).is_none_or(|c| *c == ' ')
            })?
            .0;
        title = &name[..pos];
        stem = &q[..split];
    }
    for len in [stem.len(), stem.len().saturating_sub(1), stem.len() + 1] {
        if len <= title.len()
            && title.get(len).is_none_or(|c| *c == ' ')
            && near(stem, &title[..len])
        {
            return Some(if len == title.len() { 210000 } else { 200000 });
        }
    }
    None
}
#[test]
fn edits() {
    for (s, want) in [
        ("calenddar", true),
        ("calndar", true),
        ("calendxr", true),
        ("calnedar", true),
        ("calendxx", false),
        ("cal", false),
    ] {
        assert_eq!(
            near(
                &s.chars().collect::<Vec<_>>(),
                &"calendar".chars().collect::<Vec<_>>()
            ),
            want
        );
    }
}
#[test]
fn literal_suffix() {
    for (s, want) in [("کتابx 42", true), ("کتابx 4", false), ("کتابx 24", false)] {
        assert_eq!(
            recover(
                &s.chars().collect::<Vec<_>>(),
                &"کتاب خانه 42".chars().collect::<Vec<_>>()
            )
            .is_some(),
            want
        );
    }
}
