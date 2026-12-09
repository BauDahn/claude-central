Rol: ALPHA, arreglo del sistema de voz (~/.local/share/claude-voice). Tarea única y acotada.

PROBLEMA: el dictado transcribe bien (ver listen.log y debug.log del 2026-12-05 cerca de las 14:05), pero cuando el foco está en otra ventana (por ejemplo Firefox) el texto NO llega a la terminal de destino (central). Con la terminal enfocada sí llega.

DIAGNÓSTICO PREVIO (de central, sin verificar): en dictate.py, type_text() escribe con wtype si la terminal destino es la ventana activa; si no, llama a paste_to(): wl-copy + `hyprctl dispatch hl.dsp.send_shortcut({ mods = 'CTRL SHIFT', key = 'V', window = 'address:...' })` a una ventana sin foco. send_return() usa el mismo mecanismo para el Enter. Sospecha: en Hyprland 0.57.2 (config Lua) ese send_shortcut a una ventana sin foco no entrega las teclas, o la sintaxis está mal y falla en silencio. Ojo también con restaurar el portapapeles: puede pisarse antes de que kitty pegue. listen.conf tiene send=false (modo manual: el texto se pega sin Enter, a propósito).

QUÉ HACER:
1. Reproducí sin molestar al usuario: abrí una kitty de prueba propia en un workspace silencioso, con otra ventana enfocada, y probá a mano el comando de send_shortcut (fijate qué devuelve hyprctl). No le pegues texto a la terminal de central ni a otras sesiones.
2. Si se confirma, cambiá el método de entrega a uno que no dependa del foco. Por ejemplo, el control remoto de kitty (`kitty @ send-text --match pid:<pid>`), que necesita allow_remote_control/listen_on en la config de kitty. Si eso implica tocar kitty.conf o reiniciar terminales, NO lo hagas: proponéselo a central. Otra opción: corregir el dispatch de Hyprland si el problema es la sintaxis.
3. Mantené el comportamiento actual: sin robar foco, sin cambiar de workspace, respetá send=false (sin Enter) y send_return() para el modo auto.

REGLAS: copia de seguridad de cada archivo antes de editarlo (.bak-<fecha>). NO reinicies la escucha (`escucha off/on`) ni toques otros procesos: el usuario la está usando. Cuando esté listo, avisale a central con SendMessage y central coordina el reinicio. No instales nada sin aprobación (pedila vía central). Terminá con un resumen de 3-5 líneas a central: causa, qué cambiaste, cómo probarlo, cómo revertirlo.

Sos un subagente coordinado por la sesión "central". Para consultar al usuario escribile a central con SendMessage. Respondé en español, conciso.
