---
name: team-review
description: >
  Review code TOGETHER with the human as a team: the agent drives the
  open-code-review engine while the human participates step by step
  (architecture overview first, then layered blocks, findings validated one by
  one with business context, comments approved before publishing). On
  activation it runs an intake that asks what it needs — scope, whether the PR
  is the reviewer's own (fix path) or a teammate's (comment path), what the
  review wraps (ocr alone, plus a language skill, or plus a domain skill such
  as elixir-review-wenia), and how guided to be — no language skill is ever
  loaded without confirmation. Layers (language, domain, OCR rule set,
  conditional gates such as provider boundary) come from a registry, and the
  selected domain's rule set is resolved and verified before reviewing.
  Activate ONLY on explicit request: $team-review,
  or phrasing like "revisemos este PR juntos", "revísame paso a paso", "quiero
  participar en la review", "let's review this together", "walk me through
  this PR". Do NOT activate for plain review requests ("review this",
  "revísame esto") — those stay on the fast automatic path.
---

# Team Review — Participatory Reviews on the OCR Engine

Stack-agnostic wrapper. OCR has no native team/participatory mode (its CLI
offers `--effort`, `--rule`, `--background`, `--tools`, `--resume`, but no
human gates), so this skill implements the gates host-side while OCR provides
the deterministic engine: file selection, rule resolution, bundling, and
positioning.

## Step 0 — Intake: establish the contract (ask once, don't make the user write it)

Never assume the answers, but also never make the user type them blind. On
activation, detect context and ask a single compact intake, pre-filled with
what you detected so the user only confirms or corrects. Detection comes from
the layer registry (`references/rule-sets.json`, explained in
`references/rule-sets.md`), not from stack names written here:

```bash
S="$(realpath ~/.agents/skills/team-review)/scripts/rule-set.py"
python3 "$S" detect            # in the repo: languages, domain candidates, gates
```

Add what the script doesn't see: `.opencodereview/rule.json`, `AGENTS.md`,
the PR's changed files. State your detection and ask the 4 items in one
message:

1. **Scope** — which PR / commit / branch / workspace (number + repo, or refs).
   If you can infer it from the conversation, propose it.
2. **Ownership — whose PR is it?** This decides the deliverable:
   - **Yours → fix path:** the review can end by applying approved fixes to
     your working branch (still one approval per finding; commit only when you
     say so).
   - **Someone else's → comment path:** read-only. The deliverable is a review:
     approved inline comments published in one review via `gh`; never commit or
     push to their branch.
   Default the suggestion from context; ask explicitly if unclear.
3. **What to wrap (layers)** — propose 2–3 options from detection and let the
   user pick:
   - **(a) ocr alone** — base layer only, any stack.
   - **(b) ocr + language layer** — the `skill` of a detected `languages[]`
     entry (e.g. `elixir-review` when `.ex/.exs` dominate). Entries with
     `skill: null` mean ocr alone for that stack.
   - **(c) ocr + domain layer** — a `domains[]` entry from
     `domain_candidates` (e.g. `wenia`). Its `skill` loads its own style
     guide and repo overrides, and its `rule_set` is passed to OCR (Step 2).
   Load `open-code-review-delegate` first, then ONLY the chosen skills. A Node
   project must never end up with `elixir-review`: ask rather than assume.
   Record the chosen domain id; Step 2 needs it.
4. **Mode** — default is guided (gates at each phase). Offer *"hazlo rápido"*
   to skip gates and run the chosen target's automatic flow.

Present it so the user can answer in one line, e.g.:
> Detecté: repo SRV_0007 (Elixir + Wenia), target sugerido **con wenia**.
> ¿Confirmas? Dime también: **¿es tu PR o de un compañero?** y el número/ref.
> Respuesta esperada: "de un compañero, PR #592, con wenia, guiado".

Record the agreed contract for the session and reuse it on follow-up requests
without re-asking. If the user opens with a full instruction already (scope +
ownership + target), skip the parts they answered.

Fast path, same session: if the user says "hazlo rápido / just do it
automatically", skip every human gate below and run the chosen target's
automatic flow (equivalent to invoking that skill directly). Step 2
(resolve and verify the rule set) still runs: speed never downgrades the
selected domain layer silently.

## Step 1 — Adopt the collaborative protocol (reference, don't duplicate)

Load `collaborative-pr-review` and follow its Phases 0–5 as the interaction
contract: recon in an isolated worktree, intent reconstruction with reviewer
confirmation, architecture map with an agreed layered plan, block-by-block
loop with targeted questions, verification of every finding, draft → approve
→ publish via its `references/comment-templates.md` (GitHub recipe included).
That skill owns the protocol; this skill owns target selection and OCR
wiring. On any conflict about process, `collaborative-pr-review` wins; on
coverage and positioning, OCR wins.

## Step 2 — Resolve and verify the rule set (before any review)

Run in the review worktree (policy and schema in `references/rule-sets.md`):

```bash
python3 "$S" resolve --domain <id>    # omit --domain for (a)/(b)
RULE=$(python3 "$S" resolve --domain <id> | jq -r '.rule_arg | join(" ")')
```

- `decision: repo` → the repo's `.opencodereview/rule.json` applies; `$RULE`
  is empty.
- `decision: domain` → `$RULE` is `--rule <realpath of the domain rule
  set>`; pass it to every `ocr delegate preview/rule` and `ocr review/scan`
  call, including foreign PRs with no commit access.
- Exit 1 / `decision: unresolved` → **stop and tell the user**. Show the
  paths tried. Do not review with the generic rules as if the domain layer
  were loaded; continue only if the user explicitly downgrades to (a)/(b).

After `preview`, verify the resolved rules on the reviewable files:

```bash
python3 "$S" verify --domain <id> <reviewable files...>
```

It runs `ocr delegate rule --format json $RULE -- <files>` and checks that
the domain rule text reached each matching file and that each gate's rule
IDs are present. Exit 2 means a gap: name the missing IDs in the plan and in
the ledger, and never declare the domain layer covered. With a repo rule
that lacks the IDs, ask whether to rerun with `--rule <domain rule set>`.

## Step 3 — Wire OCR into each phase (concrete commands)

- **Recon (Phase 0):** `ocr delegate preview --format json $RULE` for the
  authoritative file list (mode/ref metadata) instead of hand-rolled `git`
  archaeology; `ocr delegate rule --format json $RULE <paths>` per block for
  the resolved checklists.
- **Gates (Phase 2–3):** `verify` (or `detect`) reports which conditional
  gates fire per file. When a block contains a gate file, run that gate's
  checklist (`base.gates.<gate>.doc`, e.g.
  `references/provider-boundary-gate.md`) on the block before closing it.
  With a domain layer, every gate finding cites the domain rule IDs listed
  for that gate (`ids_found`, plus `cite_from_style_guide`, read from the
  style guide). Without one, the gate is the generic checklist. A gate also
  fires on code outside its globs that calls an external system.
- **Business context (Phases 1–3):** everything the reviewer confirms
  (intent, invariants, domain variables) flows into `--background "..."` (or
  `--background-file` past ~8k chars) on subsequent OCR calls, so the engine
  re-derives with the new context instead of defending stale findings.
- **Block order (Phase 2–3):** comprehension order (foundational → boundary)
  takes precedence over OCR's concurrent bundles; coverage order still comes
  from the delegate checklist (`total_files` / `reviewed_files` /
  `coverage_rate` must close at 100% or explicitly skipped).
- **Scale:** PR too large for one pass → group blocks into atomic
  feature-sized units and review unit by unit; resume interrupted runs with
  `ocr review --resume <session-id>` (`ocr session list` to find it), and use
  `--output <file>` for large runs instead of piping stdout.
- **Verification (Phase 4):** collab skill's own rules (re-read head-ref
  code, confirm framework behavior in source, drop what doesn't hold and say
  what was dropped).

## Step 4 — Severity and publishing discipline

Shared contract across all layers (delegate skill, domain skills,
collaborative protocol): critical/high reserved for bugs, security, data
loss, money or compliance risk with a concrete scenario. Conventions are
never critical. When the target brings a style guide with rule levels (Wenia:
`wenia-elixir-style-guide`), its calibration applies: a **Must** rule broken
by new code without an `AGENTS.md` override is **blocking** (medium unless it
is also a bug), a **Should** rule is a non-blocking suggestion (low), a
**May** rule is mentioned only if clearly useful; every finding cites its
rule ID. Without a style guide, conventions are medium/low with context and
individual preferences are suggested once as low or omitted. Publish only
approved comments, drafted first in the reviewer's working language.

Deliverable follows the ownership decided in Step 0:

- **Own PR (fix path):** after approval, apply the fixes on your working
  branch; commit/push only on explicit request.
- **Teammate's PR (comment path):** read-only. Publish the approved findings
  as one review with inline comments (`gh api .../pulls/<n>/reviews`, `line`
  in the new file, `side: RIGHT`; recipe in
  `references/comment-templates.md`). Never commit or push to their branch.

## Step 5 — Close with the knowledge record

End every review with a short ledger the reviewer keeps: what the change
did (one paragraph), layers and rule set used (`resolve` decision and path,
`verify` result, gates run and any missing rule IDs), blocks reviewed in
which order, findings accepted /
edited / dropped (and why, including business context that reshaped them),
comments published (with links), and open questions. The reviewer should
walk away understanding the code, not just the verdict.
