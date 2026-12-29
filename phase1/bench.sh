set -eu
source env.sh
cargo test --locked --offline --release --bin phase1
cargo build --locked --offline --release --bin phase1
for mode in validate stress clean; do
 target/release/phase1 typo "$mode" > "followup/$mode.csv"
done
