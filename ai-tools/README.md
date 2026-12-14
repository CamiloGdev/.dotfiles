# AI Tools — revisión de código con OCR + skills

Sistema de code review en 3 capas, sin duplicación entre ellas:

| Capa | Qué es | Dónde vive (origen) |
|---|---|---|
| Motor | `ocr` CLI (alibaba/open-code-review) + skills oficiales `open-code-review` / `open-code-review-delegate` + plugin opencode `open-code-review.ts` | Upstream (se instala, no se vendors) |
| Lenguaje | `elixir-review` (wrapper) + `~/.opencodereview/rule.json` global Elixir/OTP + skills Elixir de terceros | `skills/` (propios) + Skills CLI (terceros) |
| Organización | `wenia-elixir-style-guide` (reglas oficiales, IDs estables) + `elixir-review-wenia` (cómo revisar con esas reglas) | `skills/` (la guía es copia sin editar de `AI_0006_wenia_ai_resources_catalog`, ver su `SOURCE.md`) |
| Participativo | `team-review` (agnóstico; tú eliges qué wrapea) + `collaborative-pr-review` (protocolo) | `skills/` (propios) |

## Contenido de este directorio

- `SETUP.md` — replicación paso a paso en máquina nueva o para un compañero.
- `USO.md` — guía de uso: ocr solo, elixir-review, elixir-review-wenia,
  team-review (y cómo decirle qué wrapear). Incluye tabla fast vs team.
- `install.sh` — instalador mecánico idempotente (ocr, plugin opencode,
  symlinks de skills propios, enlaces a agentes detectados, rule global,
  regla R-NAMES-01 vía `link-agent-rules.sh`).
  Los skills de terceros y el cableado del workspace Wenia van manual según
  `SETUP.md`.
- `link-agent-skills.sh` — enlaza `~/.agents/skills` en los directorios
  globales de Goose, Cursor, Gemini y Copilot si existen; omite los que ya
  resuelven al canónico (Claude Code, Kiro) para evitar enlaces autorreferentes.
- `skills/` — fuente versionada de los skills propios:
  `elixir-review/`, `team-review/`, `collaborative-pr-review/`,
  `elixir-review-wenia/` (con `references/wenia-rule.json` y
  `references/wenia-checklist.md`, que solo apuntan a IDs de la guía) y
  `wenia-elixir-style-guide/` (copia de la guía oficial; no se edita aquí,
  se vuelve a copiar del repo fuente).
- `rule.json.d/elixir-global-rule.json` — checklist Elixir/OTP global
  (se instala como `~/.opencodereview/rule.json`).
- `rules/reference-names-not-codes.md` — regla global **R-NAMES-01**
  (always-on, todos los agentes y proyectos): nunca nombrar un repo, servicio
  o proyecto solo por su código; usar el nombre completo, con el código entre
  paréntesis si aporta precisión. Es la fuente única de la regla.
- `glossary/repo-names.md` — glosario `Código | Nombre completo | Qué es`
  de los repos WeniaCustomers que usa R-NAMES-01 (se enlaza en
  `~/.agents/glossary/repo-names.md`).
- `skills/reference-names-not-codes/` — skill que activa R-NAMES-01 bajo
  demanda y apunta a la regla y al glosario.
- `link-agent-rules.sh` — enlaza la regla canónica en los archivos globales
  de Claude Code (`~/.claude/CLAUDE.md`), OpenCode
  (`~/.config/opencode/AGENTS.md`), Kiro (`~/.kiro/steering/AGENTS.md`),
  Codex (`~/.codex/AGENTS.override.md`) y Gemini (`~/.gemini/GEMINI.md`), y
  el glosario en `~/.agents/glossary/`. Idempotente; si el target es un
  archivo real no lo sobrescribe y avisa para merge manual. Lo llama
  `install.sh`.

## Regla de mantenimiento

`ai-tools/skills/` es la fuente versionada de lo propio. Lo instalado en
`~/.agents/skills/` y en `WeniaCustomers/.agents/skills/` son symlinks a
esto. Nunca edites solo la copia instalada: edita aquí y reinstala. Si
`elixir-review-wenia` y la guía oficial difieren, gana la guía: corrige el
skill.

Lo mismo con R-NAMES-01: edita solo `rules/reference-names-not-codes.md` y
`glossary/repo-names.md`; los archivos globales de los agentes son symlinks.
