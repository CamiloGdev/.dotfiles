#!/bin/sh
# link-agent-skills.sh — enlaza los skills de ~/.agents/skills en los
# directorios globales de los agentes que usan su propio path.
#
# OpenCode, Codex, Cline, Cursor (project) y otros leen ~/.agents/skills
# directamente; no necesitan enlaces. Claude Code, Goose, Kiro, Cursor
# (global), Gemini CLI y GitHub Copilot usan su propio directorio.
#
# Solo actúa si el directorio padre del agente existe, así no crea configs
# de agentes que no están instalados. Nunca sobrescribe archivos reales.
set -eu

CANON="$HOME/.agents/skills"
[ -d "$CANON" ] || { echo "no existe $CANON" >&2; exit 1; }

AGENT_DIRS="
$HOME/.claude/skills
$HOME/.config/goose/skills
$HOME/.kiro/skills
$HOME/.cursor/skills
$HOME/.gemini/skills
$HOME/.copilot/skills
"

for agent_dir in $AGENT_DIRS; do
  parent=$(dirname "$agent_dir")
  [ -d "$parent" ] || continue

  mkdir -p "$agent_dir"
  count=0
  for skill in "$CANON"/*; do
    [ -e "$skill" ] || continue
    name=$(basename "$skill")
    target="$agent_dir/$name"
    if [ -e "$target" ] && [ ! -L "$target" ]; then
      echo "skip $target (archivo real; no se sobrescribe)" >&2
      continue
    fi
    ln -sfn "$skill" "$target"
    count=$((count + 1))
  done
  echo "agent skills: $agent_dir ($count enlaces)"
done
