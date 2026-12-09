# Claude Central

Un **coordinador por voz para sesiones de IA** en Linux + Hyprland. Hablás con un Claude principal (`central`) que ve tus otras sesiones de Claude Code, lanza subagentes de distintas IAs (`claude`, `codex`, `agy`), supervisa su avance, coordina tareas sin pisadas y te responde en voz alta.

No es un framework pesado: combina sesiones de CLI, un paquete Python liviano (`src/central/`), scripts de shell (`~/agentes/`) y archivos Markdown/JSONL en disco. Todo está pensado en español (rioplatense), con salida de voz (TTS) en inglés por defecto y configuración mediante variables de entorno y archivos en `~`.

> Arquitectura, diagramas Mermaid y flujo completo de agentes y subagentes: [docs/ARQUITECTURA.md](docs/ARQUITECTURA.md).

## Qué incluye

| Pieza | Qué hace |
|---|---|
| `voice/` | TTS local con [Kokoro](https://github.com/thewh1teagle/kokoro-onnx) (`voice.py`), escucha continua con [faster-whisper](https://github.com/SYSTRAN/faster-whisper) y VAD Silero (`listen.py`), dictado bajo demanda (`dictate.py`), nombres por voz para cada terminal (`names.py`) y envío de Enter (`send_enter.py`). Incluye *barge-in* (se calla si hablás) y *ducking* (baja el volumen de la música mientras habla o escuchás). |
| `src/central/` | El CLI **`central`** (paquete Python): registro único de eventos (`~/.central/eventos.jsonl`), ejecutor multi-IA (`codex`, `claude`, `agy`, `openai`, `eco`), supervisor de subagentes (`supervisar`), permisos por rol (`permisos.toml`), propuestas/aprobaciones, registro de decisiones, nombres griegos y visor PyQt6 (`central ver`). |
| `bin/` | `central-abrir` (abre o enfoca la ventana `kitty` del coordinador; lo ejecuta `central` sin argumentos), `escucha` (controla el dictado continuo) y `hyprd` (traduce dispatchers clásicos de `hyprctl` a la sintaxis Lua obligatoria desde Hyprland 0.57). |
| `agentes/` | Gestión de agentes fijos en ventanas `kitty` (`lanzar`, `listar`, `cerrar`, `restaurar`, `guardar-estado`), roles en `agentes/roles/*.md` (24 roles, 16 de ellos adaptados de `agency-agents`, más `_comun.md` y `_codex.md`), caché compartido (`agentes/contexto/`) y plantillas `agentes.conf.example` y `sub.conf.example`. |
| `agentes/bin/` | Herramientas compartidas (13 enlazadas en `~/.local/bin`): `sub`, `sublog`, `reportar`, `cupos`, `esperar-subs`, `probar-web`, `tareas`, `bloqueo`, `tokens`, `compactar`, `contexto-check`, `bitacora` y `equipo`. Además utilidades internas y de apoyo: `apuntes`, `autocierre`, `permisos-popup`, `ventanas-a-su-ws`, `permitir-git-c` y `sesion-existe`. |
| `central/` | El `CLAUDE.md` del coordinador y `hoy` (consulta tu agenda de Google Calendar vía MCP de Claude). |
| `config/` | Hooks de Claude (`hooks.json`, `hooks-agentes.json`), instrucciones globales de voz (`CLAUDE.global.md`), sección multi-máquina (`central-equipo.md`), perfiles de Codex (`config/codex/*.config.toml`) y unidad/timer `systemd` (`config/systemd/guardar-estado.*`). |

## Requisitos

Comprobados contra [install.sh](install.sh) y [pyproject.toml](pyproject.toml):

- **Obligatorios** (`install.sh` se detiene si faltan):
  - Linux con **Python 3.11+** (`python3` con `venv` y `pip`)
  - `git`
  - [Claude Code](https://claude.com/claude-code) (`claude`)
- **Necesarios para voz, ventanas y CLI** (`install.sh` avisa si alguno falta):
  - **Hyprland** (`hyprctl`), `kitty`, `wtype`, `jq`
  - **PipeWire / PulseAudio**: `pactl`, `parec`, `paplay` (y `parecord` si usás `voice/dictate.py`)
  - `curl` (descarga los modelos de Kokoro)
  - [uv](https://docs.astral.sh/uv/) (necesario para instalar el comando `central` y el visor Qt con `.[ui]`)
- **Opcionales según lo que uses**:
  - `PyQt6` (se instala con el extra `[ui]` de `uv` para `central ver`)
  - `notify-send` (notificaciones de escritorio en `escucha`, `dictate.py`, `compactar aviso` y botones de `permisos-popup`)
  - `script` (`util-linux`, graba la salida de la terminal en `sub` para `sublog --crudo`, `central supervisar` y `permisos-popup`)
  - `systemctl --user` (timer automático cada 10 min de `guardar-estado.timer`)
  - `firefox` (requerido por `probar-web` para pruebas headless sin red)
  - [GitHub CLI](https://cli.github.com/) (`gh`) autenticado (solo para `equipo`)
  - [Codex](https://developers.openai.com/codex) (`npm i -g @openai/codex && codex login`) y `agy` (Antigravity CLI) como motores extra
  - GPU NVIDIA con CUDA (Whisper usa CUDA si está disponible; si no, cae a CPU)

## Instalación

```bash
git clone https://github.com/BauDahn/claude-central
cd claude-central
./install.sh
```

Opciones del instalador (es seguro re-ejecutarlo cuando actualices el repo):
- `SKIP_MODELS=1 ./install.sh` — saltea la descarga de los modelos de Kokoro (~350 MB) si ya los tenés.
- `SKIP_VENV=1 ./install.sh` — no crea el virtualenv ni instala dependencias de voz (útil para pruebas o CI).

### Qué hace `install.sh`

1. Copia `voice/*.py` y `voice/interactive.md` a `~/.local/share/claude-voice/`, crea el `venv` e instala `kokoro-onnx`, `faster-whisper`, `numpy` y `soundfile`, y descarga `kokoro-v1.0.onnx` y `voices-v1.0.bin` en `models/`.
2. Instala `escucha` y `hyprd` en `~/.local/bin/` (si `hyprd` ya es un symlink, no lo pisa). Si detecta `uv`, instala el paquete `central` con `uv tool install --force --editable ".[ui]"`.
3. Copia `agentes/` (`roles/`, `bin/`, `contexto/`, `lanzar`, `cerrar`, `listar`, `restaurar`, `guardar-estado`) a `~/agentes/` (si `~/agentes` ya es un enlace al repo, no copia encima) y crea `estado/`, `tareas/` y `locks/`.
4. Enlaza 13 herramientas de `agentes/bin/` en `~/.local/bin/`: `tareas`, `bloqueo`, `tokens`, `compactar`, `contexto-check`, `equipo`, `bitacora`, `sub`, `sublog`, `reportar`, `cupos`, `esperar-subs` y `probar-web`. Asegurate de tener `~/.local/bin` en tu `PATH`.
5. Copia `agentes.conf.example` → `~/agentes/agentes.conf` y `sub.conf.example` → `~/agentes/sub.conf` (si no existen).
6. Instala `guardar-estado.service` y `guardar-estado.timer` en `~/.config/systemd/user/` e intenta habilitar el timer cada 10 minutos.
7. Prepara `~/central/` con `CLAUDE.md` (agregando `config/central-equipo.md` si faltaba) y `hoy`.
8. Si detecta `codex` o `~/.codex/`, copia los perfiles `config/codex/*.config.toml` a `~/.codex/` sin pisar los existentes.
9. Añade la sección `<voz>` de `config/CLAUDE.global.md` a `~/.claude/CLAUDE.md` y registra los hooks de `config/hooks.json` y `config/hooks-agentes.json` en `~/.claude/settings.json` (haciendo antes una copia de seguridad `settings.json.bak-claude-central-<timestamp>`).

Opcional recomendado:
- Probar la voz: `~/.local/share/claude-voice/venv/bin/python ~/.local/share/claude-voice/voice.py say "hello"`
- Reabrir agentes al iniciar Hyprland: agregá `exec-once = ~/agentes/restaurar` en tu `hyprland.conf` (o equivalente en `hyprland.lua`).

## Uso rápido

### Lo de todos los días

```bash
central                          # abre (o enfoca) la ventana del Claude coordinador
central principal                # abre Claude Code en la carpeta actual como agente principal
escucha on                       # dictado continuo (off | toggle | send | auto | names | status | log)
```

- Con `escucha on`, hablá en español: al hacer una pausa transcribe y escribe en la terminal activa (`central` por defecto). Por defecto no aprieta Enter solo (`escucha auto on` activa el envío automático; también podés decir *"enviar"* o correr `escucha send`).
- Si tenés varias sesiones en `kitty`, `escucha names` lista el nombre por voz de cada una (`central`, `alfa`, `beta`, …). Decí *"pasa a beta"* o *"alfa, revisá el último commit"*.

### Ver el grafo, los logs, el supervisor y el consumo

```bash
central ver grafo                # visor PyQt6: mapa de quién habla con quién, en vivo
central ver logs                 # mismo visor en lista cronológica de eventos
central ver uso                  # consumo por IA / agente / modelo
central bitacora --desde 2d      # eventos en texto (--agente X, --completo, --seguir)
central supervisar               # detecta subagentes inactivos, sin reporte o con salida vacía
central uso --por modelo         # consumo: backend | agente | modelo | proyecto (--reiniciar)
central optimizador              # qué logró el optimizador (pedidos, entregas, tokens ahorrados)
tokens --por agente              # consumo real de Claude desde ~/.claude/projects/*/*.jsonl
sublog                           # log compartido de subagentes (--seguir en vivo, --todo, --crudo <nombre>)
```

### Lanzar subagentes de cualquier IA (`sub`)

El usuario elige o aprueba el motor y el modelo **antes** de lanzar: tanto `sub` como `central correr` (cuando no corre en una terminal interactiva) exigen `--aprobado`.

```bash
sub --opciones                                   # catálogo de central y modelos disponibles de agy
sub --modelos                                    # lista los modelos de agy
sub agy "Gemini 4 Hydrogen (High)" ~/proyecto "tarea" --aprobado --motivo "por qué"
sub claude sonnet ~/proyecto @tarea.txt --nombre revisor --aprobado --motivo "revisión"
sub codex gpt-6-luna ~/proyecto "tarea" --esfuerzo high --aprobado --motivo "implementación"
sub --lista                                      # subagentes lanzados y si siguen abiertos
cupos                                            # cupo restante de codex, agy y claude
esperar-subs [--cualquiera] alfa beta            # espera a que reporten FIN:/CUPO: o cierren su ventana
```

- **Aislamiento automático con worktree:** si `<dir>` es un repo git, cada subagente nace en su propio worktree (`~/worktrees/<repo>/<nombre>`, rama `agente/<nombre>`). Pasá `--sin-worktree` para trabajar directo en `<dir>`, o poné `SUB_SIN_WORKTREE=1` en `sub.conf` para desactivarlo en todos los subs (solo vale el valor `1`).
- **Cupos:** antes de lanzar, `sub` consulta `cupos --motor <motor>` y rechaza lanzar en un motor agotado salvo que agregues `--forzar`.
- **Coordinación y autocierre:** desde adentro, el subagente usa `reportar --nombre <nombre> "mensaje"` para escribir en `bus.log`. Cuando el mensaje empieza por `FIN:`, `autocierre` cierra su ventana `kitty` automáticamente a los 20 segundos.
- **Ayudantes en segundo plano:** `sub` arranca `autocierre`, `ventanas-a-su-ws` (mueve al workspace del subagente cualquier ventana hija que abra), `permisos-popup` (notificación con botones *Aceptar / Siempre / Traer* cuando `agy` o `claude` piden permiso) y, para `agy`, `permitir-git-c`.
- **Prueba web headless:** `probar-web <prueba.js> [pagina.html]` sirve el worktree en `127.0.0.1` bajo `/<PROBAR_WEB_PREFIJO>/` y ejecuta `<prueba.js>` en Firefox headless sin red.

### Ejecutor headless multi-IA (`central correr`)

Claude planifica y revisa; el código lo puede ejecutar otra IA en modo headless (`codex`, `claude`, `agy`, `openai` o `eco` para pruebas) con `--modelo <id>` del catálogo `central modelos`:

```bash
central roles                                    # roles disponibles
central modelos                                  # catálogo de modelos y su costo
central correr backend --backend codex --modelo gpt-6-luna -C ~/proyecto -p proyecto -t 3 "tarea concreta, criterio de hecho y cómo verificar" --aprobado --motivo "..."
central seguir <hilo> "corregí X"                # retoma un hilo de Codex (reusa caché)
central proponer | aprobar | rechazar            # flujo de propuestas y aprobaciones
central permisos ver | dar | quitar              # permisos por rol (sobre permisos.toml)
```

`central correr` devuelve solo un resumen (`LISTO`/`BLOQUEADO`/`NECESITA` + archivos + verificado), toma y cierra la tarea del tablero (`-p` / `-t`), y suelta los bloqueos al terminar.

### Registro de decisiones

Cada lanzamiento (`sub` o `central correr`) guarda prompt, motor, modelo, motivo, resultado y tokens para poder evaluar qué modelo rindió mejor:

```bash
central decisiones ver                           # últimas decisiones
central decisiones veredicto ultima bien|mal     # tu 👍 / 👎
central decisiones exportar                      # JSONL listo para entrenar
```

### Agentes fijos, apuntes y utilidades

```bash
~/agentes/lanzar backend 2       # abre el agente 'backend' en el workspace 2 (por defecto el activo)
~/agentes/listar                 # estado (abierto/cerrado), workspace y directorio
~/agentes/cerrar backend         # cierra su ventana y lo quita de abiertos.json
~/agentes/restaurar              # reabre los agentes de abiertos.json (--ver solo lista)
~/agentes/guardar-estado         # genera estado/ESTADO.md (y publica en equipo si hay equipo.conf)
tareas ls -p miproyecto          # tablero de tareas compartido con flock
bloqueo ver                      # bloqueos de archivos/carpetas activos
compactar <sesion>               # conversación larga -> documento corto para una sesión nueva
contexto-check --pedir           # detecta caché desactualizado en contexto/INDEX.md
~/agentes/bin/apuntes ~/tema --aprobado   # genera apuntes .md desde PDFs de teoría/actividades vía sub agy
~/central/hoy                    # agenda del día desde Google Calendar
```

## Tabla de comandos

| Comando | Ubicación | Qué hace |
|---|---|---|
| `central` | `src/central/cli.py` | CLI principal; sin argumentos llama a `bin/central-abrir`. Subcomandos: `principal`, `ver`, `correr`, `seguir`, `roles`, `modelos`, `proponer`, `aprobar`, `rechazar`, `msg`, `bitacora`, `supervisar`, `optimizador`, `uso`, `permisos`, `decisiones`, `nombre`, `importar`. |
| `escucha` | `bin/escucha` | Controla el demonio de escucha continua (`toggle`, `on`, `off`, `send`, `auto`, `names`, `status`, `log`). |
| `hyprd` | `bin/hyprd` | Envoltorio de `hyprctl dispatch` / `keyword` compatible con config clásica y Lua (Hyprland 0.57+). |
| `sub` | `agentes/bin/sub` | Lanza un subagente (`agy`, `claude`, `codex`) en `kitty` sin robar foco; requiere `--aprobado`. |
| `sublog` | `agentes/bin/sublog` | Lee `bus.log` (`--seguir`, `--todo`) o la salida limpia de la terminal de un sub (`--crudo <nombre>`). |
| `reportar` | `agentes/bin/reportar` | Escribe `[nombre] mensaje` en `bus.log` (`FIN:` dispara `autocierre`). |
| `cupos` | `agentes/bin/cupos` | Muestra cupo/errores de cuota de `codex`, `agy` y `claude` (`--json`, `--motor`). |
| `esperar-subs` | `agentes/bin/esperar-subs` | Espera a que terminen los subagentes indicados (`--cualquiera` para el primero). |
| `probar-web` | `agentes/bin/probar-web` | Sirve el worktree en `127.0.0.1` y corre `<prueba.js>` en Firefox headless sin internet. |
| `tareas` | `agentes/bin/tareas` | Tablero atómico con `flock` en JSON (`add`, `ls`, `ver`, `tomar`, `listo`, `bloquear`, `liberar`, `resumen`). |
| `bloqueo` | `agentes/bin/bloqueo` | Bloqueos con TTL (`tomar`, `soltar`, `soltar-todo`, `ver`, `hook`). |
| `tokens` | `agentes/bin/tokens` | Consumo real de Claude Code desde `~/.claude/projects/*/*.jsonl` (`--desde`, `--por`, `--sesion`, `--json`). |
| `compactar` | `agentes/bin/compactar` | Extrae una conversación larga a Markdown (`<ref>`, `nueva`, `aviso`). |
| `contexto-check` | `agentes/bin/contexto-check` | Verifica vigencia de `~/agentes/contexto/INDEX.md` (`--pedir`). |
| `bitacora` | `agentes/bin/bitacora` | Importa eventos recientes y corre `central bitacora` (o `central optimizador` con `--optimizador`). |
| `equipo` | `agentes/bin/equipo` | Coordinación multi-máquina vía GitHub y `gh` (`init`, `publicar`, `ver`, `asignar`, `mias`, `avisar`, `mensajes`). |
| `apuntes` | `agentes/bin/apuntes` | Lanza un `sub agy` (`--sin-worktree`) que genera apuntes `.md` desde PDFs de teoría/práctica. |
| `~/agentes/lanzar` | `agentes/lanzar` | Abre un agente de `agentes.conf` en `kitty` (`lanzar <nombre> [workspace]`) y lo registra en `abiertos.json`. |
| `~/agentes/listar` | `agentes/listar` | Lista agentes configurados con estado, workspace y directorio. |
| `~/agentes/cerrar` | `agentes/cerrar` | Cierra la ventana del agente y lo borra de `abiertos.json`. |
| `~/agentes/restaurar` | `agentes/restaurar` | Reabre los agentes de `abiertos.json` retomando sesión si existe (`--ver` solo lista). |
| `~/agentes/guardar-estado` | `agentes/guardar-estado` | Genera `~/agentes/estado/ESTADO.md` y publica estado si hay `equipo.conf`. |
| `~/central/hoy` | `central/hoy` | Lista eventos y tareas del día desde Google Calendar (`./hoy [día]`). |

## Configuración

- **`~/agentes/agentes.conf`** (plantilla en [agentes/agentes.conf.example](agentes/agentes.conf.example)):
  Una línea por agente: `nombre|directorio|rol.md|opciones`.
  En el 4º campo (separado por comas): `model=<alias|nombre>`, `worktree=0` (opt-out: por defecto todo agente en un repo git nace en su propio worktree), `motor=codex` (con `perfil=<rol>` opcional) o `motor=agy`.
- **`~/agentes/sub.conf`** (plantilla en [agentes/sub.conf.example](agentes/sub.conf.example)):
  Define `SUB_CMDS_PRUEBA` (comandos permitidos que se citan en el prompt de `sub`), `PERMITIR_NPM_SCRIPTS` (para `permitir-git-c` con `agy`), `PROBAR_WEB_PREFIJO` (def. `web`), `PROBAR_WEB_BASES` (def. `$HOME/worktrees`; `probar-web` solo corre dentro de esas carpetas, así que si usás `SUB_SIN_WORKTREE=1` agregá ahí las carpetas donde trabajan los subs) y `SUB_SIN_WORKTREE` (def. `0`; `1` = los subs trabajan sin worktree propio).
- **`~/.central/permisos.toml`** (opcional, sobreescribe [src/central/permisos.toml](src/central/permisos.toml)):
  Perfiles por rol (`modo = "lectura" | "editar"`, `permitir`, `denegar`, `rutas`) y comandos del agente `principal`.
- **Roles:** hay 24 roles en `agentes/roles/` (como `orquestador`, `backend`, `frontend`, `seguridad`, `ideas`, `revisor`, `optimizador`, `compactador`, `verificador`, `tests`, `ux`, `rag`, etc.). Podés sumar roles propios en `~/agentes/roles/<rol>.md` o en `CENTRAL_ROLES`.

### Variables de entorno útiles

| Variable | Por defecto | Para qué sirve |
|---|---|---|
| `CENTRAL_HOME` | `~/.central` | Carpeta de datos de `central` (`eventos.jsonl`, `permisos-estado.json`, `nombres_sesion.json`). |
| `CENTRAL_ROLES` | `~/.central/roles` | Carpeta de roles propios (también usada por `apuntes`). |
| `CENTRAL_CONTEXTO` | `~/.central/contexto` | Caché de contexto para `central correr`. |
| `CENTRAL_PERMISOS` | `~/.central/permisos.toml` | Archivo de perfiles de permisos personalizado. |
| `CENTRAL_MAX_PROF` | `2` | Profundidad máxima de sub-delegación en `ejecutor.py`. |
| `AGENTES_HOME` | `~/agentes` | Raíz de scripts, roles, estado, tareas y locks. |
| `CLAUDE_HOME` | `~/.claude` | Raíz de transcripciones y configuración de Claude Code. |
| `CLAUDE_VOICE` | `af_heart` | Voz de Kokoro TTS (`CLAUDE_VOICE_LANG`, def. `en-us`). |
| `CLAUDE_VOICE_SPEED` | `1.05` | Velocidad del TTS. |
| `CLAUDE_VOICE_DUCK` | `0.3` | Factor de volumen para música mientras habla (`CLAUDE_VOICE_BARGE=1` habilita *barge-in*). |
| `LISTEN_MODEL` | `small` | Modelo de faster-whisper para `listen.py` (`DICTATE_MODEL` en `dictate.py`). |
| `LISTEN_LANG` | `es` | Idioma de escucha (`DICTATE_LANG` en `dictate.py`). |
| `LISTEN_DEVICE` | `cuda` | Dispositivo para Whisper (`cuda` o `cpu`). |
| `LISTEN_SEND` | `0` | `1` envía Enter automático tras transcribir (también configurable con `escucha auto on`). |
| `LISTEN_PROMPT` | *(vacío)* | Pista inicial para Whisper (útil para acentos o términos técnicos). |
| `PROBAR_WEB_PREFIJO` | `web` | Prefijo URL usado por `probar-web` (también en `sub.conf`). |
| `PROBAR_WEB_BASES` | `~/worktrees` | Carpetas habilitadas (separadas por `:`) para `probar-web`. |
| `COMPACT_UMBRAL` | `150000` | Umbral de tokens para el aviso automático de `compactar aviso`. |
| `BLOQUEO_TTL_MIN` | `30` | Duración en minutos de cada bloqueo de archivo/carpeta. |
| `HOY_CALENDARIO` | *(principal)* | Nombre de calendario preferido para `~/central/hoy`. |
| `TZ_LOCAL` | `Europe/Madrid` | Zona horaria usada por `~/central/hoy`. |

## Equipo multi-máquina (`equipo`)

Varias personas, cada una con su máquina y su `central`, coordinadas por **un central orquestador** mediante un repo de GitHub (requiere `gh` autenticado):

```bash
# En cada máquina, una vez:
equipo init --maquina ana --rol orquestador --repo org/proyecto --dir ~/proyectos/proyecto
equipo init --maquina beto --rol miembro    --repo org/proyecto --dir ~/proyectos/proyecto

equipo ver                       # (orquestador) estado de cada máquina, issues y PRs abiertos
equipo asignar beto "título" --cuerpo "qué, criterio de hecho"   # un issue = una rama = un PR
equipo mias                      # issues asignados a esta máquina
equipo avisar ana "PR #12 listo" --repo org/proyecto   # mensajes entre máquinas, en el repo del que se habla
equipo mensajes                  # mensajes nuevos para esta máquina
```

Lo de cada repo se habla en los issues de ese mismo repo, nunca en los de otro: `avisar` y `asignar` usan `--repo` o el repo git de la carpeta actual, y `mensajes` y `mias` revisan `REPO` y los repos de `REPOS` (en `~/agentes/equipo.conf`, separados por comas). En cada repo se usa su propio issue "Estado del equipo".

Cada máquina publica su estado (rama, cambios sin subir, agentes abiertos, últimas tareas) en un issue fijo del repo cada 10 minutos con el timer de `guardar-estado`.

## Desarrollo

```bash
uv tool install --editable '.[ui]'
QT_QPA_PLATFORM=offscreen uv run --with pytest --with PyQt6 python -m pytest tests/central -q
bash tests/run.sh
```

## Licencia

MIT. Los modelos de Kokoro y Whisper, así como los roles adaptados de `agency-agents` (`agentes/roles/_LICENCIA-agency-agents.txt`), conservan sus propias licencias.
