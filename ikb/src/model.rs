//! The contract of a knowledge base's records, built at run time from the headers of its records/*.sql:
//! one subcommand per record, one option per header parameter. tad reads the headers (tad::statements);
//! nothing here parses SQL. The same records feed the checking of a call, the help, the man page and the page.
use anyhow::{Context, Result};
use argenv::{ArgBinding, EnvBinding, Record};
use std::path::Path;
use tad::base::Base;
use tad::statements::{self, Kind, Param, Statement};

/// Every record of the place, in order.
pub fn load(root: &Path) -> Result<Vec<Statement>> {
    let base = Base::in_folder(root);
    statements::names_in(&base, Kind::Record)
        .iter()
        .map(|n| statements::load_in(&base, Kind::Record, n))
        .collect()
}

/// Every query of the place, in order.
pub fn load_queries(root: &Path) -> Vec<Statement> {
    let base = Base::in_folder(root);
    statements::names_in(&base, Kind::Query)
        .iter()
        .filter_map(|n| statements::load_in(&base, Kind::Query, n).ok())
        .collect()
}

pub fn has(s: &Statement, param: &str) -> bool {
    s.params.iter().any(|p| p.name == param)
}

/// The record's id is made from its brief (or title) when not given.
pub fn id_is_made(s: &Statement) -> bool {
    has(s, "id") && (has(s, "brief") || has(s, "title"))
}

/// The environment variable that fills a parameter when it is not given.
fn env_of(param: &str) -> Option<&'static str> {
    (param == "by").then_some("OCOECO_BY")
}

pub fn key(p: &Param) -> String {
    p.key()
}

/// The same records with each key prefixed by its record, so that the man page can tell same-named options apart.
pub fn records_prefixed(all: &[Statement]) -> Vec<Record> {
    let mut v = records(all);
    let mut i = 0;
    for s in all {
        for _ in &s.params {
            v[i].key = format!("{}_{}", s.name.replace('-', "_"), v[i].key);
            i += 1;
        }
    }
    v
}

fn record(s: &Statement, p: &Param) -> Record {
    let made = p.name == "id" && id_is_made(s);
    let mut summary = p.summary.clone();
    if made {
        summary.push_str(" (made from the brief or title when not given)");
    }
    if p.name == "material" {
        summary.push_str(" ('auto' makes research/ABOUT/DATE/)");
    }
    Record {
        key: p.key(),
        ty: "string".into(),
        default: None,
        allowed: vec![],
        separators: vec![],
        required: p.required && !made,
        stability: "stable".into(),
        since: None,
        deprecation: None,
        group: None,
        maps_to: None,
        example: None,
        observe: None,
        reviewed: None,
        summary: Some(summary),
        modified: None,
        source: None,
        env: env_of(&p.name).map(|n| EnvBinding {
            name: n.into(),
            aliases: vec![],
        }),
        arg: Some(ArgBinding {
            long: Some(p.name.clone()),
            short: None,
            arity: 1,
            value_name: Some(p.ty.name().to_uppercase()),
            negatable: false,
            repeatable: false,
            position: None,
        }),
        subcommands: vec![s.name.clone()],
    }
}

/// The records' parameters as contract records, each scoped to its subcommand.
pub fn records(all: &[Statement]) -> Vec<Record> {
    all.iter()
        .flat_map(|s| s.params.iter().map(move |p| record(s, p)))
        .collect()
}

/// The usage line: required options first, optional ones in brackets.
pub fn usage(s: &Statement) -> String {
    let mut u = format!("ikb {}", s.name);
    let made = id_is_made(s);
    for p in s
        .params
        .iter()
        .filter(|p| p.required && !(made && p.name == "id"))
    {
        u.push_str(&format!(" --{} {}", p.name, p.ty.name().to_uppercase()));
    }
    for p in s
        .params
        .iter()
        .filter(|p| !p.required || (made && p.name == "id"))
    {
        u.push_str(&format!(" [--{} {}]", p.name, p.ty.name().to_uppercase()));
    }
    u
}

fn param_line(s: &Statement, p: &Param) -> String {
    let made = p.name == "id" && id_is_made(s);
    // the usage line already marks what is required (no brackets); only a type that is not text, and a default, are said
    let mut how: Vec<String> = Vec::new();
    if p.ty.name() != "string" {
        how.push(p.ty.name().to_string());
    }
    if let Some(d) = &p.default {
        how.push(format!("default {d}"));
    }
    let how = if how.is_empty() {
        String::new()
    } else {
        format!(" ({})", how.join(", "))
    };
    let made_from = if made && !p.summary.contains("made from") {
        " (made from the brief or title when not given)"
    } else {
        ""
    };
    format!("--{}{}: {}{}", p.name, how, p.summary, made_from)
}

/// What `ikb help NAME` says.
pub fn help(s: &Statement) -> String {
    let mut t = format!("{}\n\n{}\n\n", s.summary, usage(s));
    for p in &s.params {
        t.push_str(&format!("  {}\n", param_line(s, p)));
    }
    t
}

/// The page `ikb page` prints: every record and query on one page, written from the records (and queries) of the base.
pub fn page(recs: &[Statement], queries: &[Statement]) -> String {
    let mut t = String::from(
        "# Recording into this knowledge base\n\n\
Printed by `ikb page` from this base's records/*.sql and queries/*.sql, for people to browse and never kept in a file (it would drift); an agent runs `ikb --help` and then `ikb help RECORD`, which say the same, record by record. Add to this knowledge base with `ikb RECORD --option value ...`; you need nothing else - not SQL, not the layout of the files.\n\n\
- A text option takes its text from a file with `@FILE`, or from standard input with `@-` (`--found @-`, once per call): long text and apostrophes need no quoting. `@@x` is the text `@x`.\n\
- A record is checked before it is kept; a wrong call says what is wrong and what is accepted, and nothing is changed. A record of an id that exists replaces it.\n\
- After a record `ikb` runs `tad canon` (`--skip-render` to batch several records and run it once), and says one line. Then land your change.\n\
- `--id` is made from the brief when you leave it out; `--date` is today; `--by` is `$OCOECO_BY`.\n\
- `ikb help RECORD` is this section alone; `ikb man` is the man page.\n\n## Records\n\n"
    );
    for s in recs {
        t.push_str(&format!(
            "### `ikb {}`\n\n{}\n\n```\n{}\n```\n\n",
            s.name,
            s.summary,
            usage(s)
        ));
        for p in &s.params {
            t.push_str(&format!("- {}\n", param_line(s, p)));
        }
        t.push('\n');
    }
    if !queries.is_empty() {
        t.push_str("## Asking\n\nAnswer from a query, never from `data/` or `docs/`: `tad q NAME --option value` (`--format csv` for long answers).\n\n");
        for s in queries {
            let opts: String = s
                .params
                .iter()
                .map(|p| {
                    if p.required {
                        format!(" --{} {}", p.name, p.ty.name().to_uppercase())
                    } else {
                        format!(" [--{}]", p.name)
                    }
                })
                .collect();
            t.push_str(&format!("- `tad q {}{}` - {}\n", s.name, opts, s.summary));
        }
    }
    t
}

/// The records a base keeps for machines (a feed, a derivation, a filing from a script): idealkb.toml's
/// `machine = [...]`. They run like any other but are left out of the help, the man page and the page. A base
/// with no pin has none; a pin that does not read is an error naming it, never an empty list.
pub fn machine(root: &Path) -> Result<Vec<String>> {
    let path = root.join("idealkb.toml");
    let text = match std::fs::read_to_string(&path) {
        Ok(t) => t,
        Err(e) if e.kind() == std::io::ErrorKind::NotFound => return Ok(Vec::new()),
        Err(e) => return Err(e).with_context(|| format!("reading {}", path.display())),
    };
    let pin: crate::pin::IdealkbToml = toml::from_str(&text)
        .with_context(|| format!("{} is not a pin ikb reads", path.display()))?;
    Ok(pin.machine)
}

#[cfg(test)]
mod tests {
    use super::*;

    fn base() -> std::path::PathBuf {
        let d = std::env::temp_dir().join(format!("ikb-test-{}", std::process::id()));
        std::fs::create_dir_all(d.join("records")).unwrap();
        std::fs::write(
            d.join("records/note.sql"),
            "-- A note.\n-- --id    string        YYYY-MM-DD-what\n-- --brief  string        in one line\n-- --by     string?       who\n-- --date   date = today  when\nINSERT INTO notes VALUES ($id);\n",
        )
        .unwrap();
        d
    }

    #[test]
    fn the_records_a_pin_keeps_for_machines() {
        let d = std::env::temp_dir().join(format!("ikb-test-machine-{}", std::process::id()));
        std::fs::create_dir_all(&d).unwrap();
        let pin = d.join("idealkb.toml");
        let _ = std::fs::remove_file(&pin);
        assert!(
            machine(&d).unwrap().is_empty(),
            "a base with no pin keeps none"
        );
        // a real pin, with own, machine and [why] (captured from google-walleye-lab, as in pin.rs)
        std::fs::write(
            &pin,
            include_str!("fixtures/google-walleye-lab-idealkb.toml"),
        )
        .unwrap();
        assert_eq!(machine(&d).unwrap(), ["test-run"]);
        std::fs::write(&pin, "version = \"0.40.1\"\nmachin = [\"test-run\"]\n").unwrap();
        let e = machine(&d).unwrap_err().to_string();
        assert!(e.contains("idealkb.toml is not a pin ikb reads"), "{e}");
        std::fs::remove_dir_all(&d).unwrap();
    }

    #[test]
    fn a_record_is_a_command_with_its_options() {
        let all = load(&base()).unwrap();
        assert_eq!(all.len(), 1);
        assert!(id_is_made(&all[0]));
        assert_eq!(
            usage(&all[0]),
            "ikb note --brief STRING [--id STRING] [--by STRING] [--date DATE]"
        );
        let recs = records(&all);
        assert!(recs.iter().find(|r| r.key == "brief").unwrap().required);
        assert!(!recs.iter().find(|r| r.key == "id").unwrap().required);
        assert_eq!(
            recs.iter()
                .find(|r| r.key == "by")
                .unwrap()
                .env
                .as_ref()
                .unwrap()
                .name,
            "OCOECO_BY"
        );
        assert!(page(&all, &[]).contains("### `ikb note`"));
    }
}
