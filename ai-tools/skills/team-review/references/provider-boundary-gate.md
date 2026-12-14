# Gate: provider boundary

Conditional gate, any stack. It runs on every block whose diff touches code
that talks to an external system: adapters, HTTP/SDK clients, provider or
gateway modules, webhook decoders. The path globs in
`rule-sets.json` (`base.gates.provider_boundary.paths`, plus the domain's own
paths) are only a trigger hint: also open the gate when the diff calls an
HTTP client, SDK, queue or database driver from a file outside those paths.

This file is a checklist, not a rule set. When a domain layer is selected,
its rule IDs are the authority: every finding cites them and its level comes
from the domain style guide. When no domain layer is selected, findings use
the generic wording below and the shared severity contract (SKILL.md
Step 3).

## Checklist (ask each question of the changed code)

1. **Status/result precedence.** Is the transport outcome (HTTP status,
   SDK error, timeout) classified before anything reads the body? Can a
   success-shaped body on an error status, or an error field inside a 2xx
   body, be taken as success? Is that precedence decided in one place?
2. **Decode order.** Classify → decode → project to the internal result, as
   separate steps. Success decoders only see success responses; error bodies
   go to an error decoder. A decode failure becomes an internal error, not a
   crash or a passthrough.
3. **Untrusted fields.** Every provider field the code uses is checked for
   type and non-emptiness where it is decoded (a typespec, schema
   annotation or struct pattern is not validation). Optional fields: absent
   or null is handled explicitly.
4. **Raw provider errors.** No raw client response, transport reason,
   exception or decoded provider error crosses the boundary into the caller.
   Every classifier/decoder ends in a fallback that maps unknown shapes to
   an internal error.
5. **Logging.** Logs and returned errors carry the status and the internal
   error code, never response bodies, headers, tokens, keys or user
   identifiers. No `inspect`/`repr`/`JSON.stringify` of a whole response or
   error. Alertable failures log once, at error level, with the error code.

Also check that tests cover the error-status, malformed-body and
missing-field paths, not only the happy path.

## With a domain rule set

`verify` lists, per gate file, `ids_found` (in the OCR-resolved rule) and
`cite_from_style_guide` (IDs the rule set doesn't carry; read them from the
named style guide file). Before closing the block:

- Each checklist item above is answered against the domain IDs that cover
  it, and every finding cites one of them.
- If `ids_missing` is non-empty or `verify` exited 2, the gate is **not
  covered**: say so in the block summary and in the final ledger, and fetch
  the rule text from the style guide by hand.

The mapping from items to IDs is owned by the domain style guide; read the
rule text there rather than inferring it from this file. The IDs each
domain requires are listed only in `rule-sets.json`
(`domains[].gates.provider_boundary`).
