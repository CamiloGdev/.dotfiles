# Sincronizar extensiones entre Kiro, Cursor y VS Code

Este directorio mantiene en el repo una sola lista de extensiones (`extensions.txt`)
y un script (`sync-extensions.sh`) que la aplica a cualquier editor basado en VS Code
que esté instalado en la máquina. Sirve para dejar una máquina nueva lista en un
comando y para actualizar las extensiones de todas las máquinas de forma pareja.

## Qué hace y qué no

Hace:

- Instala o actualiza (`--install-extension <id> --force`) cada extensión de la lista.
- Recorre los editores indicados y omite los que no estén instalados.
- Resuelve los IDs que cambian según el marketplace del editor (ver [Excepciones](#excepciones-por-editor)).
- En macOS exporta las CAs del llavero si hace falta, para redes con inspección TLS corporativa.

No hace:

- No desinstala nada: si una extensión sale de la lista, sigue instalada hasta que la quites a mano.
- No sincroniza `settings.json`, `keybindings.json` ni snippets (eso lo hace stow desde `vscode/`).
- No fija versiones: cada editor instala la última compatible.

## Requisitos

- `bash` (macOS o Linux).
- El CLI de cada editor en `PATH`: `code`, `cursor` y/o `kiro`.

Cómo habilitar el CLI:

- **macOS:** abre el editor → Command Palette (`Cmd+Shift+P`) → `Shell Command: Install 'code' command in PATH` (en Cursor/Kiro el comando equivalente).
- **Linux:** VS Code suele dejar `/usr/bin/code`; Cursor lo deja al instalar el `.deb`/AppImage. Si no aparece, revisa `command -v code`.
- Comprueba con `command -v code cursor kiro`.

## Uso

```bash
# todos los editores detectados (cursor, code, kiro)
~/.dotfiles/vscode/sync-extensions.sh

# uno o varios en concreto
~/.dotfiles/vscode/sync-extensions.sh cursor
~/.dotfiles/vscode/sync-extensions.sh code kiro
```

Salida esperada, por extensión:

```
==> cursor
  ok    Catppuccin.catppuccin-vsc
  skip  yinfei.luahelper (no disponible en Cursor)
  ok    biomejs.biome
```

- `ok`: instalada o ya estaba al día.
- `skip`: existe en la lista pero no en ese marketplace (caso conocido).
- `FALLO`: el editor devolvió error (red, proxy, ID inexistente). El script sigue con la siguiente.
- `no está en PATH, se omite`: ese editor no se procesa.

Es idempotente: puedes correrlo las veces que quieras.

## Máquina nueva, paso a paso

```bash
git clone git@github.com:CamiloGdev/.dotfiles.git ~/.dotfiles
cd ~/.dotfiles

# 1. instala Kiro, Cursor y/o VS Code
# 2. habilita el CLI de cada uno (ver Requisitos)
# 3. aplica las extensiones
./vscode/sync-extensions.sh
```

Verificación:

```bash
code   --list-extensions | wc -l
cursor --list-extensions | wc -l
```

El número debe parecerse al de `extensions.txt` menos los `skip` y las que tenga
el editor por su cuenta (preinstaladas).

## Añadir o quitar extensiones

1. Edita `extensions.txt` (una por línea, formato `publisher.extension`; `#` para comentarios y agrupaciones).
2. Ejecuta `./vscode/sync-extensions.sh`.
3. Commit y push, para que las demás máquinas lo reciban con `git pull`.

Para obtener el ID exacto de una extensión:

- En el editor: clic derecho en la extensión → *Copy Extension ID*.
- O desde el CLI: `code --list-extensions`.

## Excepciones por editor

Los marketplaces no son idénticos. El script aplica este mapeo en el bloque `case`
de `sync-extensions.sh`:

| En `extensions.txt` | Cursor | Motivo |
| --- | --- | --- |
| `JakeBecker.elixir-ls` | `elixir-lsp.elixir-ls` | Misma extensión, distinto ID según marketplace. |
| `yinfei.luahelper` | se omite | Solo existe en el marketplace de VS Code. |

Si aparece otra diferencia, añade un `case` para ese editor dentro del bucle.

## Redes con inspección TLS (solo macOS)

Node/Electron no confía en las CAs del llavero del sistema, así que el script
genera `~/.config/certs/macos-system-cas.pem` desde `/Library/Keychains/System.keychain`
y lo exporta como `NODE_EXTRA_CA_CERTS`. Si tu red no hace inspección TLS, no pasa nada:
el archivo simplemente no aporta nada.

## Problemas comunes

| Síntoma | Causa / solución |
| --- | --- |
| `==> code: no está en PATH, se omite` | Habilita el shell command del editor o añade su `bin` al `PATH`. |
| Varios `FALLO` seguidos | Red, proxy o VPN. Prueba a mano para ver el error real: `code --install-extension biomejs.biome --force`. |
| Una extensión no aparece en Cursor | No está en su marketplace (ver [Excepciones](#excepciones-por-editor)) o el ID difiere. |
| Se instaló pero no se activa | Revisa que la versión del editor sea compatible; el script no fija versiones. |

## Referencia rápida

```bash
./vscode/sync-extensions.sh                    # aplicar a todos
./vscode/sync-extensions.sh cursor             # solo Cursor
code --list-extensions                         # listar las instaladas
code --install-extension <id> --force          # instalar/actualizar una a mano
code --uninstall-extension <id>                # desinstalar (el script no lo hace)
```
