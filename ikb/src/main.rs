//! ikb - record into a knowledge base by domain commands. Every record of the base (records/*.sql) is a
//! subcommand with its header's options; the man page and the page are written from the same headers. ikb
//! calls tad for the work and holds no table, no SQL and no layout of its own beyond the files a record names.
use anyhow::{bail, Context, Result};
use argenv_resolve::generate::{self, Program};
use argenv_resolve::*;
use std::path::Path;
use std::process::Command;
use tad::statements::Statement;

mod complete;
mod compose;
mod edit;
mod model;
mod name;
mod pin;
mod skew;
mod text;
mod verbs;

const ABOUT: &str =
    "Record into a knowledge base by domain commands read from its own records/*.sql";

contract! {
    /// The declaration.
    TABLES: String = Input {
        key:     "tables",
        ty:      Type::Path,
        default: Some(String::new()),
        arg:     Some(Arg { value_name: "FILE", ..Arg::long("tables") }),
        summary: "The base's declaration (default: tables.toml); its records/ and queries/ are read beside it",
        ..Input::EMPTY
    };

    /// A key value, for set and remove.
    KEY: String = Input {
        key:     "key",
        ty:      Type::String,
        arg:     Some(Arg { value_name: "VALUE", ..Arg::long("key") }),
        summary: "set, remove: the row's key value (repeat for a key of several fields)",
        ..Input::EMPTY
    };

    /// A field to change, for set.
    FIELD: String = Input {
        key:     "field",
        ty:      Type::String,
        arg:     Some(Arg { value_name: "NAME=VALUE", ..Arg::long("field") }),
        summary: "set: a field and its new value (repeat for several; @FILE or @- read text)",
        ..Input::EMPTY
    };

    /// Skip canon (the name is from when tad also rendered pages; callers in every base pass it).
    SKIP_RENDER: bool = Input {
        key:     "skip_render",
        ty:      Type::Bool,
        arg:     Some(Arg::long("skip-render")),
        summary: "Do not run tad canon after the record (run it once after several records)",
        ..Input::EMPTY
    };
}

fn usage(all: &[Statement]) -> String {
    let mut s = format!(
        "ikb {}: {ABOUT}\n\nusage: ikb RECORD --option value ...   (ikb help RECORD for one; ikb page for the whole)\n\nrecords of this base:\n",
        env!("CARGO_PKG_VERSION")
    );
    for r in all {
        s.push_str(&format!("  {:<18} {}\n", r.name, r.summary));
    }
    s.push_str("\nother commands:\n");
    for (n, d) in complete::FIXED {
        s.push_str(&format!("  {n:<18} {d}\n"));
    }
    s
}

fn main() {
    if let Err(e) = run() {
        eprintln!("ikb: {e:#}");
        std::process::exit(1);
    }
}

/// Work in the base, where tad finds it (tad::base::find: tables.toml up from here, else `base` of the repository's
/// tad.toml), so ikb and tad read one rule from anywhere in the repository.
fn enter_base() {
    let Ok(cwd) = std::env::current_dir() else {
        return;
    };
    if let Ok(Some(rel)) = tad::base::find(&cwd) {
        let _ = std::env::set_current_dir(cwd.join(rel));
    }
}

fn run() -> Result<()> {
    let args: Vec<String> = std::env::args().skip(1).collect();
    if flag_value(&args, "tables").is_none() {
        enter_base();
    }
    let tables = flag_value(&args, "tables").unwrap_or_else(|| "tables.toml".into());
    let root = tad::base::Base::in_folder(Path::new(""))
        .with_tables_file(tables.clone().into())
        .root();
    let all = model::load(&root)?;
    let hidden = model::machine(&root)?;
    let shown: Vec<Statement> = all
        .iter()
        .filter(|s| !hidden.contains(&s.name))
        .cloned()
        .collect();
    let first = args.first().map(String::as_str).unwrap_or("help");
    // --help (or -h) after any command says that command, the same way for a record and for the fixed ones
    if first != "help" && args[1..].iter().any(|a| a == "--help" || a == "-h") {
        print!("{}", command_help(first, &all)?);
        return Ok(());
    }
    match first {
        "-V" | "--version" => println!(
            "ikb {} (tad {} compiled in)",
            env!("CARGO_PKG_VERSION"),
            skew::COMPILED
        ),
        "help" | "-h" | "--help" => match args.get(1).filter(|a| !a.starts_with('-')) {
            None => print!("{}", usage(&shown)),
            Some(n) => print!("{}", command_help(n, &all)?),
        },
        "set" | "remove" => {
            skew::warn();
            let call = edit::parse(first, &args[1..])?;
            let said = if first == "set" {
                edit::set(&tables, std::path::Path::new("data"), &call)?
            } else {
                edit::remove(&tables, std::path::Path::new("data"), &call)?
            };
            if !call.skip_render {
                canon(&tables, "change")?;
                let written = compose::refresh(&tables)?;
                if !written.is_empty() {
                    println!("composed pages written: {}", written.join(", "));
                }
            }
            println!(
                "{said}{}",
                if call.skip_render {
                    "; run tad canon once you have changed all"
                } else {
                    "; canon done"
                }
            );
        }
        "name" => {
            let need = |f: &str| {
                flag_value(&args, f).with_context(|| {
                    format!("ikb name needs --{f}: ikb name --role ROLE --purpose ID")
                })
            };
            let domain = match flag_value(&args, "domain") {
                Some(d) => d,
                None => name::repository()?,
            };
            println!(
                "{}",
                name::full(&need("role")?, &domain, &need("purpose")?, &name::known())?
            );
        }
        "compose" => {
            let check = args.iter().any(|a| a == "--check");
            let off = compose::run(check, &tables)?;
            if check {
                if !off.is_empty() {
                    bail!(
                        "composed pages not what their query writes: {} (run ikb compose, and commit)",
                        off.join(", ")
                    );
                }
                println!("composed pages fresh");
            } else {
                println!("composed: {} page(s) written", off.len());
            }
        }
        "tad-verbs" => {
            let dir = args.get(1).map(String::as_str).unwrap_or(".");
            let found = verbs::unknown_calls(Path::new(dir))?;
            if !found.is_empty() {
                for f in &found {
                    println!("{f}");
                }
                bail!(
                    "{} call(s) of a tad verb the pinned tad does not have",
                    found.len()
                );
            }
            println!("every tad verb called is one tad has");
        }
        "completions" => {
            let shell = args.get(1).map(String::as_str).unwrap_or("");
            print!(
                "{}",
                complete::script(shell).with_context(|| format!("completions for bash, zsh, fish or nushell; '{shell}' is none of them (ikb completions SHELL)"))?
            );
        }
        "complete" => {
            let cur = args
                .iter()
                .find_map(|a| a.strip_prefix("--cur="))
                .unwrap_or("");
            let words: Vec<String> = args[1..]
                .iter()
                .filter(|a| !a.starts_with("--cur=") && !a.starts_with("--tables"))
                .cloned()
                .collect();
            for c in complete::candidates(&shown, &words, cur) {
                println!("{c}");
            }
        }
        "page" | "man" => {
            let fixed = Contract::records();
            let resolved = Invocation {
                args: &args,
                env: &ProcessEnv,
            }
            .resolve(&fixed);
            handle_problems(&lint(&fixed, &resolved), OnProblems::FailOnError);
            if first == "man" {
                let commands: Vec<generate::Command> = shown
                    .iter()
                    .map(|s| generate::Command {
                        name: &s.name,
                        summary: &s.summary,
                    })
                    .chain(complete::FIXED.iter().map(|(n, d)| generate::Command {
                        name: n,
                        summary: d,
                    }))
                    .collect();
                let date = tad::today();
                let program = Program {
                    name: "ikb",
                    version: env!("CARGO_PKG_VERSION"),
                    about: ABOUT,
                    commands: &commands,
                    exit_status: &[
                        ("0", "done"),
                        (
                            "1",
                            "the record was refused or the call is wrong - nothing was kept",
                        ),
                        ("2", "the invocation is wrong"),
                    ],
                    see_also: &["tad(1)", "git(1)"],
                    date: &date,
                    asked: &[],
                };
                print!(
                    "{}",
                    generate::man_page(
                        &program,
                        &[fixed, model::records_prefixed(&shown)].concat()
                    )?
                );
            } else {
                print!("{}", model::page(&shown, &model::load_queries(&root)));
            }
        }
        name => record(&root, &tables, find(&all, name)?)?,
    }
    Ok(())
}

fn find<'a>(all: &'a [Statement], name: &str) -> Result<&'a Statement> {
    all.iter().find(|s| s.name == name).with_context(|| {
        format!(
            "'{name}' is not a record of this base; they are: {}\n\n(ikb help lists them with what they do)",
            all.iter().map(|s| s.name.as_str()).collect::<Vec<_>>().join(", ")
        )
    })
}

fn flag_value(args: &[String], flag: &str) -> Option<String> {
    let long = format!("--{flag}");
    args.iter().enumerate().find_map(|(i, a)| {
        if *a == long {
            args.get(i + 1).cloned()
        } else {
            a.strip_prefix(&format!("{long}=")).map(str::to_string)
        }
    })
}

fn record(root: &Path, tables: &str, s: &Statement) -> Result<()> {
    skew::warn();
    let model = [Contract::records(), model::records(std::slice::from_ref(s))].concat();
    let args: Vec<String> = std::env::args().skip(1).collect();
    let resolved = Invocation {
        args: &args,
        env: &ProcessEnv,
    }
    .resolve(&model);
    handle_problems(&lint(&model, &resolved), OnProblems::FailOnError);
    let stdin_uses = s
        .params
        .iter()
        .filter(|p| resolved.raw(&model::key(p)) == Some("@-"))
        .count();
    if stdin_uses > 1 {
        bail!("@- (standard input) is given to {stdin_uses} options; it can be read once - put the other texts in files (@FILE)");
    }
    // what was given, by an option or by its variable; a default is tad's to apply
    let mut given: Vec<(String, String)> = Vec::new();
    for p in &s.params {
        let k = model::key(p);
        if matches!(resolved.source(&k), Some(Source::Arg) | Some(Source::Env)) {
            let raw = resolved.raw(&k).unwrap_or_default();
            if raw.is_empty() {
                // a record that only updates keeps a field it is not given: an empty value there would be kept
                // quietly, as if it had cleared the field (it did not) - so it is refused, naming the ways
                if s.body.contains("UPDATE") && !s.body.contains("INSERT") {
                    bail!(
                        "--{} is empty: {} keeps what it is not given, so an empty value would clear nothing; to clear a field use `ikb set TABLE --key K --field {}=` (a wait: `ikb backlog-free --id ID --why ...`), or leave the option out",
                        p.name.replace('_', "-"),
                        s.name,
                        p.name
                    );
                }
                continue; // an empty value is not a value: the option is not given
            }
            given.push((p.name.clone(), text::expand(raw, &mut std::io::stdin())?));
        }
    }
    fn get(given: &[(String, String)], n: &str) -> Option<String> {
        given.iter().find(|(k, _)| k == n).map(|(_, v)| v.clone())
    }
    let date = get(&given, "date").unwrap_or_else(tad::today);
    let mut said = Vec::new();
    if model::id_is_made(s) && get(&given, "id").is_none() {
        let from = get(&given, "brief")
            .or_else(|| get(&given, "title"))
            .unwrap_or_default();
        let dated = s
            .params
            .iter()
            .any(|p| p.name == "id" && p.summary.starts_with("YYYY-MM-DD"));
        let id = text::slug(&from, dated.then_some(date.as_str()));
        said.push(format!("id {id}"));
        given.push(("id".into(), id));
    }
    // a file option names a place in the base's structure; `auto` makes the conventional one
    for (name, what) in [("material", "research material"), ("file", "upstream item")] {
        if let Some(i) = given.iter().position(|(k, v)| k == name && v == "auto") {
            given[i].1 = if name == "material" {
                let about = get(&given, "about")
                    .context("--material auto needs --about: the folder is research/ABOUT/DATE/")?;
                format!("research/{about}/{date}/")
            } else {
                let up = get(&given, "upstream")
                    .context("--file auto needs --upstream: the folder is upstream/UPSTREAM/ID/")?;
                let id = get(&given, "id")
                    .context("--file auto needs --id (or a title to make it from)")?;
                format!("upstream/{up}/{id}/")
            };
        }
        if let Some(m) = get(&given, name) {
            let path = std::path::Path::new(&m);
            if path.is_absolute()
                || path
                    .components()
                    .any(|c| c == std::path::Component::ParentDir)
            {
                bail!("--{name} {m} is not a path in this repository: name it from the repository's root, without ..");
            }
            // research keeps only the material behind an item, never the item: refused before anything is made
            let first = path
                .components()
                .find(|c| *c != std::path::Component::CurDir);
            if name == "file" && first == Some(std::path::Component::Normal("research".as_ref())) {
                bail!("--file {m} is under research/: an outgoing series, its cover letter, send notes or drafts go in upstream/DESTINATION/ITEM/ (--file auto) or the base's own place for them; research keeps only the material behind it");
            }
            let place = root.join(path);
            // an upstream item may be one file the base already keeps (a contributing base's round of drafts)
            if place.is_file() {
                if name == "material" {
                    bail!("--{name} {m} is a file; it names a folder to put the {what} in");
                }
                said.push(format!("{name} {m}"));
                continue;
            }
            std::fs::create_dir_all(&place)?;
            said.push(format!("{name} folder {m}"));
        }
    }
    let mut cmd = Command::new("tad");
    cmd.arg("record")
        .arg(&s.name)
        .arg(format!("--tables={tables}"));
    for (k, v) in &given {
        cmd.arg(format!("--{k}={v}"));
    }
    let out = cmd
        .output()
        .context("running tad (is it installed? ./bin/install-tad.sh)")?;
    if !out.status.success() {
        eprint!(
            "{}{}",
            String::from_utf8_lossy(&out.stdout),
            String::from_utf8_lossy(&out.stderr)
        );
        bail!("{} was refused; nothing was kept", s.name);
    }
    // a record that only updates must say it changed something: tad prints `changed: TABLE` when it did (on stdout, or on stderr once rows own stdout)
    let only_updates = s.body.contains("UPDATE") && !s.body.contains("INSERT");
    if only_updates
        && ![&out.stdout, &out.stderr].iter().any(|s| {
            String::from_utf8_lossy(s)
                .lines()
                .any(|l| l.starts_with("changed:"))
        })
    {
        bail!(
            "{} matched no row or changed nothing (the item may not exist, or already says this); nothing was kept",
            s.name
        );
    }
    if !Contract::SKIP_RENDER
        .get_from_or_default(&resolved)
        .unwrap_or(false)
    {
        canon(tables, "record")?;
        said.push("canon done".into());
        let written = compose::refresh(tables)?;
        if !written.is_empty() {
            said.push(format!("composed pages written: {}", written.join(", ")));
        }
    } else {
        said.push("run tad canon once you have recorded all".into());
    }
    let id = get(&given, "id");
    println!(
        "recorded {}{}: {}",
        s.name,
        id.as_ref().map(|i| format!(" {i}")).unwrap_or_default(),
        said.join("; ")
    );
    // an id without a date is a purpose's name: said on a line of its own, for the session that takes it up
    let dated = s
        .params
        .iter()
        .any(|p| p.name == "id" && p.summary.starts_with("YYYY-MM-DD"));
    if let (Some(i), false) = (id, dated) {
        println!("name {i}");
    }
    Ok(())
}

/// What `ikb help NAME` and `ikb NAME --help` say: a record's options from its header, a fixed command's
/// usage and its options from the contract.
fn command_help(name: &str, all: &[Statement]) -> Result<String> {
    if let Some(s) = all.iter().find(|s| s.name == name) {
        return Ok(model::help(s));
    }
    let said = complete::FIXED
        .iter()
        .find(|(n, _)| *n == name)
        .map(|(_, d)| *d)
        .with_context(|| {
            format!("'{name}' is not a command or a record of this base (ikb --help lists them)")
        })?;
    let usage = match name {
        "set" => "ikb set TABLE --key K [--key K2] --field NAME=VALUE [--field ...] [--skip-render] [--tables FILE]",
        "remove" => "ikb remove TABLE --key K [--key K2] [--skip-render] [--tables FILE]",
        "completions" => "ikb completions bash|zsh|fish|nushell",
        "compose" => "ikb compose [--check]",
        "tad-verbs" => "ikb tad-verbs [DIR]",
        "name" => "ikb name --role ROLE --purpose ID [--domain D] [--tables FILE]",
        "help" => "ikb help [COMMAND]",
        _ => "ikb page|man [--tables FILE]",
    };
    let wanted: &[&str] = match name {
        "set" => &["key", "field", "skip_render", "tables"],
        "remove" => &["key", "skip_render", "tables"],
        "page" | "man" => &["tables"],
        _ => &[],
    };
    let mut t = format!("{said}\n\n{usage}\n\n");
    for r in Contract::records()
        .iter()
        .filter(|r| wanted.contains(&r.key.as_str()))
    {
        t.push_str(&format!(
            "  {}: {}\n",
            r.arg_labels().join(", "),
            r.summary.clone().unwrap_or_default()
        ));
    }
    Ok(t)
}

/// `tad canon` after a record or a change (WHAT names which, for its error): the data written back canonical. tad
/// renders no pages any more (tad-engine decision 2026-12-11-tad-drops-render), so canon is the one step.
fn canon(tables: &str, what: &str) -> Result<()> {
    let o = Command::new("tad")
        .arg("canon")
        .args(table_args(tables))
        .output()?;
    if !o.status.success() {
        eprint!(
            "{}{}",
            String::from_utf8_lossy(&o.stdout),
            String::from_utf8_lossy(&o.stderr)
        );
        bail!("tad canon failed after the {what}");
    }
    Ok(())
}

/// The `--tables` argument for tad canon: given only when the caller named a declaration other than the default.
/// Without it tad finds the base itself, as ikb has already.
fn table_args(tables: &str) -> Vec<String> {
    if tables == "tables.toml" {
        Vec::new()
    } else {
        vec![format!("--tables={tables}")]
    }
}

#[cfg(test)]
mod tests {
    use super::table_args;

    #[test]
    fn the_default_declaration_is_left_to_tad() {
        assert!(table_args("tables.toml").is_empty());
        assert_eq!(table_args("other.toml"), vec!["--tables=other.toml"]);
    }
}
