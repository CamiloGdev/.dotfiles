# Herdr — configuración centralizada

Herdr usa un solo paquete de dotfiles para macOS y Arch/Linux. La elección del
archivo de configuración es automática según el OS; no hay que stowear paquetes
distintos.

## Archivos

| Ruta en el repo | Se usa en | Contenido |
|---|---|---|
| `herdr/.config/herdr/config.toml` | macOS | Config original, prefix Hyper de Karabiner (`ctrl+alt+cmd+shift+a`). **No tocar al sincronizar Linux.** |
| `herdr/.config/herdr/config.linux.toml` | Arch/Linux | Config Linux, prefix `ctrl+b`, `resume_agents_on_restore = true`. |
| `zsh/.zshenv` | Ambos | Selecciona `HERDR_CONFIG_PATH` según `OSTYPE`. |
| `systemd/.config/systemd/user/opencode-autorestore.service` | Arch/Linux | Equivalente al LaunchAgent `opencode-autorestore` de macOS. |
| `opencode/.config/opencode/launchd/opencode-autorestore.plist.example` | macOS | Plantilla del LaunchAgent; reemplaza `YOUR_USER` y el label al instalarlo. |

## Cómo se elige el archivo

Herdr respeta la variable oficial `HERDR_CONFIG_PATH`
(`CONFIG_PATH_ENV_VAR` en su código). En `zsh/.zshenv`:

```zsh
if [[ "${OSTYPE:-}" == darwin* ]]; then
  unset HERDR_CONFIG_PATH
else
  export HERDR_CONFIG_PATH="$HOME/.config/herdr/config.linux.toml"
fi
```

- **macOS:** sin variable → Herdr usa el default
  `~/.config/herdr/config.toml` (el original).
- **Arch/Linux:** variable definida → Herdr usa
  `~/.config/herdr/config.linux.toml`.

## Instalación / stow

En ambos OS, un solo paquete:

```sh
cd ~/.dotfiles
stow --no-folding herdr -t ~
```

`--no-folding` es importante: deja `~/.config/herdr` como directorio real para
que el socket, el log y las sesiones (`herdr.sock`, `herdr-server.log`,
`session.json`, etc.) no se escriban dentro del repo. Solo los dos archivos de
configuración son symlinks.

En Arch/Linux, además:

```sh
stow --no-folding systemd -t ~
systemctl --user daemon-reload
systemctl --user enable --now opencode-autorestore.service
```

## Verificación

```sh
# Linux: debe imprimir la ruta a config.linux.toml
zsh -c 'source ~/.zshenv; echo ${HERDR_CONFIG_PATH:-unset}'

# macOS: debe imprimir "unset"
zsh -c 'source ~/.zshenv; echo ${HERDR_CONFIG_PATH:-unset}'

# Validar el archivo que se va a usar
herdr config check

# Server
herdr status
herdr status server
```

En Linux, el server debe haber heredado la variable:

```sh
tr '\0' '\n' < /proc/"$(pgrep -x herdr | head -1)"/environ | grep HERDR_CONFIG_PATH
```

## Persistencia y sesiones

- **Linux:** Herdr desacopla su server con `setsid`; el server sobrevive al
  cierre de la terminal y del cliente. Al volver a ejecutar `herdr` te
  re-adjuntas al mismo server.
- **macOS:** el server se lanza mediante un job one-shot de launchd para que no
  muera con la app de terminal. El resultado práctico es el mismo.
- Si el server se reinicia (o reinicias la máquina), al ejecutar `herdr` Herdr
  restaura el layout guardado y, con `resume_agents_on_restore = true` más la
  integración de OpenCode, reanuda las conversaciones soportadas.
- No hay unit de systemd para el server de Herdr: su detach nativo ya cumple esa
  función. Un unit `herdr server` solo hace falta si se quiere auto-arranque al
  iniciar sesión (no es el comportamiento de macOS).
- El unit `opencode-autorestore.service` es otra cosa: vigila el PID de
  `opencode serve --service` y re-adjunta los panes de OpenCode cuando ese
  servicio se reinicia.

## Integración OpenCode

- El plugin TUI V2 está registrado en `opencode/.config/opencode/cli.json`
  (`"plugins": ["./herdr-opencode"]`).
- El plugin server-side `herdr-agent-state.js` se instala localmente en
  `~/.config/opencode/plugins/`. En esta máquina está excluido con
  `.git/info/exclude` para no alterar el remoto de macOS.
- `herdr integration status` puede decir `opencode: needs repair (v13)` porque
  el checker espera también el registro V1 en `tui.jsonc`. En V2 ese registro
  duplica el plugin y el repo lo quitó a propósito; **no re-agregar** el plugin
  V1 a `tui.jsonc`.
- Si falta el plugin server-side en una máquina nueva:

  ```sh
  herdr integration install opencode
  # Revisar que no haya agregado "plugin": ["./herdr-tui-session.js"] a tui.jsonc
  ```

## Troubleshooting

### Sincronizar en macOS sin romper el server que ya funciona

El server de macOS ya está corriendo y usando `config.toml`. Al hacer pull y
stow:

1. Verificar que el archivo de macOS no cambió:

   ```sh
   cd ~/.dotfiles
   git diff -- herdr/.config/herdr/config.toml   # debe estar vacío
   grep '^prefix =' herdr/.config/herdr/config.toml
   # esperado: prefix = "ctrl+alt+cmd+shift+a"
   ```

2. En una terminal nueva, confirmar que la variable quedó sin definir (macOS):

   ```sh
   echo ${HERDR_CONFIG_PATH:-unset}   # esperado: unset
   ```

3. El server que ya está corriendo **no necesita reiniciarse** solo porque se
   agregó `config.linux.toml`: ese archivo se ignora en macOS porque la variable
   no está definida. Si se quiere asegurar de que no quedó una variable vieja en
   el entorno del server, recargar sin perder panes:

   ```sh
   herdr server reload-config
   ```

4. Solo si hace falta reiniciar el server (cuando no haya agentes trabajando):

   ```sh
   herdr server stop
   herdr
   ```

   `herdr server stop` termina los panes; no usarlo con agentes en curso.

5. Si el TUI no arranca después del pull:

   ```sh
   herdr status
   herdr config check
   echo ${HERDR_CONFIG_PATH:-unset}
   tail -n 50 ~/.config/herdr/herdr-server.log
   ```

   Si `HERDR_CONFIG_PATH` apunta a `config.linux.toml` en macOS, hacer
   `unset HERDR_CONFIG_PATH` y abrir una terminal nueva; luego `herdr`.

6. Si `stow --no-folding herdr -t ~` reporta conflicto en
   `~/.config/herdr/config.toml`:

   ```sh
   readlink ~/.config/herdr/config.toml
   # si es un archivo real o un symlink viejo a herdr-arch:
   mv ~/.config/herdr/config.toml ~/.config/herdr/config.toml.bak
   cd ~/.dotfiles && stow --no-folding herdr -t ~
   ```

   No borrar `herdr.sock`, `herdr-server.log`, `session.json` ni
   `session-snapshots/`: no son configuración, son estado del server.

### Migración desde el paquete `herdr-arch`

`herdr-arch` ya no existe. Si una máquina tenía ese paquete stoweado, el
symlink viejo apuntaba a un archivo borrado:

```sh
readlink ~/.config/herdr/config.toml
# si apunta a .../herdr-arch/..., quitarlo y re-stowear:
rm ~/.config/herdr/config.toml
cd ~/.dotfiles && stow --no-folding herdr -t ~
```

### Arch/Linux

```sh
zsh -c 'source ~/.zshenv; echo $HERDR_CONFIG_PATH'
HERDR_CONFIG_PATH="$HOME/.config/herdr/config.linux.toml" herdr config check
herdr status
systemctl --user status opencode-autorestore.service
journalctl --user -u opencode-autorestore.service -n 50 --no-pager
tail -n 50 ~/.local/state/opencode/autorestore.log
```

### Lanzamiento desde el menú gráfico

`zsh/.zshenv` aplica a shells zsh. Si Herdr se lanza desde el menú de
aplicaciones de KDE sin pasar por una terminal, puede no heredar
`HERDR_CONFIG_PATH` y usar el `config.toml` de macOS. El flujo normal es lanzarlo
desde kitty/Ghostty. Si se necesita cubrir el menú gráfico, exportar la variable
a nivel de sesión (por ejemplo, en `~/.config/plasma-workspace/env/`).

## No hacer

- No reemplazar `herdr/.config/herdr/config.toml` por la config Linux: es la de
  macOS y debe quedar igual.
- No stowear `herdr` sin `--no-folding`: los archivos de runtime terminarían en
  el repo.
- No matar el server de Herdr con `kill`/`systemctl`: se lleva todos los panes.
  Usar `herdr server stop` cuando no haya agentes trabajando.
- No re-agregar el registro V1 de `herdr-tui-session.js` en `tui.jsonc`; en V2
  duplica el plugin registrado en `cli.json`.
