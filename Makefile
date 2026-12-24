# The checks every change passes, declared once (one-research's backlog item checks-declared-once): what land's local
# route runs on the merged tree before main moves (`land --route local`), and all GitHub's workflows run. tad and
# the released ikb are the pinned ones (bin/install-tad.sh, bin/install-ikb.sh, checksums checked), kept under the
# cache, one folder per pin - never the user's ~/.local/bin. The ikb built here is cargo's, wherever its target is.
SHELL := /bin/bash
TOOLS := $(or $(XDG_CACHE_HOME),$(HOME)/.cache)/ideal-knowledge-base/tools/$(shell cat bin/install-tad.sh bin/install-ikb.sh | sha256sum | cut -c1-16)
export PATH := $(TOOLS):$(PATH)
BUILT = $${CARGO_TARGET_DIR:-$(CURDIR)/target}/debug

.PHONY: land-check
land-check: $(TOOLS)/tad
	tad check
	tad canon && tad fmt
	@test -z "$$(git status --porcelain)" || { git status --short; echo "data/ or the .sql files are not what tad writes: run tad canon && tad fmt, and commit"; exit 1; }
	cd ikb && cargo fmt --check
	cd ikb && cargo clippy --all-targets --locked -- -D warnings
	cd ikb && cargo test --locked
	cargo build --locked -p ikb
	tad engine >/dev/null
	# ikb finds a base in a folder: the ikb built here, not the released one
	PATH="$(BUILT):$$PATH" sh bin/test-base-folder.sh
	PATH="$(BUILT):$$PATH" sh bin/test-names.sh
	PATH="$(BUILT):$$PATH" sh bin/test-compose.sh
	PATH="$(BUILT):$$PATH" sh bin/test-backlog-free.sh
	# what a hardware row is about is the base's to say: the marked part does not narrow it
	PATH="$(BUILT):$$PATH" sh bin/test-hardware-about.sh
	# what ikb lays into a base is tad fmt's layout: a base's own tad fmt changes nothing
	sh bin/test-fmt-laid.sh
	sh bin/test-pin-failures.sh
	sh bin/test-pin-takes-out.sh
	sh bin/test-pin-signs.sh
	sh bin/test-drop-rendered.sh
	PATH="$(BUILT):$$PATH" sh bin/test-tad-verbs.sh
	sh bin/test-close-older-rounds.sh
	# the life of a patch, recorded and read back, by the released ikb the pin names; in a release PR that release
	# is not published yet, so the ikb built from this very tree stands in (it is the one that release publishes)
	test -x $(TOOLS)/released/ikb || IKB_DEST=$(TOOLS)/released XDG_DATA_HOME=$(TOOLS)/share XDG_CONFIG_HOME=$(TOOLS)/config sh bin/install-ikb.sh || true
	test -x $(TOOLS)/released/ikb || install -D "$(BUILT)/ikb" .stand-in/ikb
	PATH="$(CURDIR)/.stand-in:$(TOOLS)/released:$$PATH" sh bin/test-upstream.sh
	PATH="$(CURDIR)/.stand-in:$(TOOLS)/released:$$PATH" sh bin/test-decisions.sh
	PATH="$(CURDIR)/.stand-in:$(TOOLS)/released:$$PATH" sh bin/test-ready.sh
	PATH="$(CURDIR)/.stand-in:$(TOOLS)/released:$$PATH" sh bin/test-turns.sh
	PATH="$(CURDIR)/.stand-in:$(TOOLS)/released:$$PATH" sh bin/test-things.sh
	PATH="$(CURDIR)/.stand-in:$(TOOLS)/released:$$PATH" sh bin/test-author-waits.sh
	PATH="$(CURDIR)/.stand-in:$(TOOLS)/released:$$PATH" sh bin/test-follow.sh
	PATH="$(CURDIR)/.stand-in:$(TOOLS)/released:$$PATH" sh bin/test-own.sh
	PATH="$(CURDIR)/.stand-in:$(TOOLS)/released:$$PATH" sh bin/test-send-up.sh
	PATH="$(CURDIR)/.stand-in:$(TOOLS)/released:$$PATH" sh bin/test-fork-tags.sh
	rm -rf .stand-in

$(TOOLS)/tad:
	TAD_DEST=$(TOOLS) sh bin/install-tad.sh
