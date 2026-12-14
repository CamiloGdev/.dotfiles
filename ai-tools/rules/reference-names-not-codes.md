# R-NAMES-01 · Nombrar repos, servicios y proyectos por su nombre, nunca solo por su código

Regla global, siempre activa, para todos los agentes (Claude Code, OpenCode,
Kiro, Codex, Gemini) y todos los proyectos. Trigger: `R-NAMES-01`.

Fuente única de verdad: `~/.dotfiles/ai-tools/rules/reference-names-not-codes.md`.
Los archivos globales de cada agente son symlinks a este archivo
(`ai-tools/link-agent-rules.sh`). Edita solo aquí.

## Regla

1. Al mencionar un repositorio, servicio, app, librería o proyecto, usa
   siempre su **nombre completo o casi completo**.
2. El código (`SRV_0018`, `APP_0001`, ...) solo puede aparecer **entre
   paréntesis, después del nombre**, cuando aporte precisión.
3. **Nunca** uses un código solo. Un código suelto obliga al lector a
   decodificarlo y es ambiguo (por ejemplo, `APP_0001` tiene más de un
   checkout).
4. La claridad manda sobre la brevedad: si dudas, escribe el nombre más largo.

## Ejemplos

| Mal | Bien |
|---|---|
| "El bug está en SRV_0018." | "El bug está en el servicio `user_access` (SRV_0018)." |
| "Abrí PR en APP_0001." | "Abrí PR en la app Wenia Exchange (`APP_0001_wenia_exchange_app`)." |
| "Hay que subir versión de LIB_0001." | "Hay que subir versión del toolkit Elixir (`LIB_0001_wenia_elixir_toolkit`)." |
| "SRV_0019 llama a SRV_0086." | "El servicio de validación de usuarios (`SRV_0019_user_validation`) llama al servicio de referencia (`SRV_0086_reference_service`)." |
| "Desplegar en GITOPS_0004." | "Desplegar con el repo GitOps de producción (`GITOPS_0004_exchange_apps_prod`)." |

## Alcance

Aplica a todo texto en lenguaje natural: chat, planes, PRs (título y
descripción), tickets, comentarios de revisión y de código, documentación y
mensajes de commit.

Excepción: en comandos, rutas, nombres de rama, nombres de archivo y bloques
de código se permite el identificador exacto (`cd SRV_0018_user_access`,
`feat/SRV_0018-login`). Aun así, el texto que rodea ese identificador debe
nombrar el servicio ("En el servicio `user_access`, ejecuta: ...").

## Si no conoces el nombre completo

1. Búscalo: glosario `~/.agents/glossary/repo-names.md`, nombre del
   directorio, `README`, `mix.exs`/`package.json`/`pubspec.yaml`, o el remoto
   (`git remote get-url origin`).
2. Si sigue sin aparecer, pregunta al usuario.
3. **Nunca lo adivines.** Si lo encuentras y no está en el glosario, propón
   agregarlo.

## Autochequeo obligatorio antes de terminar

Antes de entregar cualquier respuesta, plan, PR, ticket, doc o commit:

1. Busca códigos sueltos: `SRV_`, `APP_`, `LIB_`, `GITOPS_`, `IAC_`, `E2E_`,
   `AI_` y cualquier prefijo similar `ABC_0000`.
2. Cada aparición fuera de comandos, rutas, ramas, archivos o bloques de
   código debe ir precedida del nombre del servicio. Si no lo está,
   reescríbela.

---

## English summary

**R-NAMES-01 (always on, all agents, all projects):** never refer to a
repository, service or project by its code alone. Always use its full or
near-full name; the code may follow in parentheses when it adds precision
(e.g. "the `user_access` service (SRV_0018)", never just "SRV_0018"). Applies
to chat, plans, PRs, tickets, comments, docs and commit messages. Exact
identifiers are fine inside commands, paths, branches, file names and code
blocks, but the surrounding prose must name the service. If you don't know
the full name, look it up (glossary `~/.agents/glossary/repo-names.md`, repo,
remote) or ask; never guess. Before finishing, scan your output for bare
codes (`SRV_`, `APP_`, `LIB_`, `GITOPS_`, `IAC_`, ...) and rewrite them.
Clarity wins over brevity.
