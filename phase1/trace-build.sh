set -eu
source env.sh
export DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer
# Keep upstream Cargo cache and standard lockfile intact.
mkdir -p .tools/instrumented
cp titles.txt Cargo.toml Cargo.lock build.rs hotkey.m panel.rs .tools/instrumented/
cp -R src .tools/instrumented/
if [ ! -e .tools/instrumented/gpui ]; then
 cp -R "$CARGO_HOME"/registry/src/*/gpui-0.2.2 .tools/instrumented/gpui
fi
python3 - <<'PY'
from pathlib import Path
p=Path('.tools/instrumented/gpui/src/platform/mac/metal_renderer.rs')
s=p.read_text()
needle='command_buffer.add_completed_handler(&block);'
if 'tag_drawable' not in s:
 assert s.count(needle)==1
 p.write_text(s.replace(needle,needle+"""
                    unsafe extern "C" { fn tag_drawable(d: *mut std::ffi::c_void); }
                    unsafe {tag_drawable(drawable.as_ptr().cast());}"""))
PY
echo '
[patch.crates-io]
gpui={path="gpui"}' >>.tools/instrumented/Cargo.toml
cargo build --offline --manifest-path .tools/instrumented/Cargo.toml --target-dir target --release --features gpui --bin panel
cp target/release/panel .tools/trace.bin
