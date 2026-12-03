# AudioDetectionSandbox

Sandbox para **probar integraciones** de `libnotemap` con entornos consumidores reales.
**No tiene tests unitarios:** es código funcional para comprobar cómo funciona cada conexión.

> El primer acercamiento (consola en Godot) se llama **MonitorConsole**.

## Estructura (una carpeta por integración)

```text
AudioDetectionSandbox/
├── Godot/            ← MonitorConsole (consola de métricas)
├── GodotPlatformer/  ← Juego de plataformas controlado por los intervalos de la escala
├── bridge/           ← puente Python: libnotemap → UDP (JSON)
└── (próximas: Csharp/, …)
```

## Cómo funciona (patrón)

`libnotemap` se compila en el repo `AudioScaleDetector` (`libnotemap.so`, API C99).
Aquí la cadena es:

```
guitarra/mic → libnotemap.so → wrapper Python (bindings/python)
    → bridge (UDP 127.0.0.1:9407, JSON por datagrama) → Godot (escucha y pinta)
```

> **¿Por qué UDP y no stdout?** `OS.execute()` de Godot es bloqueante y no permite leer la
> salida de un proceso vivo de forma continua. Publicar por UDP local es simple, rápido y
> funciona igual aunque Godot y el puente corran en procesos separados (o en otro idioma).

## Ejecución (Godot)

### 0. Requisitos
- `libnotemap` construido: `cd ../AudioScaleDetector && cmake --preset dev && cmake --build --preset dev`
- Godot 4.x (desde https://godotengine.org — en este sandbox se sirve el proyecto; corre en tu máquina)
- `python3`

### 1. Lanzar el puente (en una terminal)
```bash
python3 bridge/notemap_bridge.py --config ../AudioScaleDetector/configs/electric_guitar_hiz.json
# opcional: NOTEMAP_LIB=... , LIBNOTEMAP_PY_PATH=..., NOTEMAP_BRIDGE_PORT=...
```
Verás por stdout las métricas (también sirve para depurar sin Godot).

### 2. Abrir el proyecto Godot
1. Godot → *Import* → selecciona `Godot/project.godot`.
2. **F5** (ejecutar la escena `scenes/main.tscn`).
3. Toca: la consola irá mostrando en vivo `gate · dBFS · f0 · cents · nota · intervalo · re-triggers`.

> **Interfaz:** barra de nivel dBFS, LEDs de estado (gate / held / fuera de escala),
> valores fijos por campo, una fila de **teclas de intervalo** que se iluminan al
> sostener la nota, y una consola de historial abajo.

## Probando sin Godot (solo el puente)
```bash
timeout 2 python3 bridge/notemap_bridge.py        # imprime JSON por stdout
```
O con un mini-receptor UDP:
```bash
python3 -c "
import socket,sys
s=socket.socket(socket.AF_INET,socket.SOCK_DGRAM); s.bind(('127.0.0.1',9407))
import time; t=time.time()
while time.time()-t<2:
    s.settimeout(0.3)
    try: print(s.recvfrom(4096)[0].decode())
    except Exception: pass
"
```

## Juego de plataformas — `GodotPlatformer` (controlado por la escala)

1. **Puente** (puerto del juego: **9408**):
```bash
python3 bridge/notemap_bridge.py --port 9408 --config ../AudioScaleDetector/configs/electric_guitar_hiz.json
```
2. **Godot** → Import → `GodotPlatformer/project.godot` → **F5**.
3. **Toca.** Asignación por defecto de los intervalos:

| Intervalo | Acción |
| :--- | :--- |
| 0 | mover a la **izquierda** (sostenido) |
| 2 | mover a la **derecha** (sostenido) |
| 4 | **saltar** (al disparar la nota/retrigger) |
| 5 | **atacar** (flash + hitbox breve) |

Para reasignar: selecciona el nodo `Stage` en la escena → arriba a la derecha tienes los `@export`
`interval_left/right/jump/attack` (o edítalos en `scripts/game.gd`).

#### Configuración de jugabilidad — `GodotPlatformer/config/game_config.json`

El salto, la velocidad y el ataque se parametrizan en ese JSON (se aplica al arrancar):

| Clave | Por defecto | Descripción |
| :--- | :--- | :--- |
| `speed` | 260 | velocidad horizontal |
| `jump_initial_velocity` | -380 | impulso inicial del salto |
| `jump_hold_velocity` | -220 | empuje hacia arriba mientras sostienes la nota |
| `jump_max_hold_s` | 0.25 | límite temporal del salto sostenido (s) |
| `gravity` | 980 | gravedad |
| `attack_duration_s` | 0.18 | duración del ataque/hitbox |

**Salto:** solo se produce **sobre suelo sólido** (suelo o plataforma); mientras mantengas la nota del salto se
alarga el salto hasta `jump_max_hold_s` (soltar antes = salto corto).

#### Combos (polifonía — Hito 6 de `libnotemap`)
Con **dos notas a la vez** se combinan acciones. Para activarlo usa el config polifónico del puente:

```bash
python3 bridge/notemap_bridge.py --port 9408 --config ../AudioScaleDetector/configs/electric_guitar_hiz_poly.json
```

Ese config añade `"detector": { "max_voices": 2 }` (1..4) al calibrado de guitarra; el juego ya aplica los
controles **por intervalo** en cada paquete, así que los combos funcionan al sostener dos intervalos a la vez:

| Combo | Cómo tocarlo | Efecto |
| :--- | :--- | :--- |
| **Correr + disparar** | sostener intervalo 0 **y** atacar (5) | avanzas mientras atacas |
| **Correr + saltar** | sostener 0 **y** disparar/retrigger 4 | avanzas mientras saltas |
| **Cualquier par** | sostener 2 intervalos distintos | las acciones de ambos se aplican |

> **Límite documentado:** la estimación multipit monoaural (top-K espectral del BACF) es fiable en
> **casos controlados: 2–3 notas simultáneas en registro medio** (guitarra/voz, sin distorsión). Con más
> notas o timbres muy densos puede confundir octavas/armónicos (ver `plan_hito_6.md` §8).

#### Nivel y meta
- El **layout se define en `game_config.json` → `level`** (sin tocar la escena):
  - `platforms`: lista de `{ "x", "y", "w" }` — edita posiciones/anchos para acercar o separar las plataformas.
  - `flag`: `{ "x", "y", "w", "h" }` — posición de la **bandera (meta)**; al tocarla aparece "¡META! 🏁"
    y el jugador se detiene. Reinicia la escena (F5) para volver a jugar.

> El puente publica ahora `helds[i]` y `trigs[i]` por intervalo (mover con notas sostenidas,
> saltar/atacar en el ataque de la nota). Puedes correr MonitorConsole (9407) y este juego
> (9408) a la vez usando **dos puentes con `--port` distintos**, o uno por vez.

## Próximas integraciones
- `Csharp/` — consumidor C# (Unity o .NET) vía P/Invoke del mismo `notemap.h`
- Otras según necesites; cada una en su carpeta, reutilizando el patrón del puente.