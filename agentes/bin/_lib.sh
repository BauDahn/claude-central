# Funciones compartidas. ROOT = ~/agentes (o $AGENTES_HOME)
ROOT="${AGENTES_HOME:-$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)}"
CONF="$ROOT/agentes.conf"
ESTADO="$ROOT/estado"

# agente_linea <nombre> -> imprime la línea del conf, o falla
agente_linea() {
  grep -v '^[[:space:]]*#' "$CONF" | awk -F'|' -v n="$1" '$1==n {print; found=1} END{exit !found}'
}
# nombres de todos los agentes
agente_nombres() {
  grep -v '^[[:space:]]*#' "$CONF" | awk -F'|' 'NF>=3 {print $1}'
}
# agente_opcion <nombre> <clave> -> valor de la clave en el 4º campo ("model=haiku,worktree=1"), o vacío
agente_opcion() {
  local linea; linea="$(agente_linea "$1")" || return 0
  awk -F'|' '{print $4}' <<<"$linea" | tr ',' '\n' | awk -F= -v k="$2" '$1==k {print $2; exit}'
}
# ventana abierta del agente (JSON de hyprctl) o vacío
agente_ventana() {
  hyprctl clients -j | jq -c --arg c "agente-$1" '.[] | select(.class==$c)' | head -n1
}
# registro de agentes abiertos (sobrevive a un apagado; lo usa `restaurar`)
registro_abiertos() { echo "$ESTADO/abiertos.json"; }
registro_set() {   # registro_set <nombre> <workspace>
  mkdir -p "$ESTADO"; local f; f="$(registro_abiertos)"; [ -s "$f" ] || echo '{}' > "$f"
  jq --arg n "$1" --arg w "$2" '.[$n]={workspace:$w,ts:(now|floor)}' "$f" > "$f.tmp" && mv "$f.tmp" "$f"
}
registro_del() {   # registro_del <nombre>
  local f; f="$(registro_abiertos)"; [ -s "$f" ] || return 0
  jq --arg n "$1" 'del(.[$n])' "$f" > "$f.tmp" && mv "$f.tmp" "$f"
}

# crear_worktree <nombre> <dir> -> imprime la ruta del worktree propio del agente (rama agente/<nombre>).
# Si <dir> no es un repo git, imprime <dir> sin cambios. Es idempotente: reutiliza el que ya exista.
crear_worktree() {
  local n="$1" d="$2" top repo wt
  top="$(git -C "$d" rev-parse --show-toplevel 2>/dev/null)" || { echo "$d"; return 0; }
  repo="$(basename "$top")"; wt="$HOME/worktrees/$repo/$n"
  if [ ! -d "$wt" ]; then
    mkdir -p "$HOME/worktrees/$repo"
    git -C "$top" worktree prune
    if git -C "$top" show-ref --verify --quiet "refs/heads/agente/$n"; then
      git -C "$top" worktree add "$wt" "agente/$n" >&2 || { echo "$d"; return 0; }
    else
      git -C "$top" worktree add "$wt" -b "agente/$n" >&2 || { echo "$d"; return 0; }
    fi
  fi
  # conserva la subcarpeta si <dir> no era la raíz del repo
  echo "$wt${d#$top}"
}
