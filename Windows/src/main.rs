#![cfg_attr(windows, windows_subsystem = "windows")]

#[cfg(any(windows, test))]
mod detection;
#[cfg(windows)]
mod platform;
#[cfg(any(windows, test))]
mod visual;

#[cfg(windows)]
fn main() {
    if std::env::args().any(|a| a == "--check") {
        std::process::exit(i32::from(platform::check().is_err()));
    }
    if let Err(e) = platform::run() {
        platform::alert(&e.to_string());
    }
}

#[cfg(not(windows))]
fn main() {
    eprintln!("KeyBeacon requires Windows. Use cargo test to replay the portable scenarios.");
}
