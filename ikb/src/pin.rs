//! The pin file of a base that follows ideal-knowledge-base (idealkb.toml): the one type that reads it, so its
//! JSON Schema (schema/idealkb.schema.json) is generated from here and a test holds it fresh. The file is written
//! by bin/follow.sh and bin/update-pins.sh; their first line names the schema of the release the pin names.

use schemars::JsonSchema;
use serde::Deserialize;
use std::collections::BTreeMap;

/// idealkb.toml: which release of ideal-knowledge-base a base follows, and which generic files it keeps as its own.
#[derive(Debug, Deserialize, JsonSchema)]
#[serde(deny_unknown_fields)]
#[allow(dead_code)]
pub struct IdealkbToml {
    /// Where the pin job finds the releases: OWNER/NAME of the repository (ideal-knowledge-base when not given).
    pub source: Option<String>,
    /// The release followed, MAJOR.MINOR.PATCH without the v.
    #[schemars(regex(pattern = r"^[0-9]+\.[0-9]+\.[0-9]+$"))]
    pub version: String,
    /// Generic files this base keeps as its own: the pin job and follow leave them as they are.
    #[serde(default)]
    pub own: Vec<String>,
    /// The records this base keeps for machines (a feed, a derivation, a filing from a script): ikb runs them like
    /// any other but leaves them out of the help, the man page and the page.
    #[serde(default)]
    pub machine: Vec<String>,
    /// Why each own file is kept: "FILE" = "the reason" or "FILE" = "upstream:ITEM" (bin/check-own.sh reads it).
    #[serde(default)]
    pub why: BTreeMap<String, String>,
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn the_schema_is_fresh() {
        schema_from_types::hold::<IdealkbToml>("../schema/idealkb.schema.json");
    }

    #[test]
    fn the_pins_of_the_bases_read() {
        let a: IdealkbToml = toml::from_str("version = \"0.35.0\"\nown = []\n").unwrap();
        assert_eq!(a.version, "0.35.0");
        let b: IdealkbToml =
            toml::from_str("source = \"x/y\"\nversion = \"0.1.0\"\nown = [\"queries/a.sql\"]\n")
                .unwrap();
        assert_eq!(b.own, ["queries/a.sql"]);
        let c: IdealkbToml =
            toml::from_str("version = \"0.40.1\"\nmachine = [\"feed\"]\n").unwrap();
        assert_eq!(c.machine, ["feed"]);
        // a real pin, captured from linux-phone-oco/google-walleye-lab at 04456dbf: own, machine and [why]
        let w: IdealkbToml =
            toml::from_str(include_str!("fixtures/google-walleye-lab-idealkb.toml")).unwrap();
        assert_eq!(w.machine, ["test-run"]);
        assert_eq!(w.why.len(), w.own.len());
        assert!(toml::from_str::<IdealkbToml>("version = \"1\"\nunknown = 1\n").is_err());
    }
}
