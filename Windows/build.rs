use std::{env, ffi::OsString, fs, path::PathBuf, process::Command};

// A plain cargo build outside a VS developer prompt may not have rc on PATH.
fn resource_compiler() -> OsString {
    if let Some(rc) = env::var_os("RC") {
        return rc;
    }
    let sdk = env::var_os("WindowsSdkDir").map(PathBuf::from).or_else(|| {
        env::var_os("ProgramFiles(x86)").map(|p| PathBuf::from(p).join("Windows Kits/10"))
    });
    if let Some(versions) = sdk.and_then(|root| fs::read_dir(root.join("bin")).ok()) {
        if let Some(rc) = versions
            .flatten()
            .map(|entry| entry.path().join("x64/rc.exe"))
            .filter(|path| path.is_file())
            .max()
        {
            return rc.into_os_string();
        }
    }
    "rc.exe".into()
}

fn main() {
    println!("cargo:rerun-if-changed=assets/KeyBeacon.ico");
    println!("cargo:rerun-if-changed=assets/KeyBeacon.rc");
    println!("cargo:rerun-if-env-changed=RC");
    println!("cargo:rerun-if-env-changed=WindowsSdkDir");
    if env::var("TARGET").unwrap() != "x86_64-pc-windows-msvc" {
        return;
    }
    let output = PathBuf::from(env::var_os("OUT_DIR").unwrap()).join("KeyBeacon.res");
    let status = Command::new(resource_compiler())
        .args(["/nologo", "/fo"])
        .arg(&output)
        .arg("assets/KeyBeacon.rc")
        .status()
        .expect("Install the Windows SDK or set RC to the path of rc.exe");
    assert!(status.success(), "Failed to compile the KeyBeacon app icon");
    println!("cargo:rustc-link-arg-bin=keybeacon={}", output.display());
}
