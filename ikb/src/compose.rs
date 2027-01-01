//! `ikb compose`: write every composed page of a base from the named query its row names, or with `--check`
//! say which page is not what its query writes. A page is the md column of its query's rows, each followed by
//! a newline - the same bytes `tad q QUERY --format json | jq -r '.[].md'` gives.

use anyhow::{bail, Context, Result};
use std::path::Path;
use std::process::Command;

/// One composed page: where it is written, the query that writes it, the value the query is asked with.
pub struct Page {
    pub page: String,
    pub query: String,
    pub param: Option<String>,
}

fn tad(args: &[&str]) -> Result<String> {
    let o = Command::new("tad")
        .args(args)
        .output()
        .context("tad is not on the path (sh bin/install-tad.sh)")?;
    if !o.status.success() {
        bail!(
            "tad {} failed: {}",
            args.join(" "),
            String::from_utf8_lossy(&o.stderr).trim()
        );
    }
    Ok(String::from_utf8_lossy(&o.stdout).into_owned())
}

/// composed_pages is idealkb's table, in the part of tables.toml between idealkb:begin and idealkb:end. A base that
/// names tables.toml in idealkb.toml's `own` is not laid that part, so a release's later tables never reach it -
/// said here, from the declaration, before tad is asked of a table it does not have.
fn declared(tables: &str) -> Result<()> {
    if crate::edit::declaration(tables)?
        .tables
        .contains_key("composed_pages")
    {
        return Ok(());
    }
    bail!(
        "{tables} declares no table composed_pages, so there are no composed pages to write. It is idealkb's table, \
         in its part of tables.toml between idealkb:begin and idealkb:end. When idealkb.toml's own names tables.toml, \
         the follow lays none of that part, and the release's later tables (composed_pages, turns, hardware) never \
         arrive. Take tables.toml out of own: the base's lines outside the markers are kept."
    )
}

/// The rows of composed_pages, from `tad sql ... --format json`.
pub fn pages() -> Result<Vec<Page>> {
    let json = tad(&[
        "sql",
        "SELECT page, query, param FROM composed_pages ORDER BY page",
        "--format",
        "json",
    ])?;
    parse_pages(&json)
}

pub fn parse_pages(json: &str) -> Result<Vec<Page>> {
    let v: serde_json::Value = serde_json::from_str(json).context("composed_pages is not JSON")?;
    let rows = v.as_array().context("composed_pages is not a list")?;
    rows.iter()
        .map(|r| {
            let s = |k: &str| r.get(k).and_then(|x| x.as_str()).map(str::to_string);
            Ok(Page {
                page: s("page").context("a composed page has no page")?,
                query: s("query").context("a composed page has no query")?,
                param: s("param").filter(|p| !p.is_empty()),
            })
        })
        .collect()
}

/// The md column of the query's rows, each followed by a newline.
pub fn text_of(json: &str) -> Result<String> {
    let v: serde_json::Value =
        serde_json::from_str(json).context("the query did not answer JSON")?;
    let rows = v.as_array().context("the query did not answer a list")?;
    let mut out = String::new();
    for r in rows {
        let md = r
            .get("md")
            .and_then(|m| m.as_str())
            .context("a row of the query has no md column")?;
        out.push_str(md);
        out.push('\n');
    }
    Ok(out)
}

fn written(p: &Page) -> Result<String> {
    let mut args = vec!["q", p.query.as_str()];
    if let Some(of) = &p.param {
        args.extend(["--of", of.as_str()]);
    }
    args.extend(["--format", "json"]);
    text_of(&tad(&args)?).with_context(|| format!("page {}", p.page))
}

/// Rewrites the composed pages after a record changed the data, so that a page never stands behind its rows: nothing
/// when the base declares no composed_pages; the pages written otherwise.
pub fn refresh(tables: &str) -> Result<Vec<String>> {
    if declared(tables).is_err() {
        return Ok(Vec::new());
    }
    run(false, tables)
}

/// The .md files under a folder, each as the path from the folder's own start (`docs/composed/a/b.md`).
fn md_files(dir: &Path, out: &mut Vec<String>) {
    let Ok(read) = std::fs::read_dir(dir) else {
        return;
    };
    for e in read.flatten() {
        let p = e.path();
        if p.is_dir() {
            md_files(&p, out);
        } else if p.extension().is_some_and(|x| x == "md") {
            out.push(p.to_string_lossy().into_owned());
        }
    }
}

/// The pages `ikb compose` wrote, one path a line, kept in the base's folder: what lets a page whose row was
/// removed be known even where it stands outside docs/composed/.
const MANIFEST: &str = ".composed-pages";

/// Write every page (or, with `check`, compare); a page no row names is taken out (or, with `check`, named). Returns the pages that were not what their query writes:
/// changed when writing, differing or missing when checking.
pub fn run(check: bool, tables: &str) -> Result<Vec<String>> {
    declared(tables)?;
    let mut off = Vec::new();
    let rows = pages()?;
    // a page under docs/composed/ that no row names is one whose row was removed: it stands and goes stale unseen
    let mut left = Vec::new();
    md_files(Path::new("docs/composed"), &mut left);
    left.sort();
    // and one outside docs/composed/ (docs/NAME.md, docs/NAME.rst) that compose wrote once: the manifest lists
    // every page it wrote, so a listed page no row names is named the same way
    if let Ok(listed) = std::fs::read_to_string(MANIFEST) {
        left.extend(listed.lines().filter(|l| !l.is_empty()).map(str::to_string));
    }
    left.sort();
    left.dedup();
    for f in left {
        if !rows.iter().any(|p| Path::new(&p.page) == Path::new(&f)) {
            if Path::new(&f).exists() {
                off.push(format!("{f} (no row names it)"));
            }
            if !check {
                let _ = std::fs::remove_file(&f);
            }
        }
    }
    // the manifest is kept only once it stands (a base not yet written by this ikb is not failed for lacking it)
    let mut names: Vec<&str> = rows.iter().map(|p| p.page.as_str()).collect();
    names.sort();
    let manifest: String = names.iter().map(|n| format!("{n}\n")).collect();
    if !check || Path::new(MANIFEST).exists() {
        let has = std::fs::read_to_string(MANIFEST).ok();
        if has.as_deref() != Some(manifest.as_str()) {
            if check {
                off.push(format!("{MANIFEST} (the pages compose wrote)"));
            } else {
                std::fs::write(MANIFEST, &manifest)?;
            }
        }
    }
    for p in rows {
        let want = written(&p)?;
        let path = Path::new(&p.page);
        let has = std::fs::read_to_string(path).ok();
        if has.as_deref() == Some(want.as_str()) {
            continue;
        }
        off.push(p.page.clone());
        if !check {
            if let Some(dir) = path.parent() {
                std::fs::create_dir_all(dir)?;
            }
            let tmp = format!("{}.tmp", p.page);
            std::fs::write(&tmp, &want)?;
            std::fs::rename(&tmp, path)?;
        }
    }
    Ok(off)
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn a_page_is_each_md_row_and_a_newline() {
        let j = r##"[{"md":"# A\n"},{"md":"b"}]"##;
        assert_eq!(text_of(j).unwrap(), "# A\n\nb\n");
        assert!(text_of(r#"[{"x":1}]"#).is_err());
    }

    #[test]
    fn the_rows_name_page_query_and_param() {
        let j = r#"[{"page":"docs/composed/a.md","query":"a","param":null},{"page":"docs/composed/concepts/b.md","query":"concept","param":"b"}]"#;
        let p = parse_pages(j).unwrap();
        assert_eq!(p.len(), 2);
        assert_eq!(p[0].param, None);
        assert_eq!(p[1].param.as_deref(), Some("b"));
    }
}
