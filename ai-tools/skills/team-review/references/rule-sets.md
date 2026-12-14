# Rule-set layers (registry and resolution)

`team-review` composes a review from layers. The wrapper logic knows none of
them by name: each language, domain and rule set is an entry in
`references/rule-sets.json`. Rules themselves stay in the skill that owns
them; the registry only routes to them and lists the rule IDs a review must
be able to cite.

| Layer | What it brings | Where it is declared |
|---|---|---|
| Base | OCR engine (`open-code-review-delegate`), built-in system rules, generic gates (e.g. provider boundary) | `base` |
| Language | Language skill (e.g. `elixir-review`) and, optionally, a rule set | `languages[]` |
| Domain | Domain skill + style guide, its OCR rule set, gate rule IDs | `domains[]` |
| Repo | `<repo>/.opencodereview/rule.json` committed by the team | detected, never registered |

## How OCR combines rule sources

Verified with `ocr` 1.14.6. Per file, OCR picks **one** rule group by
precedence: `--rule` file (`source: custom`) > repo
`.opencodereview/rule.json` (`project`) > `~/.opencodereview/rule.json`
(`global`) > built-in (`system`). Sources are not concatenated: a file that
matches the domain rule set gets the domain text plus the system rules (when
`merge_system_rule: true`), not the global language text. Files the domain
rule set doesn't match fall through to global/system. Only one `--rule` file
can be passed, so the language layer's checks that are not in the rule set
are applied host-side by loading the language skill.

## Resolution policy

1. Repo `.opencodereview/rule.json` exists → OCR uses it; do not pass
   `--rule` by default (team decision wins, same as `elixir-review-wenia`
   Step 3). Still run `verify`; if the domain IDs are missing, tell the user
   and ask whether to pass the domain rule set with `--rule`.
2. No repo rule and a domain was selected → pass the domain rule set with
   `--rule <realpath>` to every `ocr delegate preview/rule` and
   `ocr review/scan` call.
3. Domain selected but its rule set can't be found or parsed → **stop**.
   Report the paths tried. Never continue silently on global/system rules.
4. No domain selected → OCR defaults (global/system); no warning needed
   beyond saying so in the report.

The rule set path is resolved from the skill name, not hardcoded. Search
order: `$TEAM_REVIEW_SKILL_ROOTS` (path-separated), `.agents/skills` in the
repo and each ancestor directory, `~/.agents/skills`, then the directory
that physically holds `team-review` (its realpath parent, so symlinked
installs resolve to the dotfiles source). The result is `realpath`-ed.

## Commands

All run from the repo root (or pass `--repo`). `S` is the script inside this
skill:

```bash
S="$(realpath ~/.agents/skills/team-review)/scripts/rule-set.py"

python3 "$S" detect                      # suggested layers for the intake
python3 "$S" resolve --domain <id>       # decision + the --rule argument (JSON)
python3 "$S" verify  --domain <id> <reviewable files...>
```

`resolve` exits 1 when a selected domain can't be resolved. `verify` runs
`ocr delegate rule --format json [--rule <rule-set>] -- <files>` and, per
file, reports the OCR source, whether the domain rule text was applied
(`marker`), which gates fire, and which gate rule IDs were found or are
missing. It exits 2 on any gap: the domain layer must not be declared
covered.

To get the flag for OCR commands:

```bash
RULE=$(python3 "$S" resolve --domain <id> | jq -r '.rule_arg | join(" ")')
ocr delegate preview --format json $RULE --from <base> --to <head>
ocr delegate rule    --format json $RULE <files...>
```

`$RULE` is empty when the repo rule or OCR defaults apply.

## Registry schema

```jsonc
{
  "base": {
    "gates": {
      "<gate>": { "doc": "references/<gate>.md", "paths": ["<glob>", ...] }
    }
  },
  "languages": [{
    "id": "<id>", "skill": "<skill or null>", "extensions": [".x"],
    "rules_note": "<which OCR rules apply: global rule.json or system>"
  }],
  "domains": [{
    "id": "<id>", "language": "<language id>",
    "skill": "<domain review skill>", "style_guide": "<skill or null>",
    "detect": { "any_path": ["<glob dir>"], "file_contains": {"<file>": "<text>"},
                "repo_name_regex": "<regex>" },
    "rule_set": { "skill": "<skill>", "path": "<rel path>", "marker": "<text in rule>" },
    "gates": {
      "<gate>": { "paths": ["<glob>"], "rule_ids": ["<ID in rule set>"],
                  "style_guide_ids": { "<ID>": "<style guide reference file>" } }
    }
  }]
}
```

- `marker`: a string present in every rule of the rule set; `verify` uses it
  to prove the domain text reached each matching file.
- `rule_ids`: IDs that must appear in the OCR-resolved rule for gate files.
  Keep them to IDs the rule set really cites.
- `style_guide_ids`: IDs the gate must cite that the rule set doesn't carry;
  the reviewer reads them from the style guide file named.
- Globs: `**` crosses directories, `*` doesn't, `{a,b}` alternates.
- A language has no `rule_set` of its own: it relies on the global
  `rule.json` or the system rules. To pass a language-wide rule set with
  `--rule`, register it as a `domains[]` entry with that `language` (for
  example a team-agnostic `typescript-strict`), so it is selected like any
  other domain.

## Adding a language, domain or rule set

No change to `SKILL.md` or the script:

1. **Language**: add a `languages[]` entry with its extensions and its
   review skill (`null` if none). `detect` will propose it.
2. **Domain**: create or install the domain review skill with its rule set
   (`references/<name>-rule.json`, OCR format, every rule carrying the same
   marker). Add a `domains[]` entry: `language`, `skill`, `style_guide`,
   `detect` signals, `rule_set`, and the rule IDs per gate.
3. **Gate**: add it under `base.gates` with a language-neutral checklist doc
   and path globs; domains add their IDs under `domains[].gates.<gate>`.
4. Run `detect`, `resolve --domain <id>` and `verify --domain <id>` on a real
   file of that stack and keep the output as evidence.
