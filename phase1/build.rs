fn main() {
    println!("cargo:rerun-if-changed=hotkey.m");
    if cfg!(target_os = "macos") && std::env::var_os("CARGO_FEATURE_GPUI").is_some() {
        let path = format!("{}/hotkey.o", std::env::var("OUT_DIR").unwrap());
        assert!(std::process::Command::new("clang")
            .args(["-c", "hotkey.m", "-o", &path])
            .status()
            .unwrap()
            .success());
        println!("cargo:rustc-link-arg-bin=panel={path}");
        println!("cargo:rustc-link-lib=framework=Carbon");
        println!("cargo:rustc-link-lib=framework=QuartzCore");
    }
}
