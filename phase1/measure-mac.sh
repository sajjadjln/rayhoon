set -eu
dest=${1:-followup}
mkdir -p "$dest"
for kind in cycles frames; do
 .tools/trace.bin "$kind" >"$dest/$kind-final.csv" 2>"$dest/$kind-final.mem"
done
python3 launches.py >"$dest/launch.csv"
