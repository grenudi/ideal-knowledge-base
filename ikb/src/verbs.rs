//! The tad verbs a base calls: every `tad VERB` that stands where a command stands - in a Makefile recipe, a `run:`
//! block of a workflow, a shell script - read by the shell's grammar (shell-reader), never found by a pattern in
//! prose. A verb the pinned tad does not have is named with its place.

use anyhow::{bail, Context, Result};
use std::path::Path;
use std::process::Command;

/// The verbs `tad --help` lists, and the short ones it takes.
pub fn known() -> Result<Vec<String>> {
    let out = Command::new("tad")
        .arg("--help")
        .output()
        .context("running tad --help (is tad on the path?)")?;
    let text =
        String::from_utf8_lossy(&out.stdout).to_string() + &String::from_utf8_lossy(&out.stderr);
    let mut verbs: Vec<String> = text
        .lines()
        .filter_map(|l| {
            let rest = l.strip_prefix("  ")?;
            let word: String = rest
                .chars()
                .take_while(|c| c.is_ascii_lowercase() || *c == '-')
                .collect();
            (!word.is_empty() && rest[word.len()..].starts_with("  ")).then_some(word)
        })
        .collect();
    if verbs.is_empty() {
        bail!("tad --help names no verb");
    }
    verbs.extend(["q".into(), "r".into()]);
    Ok(verbs)
}

/// A piece of shell found in a file: its text and the line it starts on.
struct Piece {
    line: usize,
    text: String,
}

/// The shell of a Makefile: its recipe lines (they start with a tab), continuations joined, the recipe prefixes
/// (`@`, `-`, `+`) taken off and make's `$(TAD)` read as tad.
fn makefile(text: &str) -> Vec<Piece> {
    let mut out = Vec::new();
    let mut lines = text.lines().enumerate();
    while let Some((i, l)) = lines.next() {
        if !l.starts_with('\t') {
            continue;
        }
        let mut joined = l.trim_start_matches('\t').to_string();
        while joined.ends_with('\\') {
            joined.pop();
            match lines.next() {
                Some((_, next)) => {
                    joined.push(' ');
                    joined.push_str(next.trim_start_matches('\t'));
                }
                None => break,
            }
        }
        let joined = joined
            .trim_start_matches(['@', '-', '+', ' '])
            .replace("$(TAD)", "tad")
            .replace("${TAD}", "tad")
            .replace("$$", "$");
        out.push(Piece {
            line: i + 1,
            text: joined,
        });
    }
    out
}

/// The shell of a workflow: each `run:` value, inline or a block (`|`, `>`) of the lines indented under it.
fn workflow(text: &str) -> Vec<Piece> {
    let mut out = Vec::new();
    let lines: Vec<&str> = text.lines().collect();
    let mut i = 0;
    while i < lines.len() {
        let l = lines[i];
        let t = l.trim_start();
        let t = t.strip_prefix("- ").unwrap_or(t).trim_start();
        let Some(rest) = t.strip_prefix("run:") else {
            i += 1;
            continue;
        };
        let key_indent = l.len() - l.trim_start().len();
        let rest = rest.trim();
        if matches!(rest, "|" | ">" | "|-" | ">-" | "|+" | ">+") {
            let mut block = String::new();
            let start = i + 2;
            let mut j = i + 1;
            while j < lines.len() {
                let b = lines[j];
                let indent = b.len() - b.trim_start().len();
                if !b.trim().is_empty() && indent <= key_indent {
                    break;
                }
                block.push_str(b.trim_start());
                block.push('\n');
                j += 1;
            }
            out.push(Piece {
                line: start,
                text: block,
            });
            i = j;
        } else {
            out.push(Piece {
                line: i + 1,
                text: unquoted(rest),
            });
            i += 1;
        }
    }
    out
}

/// The calls of a verb in a piece of shell: (line, verb). A piece the grammar does not read is said, never
/// passed as running nothing.
fn calls(piece: &Piece, unread: &mut Vec<String>, file: &str) -> Vec<(usize, String)> {
    let line = match shell_reader::read(&piece.text) {
        Ok(l) => l,
        Err(why) => {
            unread.push(format!(
                "{file}:{}: not read as shell ({why}) - its tad calls were not checked",
                piece.line
            ));
            return Vec::new();
        }
    };
    line.commands
        .iter()
        .filter_map(|c| {
            let words = shell_reader::unwrapped(&c.words);
            let first = words.first()?;
            if first != "tad" && first != "$TAD" && first != "${TAD}" {
                return None;
            }
            let verb = words.get(1)?;
            (!verb.starts_with('-') && !verb.starts_with('$')).then(|| (piece.line, verb.clone()))
        })
        .collect()
}

/// Every call, in the tracked files of `dir`, of a verb tad does not have (and the pieces not read). Empty when
/// every call is a verb tad has.
pub fn unknown_calls(dir: &Path) -> Result<Vec<String>> {
    let known = known()?;
    // ikb works inside the base's folder; the files to read are the repository's, from its top
    let top = Command::new("git")
        .arg("-C")
        .arg(dir)
        .args(["rev-parse", "--show-toplevel"])
        .output()
        .context("running git rev-parse")?;
    if !top.status.success() {
        bail!("{} is not in a git repository", dir.display());
    }
    let dir = Path::new(String::from_utf8_lossy(&top.stdout).trim()).to_path_buf();
    let dir = dir.as_path();
    let listed = Command::new("git")
        .arg("-C")
        .arg(dir)
        .args(["ls-files", "-z"])
        .output()
        .context("running git ls-files")?;
    let mut found = Vec::new();
    let mut unread = Vec::new();
    for f in String::from_utf8_lossy(&listed.stdout).split('\0') {
        let name = f.rsplit('/').next().unwrap_or(f);
        let kind = if name.starts_with("Makefile") || name.ends_with(".mk") {
            1
        } else if f.starts_with(".github/workflows/")
            && (f.ends_with(".yml") || f.ends_with(".yaml"))
        {
            2
        } else if f.starts_with("bin/") && f.ends_with(".sh") {
            3
        } else {
            continue;
        };
        let Ok(text) = std::fs::read_to_string(dir.join(f)) else {
            continue;
        };
        let pieces = match kind {
            1 => makefile(&text),
            2 => workflow(&runner_words(&text)),
            _ => vec![Piece { line: 1, text }],
        };
        for p in pieces {
            for (line, verb) in calls(&p, &mut unread, f) {
                if !known.contains(&verb) {
                    found.push(format!(
                        "{f}:{line}: tad {verb} - the pinned tad has no such verb"
                    ));
                }
            }
        }
    }
    found.extend(unread);
    Ok(found)
}

/// A workflow's `${{ expression }}` is the runner's, not the shell's: it stands as one word, so the line reads.
fn runner_words(text: &str) -> String {
    let mut out = String::new();
    let mut rest = text;
    while let Some(open) = rest.find("${{") {
        out.push_str(&rest[..open]);
        match rest[open..].find("}}") {
            Some(close) => {
                out.push('X');
                rest = &rest[open + close + 2..];
            }
            None => {
                rest = &rest[open..];
                break;
            }
        }
    }
    out.push_str(rest);
    out
}

/// A YAML scalar that is wholly one quoted string is that string; any other is as written.
fn unquoted(s: &str) -> String {
    for q in ['"', '\''] {
        if s.len() >= 2 && s.starts_with(q) && s.ends_with(q) {
            return s[1..s.len() - 1].to_string();
        }
    }
    s.to_string()
}
