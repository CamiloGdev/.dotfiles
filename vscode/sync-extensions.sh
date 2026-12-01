#!/usr/bin/env bash
# Sincroniza las extensiones declaradas en vscode/extensions.txt con los
# editores basados en VS Code que estén disponibles en el PATH.
#
# Uso:
#   ~/.dotfiles/vscode/sync-extensions.sh            # todos los editores detectados
#   ~/.dotfiles/vscode/sync-extensions.sh cursor     # solo uno
#
# Nota: se instala/actualiza, no se desinstala nada. Las extensiones extra de
# cada editor se conservan.
#
# Guía completa: vscode/README.md

set -u

DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
LIST="$DIR/extensions.txt"

# En Macs con inspección TLS corporativa (Netskope/Zscaler), Node/Electron no
# confía en las CAs del llavero del sistema. Exportarlas y apuntarlas aquí.
CA_BUNDLE="$HOME/.config/certs/macos-system-cas.pem"
if [[ ! -f "$CA_BUNDLE" ]]; then
  mkdir -p "$(dirname "$CA_BUNDLE")"
  security find-certificate -a -p /Library/Keychains/System.keychain > "$CA_BUNDLE" 2>/dev/null || true
fi
if [[ -s "$CA_BUNDLE" ]]; then
  export NODE_EXTRA_CA_CERTS="$CA_BUNDLE"
fi

if [[ ! -f "$LIST" ]]; then
  echo "No existe $LIST" >&2
  exit 1
fi

if [[ $# -gt 0 ]]; then
  EDITORS=("$@")
else
  EDITORS=(cursor code kiro)
fi

for editor in "${EDITORS[@]}"; do
  if ! command -v "$editor" >/dev/null 2>&1; then
    echo "==> $editor: no está en PATH, se omite"
    continue
  fi

  echo "==> $editor"
  while IFS= read -r ext || [[ -n "$ext" ]]; do
    [[ -z "$ext" || "$ext" == \#* ]] && continue

    # IDs que difieren según el marketplace del editor.
    if [[ "$editor" == "cursor" ]]; then
      case "$ext" in
        JakeBecker.elixir-ls) ext="elixir-lsp.elixir-ls" ;;
        yinfei.luahelper) echo "  skip  $ext (no disponible en Cursor)"; continue ;;
      esac
    fi

    if "$editor" --install-extension "$ext" --force >/dev/null 2>&1; then
      echo "  ok    $ext"
    else
      echo "  FALLO $ext" >&2
    fi
  done < "$LIST"
done
