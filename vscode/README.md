# Sincronizar extensiones entre VS Code, Cursor/Grok Build y Kiro

Este directorio mantiene **una sola lista de extensiones** (`extensions.txt`) y un
script (`sync-extensions.sh`) que la aplica a los editores basados en VS Code que
estén instalados. La lista vive en git, así que una máquina nueva queda lista con
un comando y todas las máquinas reciben los cambios con `git pull`.

La idea central: **el manifiesto es la fuente de verdad, no lo que esté instalado
en un editor concreto**. Los editores son destinos; el repo decide qué debe haber.

> Instrucciones operativas para agentes: [`vscode/AGENTS.md`](AGENTS.md).

## Qué pasa al instalar, desinstalar o cambiar de editor

| Acción | Qué hace este repo | Comando |
| --- | --- | --- |
| Instalas una extensión en Cursor/Kiro/VS Code | Se queda solo en ese editor hasta que la captures | `./sync-extensions.sh capture cursor` |
| Capturas lo instalado | Se añade al manifiesto y se propaga a los demás | `capture` (ya sincroniza) |
| Desinstalas una extensión en un editor | El siguiente `sync` la vuelve a instalar: manda el manifiesto | — |
| Quieres quitarla de verdad, en todos | Se borra del manifiesto y se desinstala de todos | `./sync-extensions.sh remove <id>` |
| Quieres que los editores queden idénticos | Instala lo que falta y desinstala lo que sobra | `./sync-extensions.sh sync --prune` |
| Una extensión solo tiene sentido en un editor | Va a un overlay, no al manifiesto compartido | `./sync-extensions.sh add <id> --editor code` |
| Quieres actualizar versiones | Reinstala lo declarado para buscar la última compatible | `./sync-extensions.sh sync --update` |

En resumen: **las instalaciones se suman de forma explícita** con `capture`, y
**las bajas se propagan de forma explícita** con `remove`. El `sync` normal nunca
desinstala, para que un descuido en un editor no te desarme los otros dos.

## Qué hacen los expertos (y por qué elegimos esto)

Investigando cómo lo resuelven las herramientas serias, hay dos familias:

1. **Sync nativo de un solo ecosistema.** VS Code tiene *Settings Sync*: sube
   ajustes y extensiones a una cuenta Microsoft/GitHub, fusiona cambios y, si hay
   conflicto, te obliga a elegir entre local y remoto. Funciona muy bien entre
   instalaciones de VS Code, pero **no está pensado para sincronizar con Cursor,
   Kiro o Grok Build**: cada fork tiene su propio marketplace y su propio ciclo de
   versiones.
2. **Estado declarativo.** Home Manager/Nix declara las extensiones en código
   (`programs.vscode.profiles.default.extensions`, y módulos separados para Cursor
   y Kiro). Cuando el directorio de extensiones es inmutable, el editor arranca
   exactamente con lo declarado: lo que no está en la config, no está instalado.
   Es el mismo modelo que Ansible o Terraform: describes el estado y la herramienta
   reconcilia.

Los detalles que rompen un sync bidireccional "en vivo" entre estos tres editores:

- **Los marketplaces no son iguales.** Kiro usa OpenVSX; Cursor/Grok Build usa su
  marketplace basado en OpenVSX; VS Code usa el Marketplace de Microsoft. Una
  extensión puede existir con **otro ID** o no existir.
- **Hay IDs alias.** ElixirLS es `elixir-lsp.elixir-ls` en OpenVSX y
  `JakeBecker.elixir-ls` en VS Code. Phoenix es `victorbjorklund.phoenix` en
  OpenVSX y `phoenixframework.phoenix` en VS Code.
- **Los editores traen extras.** Kiro instala su toolkit de AWS; Cursor trae sus
  propias variantes. Si haces unión ciega, esos extras se riegan a los demás.
- **No hay señal de intención.** Si una extensión falta en un editor, ¿la
  borraste tú o nunca estuvo? Sin un historial no se puede distinguir. Un sync
  automático que interprete "falta" como "borrar" puede vaciar la lista entera si
  reinstalas un editor o abres un perfil vacío.
- **Los loops y las carreras existen.** Instalar en A dispara un cambio que
  instala en B, que a su vez intenta instalar en A; con alias de por medio, el
  sistema puede oscilar entre dos IDs para siempre.

Por eso las herramientas serias usan **estado deseado + aplicación explícita**, no
un espejo bidireccional silencioso. Incluso VS Code, que sí tiene sync, no fusiona
a ciegas: pausa y te pide resolver conflictos. Nuestro `capture`/`remove` es la
versión de eso para tres editores: tú das la orden, el repo la aplica.

La alternativa de la extensión *Syncing* (GitHub Gist) también es válida y
soporta variantes de VS Code, pero funciona a base de **push/pull manual** y
"download siempre sobrescribe local, instala/actualiza/elimina extensiones". Es
prácticamente el mismo modelo que este repo, con un Gist en vez de git y con un
token de por medio. Preferimos git: ya está versionado, se revisa en un diff y no
depende de una extensión extra en cada editor.

## Archivos

| Archivo | Para qué |
| --- | --- |
| `extensions.txt` | Manifiesto compartido. Una extensión por línea, `#` para comentarios. |
| `extensions.aliases.tsv` | IDs que cambian según el marketplace: `canónica <TAB> editor <TAB> id`. |
| `extensions.skip.tsv` | Extensiones que no deben intentarse en un editor: `canónica <TAB> editor`. |
| `extensions.code.txt` | Overlay solo para VS Code. |
| `extensions.cursor.txt` | Overlay solo para Cursor/Grok Build. |
| `extensions.kiro.txt` | Overlay solo para Kiro. |
| `sync-extensions.sh` | El reconciliador. |

El conjunto efectivo de un editor es: **compartido + su overlay**, con los alias
resueltos y los `skip` aplicados. El manifiesto compartido manda; los overlays son
la excepción deliberada.

## Requisitos

- `bash` (macOS o Linux).
- El CLI de cada editor en `PATH`: `code`, `cursor` y/o `kiro`.

Cómo habilitar el CLI:

- **macOS:** abre el editor → Command Palette (`Cmd+Shift+P`) → `Shell Command:
  Install 'code' command in PATH` (en Cursor/Kiro el comando equivalente).
- **Linux:** VS Code suele dejar `/usr/bin/code`; Cursor lo deja al instalar el
  `.deb`/AppImage. Comprueba con `command -v code cursor kiro`.

## Uso

```bash
# Comando principal: instala lo que falta en todos los editores detectados.
./vscode/sync-extensions.sh

# Ver el estado sin tocar nada (útil antes y después de un cambio).
./vscode/sync-extensions.sh status

# Un solo editor.
./vscode/sync-extensions.sh sync cursor
./vscode/sync-extensions.sh sync code kiro
```

Salida típica:

```
==> cursor (Cursor/Grok Build): 28 deseadas
  nada que instalar
==> code (VS Code): 28 deseadas
  ok      amazonwebservices.aws-toolkit-vscode
  ok      biomejs.biome
  ...
==> kiro (Kiro): 28 deseadas
  ok      elixir-lsp.elixir-ls
  ...
```

- `ok`: instalada o ya estaba.
- `FALLO`: el editor devolvió error (red, proxy, ID inexistente, incompatibilidad).
  El script sigue con la siguiente y termina con código distinto de cero.
- `no está en PATH, se omite`: ese editor no se procesa.

`sync` es idempotente y no desinstala nada. Para actualizar versiones:

```bash
./vscode/sync-extensions.sh sync --update
```

Para dejar los tres editores exactamente iguales al manifiesto (más sus overlays):

```bash
./vscode/sync-extensions.sh sync --prune
```

`--prune` primero instala lo que falta y **solo poda si no quedó nada pendiente**.
Si una instalación falla, no desinstala nada en ese editor. Es deliberado: evita
quedarte sin la extensión vieja y sin la nueva.

## Añadir y quitar extensiones

### Instalaste algo en un editor y quieres llevarlo a los demás

```bash
# Captura la unión de lo instalado en Cursor y lo aplica a todos.
./vscode/sync-extensions.sh capture cursor

# Captura de varios editores a la vez.
./vscode/sync-extensions.sh capture code kiro
```

`capture` añade lo que ya esté instalado y no esté en el manifiesto, y después
sincroniza. No borra nada. **Capturar promueve a compartido**: si la extensión
solo tiene sentido en ese editor (o el editor la trajo preinstalada), no la
captures; añádela a su overlay con `add ... --editor <editor>`. Si capturas una
extensión que no existe en otro marketplace, el `sync` de ese editor reportará
`FALLO`; para eso están los overlays y los `skip`.

### Añadir a mano

```bash
# Al manifiesto compartido.
./vscode/sync-extensions.sh add biomejs.biome

# Solo a VS Code.
./vscode/sync-extensions.sh add yinfei.luahelper --editor code

# Sin sincronizar todavía.
./vscode/sync-extensions.sh add humao.rest-client --no-sync
```

También puedes editar `extensions.txt` a mano y ejecutar `./vscode/sync-extensions.sh`.

### Quitar

```bash
./vscode/sync-extensions.sh remove sumneko.lua
```

Pide confirmación, borra la extensión de todos los manifiestos y la desinstala de
todos los editores disponibles. Si solo quieres dejar de gestionarla pero
conservarla instalada:

```bash
./vscode/sync-extensions.sh remove sumneko.lua --keep-installed
```

### Si desinstalas desde la UI de un editor

No pasa nada inmediato: el siguiente `sync` la reinstalará porque sigue en el
manifiesto. Esa es la protección contra borrados accidentales. Para que el cambio
sea real, usa `remove` (o edita el manifiesto y ejecuta `sync --prune`).

## Máquina nueva, paso a paso

```bash
git clone git@github.com:CamiloGdev/.dotfiles.git ~/.dotfiles
cd ~/.dotfiles

# 1. instala VS Code, Cursor/Grok Build y/o Kiro
# 2. habilita el CLI de cada uno (ver Requisitos)
# 3. aplica las extensiones
./vscode/sync-extensions.sh
```

Verificación:

```bash
./vscode/sync-extensions.sh status
```

Cada editor debe terminar en `OK` (o mostrar solo los extras que hayas puesto a
propósito en su overlay).

## Excepciones por marketplace

Los marketplaces no son idénticos. Las diferencias conocidas viven en
`extensions.aliases.tsv`:

| En `extensions.txt` | VS Code | Cursor/Kiro (OpenVSX) | Motivo |
| --- | --- | --- | --- |
| `elixir-lsp.elixir-ls` | `JakeBecker.elixir-ls` | `elixir-lsp.elixir-ls` | Misma extensión, publisher distinto. |
| `victorbjorklund.phoenix` | `phoenixframework.phoenix` | `victorbjorklund.phoenix` | Misma extensión, namespace distinto. |

Caso especial:

- `yinfei.luahelper` solo existe en el Marketplace de VS Code. Se sacó del
  manifiesto compartido; si la quieres, añádela a `extensions.code.txt` (o usa
  `add ... --editor code`). Lua sigue cubierto en los tres por `sumneko.lua`.

Si aparece otra diferencia, añade una línea al TSV y vuelve a ejecutar `status`.

El manifiesto sincroniza **IDs**, no versiones. Cada marketplace publica versiones
distintas y cada editor resuelve la última que su motor soporta; por eso puede
haber diferencias de versión entre VS Code, Cursor y Kiro aunque el conjunto de
extensiones sea idéntico. Para fijar versiones habría que distribuir VSIX, que es
otro nivel de control y complica las actualizaciones.

## Por qué no sincronizamos `settings.json` ni keybindings aquí

Eso lo hace stow desde `vscode/`, y cada fork tiene matices propios (ajustes de
Kiro, de Cursor, etc.). Este script solo se ocupa de la **lista de extensiones**.
Si además activas *Settings Sync* en VS Code, desactiva la categoría **Extensions**
(o añade las extensiones a `settingsSync.ignoredExtensions`) para que no pelee con
el manifiesto.

## Perfiles

El script gestiona el **perfil por defecto** de cada editor. Si algún día usas
perfiles de VS Code para separar contextos (por ejemplo, Elixir vs frontend), esos
perfiles se gestionan aparte: sus extensiones no salen en `--list-extensions` del
perfil por defecto. Para diferencias entre editores, usa los overlays; para
diferencias entre proyectos, usa perfiles.

## Extensiones deshabilitadas (enable/disable)

`status` y `sync` gestionan qué está **instalado**, no qué está **habilitado**.
Deshabilitar una extensión desde la UI no la saca de `--list-extensions`: sigue
instalada y el manifiesto la sigue considerando presente. Eso es deliberado: el
estado habilitado/deshabilitado es estado interno del editor.

Por qué no se sincroniza automáticamente:

- El CLI solo tiene `--disable-extension`, y es **no persistente** (solo para la
  ventana que se abre); no hay `--enable-extension`.
- El estado persistente vive en `state.vscdb` (SQLite interno). Editarlo a mano
  mientras el editor está abierto es frágil y se puede sobrescribir.
- VS Code Settings Sync sí sincroniza enablement, pero solo dentro de VS Code;
  Cursor y Kiro no comparten ese estado.

Para inspeccionarlo (solo lectura, macOS):

```bash
for e in code cursor kiro; do
  case "$e" in
    code)   db="$HOME/Library/Application Support/Code/User/globalStorage/state.vscdb" ;;
    cursor) db="$HOME/Library/Application Support/Cursor/User/globalStorage/state.vscdb" ;;
    kiro)   db="$HOME/Library/Application Support/Kiro/User/globalStorage/state.vscdb" ;;
  esac
  echo "### $e"
  sqlite3 -readonly "$db" \
    "SELECT value FROM ItemTable WHERE key='extensionsIdentifiers/disabled';" \
    | jq -r '.[].id' 2>/dev/null | sort
done
```

Si quieres alinear el enablement, hazlo desde la UI de cada editor (o usa
perfiles). No lo cambies tocando `state.vscdb`.

## Redes con inspección TLS (solo macOS)

Node/Electron no confía en las CAs del llavero del sistema, así que el script
genera `~/.config/certs/macos-system-cas.pem` desde `/Library/Keychains/System.keychain`
y lo exporta como `NODE_EXTRA_CA_CERTS`. Si tu red no hace inspección TLS, no pasa
nada: el archivo simplemente no aporta nada.

## Problemas comunes

| Síntoma | Causa / solución |
| --- | --- |
| `==> code: no está en PATH, se omite` | Habilita el shell command del editor o añade su `bin` al `PATH`. |
| Varios `FALLO` seguidos | Red, proxy o VPN. Prueba a mano para ver el error real: `code --install-extension biomejs.biome`. |
| Una extensión no aparece en Cursor/Kiro | No está en su marketplace. Revisa el alias o ponla en el overlay de VS Code. |
| Kiro tiene dos ElixirLS | Tenía el `JakeBecker` viejo instalado por VSIX. `sync --prune kiro` instala el canónico y elimina el viejo. |
| Se instaló pero no se activa | La versión del editor es menor que la que pide la extensión. Prueba `sync --update` o revisa la compatibilidad. |
| `status` dice que sobra algo que quiero | Está instalado pero no declarado. Captúralo (`capture`) o añádelo al overlay. |

## Referencia rápida

```bash
./vscode/sync-extensions.sh                    # instalar lo que falta
./vscode/sync-extensions.sh status             # ver drift
./vscode/sync-extensions.sh sync --update      # actualizar versiones
./vscode/sync-extensions.sh sync --prune       # espejo exacto
./vscode/sync-extensions.sh capture cursor     # adoptar lo instalado en Cursor
./vscode/sync-extensions.sh add <id>           # añadir al manifiesto
./vscode/sync-extensions.sh remove <id>        # quitar de todos
./vscode/sync-extensions.sh list               # ver conjuntos efectivos

code --list-extensions                         # listar las instaladas
code --install-extension <id>                  # instalar/actualizar una a mano
code --uninstall-extension <id>                # desinstalar una a mano
```

## Referencias

- VS Code Settings Sync (merge y resolución de conflictos):
  <https://code.visualstudio.com/docs/configure/settings-sync>
- VS Code Profiles (conjuntos de extensiones por contexto):
  <https://code.visualstudio.com/docs/configure/profiles>
- Migración desde VS Code a Cursor/Grok Build (import de una sola vez):
  <https://cursor.com/docs/configuration/migrations/vscode>
- Migración desde VS Code a Kiro (perfil de una sola vez; solo OpenVSX):
  <https://kiro.dev/docs/upgrade-guides/migrating-from-vscode/>
- Kiro y OpenVSX:
  <https://kiro.dev/docs/extensions/>
- Home Manager: extensiones declarativas para VS Code, Cursor y Kiro:
  <https://nix-community.github.io/home-manager/options.xhtml>
- Extensión Syncing (Gist, push/pull manual, install/update/remove):
  <https://github.com/nonoroazoro/vscode-syncing>
- Cursor: transición a OpenVSX:
  <https://forum.cursor.com/t/extension-marketplace-changes-transition-to-openvsx/109138>
