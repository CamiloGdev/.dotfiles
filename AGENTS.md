# AGENTS.md

## Extensiones de editores (VS Code, Cursor/Grok Build, Kiro)

Este repo gestiona las extensiones de los tres editores con un manifiesto
declarativo. Antes de tocar nada, lee `vscode/AGENTS.md` (playbook operativo) y
`vscode/README.md` (guía humana).

Reglas rápidas:

- La fuente de verdad es `vscode/extensions.txt`; no lo que esté instalado en un
  editor concreto.
- Para poner una máquina al día: valida `origin`, `git pull --ff-only`, luego
  `./vscode/sync-extensions.sh` y `./vscode/sync-extensions.sh status`.
- En una máquina nueva **no** ejecutes `capture` por defecto: primero se aplica el
  manifiesto remoto. Capturar importaría extensiones viejas o accidentales.
- `remove` y `sync --prune` son destructivos: solo con confirmación explícita del
  usuario.
- No toques `vscode/settings.json` ni otros ajustes como parte de una tarea de
  extensiones; eso se gestiona aparte.
- No commitees archivos personales o sin relación (`.finanzas/`,
  `reposDeReferencia/`, `vscode/settings.json`, logs, etc.). Stagea solo lo que
  corresponda a la tarea.
