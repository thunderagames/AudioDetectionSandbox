#!/usr/bin/env python3
"""notemap_bridge — lee libnotemap (mismo wrapper Python del repo principal) y
publica las métricas por UDP en formato JSON para que la consola de Godot las
muestre en tiempo real (sandbox).

Uso:
    python3 bridge/notemap_bridge.py [--config <json>] [--port 9407]

Variables de entorno (opcional):
    NOTEMAP_LIB        -> ruta a libnotemap.so
    LIBNOTEMAP_PY_PATH -> ruta a bindings/python (default: ../AudioScaleDetector)
    NOTEMAP_BRIDGE_PORT-> puerto UDP
"""
import argparse
import json
import math
import socket
import sys
import time


def _locate_wrapper():
    env = __import__("os").environ.get("LIBNOTEMAP_PY_PATH")
    if env:
        return env
    import os

    # notemap_bridge.py está en <repo>/bridge → ../.. = carpeta padre de los repos.
    parent = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..")
    candidate = os.path.join(parent, "AudioScaleDetector", "bindings", "python")
    if os.path.isdir(candidate):
        return candidate
    raise SystemExit("no encuentro el wrapper de libnotemap; usa LIBNOTEMAP_PY_PATH")


sys.path.insert(0, _locate_wrapper())

try:
    import libnotemap as nm
except ImportError as exc:  # noqa: F841
    sys.exit("no se pudo importar libnotemap (¿libnotemap.so construido?): %s" % exc)


def _freq_to_note(frequency_hz):
    if frequency_hz <= 0.0:
        return "---"
    midi = int(round(69.0 + 12.0 * math.log2(frequency_hz / 440.0)))
    return nm.midi_to_note_name(midi)


def main():
    ap = argparse.ArgumentParser(description="libnotemap -> UDP para Godot (sandbox)")
    ap.add_argument("--config", default="configs/electric_guitar_hiz.json")
    ap.add_argument("--port", type=int, default=9407)
    args = ap.parse_args()

    import os  # noqa: F811

    config_path = args.config
    if not os.path.isabs(config_path):
        parent = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..")
        config_path = os.path.join(parent, "AudioScaleDetector", config_path)

    sock = socket.socket(socket.AF_INET, socket.SOCK_DGRAM)
    sock.bind(("127.0.0.1", 0))

    with nm.Notemap(config_path=config_path) as ctx:
        if not ctx.start_stream():
            print("no se pudo iniciar el stream de captura", file=sys.stderr)
            return 1
        print("bridge UDP -> 127.0.0.1:%d (Ctrl-C para salir)" % args.port, file=sys.stderr, flush=True)

        retriggers = 0
        while True:
            # IMPORTANTE: is_triggered() se limpia con nm_poll(). Para capturar
            # saltos/ataques (NOTE_ON / NOTE_RETRIGGER) hay que LEER ANTES de poll.
            helds = [int(ctx.is_held(i)) for i in range(8)]
            trigs = [int(ctx.is_triggered(i)) for i in range(8)]
            active = ctx.active_interval()
            held = ctx.is_held(active)
            triggered_now = ctx.is_triggered(active)
            metrics = ctx.signal_metrics() or {}
            ctx.poll()  # consumidor: limpia el latch del trigger

            if triggered_now:
                retriggers += 1

            payload = {
                "t": int(time.time() * 1000),
                "gate": int(metrics.get("gate_open", False)),
                "rms": round(float(metrics.get("rms_dbfs", 0.0)), 1),
                "f0": round(float(metrics.get("frequency_hz", 0.0)), 1),
                "cents": round(float(metrics.get("cents_deviation", 0.0)), 2),
                "nota": _freq_to_note(float(metrics.get("frequency_hz", 0.0))),
                "interval": int(active),
                "held": int(held),
                "oos": int(ctx.is_out_of_scale()),
                "retr": retriggers,
                # Estados por intervalo (juegos → controles): sostenido o disparado.
                "helds": helds,
                "trigs": trigs,
            }
            line = json.dumps(payload)
            sock.sendto(line.encode("utf-8"), ("127.0.0.1", args.port))
            print(line, flush=True)  # también a stdout para depuración sin Godot
            time.sleep(0.040)


if __name__ == "__main__":
    try:
        main()
    except KeyboardInterrupt:
        print("puente detenido", file=sys.stderr)
        sys.exit(0)