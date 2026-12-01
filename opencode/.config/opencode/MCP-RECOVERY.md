# Protocolo: MCP en estado `failed` (OpenCode)

Runbook para cuando un servidor MCP aparece en rojo con `Request timed out`
(o `failed` sin más) sin que hayas tocado nada.

Aplica a **cualquier** MCP, no solo a `playwright`.

---

## 1. Síntoma

- En la TUI el servidor aparece `failed` / sus tools desaparecen, o
  `opencode mcp list` lo muestra así.
- En el log: `mcp connect failed server=<nombre> status.error="Request timed out"`.
- Suele pasar **al abrir la laptop después de cerrarla**.

## 2. Causa

Los MCP locales que se lanzan con `npx` (nuestro caso: `playwright`) consultan el
registro de npm **en cada arranque** para resolver `@latest`. Al despertar de
suspensión la red/DNS tarda unos segundos en volver, así que el handshake se
queda esperando. Si además la Mac vuelve a dormirse a mitad del intento, el
plazo de 60 s vence mientras está suspendida.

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

# ¿el fallo coincide con un despertar de la Mac?
grep 'server=<nombre>' ~/.local/share/opencode/log/opencode.log | tail -5
pmset -g log | grep -E "Entering Sleep|DarkWake from|Wake from" | tail -10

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

## 8. Instalación del script

Canónico en el repo de dotfiles:

```
opencode/.config/opencode/bin/mcp-doctor
```

Symlink ya creado:

```sh
ln -sfn ~/.dotfiles/opencode/.config/opencode/bin/mcp-doctor ~/.local/bin/mcp-doctor
```

Requisitos: `curl`, `python3`, `lsof` (todos de serie en macOS) y el servicio de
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

Las TUI reconectan solas leyendo el registro; la sesión en curso continúa. El
password viejo deja de valer en cuanto arranca el servicio nuevo.
