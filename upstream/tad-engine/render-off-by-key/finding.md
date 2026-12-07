# A tad.toml key so `tad render` writes no pages for a base that renders on demand

A base that does not commit tad's table pages (one-research since 2026-12-07, by the author's word "Render on demand";
the pages are 1.8 MB over 43 files, nobody reads them, and each commit changes 9x the lines of the data) has to keep
them out of git with a `.gitignore` line, and still every record's `tad render` writes them into `docs/`.

Asked: one key in the repository's root `tad.toml`, beside `base`, for example `render = false`.
- `tad render` with the key writes no table pages and exits 0 (nothing to do).
- `tad render --docs DIR` still renders them to DIR when asked (CI uses it to check that they render).
- `tad check` and `tad canon` do not change; a base without the key behaves as today.

Why in tad: it is the program that renders and already owns `base` in the same file; ikb and the bases' scripts then
need no setting of their own. Wanted by: grenudi/one-research (item table-pages-off-by-key, which drops its
.gitignore line when the key exists); other bases follow only where no reader of their pages is left (the docs site
and the playbook's make rst/site read them, so those keep them).

From ideal-knowledge-base backlog docs-pages-rendered-in-ci. Draft: no tad-engine session was live to ask; to send
as an issue on creation-guidelines/tad-engine on the author's word.
