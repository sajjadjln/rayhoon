set -eu
source env.sh
cargo test --locked --offline --release --bin phase1
cargo build --locked --offline --release --bin phase1
for round in 1 2 3;do
 out="followup/run$round"
 mkdir -p "$out"
 for mode in validate stress clean holdout replay;do
  target/release/phase1 typo "$mode" >"$out/$mode.csv"
 done
 python3 report.py "$out" >"$out/summary.txt"
done
