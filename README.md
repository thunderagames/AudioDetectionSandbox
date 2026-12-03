# AudioDetectionSandbox

Sandbox para **probar integraciones** de `libnotemap` con entornos consumidores reales.
**No tiene tests unitarios:** es código funcional para comprobar cómo funciona cada conexión.

> El primer acercamiento (consola en Godot) se llama **MonitorConsole**.

## Estructura (una carpeta por integración)

```text
AudioDetectionSandbox/
├── Godot/            ← consola en Godot 4 (proyecto GDScript + escena)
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

## Próximas integraciones
- `Csharp/` — consumidor C# (Unity o .NET) vía P/Invoke del mismo `notemap.h`
- Otras según necesites; cada una en su carpeta, reutilizando el patrón del puente.