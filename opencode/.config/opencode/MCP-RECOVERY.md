# Protocolo: MCP en estado `failed` (OpenCode)

Runbook para cuando un servidor MCP aparece en rojo con `Request timed out`
(o `failed` sin más) sin que hayas tocado nada.

Aplica a **cualquier** MCP, no solo a `playwright`.

---

## 1. Síntoma

- En la TUI el servidor aparece `failed` / sus tools desaparecen, o
  `opencode mcp list` lo muestra así.
- En el log: `mcp connect failed server=<nombre> status.error="Request timed out"`.
- Suele pasar **al despertar el equipo después de suspenderlo**.

## 2. Causa

Los MCP locales que se lanzan con `npx` (nuestro caso: `playwright`) consultan el
registro de npm **en cada arranque** para resolver `@latest`. Al despertar de
suspensión la red/DNS tarda unos segundos en volver, así que el handshake se
queda esperando. Si además el equipo vuelve a dormirse a mitad del intento, el
plazo de 60 s vence mientras está suspendido.

OpenCode **no reintenta** un MCP local que falló: queda `failed` hasta que se
reconecta a mano o se reinicia el servicio. Es una limitación conocida del
proyecto (ver [contexto](#7-contexto-upstream-documentación-y-issues)).

Evidencia de un caso real (30/11/2026, `.finanzas`): el fallo se registró 5 s
después de un `DarkWake`, con `http.span` = 3 653 590 ms ≈ la duración exacta del
sueño de mantenimiento (3652 s), y con la tapa todavía cerrada.

## 3. Protocolo de recuperación

De menor a mayor impacto. Parar en cuanto el servidor vuelva a `connected`.

### Nivel 1 — desde la TUI (5 s, sin salir de OpenCode)

```
/mcps  →  <servidor>  →  connect
```

### Nivel 2 — desde la terminal

```sh
mcp-doctor                 # playwright en el directorio actual
mcp-doctor newrelic_pdn    # cualquier otro servidor
mcp-doctor --list          # solo ver estado
mcp-doctor --dir ~/ruta    # otra location
```

Hace, en orden: lee el estado real del servicio, espera a que haya red si hace
falta, reconecta vía `POST /api/experimental/mcp/<server>/connect` y verifica.
Sale con código 0 solo si quedó `connected`.

### Nivel 3 — recargar la location completa

Equivale a `/reload` de la TUI, pero desde la terminal:

```sh
mcp-doctor --reload
```

Recarga config, plugins, watchers y todos los MCP de ese directorio. Es el
equivalente a "guardar la config": útil si cambiaste `opencode.jsonc`.

### Nivel 4 — último recurso

```sh
opencode service status
opencode service restart
```

Reinicia el servicio compartido. Corta la conexión de todas las TUI abiertas
(las sesiones se conservan en la base, pero cada pane tiene que reconectar).

> Nota: las ediciones a `opencode.jsonc` hechas desde `~/.dotfiles/...` **no
> siempre** disparan el hot-reload, porque el archivo real está detrás de un
> symlink. Si editás config y no ves efecto, usá `mcp-doctor --reload` o `/reload`.

## 4. Diagnóstico (si el nivel 2 no alcanza)

```sh
# estado por directorio
mcp-doctor --list

# ¿el fallo coincide con un despertar del equipo?
grep 'server=<nombre>' ~/.local/share/opencode/log/opencode.log | tail -5

# macOS
pmset -g log | grep -E "Entering Sleep|DarkWake from|Wake from" | tail -10

# Linux (Arch)
journalctl --since "1 hour ago" --no-pager | grep -iE "suspend|hibernate|resume" | tail -10

# ¿hay red/DNS en este momento?
curl -sSf -o /dev/null -w '%{http_code}\n' https://registry.npmjs.org/-/ping

# ¿el launcher arranca de verdad?
npx -y @playwright/mcp@latest --version
```

Interpretación rápida:

| Señal en el log | Significado |
| --- | --- |
| `http.span` de decenas de minutos | el intento quedó congelado por suspensión |
| `getaddrinfo ENOTFOUND …` cerca del fallo | no había DNS al intentar conectar |
| `MCP server process exited with code 0` | el proceso hijo terminó (sesión/reinicio) |
| conecta en 1–15 s normalmente | config y binario están bien; fue transitorio |

## 5. Verificación

```sh
mcp-doctor --list   # debe decir connected
```

Y en el log:

```
message="mcp connected" server=playwright tools=25
```

## 6. Por qué NO se cambia la configuración

Decisión explícita: se mantiene el arranque de fábrica

```jsonc
"command": ["npx", "-y", "@playwright/mcp@latest", "--browser", "chrome"]
```

porque preserva la **actualización automática** a la última versión. El costo es
que el arranque depende del registro de npm, y por eso existe este protocolo.
No se fija versión ni se instala el paquete localmente.

## 7. Contexto upstream (documentación y issues)

- Docs V2, MCP: <https://opencode.ai/docs/mcp-servers> — `/mcps` permite
  conectar/desconectar; los cambios de config se recargan sin reiniciar, y
  `/reload` fuerza la recarga.
- Docs V2, troubleshooting: <https://opencode.ai/docs/troubleshooting>.
- Issue #53157 (verificado): el timeout de connect está fijo en 30 s, el
  `timeout` por servidor no siempre se respeta, y **un connect fallido no se
  reintenta**; menciona como duplicados #51437 y #8121.
- El endpoint de reconexión que usa este protocolo
  (`POST /api/experimental/mcp/<server>/connect`) es **experimental**: si
  desaparece en una versión futura, usá `/mcps` (nivel 1) o `/reload` (nivel 3).
- Servicio compartido y suspensión (verificado 2026-12-01, v2.2.7 → v2.4.3):
  - [#58111](https://github.com/anomalyco/opencode/issues/58111) **abierto**: el
    probe usa `fetch` con keep-alive y timeout de 2 s; al volver de suspensión
    pega contra un socket muerto, 3 timeouts = "servicio no responde" y el
    servicio se mata y respawnea. Es el disparador del incidente del 19:43.
  - [#53497](https://github.com/anomalyco/opencode/issues/53497) **cerrado como
    not planned**: es exactamente nuestro síntoma (TUI con `--session` cae a
    sesión vacía cuando el backend se reemplaza).
  - [#54810](https://github.com/anomalyco/opencode/issues/54810) **abierto**: el
    arranque lento de un store grande hace que el health check declare muerto al
    servicio y se dispare la tormenta de `serve --service`.
  - Las notas de v2.3.0–v2.4.3 no mencionan arreglos de servicio, suspensión ni
    re-attach. Actualizar **no** resuelve esto; `oc-panes-restore` sí.


## 8. Instalación del script

Canónico en el repo de dotfiles:

```
opencode/.config/opencode/bin/mcp-doctor
```

Symlink ya creado:

```sh
ln -sfn ~/.dotfiles/opencode/.config/opencode/bin/mcp-doctor ~/.local/bin/mcp-doctor
```

Requisitos: `curl`, `python3`, `lsof` (de serie en macOS; en Arch:
`sudo pacman -S --needed curl python lsof`) y el servicio de
OpenCode corriendo. No imprime credenciales: lee el password del servicio desde
`~/.config/opencode/service.json` y lo usa con basic auth (`opencode:<password>`)
solo en memoria.

## 9. Rotación del password del servicio

Ojo con el atajo: `opencode service set password <valor>` **reinicia el
servicio**, y como el comando vive dentro de ese servicio, se cancela a mitad y
no llega a escribir nada. Procedimiento que sí funciona:

1. Escribir la clave `password` en `~/.config/opencode/service.json` preservando
   el resto de claves, con permisos `600` (escritura atómica: temp + rename).
2. Reiniciar **detachado**, para que el proceso sobreviva al `SIGTERM` del
   servicio:

   ```sh
   python3 -c "import subprocess; subprocess.Popen(['opencode','service','restart'], start_new_session=True, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)"
   ```

3. Verificar que `~/.local/state/opencode/service.json` (registro que leen los
   clientes) tiene el **mismo hash** que la config, y que `opencode api get
   /api/info` responde.

El password viejo deja de valer en cuanto arranca el servicio nuevo.

> **No es cierto que las TUI reconecten solas.** Verificado el 2026-12-01: tras
> un `service restart` (o un `service set password`, que reinicia igual) las TUI
> ajenas a la que lanzó el comando quedan en la pantalla de inicio ("Ask
> anything…") con el título `OpenCode`, aunque el proceso siga con
> `--session <id>` y la sesión esté intacta en `opencode.db`. Hay que
> re-adjuntarlas una por una con `oc-panes-restore` (ver §10). La única TUI que
> "continúa" es la que ejecutó el restart, y solo porque su cliente reconecta.

## 10. Recuperar las TUI caídas tras reiniciar el servicio

Causa exacta de los dos incidentes vividos (2026-11-30 19:43 por DarkWake, y
2026-11-30 21:39 por `service set password`): el servicio compartido se
reemplaza, las TUI pasan a la pantalla de inicio y **no vuelven solas**. Las
sesiones siguen intactas en `opencode.db`; lo que se pierde es el *attach*.

Herdr conserva el mapa pane → session. La recuperación es:

```sh
oc-panes-restore --dry-run   # ver qué haría
oc-panes-restore             # re-adjuntar todos los panes caídos
```

El script está en `~/.local/bin/oc-panes-restore`. Detalles que importan:

- Nunca escribir en un pane que muestra "Ask anything…": crea una sesión nueva
  y vacía. Restaurar primero.
- Si el pane arrancó sin `--session`, Herdr no tiene mapa. Recuperarlo por
  evidencia: hora de creación del pane en `~/.config/herdr/herdr-server.log`
  contra `session_v2.time_created` y `directory`.
- No matar el server de Herdr: se lleva todos los panes y el mapa.
- Verificar después: cada pane debe tener su proceso `opencode --session <id>`
  y un solo `opencode serve --service`, y `herdr agent list` debe mostrar
  `OC | …` o, si la sesión no tiene título, contenido real al leer el pane.

Verificación rápida del estado global:

```sh
ps -eo pid,command | grep -c '[o]pencode serve --service'          # == 1
ps -eo pid,command | grep '[o]pencode --session' | wc -l           # # panes
herdr agent list | python3 -c "import json,sys;[print(a['pane_id'],a.get('terminal_title_stripped')) for a in json.load(sys.stdin)['result']['agents'] if a.get('agent')=='opencode']"
```


## 11. Automatización y mantenimiento

### Re-attach automático (`oc-service-watch`)

Un LaunchAgent (por ejemplo `com.example.opencode-autorestore`) corre
`oc-service-watch`, que vigila el `pid` en `~/.local/state/opencode/service.json`.
**Solo cuando el pid cambia** (sleep/wake, `service restart`, `service set …`,
actualización) espera a que el servicio responda y corre `oc-panes-restore`.
Mientras el servicio está estable no toca ningún pane, así que no interfiere con
un chat nuevo.

```sh
# Usa el label con el que instalaste el LaunchAgent.
LABEL="com.example.opencode-autorestore"
launchctl print gui/$(id -u)/"$LABEL" | head
tail -f ~/.local/state/opencode/autorestore.log

# pausar sin descargar el agente
touch ~/.local/state/opencode/autorestore.pause   # reanudar: rm el archivo

# desinstalar
launchctl bootout gui/$(id -u)/"$LABEL"
```

### Alinear versiones tras `brew upgrade`

`brew upgrade opencode-v2` borra el binario viejo, pero los procesos TUI siguen
corriendo desde el inodo eliminado. Si el servicio y las TUI quedan en versiones
distintas, la reconexión empeora (y una TUI nueva puede forzar un reinicio).

```sh
oc-panes-restore --all      # reinicia todos los panes con su misma sesión
```

### Podar la base (`oc-db-prune`)

Es la mitigación de #54810: con un store grande, el arranque del servicio es
lento, el health check lo declara muerto y se dispara la tormenta de
`serve --service`. Podar acorta el arranque y el WAL checkpoint.

```sh
oc-db-prune --dry-run      # informa qué borraría (no toca nada)
oc-db-prune                # pide confirmación escribiendo "podar"
oc-db-prune --months 3 --yes
```

Criterio: borra sesiones **sin actividad** en los últimos N meses
(`time_updated`, no fecha de creación) en los dos formatos de la base (v1:
`session`/`message`/`part`/`todo`; v2: `session_v2`/`session_message`/`blob_ref`)
y los `job` asociados. Secuencia:

1. Respaldo consistente en `~/.local/share/opencode/backups/` (rotación: deja 2).
2. `opencode service stop` → borrado en una transacción con `foreign_keys=ON`.
3. `wal_checkpoint(TRUNCATE)` + `VACUUM` + `PRAGMA optimize` + `integrity_check`.
4. `opencode service start` → `oc-panes-restore --all`.

El paso 2-4 corta las TUI ~1-2 minutos; el `trap` del script garantiza que el
servicio vuelva arriba y los panes se re-adjunten incluso si algo falla. Para
volver atrás: `opencode service stop` y reemplazar la base por el respaldo.

> No lo corras desde una TUI que estés usando: el reinicio del servicio corta
> ese pane. Lanzalo detached o desde una terminal normal.

## 12. Dependencias de plugins (`~/.config/opencode`)

- **Gestor: npm.** `bun` no está instalado; el viejo `bun.lock` quedó congelado en
  `1.2.15` y se eliminó. La fuente de verdad es `package.json` + `package-lock.json`.
- **`@opencode-ai/plugin`** (dependencia): SDK V1. `plugins/open-code-review.ts`
  lo importa de forma estática (`tool()`), así que debe existir aunque en V2 solo
  corra la rama `setupV2`.
- **`@opencode/plugin`** (devDependency): SDK V2, versionado igual que la app
  (2.4.3). El plugin lo usa solo como tipos; la doc oficial pide que cada plugin
  dependa de la versión del release al que apunta.
- **`node_modules` vive en el repo** (ignorado por git) y
  `~/.config/opencode/node_modules` es un symlink a él, para que haya una sola
  instalación y el runtime resuelva los módulos igual que el editor.
- **Dónde se registran los plugins:** `cli.json` (`plugins`) para partes de
  TUI/CLI, `opencode.jsonc` (`plugins`) para partes de servidor. `tui.jsonc` ya
  no lleva plugins: esa era la forma de V1 y quedaba duplicando el registro de
  `herdr-opencode`.
