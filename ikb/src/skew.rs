//! ikb reads tables.toml, query and record headers, and writes a changed row with the tad library compiled in
//! (`COMPILED`, the tag in Cargo.toml); everything else - records, canon, check, queries - it asks of the installed
//! `tad`. Two readers of one base: when they are of different minors they can differ on a rule or a header, so the
//! pair is said before a row is written, and a test keeps `COMPILED` equal to the tag Cargo.toml names.

use std::process::Command;

/// The tad release whose library is compiled into this ikb: the tag in ikb/Cargo.toml.
pub(crate) const COMPILED: &str = "0.20.0";

fn minor(v: &str) -> Option<(u64, u64)> {
    let mut p = v.trim().trim_start_matches("tad ").split('.');
    Some((p.next()?.parse().ok()?, p.next()?.parse().ok()?))
}

/// The line to say when the installed tad is of another minor than the compiled-in one; None when they fit or when
/// no tad answers (the step that needs it says so itself).
pub(crate) fn said(installed: &str) -> Option<String> {
    let (a, b) = (minor(installed)?, minor(COMPILED)?);
    (a != b).then(|| {
        format!(
            "ikb: reads rows with tad {COMPILED} compiled in, but the installed tad is {}: \
             they can read a rule or a header differently; install the same minor (ikb --version says which)",
            installed.trim().trim_start_matches("tad ")
        )
    })
}

/// Said on stderr before a row is written; never stops the work (a pin round moves tad on its own day).
pub(crate) fn warn() {
    let Ok(o) = Command::new("tad").arg("--version").output() else {
        return;
    };
    if let Some(line) = said(&String::from_utf8_lossy(&o.stdout)) {
        eprintln!("{line}");
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn same_minor_says_nothing() {
        assert_eq!(said("tad 0.20.3\n"), None);
    }

    #[test]
    fn another_minor_is_said() {
        let s = said("tad 0.19.1\n").unwrap();
        assert!(s.contains("0.19.1") && s.contains(COMPILED));
    }

    #[test]
    fn no_answer_says_nothing() {
        assert_eq!(said(""), None);
    }

    #[test]
    fn compiled_is_the_tag_in_cargo_toml() {
        let toml = include_str!("../Cargo.toml");
        assert!(
            toml.contains(&format!("tag = \"tad-v{COMPILED}\"")),
            "COMPILED and Cargo.toml's tad tag differ"
        );
    }
}
