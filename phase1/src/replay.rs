// Phase 1 model only. Executions are integer IDs in memory.
#[derive(Default)]
struct State {
    revision: u64,
    selected: Option<u32>,
    pending: Option<u64>,
    active: bool,
    opened: Vec<u32>,
    rows: Vec<u32>,
}
impl State {
    fn edit(&mut self) -> u64 {
        self.rows.clear();
        self.revision += 1;
        self.selected = None;
        self.pending = None;
        self.active = true;
        self.revision
    }
    fn dismiss(&mut self) {
        self.active = false;
        self.pending = None;
        self.selected = None;
    }
    fn enter(&mut self) {
        if !self.active {
            return;
        }
        if let Some(id) = self.selected {
            assert!(self.rows.contains(&id));
            self.opened.push(id);
            self.dismiss()
        } else {
            self.pending = Some(self.revision)
        }
    }
    fn local(&mut self, revision: u64, id: u32) {
        if !self.active || revision != self.revision {
            return;
        }
        self.rows.insert(0, id);
        self.selected.get_or_insert(id);
        if self.pending == Some(revision) {
            self.enter()
        }
    }
    fn provider(&mut self, revision: u64, id: u32) {
        if self.active
            && self.revision == revision
            && self.selected.is_some()
            && !self.rows.contains(&id)
        {
            self.rows.push(id)
        }
    }
}
pub fn run() {
    let mut state = State::default();
    let mut executions = 0;
    for i in 0..10000u32 {
        let before = state.opened.len();
        let prev = state.edit();
        state.local(prev, i);
        let current = state.edit();
        state.local(prev, i);
        assert!(state.selected.is_none());
        if i % 2 == 0 {
            state.enter()
        }
        if i % 5 == 0 {
            state.dismiss()
        } else if i % 5 == 1 {
            state.edit();
        }
        state.local(current, i + 1);
        if i % 5 >= 2 && i % 2 == 1 {
            state.provider(prev, i + 7);
            state.provider(current, i + 8);
            assert_eq!(state.rows, [i + 1, i + 8]);
            assert_eq!(state.selected, Some(i + 1));
            state.local(current, i + 5);
            state.enter()
        }
        state.local(current, i + 6);
        if i % 5 >= 2 {
            executions += 1;
            assert_eq!(&state.opened[before..], &[i + 1])
        } else {
            assert_eq!(state.opened.len(), before)
        }
    }
    assert_eq!(executions, 6000);
    println!("sequences,dispatches,cancellations\n10000,{executions},4000")
}
#[test]
fn replay() {
    run()
}
