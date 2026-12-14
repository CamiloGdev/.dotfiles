#!/bin/sh
# link-agent-rules.sh — enlaza la regla global R-NAMES-01 en los archivos de
# instrucciones globales de cada agente (una sola fuente de verdad).
#
#   Claude Code -> ~/.claude/CLAUDE.md
#   OpenCode    -> ~/.config/opencode/AGENTS.md
#   Kiro        -> ~/.kiro/steering/AGENTS.md
#   Codex       -> ~/.codex/AGENTS.override.md   (solo si existe ~/.codex)
#   Gemini CLI  -> ~/.gemini/GEMINI.md           (solo si existe ~/.gemini)
#
# Además enlaza el glosario en ~/.agents/glossary/repo-names.md, que es la
# ruta que cita la regla.
#
# Idempotente. Nunca sobrescribe un archivo real ni un symlink ajeno: avisa
# para que hagas el merge/import manual.
set -eu

AI_TOOLS_DIR="$(cd "$(dirname "$0")" && pwd)"
CANON="$AI_TOOLS_DIR/rules/reference-names-not-codes.md"
GLOSSARY="$AI_TOOLS_DIR/glossary/repo-names.md"

[ -f "$CANON" ] || { echo "no existe $CANON" >&2; exit 1; }
[ -f "$GLOSSARY" ] || { echo "no existe $GLOSSARY" >&2; exit 1; }

CREATED=""
OK=""
SKIPPED=""

# link_rule <source> <target> <label>
link_rule() {
  src=$1
  target=$2
  label=$3

  if [ -L "$target" ]; then
    current=$(readlink "$target")
    if [ "$current" = "$src" ]; then
      echo "ok      $label: $target -> $src"
      OK="$OK
  $label: $target"
      return 0
    fi
    echo "AVISO   $label: $target es symlink a $current (no se toca)." >&2
    echo "        Haz merge manual o apúntalo a $src." >&2
    SKIPPED="$SKIPPED
  $label: $target (symlink ajeno -> $current)"
    return 0
  fi

  if [ -e "$target" ]; then
    echo "AVISO   $label: $target es un archivo real (no se sobrescribe)." >&2
    echo "        Importa la regla a mano (p. ej. añade una línea que cite $src) o" >&2
    echo "        mueve el contenido y vuelve a ejecutar este script." >&2
    SKIPPED="$SKIPPED
  $label: $target (archivo real)"
    return 0
  fi

  mkdir -p "$(dirname "$target")"
  ln -s "$src" "$target"
  echo "creado  $label: $target -> $src"
  CREATED="$CREATED
  $label: $target"
}

link_rule "$CANON" "$HOME/.claude/CLAUDE.md" "Claude Code"
link_rule "$CANON" "$HOME/.config/opencode/AGENTS.md" "OpenCode"
link_rule "$CANON" "$HOME/.kiro/steering/AGENTS.md" "Kiro"

if [ -d "$HOME/.codex" ]; then
  link_rule "$CANON" "$HOME/.codex/AGENTS.override.md" "Codex"
else
  SKIPPED="$SKIPPED
  Codex: ~/.codex no existe"
fi

if [ -d "$HOME/.gemini" ]; then
  link_rule "$CANON" "$HOME/.gemini/GEMINI.md" "Gemini CLI"
else
  SKIPPED="$SKIPPED
  Gemini CLI: ~/.gemini no existe"
fi

link_rule "$GLOSSARY" "$HOME/.agents/glossary/repo-names.md" "Glosario"

echo
echo "Resumen R-NAMES-01"
echo "Creados:${CREATED:- ninguno}"
echo "Ya enlazados:${OK:- ninguno}"
echo "Omitidos:${SKIPPED:- ninguno}"
