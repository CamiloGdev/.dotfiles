# SETUP — replicar el sistema en máquina nueva o con un compañero

Tiempo estimado: 15–20 min. Todo verificado en macOS (Apple Silicon) con
opencode 1.x, Codex CLI y kiro-cli.

## 0. Requisitos

- `git >= 2.41` — `git --version` (OCR lo exige para diffs y file selection).
- Node 22.20+ — `node --version` (Skills CLI + plugin opencode).
- Homebrew (macOS) — o adapta el paso 1 a tu package manager.
- Este repo de dotfiles clonado (para `ai-tools/`).

## 1. Motor OCR (upstream, no se vendors)

```bash
brew install open-code-review
ocr --version   # >= 1.9.0 (necesario para --format json en delegation)
```

Alternativas oficiales: `npm install -g @alibaba-group/open-code-review` o el
`install.sh` de `alibaba/open-code-review`. En macOS se recomienda brew
(sin sudo, `brew upgrade` para actualizar).

## 2. Plugin opencode (upstream)

El archivo `open-code-review.ts` registra `ocr_review`, `ocr_health`,
`/ocr-review`, `/ocr-health`. Requiere `@opencode-ai/plugin` (opencode 1.x).

```bash
mkdir -p ~/.config/opencode/plugins
curl -fsSL https://raw.githubusercontent.com/alibaba/open-code-review/main/plugins/open-code-review/opencode/open-code-review.ts \
  -o ~/.config/opencode/plugins/open-code-review.ts
cd ~/.config/opencode && npm init -y 2>/dev/null
npm install @opencode-ai/plugin   # omite si ya está en package.json
```

O hazlo correr con `ai-tools/install.sh` (hace los pasos 1, 2, 4, 5 y 5b).
Reinicia opencode después.

> Nota: solo las herramientas del plugin (`ocr_review`, `/ocr-review`) usan el
> LLM propio de OCR y exigen `ocr config provider` → `ocr config model` →
> `ocr llm test`. Todos los skills que instalamos (`open-code-review-delegate`,
> `elixir-review`, `elixir-review-wenia`, `team-review`) usan **delegation**:
> revisan con TU modelo y no requieren configurar el LLM de OCR.

## 3. Skills de terceros (Elixir globales + archify, no propios)

Se instalan con el Skills CLI de Vercel (`skills.sh`, ~70 agentes incl.
opencode/codex/kiro-cli). Está instalado globalmente (`npm install -g skills`)
y también se puede usar con `npx skills`. Con `-g` instala en
`~/.agents/skills/` (universal, enlaza a todos los agentes detectados):

```bash
skills --version
skills list -g                                      # globales administrados
npx skills find elixir                              # descubre
npx skills add -g -a '*' <owner/repo> --skill <nombre> -y   # instala
npx skills update -g                                # actualiza los que tengan upstream
```

> Usa `npx`, **no** `pnpm dlx`: en esta máquina `pnpm dlx` falla con
> `self-signed certificate in certificate chain`. `npx` es además la vía
> oficial documentada por el Skills CLI.

Los skills de terceros que usa este sistema (todos globales):
`elixir-otp-patterns`, `elixir-ecto-patterns`, `elixir-antipatterns`,
`elixir-pro`, `elixir-pattern-matching`, `archify` (+ los oficiales
`open-code-review` y `open-code-review-delegate`, que llegan con el repo de
Alibaba). No se usa un `elixir-expert` genérico: el detalle OTP/Ecto/anti-
patrones ya lo cubren los `elixir-*` anteriores.

Nota: `archify` y el resto de terceros viven en `~/.agents/skills/`.
OpenCode/Codex/Cline leen ese directorio directamente. `install.sh` llama a
`link-agent-skills.sh`, que crea un symlink por skill en los directorios
globales reales (Goose, Cursor, Gemini y Copilot) y omite los que ya son un
symlink al directorio canónico (Claude Code y Kiro), para no crear enlaces
autorreferentes. Si instalas otro agente, agrega su ruta global a ese
script (o usa `npx skills add -g -a <agente>`).

## 4. Skills propios (vendored en `ai-tools/skills/`)

`elixir-review/`, `team-review/`, `collaborative-pr-review/`,
`elixir-review-wenia/` (con `references/`) y `wenia-elixir-style-guide/`
(copia de la guía oficial). Instalar como symlinks (una sola fuente de
verdad). `install.sh` lo hace automáticamente recorriendo `skills/*/`; el loop
manual equivalente es:

```bash
for s in elixir-review team-review collaborative-pr-review elixir-review-wenia wenia-elixir-style-guide reference-names-not-codes; do
  ln -sfn "$HOME/.dotfiles/ai-tools/skills/$s" "$HOME/.agents/skills/$s"
done
```

En el workspace Wenia los dos skills Wenia se enlazan también en
`WeniaCustomers/.agents/skills/`; ver paso 6.

## 5. Regla Elixir global

```bash
mkdir -p ~/.opencodereview
cp ai-tools/rule.json.d/elixir-global-rule.json ~/.opencodereview/rule.json
```

## 5b. Regla global de nombres (R-NAMES-01)

Regla always-on para todos los agentes y proyectos: nunca nombrar un repo,
servicio o proyecto solo por su código (fuente:
`ai-tools/rules/reference-names-not-codes.md`, glosario:
`ai-tools/glossary/repo-names.md`, skill: `reference-names-not-codes`).

```bash
sh ai-tools/link-agent-rules.sh
ls -l ~/.claude/CLAUDE.md ~/.config/opencode/AGENTS.md ~/.kiro/steering/AGENTS.md \
      ~/.codex/AGENTS.override.md ~/.gemini/GEMINI.md ~/.agents/glossary/repo-names.md
```

Cada target debe ser un symlink a
`.../ai-tools/rules/reference-names-not-codes.md` (el glosario, a
`.../ai-tools/glossary/repo-names.md`). Codex y Gemini solo se enlazan si
existen `~/.codex` y `~/.gemini`. Si un target ya era un archivo real, el
script no lo toca y avisa: importa la regla a mano. Reinicia las sesiones de
los agentes para que la carguen.

## 6. Cableado workspace Wenia (solo máquinas con ese checkout)

```bash
WS=/ruta/a/WeniaCustomers   # ajusta (NO es repo git: es contenedor)
mkdir -p "$WS/.agents/skills"
for s in elixir-review-wenia wenia-elixir-style-guide; do
  ln -sfn "$HOME/.dotfiles/ai-tools/skills/$s" "$WS/.agents/skills/$s"
done
for d in "$WS"/SRV_* "$WS"/LIB_* "$WS"/APP_* "$WS"/GITOPS_* "$WS"/IAC_*; do
  [ -d "$d/.git" ] && [ ! -e "$d/.agents" ] && ln -s ../.agents "$d/.agents"
done
ln -sfn ../.agents/skills "$WS/.kiro/skills"   # skills en Kiro (IDE/CLI)
```

Cada repo de servicio es su propio worktree git: sin el symlink `.agents`
el skill del workspace es invisible ahí (opencode solo sube hasta la raíz
del repo). Para Kiro se necesita `.kiro/skills` (los repos ya traen
`.kiro -> ../.kiro`).

## 7. Verificación (5 min)

```bash
ocr delegate preview --format json --repo <un-repo-git> | head -c 400
ocr rules check --repo <un-repo-git> <un-archivo.ex>   # Source: Global, Pattern: **/*.ex*
opencode run --dir <repo> 'Reply with ONLY yes or no: is a skill named team-review available to you right now?'
```

En TUI: `/ocr-review` (opencode), `$` (codex: debe listar los skills),
`kiro-cli chat --no-interactive '...'` o panel *Agent Steering & Skills*.
Detalle completo de qué validar por herramienta: ver notas de
implementación (detección viva opencode/codex/kiro-cli en workspace y repo).

## 8. Compartir con un compañero

Pásale este directorio + `SETUP.md`: pasos 1–4 y 7 son universales; el 5–6
solo si trabaja en el fleet Wenia (y entonces también necesita el checkout
`wenia-elixir-style-guide`, que es la fuente de las reglas; las guías de
`customersDocs/AI/reviewCode` quedaron reemplazadas y solo son historia).
