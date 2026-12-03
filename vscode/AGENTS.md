# Instrucciones para agentes: extensiones de VS Code, Cursor/Grok Build y Kiro

Este documento es el playbook operativo para cualquier agente que tenga que
sincronizar, revisar o reparar las extensiones de los editores. La guía humana
está en `vscode/README.md`; esto es el "qué hacer y en qué orden" para un agente.

## Alcance

- **Sí:** qué extensiones están instaladas en VS Code (`code`), Cursor/Grok Build
  (`cursor`) y Kiro (`kiro`).
- **No:** el estado habilitado/deshabilitado de cada extensión. Ese estado es
  interno del editor y no se gestiona con este manifiesto (ver más abajo).
- **No:** `settings.json`, `keybindings.json`, snippets, perfiles de VS Code ni
  ajustes internos de cada fork. Eso se gestiona aparte con stow.
- **No:** symlinks o directorios de extensiones compartidos entre editores. Cada
  fork tiene su motor, sus versiones y sus IDs; compartir el directorio rompe cosas.

## Modelo mental

`vscode/extensions.txt` es la **fuente de verdad**. Los editores son destinos.

- `sync` instala lo que falta. **Nunca desinstala.**
- `sync --update` reinstala lo declarado para buscar actualizaciones.
- `sync --prune` deja el editor idéntico al manifiesto (más su overlay). Es
  destructivo: **solo con confirmación explícita del usuario.**
- `capture <editor>` promueve lo instalado en ese editor al manifiesto compartido
  y sincroniza. **No lo ejecutes por defecto en una máquina nueva**: importaría
  extensiones viejas o accidentales de esa máquina.
- `remove <id>` borra del manifiesto y desinstala de todos. **Solo con confirmación
  explícita del usuario.**
- `add <id>` añade al manifiesto compartido; `add <id> --editor code|cursor|kiro`
  lo añade al overlay de ese editor.
- `status` es de solo lectura y debe ser el primer y último comando de cualquier
  intervención.

Archivos:

| Archivo | Rol |
| --- | --- |
| `vscode/extensions.txt` | Manifiesto compartido. |
| `vscode/extensions.aliases.tsv` | `canónica <TAB> editor <TAB> id` para IDs que cambian por marketplace. |
| `vscode/extensions.skip.tsv` | `canónica <TAB> editor` para IDs que no existen en ese marketplace. |
| `vscode/extensions.code.txt` | Overlay solo VS Code. |
| `vscode/extensions.cursor.txt` | Overlay solo Cursor/Grok Build. |
| `vscode/extensions.kiro.txt` | Overlay solo Kiro. |
| `vscode/sync-extensions.sh` | Reconciliador. |

## Reglas de seguridad

1. **Nunca** ejecutes `remove` ni `sync --prune` sin que el usuario lo pida de
   forma explícita. Son las dos operaciones destructivas.
2. **Nunca** hagas `capture` en una máquina nueva "para ver qué hay". Primero se
   trae el manifiesto remoto y se aplica; capturar antes contamina el repo con el
   estado local.
3. **Nunca** edites, borres ni commitees `vscode/settings.json` como parte de una
   tarea de extensiones. Puede tener cambios personales sin commitear.
4. **Nunca** uses `git reset --hard`, `git checkout -- <archivo>` ni `git clean -fd`
   para "arreglar" el repo sin permiso explícito. Hay archivos personales sin
   trackear (`.finanzas/`, `reposDeReferencia/`, logs, etc.).
5. **Nunca** cambies el remoto `origin` ni la rama por tu cuenta. Si el remoto no
   es el esperado, detente y pregunta.
6. Si un `sync` falla, **no** lo tapes con `|| true` ni con `--force` a ciegas.
   Primero diagnostica el error real.

## Playbook: máquina nueva o "quiero ponerme al día"

Objetivo: que el manifiesto de la otra máquina (que ya está en git) sea el que
mande, y que la máquina actual quede con ese conjunto.

### 1. Localizar el repo

```bash
cd ~/.dotfiles
```

Si no existe, clónalo solo si el usuario lo pide:

```bash
git clone git@github.com:CamiloGdev/.dotfiles.git ~/.dotfiles
cd ~/.dotfiles
```

### 2. Validar el remoto y la rama

```bash
git remote -v
git remote get-url origin
git branch --show-current
git rev-parse --abbrev-ref --symbolic-full-name '@{u}'
```

Esperado:

- `origin` = `git@github.com:CamiloGdev/.dotfiles.git` (o su equivalente HTTPS).
- Rama = `main`.
- Upstream = `origin/main`.

Si el remoto no coincide, o no hay upstream, **detente y pregunta**. No adivines
ni cambies URLs.

### 3. Traer los cambios de la otra máquina

```bash
git fetch --prune origin
git status -sb
git log --oneline --decorate HEAD..origin/main
git log --oneline --decorate origin/main..HEAD
```

Interpretación:

- `HEAD..origin/main` con commits: la otra máquina tiene cambios que esta no.
- `origin/main..HEAD` con commits: esta máquina tiene commits locales sin push.
- `git status -sb` debe decir `## main...origin/main` sin `[behind N]`.

Si está behind:

```bash
git pull --ff-only
```

Si `--ff-only` falla por cambios locales, **no fuerces**. Inspecciona:

```bash
git status --short
```

- Si los cambios son del usuario y no tienen que ver con extensiones, pide
  instrucciones antes de tocarlos.
- Si el conflicto es solo con un archivo trackeado y el usuario autoriza, se puede
  guardar temporalmente ese archivo concreto:

  ```bash
  git stash push -m "pre-pull $(date +%Y%m%d-%H%M%S)" -- vscode/settings.json
  git pull --ff-only
  git stash pop
  ```

  No uses `git stash -u`: arrastraría `.finanzas/`, `reposDeReferencia/` y otros
  archivos personales sin trackear.

### 4. Ver el estado antes de tocar nada

```bash
./vscode/sync-extensions.sh status
```

Esto no cambia nada. Muestra, por editor:

- `faltan`: declaradas en el manifiesto pero no instaladas.
- `sobran`: instaladas pero no declaradas.
- `OK`: conjunto idéntico.

En una máquina nueva lo normal es que falten muchas. Los `sobran` suelen ser
extensiones preinstaladas por el editor o restos de la máquina anterior.

### 5. Aplicar el manifiesto remoto

```bash
./vscode/sync-extensions.sh
```

Si quieres forzar también actualizaciones de versión:

```bash
./vscode/sync-extensions.sh sync --update
```

No uses `--prune` en este paso salvo que el usuario lo pida. `sync` es aditivo y
respeta lo que ya esté instalado.

### 6. Verificar

```bash
./vscode/sync-extensions.sh status
```

Criterio de éxito:

- Cada editor termina en `OK`, o solo muestra extras que estén puestos a propósito
  en su overlay.
- No hay `FALLO` sin explicar.
- `git status --short` no muestra cambios inesperados en `vscode/extensions*`.

Si hay `sobran` y el usuario quiere espejo exacto:

```bash
# Solo con confirmación explícita:
./vscode/sync-extensions.sh sync --prune
```

Si los `sobran` son extensiones nuevas que el usuario quiere conservar y llevar a
las otras máquinas:

```bash
# Solo si el usuario confirma que quiere promoverlas:
./vscode/sync-extensions.sh capture cursor
git diff -- vscode/extensions.txt
```

Después revisa el diff, commitea y haz push (ver "Commit y push").

## Playbook: día a día

### Instalé una extensión en un editor y quiero las otras máquinas igual

```bash
./vscode/sync-extensions.sh capture cursor   # o code / kiro
git diff -- vscode/extensions.txt
./vscode/sync-extensions.sh status
```

`capture` ya sincroniza. Si la extensión es específica de ese editor, no la
captures: usa `add <id> --editor <editor>`.

### Quiero quitar una extensión de todas las máquinas

```bash
# Pedir confirmación al usuario antes de ejecutar:
./vscode/sync-extensions.sh remove <id>
git diff -- vscode/extensions.txt
```

`remove` borra de los manifiestos y desinstala de los editores disponibles.

### Quiero actualizar versiones

```bash
./vscode/sync-extensions.sh sync --update
```

Recuerda: se sincronizan **IDs**, no versiones. Diferencias de versión entre
editores son normales porque cada marketplace publica versiones distintas y cada
motor resuelve la última compatible.

### Quiero añadir algo solo a un editor

```bash
./vscode/sync-extensions.sh add yinfei.luahelper --editor code
```

El overlay correcto es `extensions.<editor>.txt`, donde `<editor>` es `code`,
`cursor` o `kiro`.

## Habilitadas vs deshabilitadas (fuera de alcance)

`status` y `sync` solo miran **instalación**. Una extensión deshabilitada sigue
apareciendo en `--list-extensions` y el manifiesto la sigue considerando
instalada; por eso `status` puede decir `OK` aunque el enablement no coincida
entre editores.

No intentes sincronizar enable/disable con este script:

- El CLI solo tiene `--disable-extension`, y es **no persistente** (solo para la
  ventana que se abre). No hay `--enable-extension`.
- El estado persistente está en `state.vscdb`, que es estado interno del editor.
  No lo edites a mano: el editor puede sobrescribirlo o corromperse.
- VS Code Settings Sync sí sincroniza enablement, pero solo dentro de VS Code.

Si el usuario pregunta si las deshabilitadas están sincronizadas, inspecciona en
solo lectura (macOS) y reporta diferencias:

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

La única acción permitida es recomendar al usuario alinear desde la UI de cada
editor (o usar perfiles). No edites `state.vscdb` ni prometas que el script lo
hará. IDs que aparezcan como deshabilitados pero no estén en el manifiesto (por
ejemplo `github.copilot-chat`) son estado residual o built-ins: no los añadas al
manifiesto por ese motivo.

## Diagnóstico de fallos

### `==> code: no está en PATH, se omite`

El CLI del editor no está disponible en la shell del agente.

```bash
command -v code cursor kiro
```

Si falta, el usuario debe habilitar el shell command del editor (Command Palette →
`Shell Command: Install 'code' command in PATH`) o añadir su `bin` al `PATH`.
No inventes rutas ni symlinks sin permiso.

### `FALLO <id>` al instalar

1. Repite el comando a mano para ver el error real:

   ```bash
   code --install-extension <id>
   cursor --install-extension <id>
   kiro --install-extension <id>
   ```

2. Comprueba red/proxy:

   ```bash
   curl -I https://open-vsx.org
   curl -I https://marketplace.visualstudio.com
   ```

3. Si el error es "not found" o "no disponible":
   - Verifica el ID canónico en `extensions.txt`.
   - Comprueba OpenVSX:

     ```bash
     curl -s -o /dev/null -w '%{http_code}\n' https://open-vsx.org/api/<publisher>/<name>
     ```

   - Si el marketplace usa otro ID, añade una línea a `extensions.aliases.tsv`.
   - Si no existe en ese marketplace, usa `extensions.skip.tsv` o el overlay del
     editor que sí lo tiene.

4. Si el error es de compatibilidad de versión:
   - El editor es más viejo que el `engines.vscode` de la extensión.
   - Opciones: actualizar el editor, fijar una versión anterior o instalar un VSIX
     compatible. No lo fuerces con `--force` sin entender el riesgo.

### `status` muestra `sobran` en un editor

Puede ser:

- Una extensión preinstalada por el editor (Kiro/AWS, etc.). Si se quiere
  conservar, va al overlay de ese editor.
- Una extensión que el usuario instaló y no capturó. Si se quiere promover,
  `capture <editor>` con confirmación.
- Un resto de una versión anterior con otro ID (por ejemplo, ElixirLS
  `JakeBecker` en Kiro). Si el canónico ya está instalado, `sync --prune <editor>`
  lo elimina; pide confirmación.

### Kiro tiene dos ElixirLS

Síntoma: `status` muestra `jakebecker.elixir-ls` como extra y
`elixir-lsp.elixir-ls` como deseada.

```bash
# Con confirmación:
./vscode/sync-extensions.sh sync --prune kiro
```

El alias correcto está en `extensions.aliases.tsv`: VS Code usa
`JakeBecker.elixir-ls`; Cursor/Kiro usan `elixir-lsp.elixir-ls`.

### `status` dice `OK` pero las versiones no coinciden

Es esperado. El manifiesto sincroniza IDs, no versiones. Para comparar:

```bash
for e in code cursor kiro; do
  echo "### $e"
  "$e" --list-extensions --show-versions | sort
done
```

### VS Code Settings Sync pelea con el manifiesto

Si el usuario tiene *Settings Sync* activo con la categoría **Extensions**, puede
reinstalar o quitar extensiones por su cuenta. Opciones:

- Desactivar **Extensions** en `Settings Sync: Configure...`.
- O añadir las IDs a `settingsSync.ignoredExtensions`.

No cambies la configuración del usuario sin avisar.

### Perfiles de VS Code

El script gestiona el **perfil por defecto**. Si el usuario usa perfiles
adicionales, sus extensiones no salen en el `--list-extensions` del perfil por
defecto y no están cubiertas por este manifiesto. No asumas que `status` lo ve
todo si hay perfiles.

## Commit y push

Solo cuando haya cambios intencionados en el manifiesto, alias, overlays, script
o documentación.

1. Revisa qué hay:

   ```bash
   git status --short
   git diff -- vscode/
   ```

2. Stagea **solo** los archivos de extensiones. No stagees `vscode/settings.json`
   ni cambios personales de otros directorios:

   ```bash
   git add vscode/extensions.txt \
           vscode/extensions.aliases.tsv \
           vscode/extensions.skip.tsv \
           vscode/extensions.code.txt \
           vscode/extensions.cursor.txt \
           vscode/extensions.kiro.txt \
           vscode/sync-extensions.sh \
           vscode/README.md \
           vscode/AGENTS.md \
           AGENTS.md
   ```

3. Valida:

   ```bash
   bash -n vscode/sync-extensions.sh
   git diff --cached --check
   ./vscode/sync-extensions.sh status
   ```

4. Commit con el estilo del repo:

   ```bash
   git commit -m "feat(vscode): ..."
   ```

5. Antes del push, vuelve a comprobar que no haya cambios remotos nuevos:

   ```bash
   git fetch --prune origin
   git status -sb
   ```

   Si no hay divergencia:

   ```bash
   git push origin main
   ```

   Si hay divergencia, no fuerces el push. Pregunta y resuelve con rebase/merge
   según lo que autorice el usuario.

## Checklist de "máquina al día"

- [ ] `origin` apunta a `CamiloGdev/.dotfiles`.
- [ ] Rama `main` con upstream `origin/main`.
- [ ] `git fetch --prune origin` sin errores.
- [ ] `git pull --ff-only` aplicado (o ya estaba al día).
- [ ] `./vscode/sync-extensions.sh status` ejecutado antes y después.
- [ ] Sin `FALLO` sin diagnosticar.
- [ ] `OK` en los tres editores, o extras deliberados en overlays.
- [ ] Si se tocó el manifiesto: diff revisado, commit y push hechos.
- [ ] `vscode/settings.json` y otros cambios personales intactos.
- [ ] Recuerda: `OK` significa **instaladas**, no necesariamente habilitadas.
