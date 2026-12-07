//! `ikb name --role R --purpose ID`: the full name of an agent, ABBR--ROLE--PURPOSE (decision
//! 2026-12-07-abbr-role-purpose in ideal-agent). PURPOSE is a record's id; ABBR is the initials of the role's words,
//! then of the purpose's, where a run of the purpose's words that a row of the base has an abbreviation for
//! (`abbr` of `things`, read by `tad q abbr`) gives that abbreviation whole.
use anyhow::{bail, Result};

fn is_name(s: &str) -> bool {
    !s.is_empty()
        && s.split('-').all(|w| {
            !w.is_empty()
                && w.chars()
                    .all(|c| c.is_ascii_lowercase() || c.is_ascii_digit())
        })
}

/// The abbreviation: initials of the role's words, then of the purpose's; the longest run of the purpose's words
/// that is a known phrase gives its abbreviation instead.
pub fn abbr(role: &str, purpose: &str, known: &[(String, String)]) -> String {
    let mut out: String = role.split('-').filter_map(|w| w.chars().next()).collect();
    let words: Vec<&str> = purpose.split('-').collect();
    let mut i = 0;
    while i < words.len() {
        let hit = (i + 1..=words.len()).rev().find_map(|j| {
            let phrase = words[i..j].join("-");
            known
                .iter()
                .find(|(p, _)| *p == phrase)
                .map(|(_, a)| (j, a))
        });
        match hit {
            Some((j, a)) => {
                out.push_str(a);
                i = j;
            }
            None => {
                out.extend(words[i].chars().next());
                i += 1;
            }
        }
    }
    out
}

/// The whole name, checked: the role and the purpose are ids in dashes, the purpose at most 24 characters.
pub fn full(role: &str, purpose: &str, known: &[(String, String)]) -> Result<String> {
    if !is_name(role) {
        bail!("--role {role:?} is words in dashes, lowercase (builder, lane-coordinator)");
    }
    if !is_name(purpose) {
        bail!("--purpose {purpose:?} is a record's id: lowercase words in dashes (tad q find --text WORDS finds it)");
    }
    if purpose.len() > crate::text::NAME_MAX {
        bail!(
            "--purpose {purpose} is {} characters; a name is at most {} (make the record with a shorter --id)",
            purpose.len(),
            crate::text::NAME_MAX
        );
    }
    Ok(format!("{}--{role}--{purpose}", abbr(role, purpose, known)))
}

/// The known abbreviations from `tad q abbr --format json`: rows of {phrase, abbr}; none when the base has no
/// such query (a base not yet at the release that has it).
pub fn known() -> Vec<(String, String)> {
    let Ok(o) = std::process::Command::new("tad")
        .args(["q", "abbr", "--format", "json"])
        .output()
    else {
        return Vec::new();
    };
    if !o.status.success() {
        return Vec::new();
    }
    parse(&String::from_utf8_lossy(&o.stdout))
}

fn parse(json: &str) -> Vec<(String, String)> {
    let Ok(v) = serde_json::from_str::<serde_json::Value>(json) else {
        return Vec::new();
    };
    v.as_array()
        .map(|rows| {
            rows.iter()
                .filter_map(|r| {
                    Some((
                        r.get("phrase")?.as_str()?.to_string(),
                        r.get("abbr")?.as_str()?.to_string(),
                    ))
                })
                .collect()
        })
        .unwrap_or_default()
}

#[cfg(test)]
mod tests {
    use super::*;

    fn known() -> Vec<(String, String)> {
        [
            ("ideal-knowledge-base", "ikb"),
            ("ideal-agent", "ia"),
            ("ideal-agent-roles", "iar"),
            ("rust-ide-one", "rio"),
        ]
        .iter()
        .map(|(p, a)| (p.to_string(), a.to_string()))
        .collect()
    }

    #[test]
    fn initials_then_known_runs() {
        let k = known();
        assert_eq!(
            full("builder", "ideal-knowledge-base", &k).unwrap(),
            "bikb--builder--ideal-knowledge-base"
        );
        // the longest run wins: ideal-agent-roles is iar, not ia + r
        assert_eq!(
            full("coordinator", "ideal-agent-roles", &k).unwrap(),
            "ciar--coordinator--ideal-agent-roles"
        );
        assert_eq!(
            full("lane-coordinator", "rust-ide-one", &k).unwrap(),
            "lcrio--lane-coordinator--rust-ide-one"
        );
        // nothing known: initials of every word
        assert_eq!(
            full("builder", "ikb-makes-names", &[]).unwrap(),
            "bimn--builder--ikb-makes-names"
        );
        // a known run in the middle
        assert_eq!(
            full("builder", "fix-ideal-agent-docs", &k).unwrap(),
            "bfiad--builder--fix-ideal-agent-docs"
        );
    }

    #[test]
    fn refuses_what_is_no_name() {
        assert!(full("Builder", "x", &[]).is_err());
        assert!(full("builder", "has space", &[]).is_err());
        assert!(full("builder", "a--b", &[]).is_err());
        let long = full("builder", &format!("{}word", "word-".repeat(5)), &[]);
        assert!(long.unwrap_err().to_string().contains("at most 24"));
    }

    #[test]
    fn reads_the_query_rows() {
        let rows = parse(r#"[{"phrase":"ideal-knowledge-base","abbr":"ikb"},{"phrase":"x"}]"#);
        assert_eq!(
            rows,
            vec![("ideal-knowledge-base".to_string(), "ikb".to_string())]
        );
        assert!(parse("not json").is_empty());
    }
}
