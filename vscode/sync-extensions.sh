#!/usr/bin/env bash
# Sincroniza las extensiones declaradas en vscode/extensions.txt con los
# editores basados en VS Code que estén disponibles en el PATH.
#
# Modelo: el manifiesto es la fuente de verdad. Este script instala lo que
# falta; las actualizaciones se piden con --update. NO desinstala nada salvo
# que se lo pidas explícitamente con --prune (o con el comando remove).
#
# Guía completa: vscode/README.md

set -u
export LC_ALL=C

DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SHARED="$DIR/extensions.txt"
ALIASES="$DIR/extensions.aliases.tsv"
SKIPS="$DIR/extensions.skip.tsv"
DEFAULT_EDITORS=(code cursor kiro)

# En Macs con inspección TLS corporativa (Netskope/Zscaler), Node/Electron no
# confía en las CAs del llavero del sistema. Exportarlas y apuntarlas aquí.
CA_BUNDLE="$HOME/.config/certs/macos-system-cas.pem"
if [[ ! -f "$CA_BUNDLE" ]]; then
  mkdir -p "$(dirname "$CA_BUNDLE")"
  if command -v security >/dev/null 2>&1; then
    security find-certificate -a -p /Library/Keychains/System.keychain > "$CA_BUNDLE" 2>/dev/null || true
  fi
fi
if [[ -s "$CA_BUNDLE" ]]; then
  export NODE_EXTRA_CA_CERTS="$CA_BUNDLE"
fi

usage() {
  cat <<'EOF'
Uso:
  sync-extensions.sh [sync|apply] [--update] [--prune] [editor...]
  sync-extensions.sh status [editor...]
  sync-extensions.sh capture [editor...] [--no-sync]
  sync-extensions.sh add <id> [--editor code|cursor|kiro] [--no-sync]
  sync-extensions.sh remove <id> [--yes] [--keep-installed]
  sync-extensions.sh prune [editor...]
  sync-extensions.sh list [editor...]

Editores:
  code     VS Code
  cursor   Cursor / Grok Build (el CLI se sigue llamando cursor)
  kiro     Kiro

Comandos:
  sync      Instala las extensiones que faltan en cada editor. Es el comando
            por defecto si no se indica ninguno. Con --update reinstala todas
            las declaradas para buscar actualizaciones. Con --prune, después
            de instalar, desinstala las que sobran (espejo exacto).
  status    Muestra qué falta y qué sobra en cada editor, sin cambiar nada.
  capture   Añade al manifiesto compartido lo que ya esté instalado en los
            editores indicados (union). Después sincroniza, salvo --no-sync.
  add       Añade una extensión al manifiesto (compartido, o al overlay del
            editor con --editor) y sincroniza.
  remove    Quita una extensión de todos los manifiestos y la desinstala de
            todos los editores. Pide confirmación salvo --yes.
  prune     Desinstala las extensiones que no estén declaradas. Se niega si
            faltan declaradas por instalar (usa sync --prune).
  list      Imprime el manifiesto compartido y el conjunto efectivo por editor.

Ejemplos:
  ./sync-extensions.sh
  ./sync-extensions.sh status
  ./sync-extensions.sh capture cursor
  ./sync-extensions.sh add biomejs.biome
  ./sync-extensions.sh add yinfei.luahelper --editor code
  ./sync-extensions.sh remove sumneko.lua
  ./sync-extensions.sh sync --prune
EOF
}

die() { printf 'error: %s\n' "$*" >&2; exit 1; }

lower() { printf '%s\n' "$1" | tr '[:upper:]' '[:lower:]'; }
trim() { printf '%s' "$1" | sed 's/^[[:space:]]*//;s/[[:space:]]*$//'; }

# Lee un manifiesto: una extensión por línea, # comenta hasta el final.
read_list() {
  local file="$1" line
  [ -f "$file" ] || return 0
  while IFS= read -r line || [ -n "$line" ]; do
    line="${line%%#*}"
    line="$(trim "$line")"
    [ -n "$line" ] && printf '%s\n' "$line"
  done < "$file"
}

manifest_has() {
  local file="$1" id="$2" line
  [ -f "$file" ] || return 1
  while IFS= read -r line || [ -n "$line" ]; do
    line="${line%%#*}"
    line="$(trim "$line")"
    [ -z "$line" ] && continue
    [ "$(lower "$line")" = "$(lower "$id")" ] && return 0
  done < "$file"
  return 1
}

# ID que usa un editor para una extensión canónica.
alias_target() {
  local editor="$1" canonical="$2" c ed target
  if [ -f "$ALIASES" ]; then
    while IFS=$'\t' read -r c ed target || [ -n "${c:-}" ]; do
      c="${c%%#*}"
      c="$(trim "$c")"
      ed="$(trim "${ed:-}")"
      target="$(trim "${target:-}")"
      [ -z "$c" ] && continue
      if [ "$(lower "$c")" = "$(lower "$canonical")" ] && [ "$ed" = "$editor" ]; then
        printf '%s\n' "$target"
        return 0
      fi
    done < "$ALIASES"
  fi
  printf '%s\n' "$canonical"
}

# ID canónico de cualquier alias de marketplace (para capture/remove).
canonical_for() {
  local installed="$1" c ed target
  if [ -f "$ALIASES" ]; then
    while IFS=$'\t' read -r c ed target || [ -n "${c:-}" ]; do
      c="${c%%#*}"
      c="$(trim "$c")"
      target="$(trim "${target:-}")"
      [ -z "$c" ] && continue
      if [ "$(lower "$target")" = "$(lower "$installed")" ]; then
        printf '%s\n' "$c"
        return 0
      fi
    done < "$ALIASES"
  fi
  printf '%s\n' "$installed"
}

is_skipped() {
  local editor="$1" canonical="$2" c ed
  [ -f "$SKIPS" ] || return 1
  while IFS=$'\t' read -r c ed || [ -n "${c:-}" ]; do
    c="${c%%#*}"
    c="$(trim "$c")"
    ed="$(trim "${ed:-}")"
    [ -z "$c" ] && continue
    if [ "$(lower "$c")" = "$(lower "$canonical")" ] && [ "$ed" = "$editor" ]; then
      return 0
    fi
  done < "$SKIPS"
  return 1
}

# Conjunto efectivo para un editor: compartido + overlay, con alias y skips.
desired_for() {
  local editor="$1" id target
  {
    read_list "$SHARED"
    read_list "$DIR/extensions.$editor.txt"
  } | while IFS= read -r id; do
    [ -z "$id" ] && continue
    is_skipped "$editor" "$id" && continue
    target="$(alias_target "$editor" "$id")"
    [ -n "$target" ] && lower "$target"
  done | sort -u
}

installed_for() {
  local editor="$1" id
  "$editor" --list-extensions 2>/dev/null | while IFS= read -r id; do
    [ -n "$id" ] && lower "$id"
  done | sort -u
}

normalize_editor() {
  case "$1" in
    code|vscode|vs-code) printf 'code\n' ;;
    cursor|grok|grok-build|grokbuild) printf 'cursor\n' ;;
    kiro) printf 'kiro\n' ;;
    *) printf '%s\n' "$1" ;;
  esac
}

editor_label() {
  case "$1" in
    code) printf 'VS Code' ;;
    cursor) printf 'Cursor/Grok Build' ;;
    kiro) printf 'Kiro' ;;
    *) printf '%s' "$1" ;;
  esac
}

editor_available() { command -v "$1" >/dev/null 2>&1; }

confirm() {
  local answer
  if [ "${YES:-0}" -eq 1 ]; then
    return 0
  fi
  if [ -r /dev/tty ]; then
    printf '¿Continuar? [s/N] ' > /dev/tty
    read -r answer < /dev/tty || return 1
  elif [ -t 0 ]; then
    printf '¿Continuar? [s/N] '
    read -r answer || return 1
  else
    printf 'No hay terminal para confirmar; repite con --yes.\n' >&2
    return 1
  fi
  case "$answer" in
    s|S|si|Si|SI|y|Y|yes|YES) return 0 ;;
    *) return 1 ;;
  esac
}

install_extension() {
  local editor="$1" id="$2" force="${3:-0}" output
  if [ "$force" -eq 1 ]; then
    if output="$("$editor" --install-extension "$id" --force 2>&1)"; then
      printf '  ok      %s\n' "$id"
      return 0
    fi
  else
    if output="$("$editor" --install-extension "$id" 2>&1)"; then
      printf '  ok      %s\n' "$id"
      return 0
    fi
  fi
  printf '  FALLO   %s\n' "$id" >&2
  printf '%s\n' "$output" | sed 's/^/          /' | tail -n 3 >&2
  return 1
}

uninstall_extension() {
  local editor="$1" id="$2" output
  if output="$("$editor" --uninstall-extension "$id" 2>&1)"; then
    printf '  ok      - %s\n' "$id"
    return 0
  fi
  printf '  FALLO   - %s\n' "$id" >&2
  printf '%s\n' "$output" | sed 's/^/          /' | tail -n 3 >&2
  return 1
}

status_editor() {
  local editor="$1" d="$TMP/$editor.status"
  desired_for "$editor" > "$d.desired"
  installed_for "$editor" > "$d.installed"
  comm -23 "$d.desired" "$d.installed" > "$d.missing"
  comm -13 "$d.desired" "$d.installed" > "$d.extra"

  printf '==> %s (%s)\n' "$editor" "$(editor_label "$editor")"
  printf '  %s deseadas, %s instaladas\n' \
    "$(wc -l < "$d.desired" | tr -d ' ')" \
    "$(wc -l < "$d.installed" | tr -d ' ')"

  if [ -s "$d.missing" ]; then
    printf '  faltan:\n'
    sed 's/^/    - /' "$d.missing"
  fi
  if [ -s "$d.extra" ]; then
    printf '  sobran (solo en este editor):\n'
    sed 's/^/    + /' "$d.extra"
  fi
  if [ ! -s "$d.missing" ] && [ ! -s "$d.extra" ]; then
    printf '  OK\n'
  fi

  [ ! -s "$d.missing" ] && [ ! -s "$d.extra" ]
}

prune_editor() {
  local editor="$1" d="$TMP/$editor.prune" failed=0
  desired_for "$editor" > "$d.desired"
  installed_for "$editor" > "$d.installed"
  comm -23 "$d.desired" "$d.installed" > "$d.missing"
  comm -13 "$d.desired" "$d.installed" > "$d.extra"

  if [ ! -s "$d.desired" ]; then
    printf '==> %s: manifiesto vacío, no desinstalo nada\n' "$editor" >&2
    return 1
  fi
  if [ -s "$d.missing" ]; then
    printf '==> %s: faltan %s declaradas; no puedo podar (usa sync --prune)\n' \
      "$editor" "$(wc -l < "$d.missing" | tr -d ' ')" >&2
    return 1
  fi
  if [ ! -s "$d.extra" ]; then
    printf '==> %s: nada que desinstalar\n' "$editor"
    return 0
  fi

  printf '==> %s: desinstalando extras\n' "$editor"
  local id
  while IFS= read -r id; do
    [ -z "$id" ] && continue
    uninstall_extension "$editor" "$id" || failed=1
  done < "$d.extra"
  return "$failed"
}

sync_editor() {
  local editor="$1" d="$TMP/$editor.sync" failed=0 id
  desired_for "$editor" > "$d.desired"
  installed_for "$editor" > "$d.installed"
  comm -23 "$d.desired" "$d.installed" > "$d.missing"

  printf '==> %s (%s): %s deseadas\n' \
    "$editor" "$(editor_label "$editor")" \
    "$(wc -l < "$d.desired" | tr -d ' ')"

  if [ ! -s "$d.desired" ]; then
    printf '  manifiesto vacío; no hago nada\n' >&2
    return 1
  fi

  if [ "${UPDATE:-0}" -eq 1 ]; then
    while IFS= read -r id; do
      [ -z "$id" ] && continue
      install_extension "$editor" "$id" 1 || failed=1
    done < "$d.desired"
  elif [ -s "$d.missing" ]; then
    while IFS= read -r id; do
      [ -z "$id" ] && continue
      install_extension "$editor" "$id" 0 || failed=1
    done < "$d.missing"
  else
    printf '  nada que instalar\n'
  fi

  installed_for "$editor" > "$d.installed.after"
  comm -23 "$d.desired" "$d.installed.after" > "$d.still-missing"
  if [ -s "$d.still-missing" ]; then
    printf '  quedan sin instalar:\n' >&2
    sed 's/^/    - /' "$d.still-missing" >&2
    failed=1
  fi

  if [ "${PRUNE:-0}" -eq 1 ]; then
    if [ -s "$d.still-missing" ]; then
      printf '  prune omitido: primero hay que resolver las que faltan\n' >&2
      failed=1
    else
      prune_editor "$editor" || failed=1
    fi
  fi

  return "$failed"
}

ensure_newline() {
  local file="$1"
  if [ -s "$file" ] && [ "$(tail -c 1 "$file" | od -An -t u1 | tr -d ' ')" != "10" ]; then
    printf '\n' >> "$file"
  fi
}

ensure_capture_header() {
  local file="$1"
  grep -qF '# --- capturadas automáticamente ---' "$file" 2>/dev/null && return 0
  ensure_newline "$file"
  printf '\n# --- capturadas automáticamente ---\n' >> "$file"
}

append_manifest() {
  local file="$1" id="$2"
  manifest_has "$file" "$id" && return 1
  ensure_newline "$file"
  printf '%s\n' "$id" >> "$file"
  return 0
}

capture_editor() {
  local editor="$1" d="$TMP/$editor.capture" added=0 header_done=0
  local id canonical other
  installed_for "$editor" > "$d.installed"

  printf '==> %s (%s): capturando\n' "$editor" "$(editor_label "$editor")"
  while IFS= read -r id; do
    [ -z "$id" ] && continue
    canonical="$(canonical_for "$id")"

    manifest_has "$SHARED" "$canonical" && continue
    manifest_has "$DIR/extensions.$editor.txt" "$canonical" && continue

    # No promuevas algo que ya vive como extra de otro editor.
    for other in "${DEFAULT_EDITORS[@]}"; do
      [ "$other" = "$editor" ] && continue
      manifest_has "$DIR/extensions.$other.txt" "$canonical" && continue 2
    done

    if [ "$header_done" -eq 0 ]; then
      ensure_capture_header "$SHARED"
      header_done=1
    fi
    append_manifest "$SHARED" "$canonical" || continue
    printf '  + %s\n' "$canonical"
    added=$((added + 1))
  done < "$d.installed"

  if [ "$added" -eq 0 ]; then
    printf '  nada nuevo que capturar\n'
  else
    printf '  %s extensión(es) añadidas a %s\n' "$added" "$(basename "$SHARED")"
  fi
}

remove_from_file() {
  local file="$1" id="$2" tmp="$TMP/remove.$$"
  [ -f "$file" ] || return 0
  awk -v target="$(lower "$id")" '
    {
      line=$0
      sub(/#.*/, "", line)
      gsub(/^[ \t]+/, "", line)
      gsub(/[ \t]+$/, "", line)
      if (tolower(line) == target) next
      print
    }
  ' "$file" > "$tmp" || return 1
  mv "$tmp" "$file"
}

ids_for_canonical() {
  local canonical="$1" c ed target
  printf '%s\n' "$canonical"
  [ -f "$ALIASES" ] || return 0
  while IFS=$'\t' read -r c ed target || [ -n "${c:-}" ]; do
    c="${c%%#*}"
    c="$(trim "$c")"
    target="$(trim "${target:-}")"
    [ -z "$c" ] && continue
    if [ "$(lower "$c")" = "$(lower "$canonical")" ]; then
      printf '%s\n' "$target"
    fi
  done < "$ALIASES"
}

remove_id() {
  local input="$1" canonical ids editor id installed failed=0
  canonical="$(canonical_for "$input")"
  ids="$(ids_for_canonical "$canonical" | while IFS= read -r id; do lower "$id"; done | sort -u)"

  printf 'Extensión: %s\n' "$canonical"
  printf 'IDs a desinstalar: %s\n' "$(printf '%s' "$ids" | tr '\n' ' ')"
  if [ "${KEEP_INSTALLED:-0}" -eq 0 ]; then
    printf 'Se quitará de los manifiestos y se desinstalará de todos los editores disponibles.\n'
  else
    printf 'Se quitará de los manifiestos, pero se conservará instalada.\n'
  fi
  confirm || { printf 'cancelado\n'; return 1; }

  while IFS= read -r id; do
    [ -z "$id" ] && continue
    remove_from_file "$SHARED" "$id"
    for editor in "${DEFAULT_EDITORS[@]}"; do
      remove_from_file "$DIR/extensions.$editor.txt" "$id"
    done
  done <<EOF
$ids
EOF

  if [ "${KEEP_INSTALLED:-0}" -eq 1 ]; then
    printf 'manifiestos actualizados; instalaciones conservadas\n'
    return 0
  fi

  for editor in "${DEFAULT_EDITORS[@]}"; do
    editor_available "$editor" || continue
    installed_for "$editor" > "$TMP/$editor.remove"
    while IFS= read -r id; do
      [ -z "$id" ] && continue
      grep -qxF "$id" "$TMP/$editor.remove" || continue
      printf '==> %s\n' "$editor"
      uninstall_extension "$editor" "$id" || failed=1
    done <<EOF
$ids
EOF
  done
  return "$failed"
}

add_id() {
  local input="$1" editor="${EDITOR_OVERRIDE:-}" canonical file
  canonical="$(canonical_for "$input")"
  if [ -n "$editor" ]; then
    file="$DIR/extensions.$editor.txt"
    printf 'Añadiendo %s al overlay de %s\n' "$canonical" "$editor"
    if manifest_has "$SHARED" "$canonical"; then
      printf '  ya está en el manifiesto compartido; no hace falta el overlay\n'
      return 0
    fi
  else
    file="$SHARED"
    printf 'Añadiendo %s al manifiesto compartido\n' "$canonical"
  fi
  if append_manifest "$file" "$canonical"; then
    printf '  + %s -> %s\n' "$canonical" "$(basename "$file")"
  else
    printf '  ya estaba en %s\n' "$(basename "$file")"
  fi
}

select_editors() {
  local arg ed
  EDITORS=()
  if [ ${#ARGS[@]} -eq 0 ]; then
    EDITORS=("${DEFAULT_EDITORS[@]}")
    return 0
  fi
  for arg in "${ARGS[@]}"; do
    ed="$(normalize_editor "$arg")"
    case "$ed" in
      code|cursor|kiro) EDITORS+=("$ed") ;;
      *) die "editor desconocido: $arg (usa code, cursor o kiro)" ;;
    esac
  done
}

run_for_editors() {
  local cmd="$1" rc=0 editor
  select_editors
  for editor in "${EDITORS[@]}"; do
    if ! editor_available "$editor"; then
      printf '==> %s: no está en PATH, se omite\n' "$editor" >&2
      rc=1
      continue
    fi
    "$cmd" "$editor" || rc=1
  done
  return "$rc"
}

# --- argumentos -------------------------------------------------------------

CMD="sync"
PRUNE=0
UPDATE=0
YES=0
NO_SYNC=0
KEEP_INSTALLED=0
EDITOR_OVERRIDE=""
ARGS=()

while [ $# -gt 0 ]; do
  case "$1" in
    -h|--help|help) usage; exit 0 ;;
    --prune) PRUNE=1 ;;
    --update) UPDATE=1 ;;
    --yes|-y) YES=1 ;;
    --no-sync) NO_SYNC=1 ;;
    --keep-installed) KEEP_INSTALLED=1 ;;
    --editor) shift; [ $# -gt 0 ] || die "--editor requiere un valor"; EDITOR_OVERRIDE="$(normalize_editor "$1")" ;;
    --editor=*) EDITOR_OVERRIDE="$(normalize_editor "${1#*=}")" ;;
    status|sync|apply|prune|capture|add|remove|list) CMD="$1" ;;
    --*) die "opción desconocida: $1" ;;
    *) ARGS+=("$1") ;;
  esac
  shift
done

[ -f "$SHARED" ] || die "no existe $SHARED"

if [ -n "$EDITOR_OVERRIDE" ]; then
  case "$EDITOR_OVERRIDE" in
    code|cursor|kiro) ;;
    *) die "--editor debe ser code, cursor o kiro" ;;
  esac
fi

TMP="$(mktemp -d "${TMPDIR:-/tmp}/vsx.XXXXXX")" || exit 1
trap 'rm -rf "$TMP"' EXIT

case "$CMD" in
  status)
    run_for_editors status_editor
    exit $?
    ;;
  sync|apply)
    run_for_editors sync_editor
    exit $?
    ;;
  prune)
    run_for_editors prune_editor
    exit $?
    ;;
  capture)
    run_for_editors capture_editor
    rc=$?
    if [ "$NO_SYNC" -eq 0 ]; then
      ARGS=()
      run_for_editors sync_editor || rc=1
    fi
    exit "$rc"
    ;;
  add)
    [ ${#ARGS[@]} -ge 1 ] || die "uso: sync-extensions.sh add <id> [--editor code|cursor|kiro]"
    add_id "${ARGS[0]}"
    rc=$?
    if [ "$NO_SYNC" -eq 0 ]; then
      ARGS=()
      run_for_editors sync_editor || rc=1
    fi
    exit "$rc"
    ;;
  remove)
    [ ${#ARGS[@]} -ge 1 ] || die "uso: sync-extensions.sh remove <id> [--yes]"
    remove_id "${ARGS[0]}"
    exit $?
    ;;
  list)
    printf '==> compartidas (%s)\n' "$(read_list "$SHARED" | wc -l | tr -d ' ')"
    read_list "$SHARED" | sed 's/^/  /'
    select_editors
    for editor in "${EDITORS[@]}"; do
      printf '==> %s (%s)\n' "$editor" "$(editor_label "$editor")"
      desired_for "$editor" | sed 's/^/  /'
    done
    exit 0
    ;;
  *)
    die "comando desconocido: $CMD"
    ;;
esac
