---
name: reference-names-not-codes
description: >
  Rule R-NAMES-01, always on in every project and every response: never refer
  to a repository, service, app, library or project by its code alone
  (SRV_0018, APP_0001, LIB_0001, GITOPS_0004, IAC_0012...). Always write the
  full or near-full name, with the code in parentheses only when it adds
  precision. Use this skill whenever writing chat replies, plans, PRs,
  tickets, review comments, docs or commit messages that mention a repo or
  service, whenever a bare code like SRV_xxxx appears, or when the user says
  R-NAMES-01.
---

# reference-names-not-codes (R-NAMES-01)

Nunca nombres un repo, servicio o proyecto solo por su código. Usa el nombre
completo o casi completo; el código va entre paréntesis después, si aporta
precisión. La claridad manda sobre la brevedad.

| Mal | Bien |
|---|---|
| SRV_0018 | el servicio `user_access` (SRV_0018) |
| APP_0001 | la app Wenia Exchange (`APP_0001_wenia_exchange_app`) |
| LIB_0001 | el toolkit Elixir (`LIB_0001_wenia_elixir_toolkit`) |

- Aplica a chat, planes, PRs, tickets, comentarios, docs y commits.
- En comandos, rutas, ramas, archivos y bloques de código se permite el
  identificador exacto, pero el texto alrededor nombra el servicio.
- Si no conoces el nombre: búscalo en el glosario
  `~/.agents/glossary/repo-names.md`, el repo o el remoto, o pregunta. Nunca
  lo adivines.
- Antes de terminar: busca códigos sueltos (`SRV_`, `APP_`, `LIB_`,
  `GITOPS_`, `IAC_`, ...) y reescríbelos.

Regla canónica completa: `~/.dotfiles/ai-tools/rules/reference-names-not-codes.md`.
Glosario: `~/.agents/glossary/repo-names.md`
(fuente `~/.dotfiles/ai-tools/glossary/repo-names.md`).
