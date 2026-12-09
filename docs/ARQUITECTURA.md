# Arquitectura: voz, agentes en paralelo, comunicación y estado

La idea de fondo es simple: **una sola persona habla con un único Claude (`central`), y ese coordinador reparte trabajo entre sesiones fijas, subagentes visibles de cualquier IA y un ejecutor headless**, cada uno con su rol, sus permisos y su aislamiento en disco. No es un framework pesado: son sesiones de CLI, un paquete Python liviano (`src/central/`), scripts de shell (`~/agentes/`) y archivos Markdown/JSONL en disco.

## Flujo extremo a extremo

```mermaid
flowchart LR
    U["Usuario (voz / micrófono)"] -->|"audio"| L["voice/listen.py (Silero VAD + faster-whisper)"]
    L -->|"destino por voz (central, alfa, beta...)"| N["voice/names.py + dictate.py (wtype / hyprd)"]
    N -->|"texto en kitty"| C["central (CLAUDE_CENTRAL=1)"]
    C -->|"hook Stop / UserPromptSubmit (<voz>...</voz>)"| V["voice/voice.py (Kokoro TTS + barge-in + ducking)"]
    V -->|"audio"| U

    C -->|"ListAgents / SendMessage"| S["Agentes fijos (~/agentes/lanzar -> kitty + _run)"]
    C -->|"sub <agy|claude|codex> --aprobado"| SUB["Subagentes visibles (kitty + _sub)"]
    C -->|"central correr --modelo ... --aprobado"| EJ["Ejecutor headless (src/central/ejecutor.py)"]

    S -->|"PEDIR-CONTEXTO / CONTEXTO-LISTO"| OPT["optimizador (~/agentes/contexto/)"]
    S -->|"transcripciones"| TR["~/.claude/projects/*/*.jsonl"]

    SUB -->|"reportar"| BUS["~/agentes/estado/subs/bus.log"]
    SUB -->|"script -q -f"| RAW["~/agentes/estado/subs/<nombre>.log"]
    SUB -->|"registro y decisiones"| EV["~/.central/eventos.jsonl"]
    EJ -->|"msg, uso, decisiones"| EV
    TR -->|"central importar central"| EV

    BUS -->|"lectura en vivo"| SL["sublog / esperar-subs / central supervisar / autocierre"]
    RAW -->|"sublog --crudo / permisos-popup / supervisar"| SL
    EV -->|"bitacora, uso, optimizador"| VIS["CLI central + Visor PyQt6 (central ver)"]
    SL -->|"estado y alertas"| C
    VIS -->|"resumen y grafo"| U
```

## Piezas del sistema

```mermaid
flowchart TD
    subgraph VOZ["Voz y escritorio (voice/ + bin/)"]
        LISTEN["listen.py + dictate.py + send_enter.py"]
        NAMES["names.py (destino por voz)"]
        TTS["voice.py (Kokoro TTS + hooks Claude)"]
        ESCUCHA["bin/escucha"]
        HYPRD["bin/hyprd (Hyprland clásico y Lua)"]
        ABRIR["bin/central-abrir"]
    end

    subgraph CENTRAL["Paquete central (src/central/)"]
        CLI["cli.py (subcomandos central)"]
        LANZAR["lanzar.py (central principal)"]
        EJEC["ejecutor.py + tablero.py + contexto.py"]
        PERM["permisos.py + permisos.toml + modelos.toml"]
        REG["eventos.py + buzon.py + uso.py + decisiones.py + nombres.py"]
        SUP["supervisor.py (central supervisar)"]
        IMP["importar.py"]
        GUI["gui/visor.py (PyQt6: grafo, logs, uso)"]
    end

    subgraph AGENTES["Agentes y herramientas (~/agentes/)"]
        GEST["lanzar / listar / cerrar / restaurar / guardar-estado"]
        SUBS["bin/sub + bin/_sub + bin/sublog + bin/reportar"]
        SUBH["bin/cupos + bin/esperar-subs + bin/autocierre + bin/permisos-popup + bin/ventanas-a-su-ws + bin/permitir-git-c + bin/probar-web + bin/apuntes"]
        COORD["bin/tareas + bin/bloqueo + bin/contexto-check"]
        METR["bin/tokens + bin/compactar + bin/bitacora"]
        EQUIPO["bin/equipo (coordinación vía GitHub)"]
        ROLES["roles/*.md + agentes.conf + sub.conf"]
    end

    subgraph BACKENDS["Motores de IA (src/central/backends.py)"]
        B_CLAUDE["claude (Claude Code)"]
        B_CODEX["codex (@openai/codex + ~/.codex/*.config.toml)"]
        B_AGY["agy (Antigravity CLI / Gemini)"]
        B_OAI["openai (API compatible) + eco (pruebas)"]
    end

    subgraph ESTADO["Estado y caché en disco"]
        E_CENTRAL["~/.central/ (eventos.jsonl, permisos-estado.json, nombres_sesion.json)"]
        E_AGENTES["~/agentes/estado/ (abiertos.json, ESTADO.md, avisos.log, subs.json, subs/)"]
        E_TAB["~/agentes/tareas/*.json + ~/agentes/locks/*.json"]
        E_CTX["~/agentes/contexto/ (INDEX.md, docs/, mapas/, prompts/, conversaciones/)"]
        E_GH["GitHub Issues / PRs (equipo)"]
    end

    ESCUCHA --> LISTEN
    LISTEN --> NAMES
    LISTEN --> HYPRD
    TTS --> NAMES
    CLI --> ABRIR
    CLI --> LANZAR
    CLI --> EJEC
    CLI --> SUP
    CLI --> GUI
    CLI --> IMP
    EJEC --> PERM
    EJEC --> REG
    EJEC --> BACKENDS
    GEST --> HYPRD
    GEST --> ROLES
    SUBS --> HYPRD
    SUBS --> REG
    SUBS --> E_AGENTES
    SUBS --> SUBH
    GEST --> E_AGENTES
    COORD --> E_TAB
    COORD --> E_CTX
    REG --> E_CENTRAL
    SUP --> E_AGENTES
    GUI --> E_CENTRAL
    EQUIPO --> E_GH
    EQUIPO --> E_AGENTES
```

## 1. Flujo de un subagente (`sub → _sub → kitty → reportar → sublog → autocierre`)

```mermaid
sequenceDiagram
    participant C as Coordinador (central)
    participant S as agentes/bin/sub
    participant K as kitty (agente-<nombre>) + _sub
    participant P as permisos-popup
    participant B as bus.log / sublog
    participant A as autocierre

    C->>S: sub <motor> [modelo] <dir> "tarea" --aprobado --motivo "..."
    S->>S: Verifica --aprobado y cupos --motor <motor>
    S->>S: Asigna nombre griego (central nombre asignar) y crea worktree (salvo --sin-worktree)
    S->>S: Arma prompt con preámbulo (COORDINACIÓN, PERMISOS, CONTEXTO, CUPO, COMANDOS) + sub.conf
    S-->>A: Arranca autocierre y ventanas-a-su-ws en background (flock, instancia única)
    S->>S: Si motor=agy, ejecuta permitir-git-c <dir>
    S->>K: hyprctl dispatch hl.dsp.exec_cmd(kitty --class agente-<nombre> ... _sub)
    K->>B: reportar "inicia (<motor> <modelo>) en <dir>"
    K-->>P: Arranca permisos-popup <nombre> <log> <pid>
    K->>K: Ejecuta agy / claude / codex dentro de script -q -f <log>
    P-->>K: Ante OSC 7501 (permiso), muestra notify-send con botones y envía tecla al kitty
    K->>B: reportar --nombre <nombre> "hito / avance"
    K->>B: reportar --nombre <nombre> "FIN: resumen"
    A->>B: Detecta [<nombre>] FIN: (solo si <nombre> está en subs.json)
    A->>K: Espera 20 s y ejecuta ~/agentes/cerrar <nombre>
    K->>B: reportar "terminó (código rc)" + central decisiones cerrar
```

Detalles clave del ciclo de `sub`:

- **Aprobación y cupo:** `sub` exige `--aprobado --motivo "..."` antes de lanzar. Luego corre `cupos --motor <motor>` y aborta si el cupo está agotado (código 2), salvo `--forzar`.
- **Aislamiento automático:** si `<dir>` es un repositorio git y no se pasó `--sin-worktree`, `crear_worktree` (`agentes/bin/_lib.sh`) crea o reutiliza `~/worktrees/<repo>/<nombre>` en la rama `agente/<nombre>`.
- **Preámbulo y `sub.conf`:** `sub` escribe `<SUBS>/<nombre>.prompt` uniendo la tarea con 5 bloques de reglas (`COORDINACIÓN`, `PERMISOS`, `CONTEXTO`, `CUPO`, `COMANDOS`) usando `SUB_CMDS_PRUEBA` y `PROBAR_WEB_PREFIJO` desde `~/agentes/sub.conf`.
- **Ventanas y permisos:**
  - `ventanas-a-su-ws` escucha `openwindow>>` en el socket de Hyprland y mueve al workspace de la ventana `kitty` (`agente-*` o `claude-central`) cualquier ventana hija que abra el agente (navegadores, apps de prueba).
  - `permisos-popup` lee el log de `script` buscando secuencias OSC 7501 (`state=blocked:kind=permission`) de `agy` o `claude` y muestra una notificación `notify-send` con acciones **Aceptar** (`1`), **Siempre (conversación)** (`2`) o **Traer ventana**.
  - `permitir-git-c` agrega permisos locales de `git -C <dir>` y scripts `npm --prefix <dir>` (definidos en `PERMITIR_NPM_SCRIPTS` de `sub.conf`) en `~/.gemini/antigravity-cli/settings.json` cuando el motor es `agy`, limpiando worktrees ya borrados.
- **Seguimiento y cierre:** `sublog` lee `~/agentes/estado/subs/bus.log` (`--seguir`, `--todo`) o el log de terminal limpio (`--crudo <nombre>`). `esperar-subs` espera a que los subagentes indicados reporten `FIN:`/`CUPO:` o cierren su ventana. `central supervisar` cruza `subs.json`, `bus.log`, `subs/*.log` y `ps` para alertar sobre inactivos o salidas vacías. Cuando un subagente reporta `FIN:`, `autocierre` espera 20 s y cierra su ventana con `~/agentes/cerrar`.

## 2. Agentes fijos (`lanzar` → `_run`) y ejecutor (`central correr`)

### Agentes fijos (`~/agentes/lanzar` y `agentes/bin/_run`)

- `~/agentes/lanzar <nombre> [workspace]` lee `~/agentes/agentes.conf` (`nombre|directorio|rol.md|opciones`).
- Si ya existe una ventana `kitty` con clase `agente-<nombre>` (vía `hyprctl clients -j`), no duplica. Si no, la abre sin robar foco usando `bin/hyprd` y la registra en `~/agentes/estado/abiertos.json`.
- Dentro de `kitty`, `agentes/bin/_run` exporta `AGENTE=<nombre>` y `AGENTES_HOME`, y arranca según `motor`:
  - `claude` (por defecto): añade `--model <model>`, y si el directorio es un repo git y no está `worktree=0` en `agentes.conf`, agrega `--worktree <nombre>` (el aislamiento por worktree es por defecto; `worktree=0` lo desactiva). Si `RESTAURAR=1` y existe sesión previa (`sesion-existe`), usa `--resume <nombre>`; si no, pasa el rol + `roles/_comun.md`.
  - `codex`: abre `codex -p <perfil>` con `~/.codex/<perfil>.config.toml` y el rol + `roles/_codex.md`.
  - `agy`: abre `agy --mode accept-edits` (con `--model` si está definido) y el rol + `roles/_comun.md`.

### Ejecutor headless (`central correr` y `central seguir`)

- Ejecuta un rol sin abrir ventana mediante `src/central/ejecutor.py` y `src/central/backends.py` (`codex`, `claude`, `agy`, `openai`, `eco`).
- Exige `--modelo` y `--aprobado` cuando no corre en una TTY interactiva.
- Inyecta el prompt del rol, `src/central/reglas.md`, el perfil de permisos (`src/central/permisos.toml` + concesiones en `~/.central/permisos-estado.json`) y el contexto cacheado (`src/central/contexto.py`).
- Si se pasan `-p <proyecto> -t <id>`, toma la tarea en `~/agentes/tareas/<proyecto>.json` antes de correr y la cierra al finalizar; además suelta bloqueos del agente (`tablero.soltar_bloqueos`) y registra eventos de mensaje, uso y decisión en `~/.central/eventos.jsonl`.
- `central seguir <hilo> "mensaje"` retoma un hilo de Codex usando `codex exec resume` y reutiliza la caché.

## 3. Sistema de voz (`voice/` y `bin/escucha`)

- **Salida (TTS, `voice/voice.py`):** se dispara desde los hooks de Claude (`config/hooks.json` en `Stop` y `UserPromptSubmit`). Solo habla la sesión con `CLAUDE_CENTRAL=1`; el resto de sesiones queda mudo. Extrae el contenido de `<voz>…</voz>` en inglés y lo sintetiza localmente con Kokoro (`kokoro-v1.0.onnx` + `voices-v1.0.bin`). Incluye *ducking* (baja otros reproductores vía `pactl` mientras habla) y *barge-in* (vigila el micrófono con `parec` y corta el audio si hablás).
- **Entrada continua (`voice/listen.py` + `bin/escucha`):** demonio en segundo plano controlado con `escucha [toggle|on|off|send|auto|names|status|log]`. Usa Silero VAD + `faster-whisper` (CUDA si está disponible, o CPU). Se pausa automáticamente mientras Claude habla y escribe el texto en la terminal destino mediante `wtype` y `hyprd`.
- **Enrutamiento por nombre (`voice/names.py`):** asigna nombres hablables (`central`, `alfa`, `beta`, …) a las ventanas `kitty` con sesiones activas para dirigir el dictado por voz (*"pasa a beta"*, *"alfa, revisá…"*).
- **Dictado puntual y Enter (`voice/dictate.py`, `voice/send_enter.py`):** `dictate.py` graba bajo demanda con `parecord` y escribe con `wtype`; `send_enter.py` envía Enter a la terminal activa (`escucha send`).

## 4. Comunicación, estado y timers

### Canales de comunicación

1. **Sesiones de Claude Code:** `ListAgents` y `SendMessage` (`to=<nombre>`), con mensajes cortos con prefijo (`ASIGNA:`, `NECESITA:`, `LISTO:`, `PEDIR-CONTEXTO:`, `CONTEXTO-LISTO:`). Se importan al registro único con `central importar central` (o `bitacora`).
2. **Bus compartido de subagentes (`sub`):** `~/agentes/estado/subs/bus.log` (append-only con `reportar`, leído con `sublog`, `esperar-subs`, `autocierre` y `central supervisar`).
3. **Registro único de eventos (`~/.central/eventos.jsonl`):** JSONL append-only con `flock`. Guarda `msg`, `uso`, `permiso`, `propuesta`, `aprobacion`, `rechazo` y decisiones; alimenta `central bitacora`, `central uso`, `central optimizador` y el visor PyQt6 (`central ver`).
4. **Caché y coordinación en disco (`~/agentes/`):**
   - `contexto/` (`INDEX.md`, `docs/`, `mapas/`, `prompts/`, `conversaciones/`): vía de datos compartida (se pasan rutas, no contenido). `contexto-check` detecta entradas vencidas.
   - `tareas/<proyecto>.json`: tablero atómico con `flock` (`tareas`).
   - `locks/<hash>.json`: bloqueos de archivo/carpeta con TTL (`BLOQUEO_TTL_MIN`, def. 30 min) ejecutados automáticamente por el hook `PreToolUse` (`config/hooks-agentes.json` → `bloqueo hook`).

### Persistencia y timers

- **Recuperación tras apagado:** `lanzar` guarda cada agente abierto en `~/agentes/estado/abiertos.json` y `cerrar` lo elimina. `~/agentes/restaurar` (pensado para `exec-once = ~/agentes/restaurar` en Hyprland) reabre los que quedaron en `abiertos.json` y retoma la sesión con `claude --resume <nombre>` si existe.
- **Timer `systemd` (`config/systemd/guardar-estado.{service,timer}`):** corre `~/agentes/guardar-estado` cada 10 minutos (y al minuto del arranque). Genera `~/agentes/estado/ESTADO.md` con agentes abiertos, resumen del tablero de tareas y entradas viejas de `contexto/` — `central` lo lee al iniciar (`central/CLAUDE.md`). Si existe `~/agentes/equipo.conf`, además ejecuta `equipo publicar` para actualizar el issue de estado en GitHub.
- **Compactación y aviso de contexto:** el hook `Stop` (`config/hooks-agentes.json`) corre `compactar aviso`; cuando una sesión supera `COMPACT_UMBRAL` (def. 150.000 tokens), escribe en `~/agentes/estado/avisos.log` y lanza una notificación con `notify-send`.
