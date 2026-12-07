//! `ikb name --role R --purpose ID [--domain D]`: the full name of an agent, ABBR--ROLE--DOMAIN--PURPOSE (ideal-agent's
//! decision 2026-12-07-abbr-role-domain-purpose). PURPOSE is a record's id in this base; DOMAIN is the repository whose
//! base holds it (a lane's name by --domain); ABBR is one part per name part joined by one dash: the initials of the
//! role's words, the domain's abbreviation in use or else its initials, the initials of the purpose's words - where a
//! run of words has an abbreviation in use (`abbr` of `things`, read by `tad q abbr`) it gives that abbreviation whole.
use anyhow::{bail, Context, Result};

fn is_name(s: &str) -> bool {
    !s.is_empty()
        && s.split('-').all(|w| {
            !w.is_empty()
                && w.chars()
                    .all(|c| c.is_ascii_lowercase() || c.is_ascii_digit())
        })
}

/// The initials of a run of words, a known phrase inside it taken whole (the longest run first).
fn part(words: &str, known: &[(String, String)]) -> String {
    let words: Vec<&str> = words.split('-').collect();
    let mut out = String::new();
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

/// The abbreviation: one part for the role, one for the domain, one for the purpose, joined by one dash. The role is
/// initials only; the domain and the purpose take an abbreviation in use where their words name a thing that has one.
pub fn abbr(role: &str, domain: &str, purpose: &str, known: &[(String, String)]) -> String {
    let role: String = role.split('-').filter_map(|w| w.chars().next()).collect();
    format!("{role}-{}-{}", part(domain, known), part(purpose, known))
}

/// The whole name, checked: role, domain and purpose are ids in dashes, the purpose at most 24 characters.
pub fn full(role: &str, domain: &str, purpose: &str, known: &[(String, String)]) -> Result<String> {
    for (what, v, hint) in [
        ("role", role, "builder, lane-coordinator"),
        (
            "domain",
            domain,
            "the repository or lane: rust-ide-one, walleye, top",
        ),
        (
            "purpose",
            purpose,
            "a record's id: tad q find --text WORDS finds it",
        ),
    ] {
        if !is_name(v) {
            bail!("--{what} {v:?} is lowercase words in dashes ({hint})");
        }
    }
    if purpose.len() > crate::text::NAME_MAX {
        bail!(
            "--purpose {purpose} is {} characters; a name is at most {} (make the record with a shorter --id)",
            purpose.len(),
            crate::text::NAME_MAX
        );
    }
    Ok(format!(
        "{}--{role}--{domain}--{purpose}",
        abbr(role, domain, purpose, known)
    ))
}

/// The repository this base belongs to: the last part of the origin remote's address, without `.git`.
pub fn repository() -> Result<String> {
    let o = std::process::Command::new("git")
        .args(["remote", "get-url", "origin"])
        .output()
        .context("running git to find the repository (give --domain instead)")?;
    if !o.status.success() {
        bail!("no origin remote to take the domain from: give --domain (the repository or lane the purpose is in)");
    }
    let url = String::from_utf8_lossy(&o.stdout);
    let last = url
        .trim()
        .trim_end_matches(".git")
        .rsplit(['/', ':'])
        .next();
    Ok(last.unwrap_or_default().to_string())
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
            ("rust-ide-one", "rio"),
            ("linux-phone-oco", "lpoco"),
        ]
        .iter()
        .map(|(p, a)| (p.to_string(), a.to_string()))
        .collect()
    }

    #[test]
    fn one_part_per_name_part() {
        let k = known();
        // the examples of the decision
        assert_eq!(
            full("builder", "ideal-knowledge-base", "owner", &k).unwrap(),
            "b-ikb-o--builder--ideal-knowledge-base--owner"
        );
        assert_eq!(
            full("builder", "rust-ide-one", "pacman-packages", &k).unwrap(),
            "b-rio-pp--builder--rust-ide-one--pacman-packages"
        );
        assert_eq!(
            full("coordinator", "top", "owner", &k).unwrap(),
            "c-t-o--coordinator--top--owner"
        );
        assert_eq!(
            full("lane-coordinator", "walleye", "owner", &k).unwrap(),
            "lc-w-o--lane-coordinator--walleye--owner"
        );
        // no abbreviation in use: the initials of every word
        assert_eq!(
            full("builder", "one-research", "ikb-makes-names", &[]).unwrap(),
            "b-or-imn--builder--one-research--ikb-makes-names"
        );
        // a known run inside the purpose is taken whole, the longest first
        assert_eq!(
            full("builder", "docs", "fix-ideal-knowledge-base", &k).unwrap(),
            "b-d-fikb--builder--docs--fix-ideal-knowledge-base"
        );
    }

    #[test]
    fn refuses_what_is_no_name() {
        assert!(full("Builder", "d", "x", &[]).is_err());
        assert!(full("builder", "d", "has space", &[]).is_err());
        assert!(full("builder", "d", "a--b", &[]).is_err());
        assert!(full("builder", "", "x", &[]).is_err());
        let long = full("builder", "d", &format!("{}word", "word-".repeat(5)), &[]);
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
