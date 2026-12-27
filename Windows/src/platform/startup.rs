//! Opt-in, per-user Windows Startup shortcut. The shortcut itself is the
//! setting: never recreate it on launch, and never touch OS approval policy.
use std::{
    ffi::{OsStr, OsString},
    fs,
    os::windows::ffi::{OsStrExt, OsStringExt},
    path::{Path, PathBuf},
};
use windows::{
    core::{w, Interface, PCWSTR},
    Win32::{
        Storage::FileSystem::{GetLongPathNameW, MoveFileExW, MOVEFILE_COPY_ALLOWED},
        System::Com::{
            CoCreateGuid, CoCreateInstance, CoTaskMemFree, IPersistFile, CLSCTX_INPROC_SERVER,
            STGM_READ,
        },
        UI::Shell::{
            FOLDERID_Startup, IShellLinkW, SHGetKnownFolderPath, ShellLink, KF_FLAG_DONT_VERIFY,
            SLGP_RAWPATH,
        },
    },
};

type Result<T> = std::result::Result<T, Box<dyn std::error::Error>>;

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum Status {
    Off,
    On,
    Conflict,
}

fn wide(path: &Path) -> Vec<u16> {
    path.as_os_str().encode_wide().chain([0]).collect()
}

fn startup_link() -> Result<PathBuf> {
    unsafe {
        let raw = SHGetKnownFolderPath(&FOLDERID_Startup, KF_FLAG_DONT_VERIFY, None)?;
        let dir = PathBuf::from(OsString::from_wide(raw.as_wide()));
        CoTaskMemFree(Some(raw.0.cast()));
        Ok(dir.join("KeyBeacon.lnk"))
    }
}

fn shell_link() -> Result<IShellLinkW> {
    // The application initializes the UI thread as a COM STA before use.
    Ok(unsafe { CoCreateInstance(&ShellLink, None, CLSCTX_INPROC_SERVER)? })
}

fn matches_exe(target: &OsStr, exe: &Path) -> bool {
    if target.eq_ignore_ascii_case(exe.as_os_str()) {
        return true;
    }
    // Shell links expand DOS aliases (e.g. RUNNER~1 in a temp path).
    // Expand only our own executable. Never follow a foreign shortcut target.
    let mut buf = vec![0u16; 32768];
    let len = unsafe { GetLongPathNameW(PCWSTR(wide(exe).as_ptr()), Some(&mut buf)) as usize };
    len > 0
        && len < buf.len()
        && target.eq_ignore_ascii_case(&OsString::from_wide(&buf[..len]))
}

fn inspect(link: &Path, exe: &Path) -> Result<Status> {
    match fs::symlink_metadata(link) {
        Err(e) if e.kind() == std::io::ErrorKind::NotFound => return Ok(Status::Off),
        Err(e) => return Err(e.into()),
        Ok(m) if !m.is_file() => return Ok(Status::Conflict),
        Ok(_) => {}
    }
    let (target, args) = read_link(link)?;
    let same = matches_exe(&target, exe);
    // Also recognize a plain shortcut that the user already made.
    Ok(if same && (args.is_empty() || args == "--startup") {
        Status::On
    } else {
        Status::Conflict
    })
}

fn read_link(link: &Path) -> Result<(OsString, OsString)> {
    let shortcut = shell_link()?;
    let file: IPersistFile = shortcut.cast()?;
    let mut target = vec![0u16; 32768];
    let mut args = [0u16; 256];
    unsafe {
        file.Load(PCWSTR(wide(link).as_ptr()), STGM_READ)?;
        // Do not resolve a missing target or open a link-tracking dialog.
        shortcut.GetPath(&mut target, std::ptr::null_mut(), SLGP_RAWPATH.0 as u32)?;
        shortcut.GetArguments(&mut args)?;
    }
    let trim = |buf: &[u16]| {
        OsString::from_wide(&buf[..buf.iter().position(|&c| c == 0).unwrap_or(buf.len())])
    };
    Ok((trim(&target), trim(&args)))
}

fn save_link(link: &Path, exe: &Path) -> Result<()> {
    let shortcut = shell_link()?;
    let file: IPersistFile = shortcut.cast()?;
    let dir = exe.parent().ok_or("Missing executable directory")?;
    unsafe {
        shortcut.SetPath(PCWSTR(wide(exe).as_ptr()))?;
        shortcut.SetWorkingDirectory(PCWSTR(wide(dir).as_ptr()))?;
        shortcut.SetDescription(w!("KeyBeacon"))?;
        shortcut.SetArguments(w!("--startup"))?;
        file.Save(PCWSTR(wide(link).as_ptr()), true)?;
    }
    Ok(())
}

fn publish(temp: &Path, link: &Path, exe: &Path) -> Result<()> {
    let (target, args) = read_link(temp)?;
    if !matches_exe(&target, exe) || args != "--startup" {
        return Err("Startup shortcut verification failed".into());
    }
    fs::create_dir_all(link.parent().ok_or("Missing Startup directory")?)?;
    // No MOVEFILE_REPLACE_EXISTING: a shortcut added during setup wins.
    unsafe {
        MoveFileExW(
            PCWSTR(wide(temp).as_ptr()),
            PCWSTR(wide(link).as_ptr()),
            MOVEFILE_COPY_ALLOWED,
        )?;
    }
    Ok(())
}

fn enable(link: &Path, exe: &Path) -> Result<()> {
    // Keep partial or unverifiable shortcuts out of the Startup folder.
    let id = unsafe { CoCreateGuid()? };
    let dir = std::env::temp_dir().join(format!("KeyBeacon-{id:?}"));
    fs::create_dir(&dir)?;
    let temp = dir.join("KeyBeacon.lnk");
    let result = save_link(&temp, exe).and_then(|()| publish(&temp, link, exe));
    let _ = fs::remove_file(temp);
    let _ = fs::remove_dir(dir);
    result
}

fn apply(link: &Path, exe: &Path, enabled: bool) -> Result<()> {
    // Re-check at click time in case another process changed the entry while
    // the menu was open. The menu sends the desired state, not a blind toggle.
    match (inspect(link, exe)?, enabled) {
        (Status::Conflict, _) => Err("Startup shortcut belongs to another target".into()),
        (Status::On, false) => Ok(fs::remove_file(link)?),
        (Status::Off, true) => enable(link, exe),
        _ => Ok(()),
    }
}

pub fn status() -> Result<Status> {
    inspect(&startup_link()?, &std::env::current_exe()?)
}

pub fn set(enabled: bool) -> Result<()> {
    apply(&startup_link()?, &std::env::current_exe()?, enabled)
}

#[cfg(test)]
mod tests {
    use super::*;
    use windows::Win32::System::Com::{CoInitializeEx, CoUninitialize, COINIT_APARTMENTTHREADED};

    // Exercise native .lnk serialization in a disposable folder, never the
    // test runner's real Startup folder.
    fn sandbox(test: impl FnOnce(&Path, &Path)) {
        unsafe { CoInitializeEx(None, COINIT_APARTMENTTHREADED).ok().unwrap() };
        struct Sandbox(PathBuf);
        impl Drop for Sandbox {
            fn drop(&mut self) {
                let _ = fs::remove_dir_all(&self.0);
                unsafe { CoUninitialize() };
            }
        }
        let dir = std::env::temp_dir().join(format!(
            "KeyBeacon 测试 {:?}",
            unsafe { CoCreateGuid().unwrap() }
        ));
        fs::create_dir(&dir).unwrap();
        let temp = Sandbox(dir);
        let exe = temp.0.join("KeyBeacon.exe");
        fs::write(&exe, b"test").unwrap();
        test(&temp.0.join("Startup").join("KeyBeacon.lnk"), &exe);
    }

    #[test]
    fn defaults_off_and_can_enable_and_disable_twice() {
        sandbox(|link, exe| {
            assert_eq!(inspect(link, exe).unwrap(), Status::Off);
            assert!(!link.parent().unwrap().exists());
            for _ in 0..2 {
                apply(link, exe, true).unwrap();
                assert_eq!(inspect(link, exe).unwrap(), Status::On);
                assert_eq!(read_link(link).unwrap().1, "--startup");
            }
            for _ in 0..2 {
                apply(link, exe, false).unwrap();
                assert_eq!(inspect(link, exe).unwrap(), Status::Off);
            }
        });
    }

    #[test]
    fn accepts_short_paths_expanded_by_the_shell() {
        use windows::Win32::Storage::FileSystem::GetShortPathNameW;

        sandbox(|link, exe| {
            let mut buf = vec![0u16; 32768];
            let len = unsafe {
                GetShortPathNameW(PCWSTR(wide(exe).as_ptr()), Some(&mut buf)) as usize
            };
            // Not all filesystems issue DOS aliases.
            if len == 0 || len >= buf.len() {
                return;
            }
            let alias = PathBuf::from(OsString::from_wide(&buf[..len]));
            apply(link, &alias, true).unwrap();
            assert_eq!(inspect(link, &alias).unwrap(), Status::On);
            assert_eq!(inspect(link, exe).unwrap(), Status::On);
            apply(link, exe, false).unwrap();
        });
    }

    #[test]
    fn verifies_before_publishing_and_never_overwrites() {
        sandbox(|link, exe| {
            let temp = exe.with_file_name("draft.lnk");
            fs::write(&temp, b"bad link").unwrap();
            assert!(publish(&temp, link, exe).is_err());
            assert!(!link.exists());
            fs::remove_file(&temp).unwrap();
            save_link(&temp, exe).unwrap();
            assert!(publish(&temp, link, &exe.with_file_name("Other.exe")).is_err());
            assert!(!link.exists());
            fs::create_dir(link.parent().unwrap()).unwrap();
            fs::write(link, b"arrived during setup").unwrap();
            assert!(publish(&temp, link, exe).is_err());
            assert_eq!(fs::read(link).unwrap(), b"arrived during setup");
        });
    }

    #[test]
    fn recognizes_plain_links_but_preserves_custom_arguments() {
        sandbox(|link, exe| {
            fs::create_dir(link.parent().unwrap()).unwrap();
            let shortcut = shell_link().unwrap();
            let file: IPersistFile = shortcut.cast().unwrap();
            unsafe {
                shortcut.SetPath(PCWSTR(wide(exe).as_ptr())).unwrap();
                file.Save(PCWSTR(wide(link).as_ptr()), true).unwrap();
                assert_eq!(inspect(link, exe).unwrap(), Status::On);
                assert!(publish(link, &exe.with_file_name("test.lnk"), exe).is_err());
                shortcut.SetArguments(w!("--diagnose")).unwrap();
                file.Save(PCWSTR(wide(link).as_ptr()), true).unwrap();
            }
            assert_eq!(inspect(link, exe).unwrap(), Status::Conflict);
            assert!(apply(link, exe, false).is_err());
            assert!(link.exists());
        });
    }

    #[test]
    fn preserves_another_copys_link_and_external_deletion() {
        sandbox(|link, exe| {
            apply(link, exe, true).unwrap();
            let other = exe.with_file_name("Other.exe");
            let bytes = fs::read(link).unwrap();
            assert_eq!(inspect(link, &other).unwrap(), Status::Conflict);
            assert!(apply(link, &other, true).is_err());
            assert!(apply(link, &other, false).is_err());
            assert_eq!(fs::read(link).unwrap(), bytes);
            fs::remove_file(link).unwrap();
            assert_eq!(inspect(link, exe).unwrap(), Status::Off);
        });
    }

    #[test]
    fn preserves_unrecognized_files() {
        sandbox(|link, exe| {
            fs::create_dir(link.parent().unwrap()).unwrap();
            fs::write(link, b"unrelated").unwrap();
            assert!(apply(link, exe, true).is_err());
            assert!(apply(link, exe, false).is_err());
            assert_eq!(fs::read(link).unwrap(), b"unrelated");
        });
    }
}
