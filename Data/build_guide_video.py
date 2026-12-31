#!/usr/bin/env python3
"""Graba el video de la primera vez con la app de verdad, en el simulador.

    xcodebuild build-for-testing -project BusNap.xcodeproj -scheme BusNap \\
        -destination id=<simulador> -derivedDataPath <carpeta>
    python3 Data/build_guide_video.py <simulador> <carpeta>            # graba y arma
    python3 Data/build_guide_video.py <simulador> <carpeta> --armar    # solo arma
    python3 Data/build_guide_video.py <simulador> <carpeta> --ingles   # la app en inglés

`GuideVideoRecorder` hace los toques y dice cuándo y dónde; aquí se corta, se
acelera el trayecto, se oscurece mientras duermes y se dibuja cada toque.
Escribe BusNap/Resources/Guide/guia.mp4 (sin sonido) y guia.json (los textos y su
segundo); en inglés, guia.en.mp4 y guia.en.json. Los textos van en español en los
dos: la app los traduce con su catálogo.
Necesita ffmpeg.
"""
import json
import os
import re
import signal
import subprocess
import sys
import time
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
OUT = ROOT / "BusNap/Resources/Guide"
DEVICE, BUILD = sys.argv[1], Path(sys.argv[2])
ENGLISH = "--ingles" in sys.argv
NAME = "guia.en" if ENGLISH else "guia"
RAW, MARKS = BUILD / f"{NAME}.mov", BUILD / f"{NAME}.txt"
WIDTH, HEIGHT, FPS, POINTS = 720, 1558, 30, 414
START = "20.9674,-89.6237"  # Centro de Mérida


def record():
    simctl = ["xcrun", "simctl"]
    subprocess.run([*simctl, "location", DEVICE, "set", START], check=True)
    subprocess.run([*simctl, "privacy", DEVICE, "grant", "location-always", "com.leonardo.BusNap"], check=True)
    subprocess.run([*simctl, "ui", DEVICE, "appearance", "dark"], check=True)
    subprocess.run([*simctl, "status_bar", DEVICE, "override", "--time", "9:41", "--batteryState", "charged",
                    "--batteryLevel", "100", "--wifiBars", "3", "--cellularBars", "4"], check=True)
    video = subprocess.Popen([*simctl, "io", DEVICE, "recordVideo", "--codec", "h264", "--force", str(RAW)],
                             stderr=subprocess.PIPE, text=True)
    try:
        while "Recording started" not in (line := video.stderr.readline()):
            if not line:
                sys.exit("No se pudo grabar la pantalla")
        started = time.time()
        test = subprocess.run(
            ["xcodebuild", "test-without-building", "-project", str(ROOT / "BusNap.xcodeproj"), "-scheme", "BusNap",
             "-destination", f"id={DEVICE}", "-derivedDataPath", str(BUILD), "CODE_SIGNING_ALLOWED=NO",
             "-parallel-testing-enabled", "NO", "-only-testing:BusNapUITests/GuideVideoRecorder",
             "-testLanguage", "en" if ENGLISH else "es", "-testRegion", "US" if ENGLISH else "MX"],
            env={**os.environ, "TEST_RUNNER_BUSNAP_GRABAR": "1", "TEST_RUNNER_BUSNAP_IDIOMA": "en" if ENGLISH else "es"}, capture_output=True, text=True)
    finally:
        video.send_signal(signal.SIGINT)
        video.wait()
        subprocess.run([*simctl, "status_bar", DEVICE, "clear"])
    MARKS.write_text(f"{started}\n" + "\n".join(re.findall(r"GUIA .+", test.stdout)))
    if test.returncode:
        sys.exit("\n".join((test.stdout + test.stderr).splitlines()[-25:]))


def edit():
    started, *lines = MARKS.read_text().splitlines()
    marks = {}
    for line in lines:
        _, name, at, x, y = line.split()
        marks[name] = (float(at) - float(started), float(x), float(y))

    # La grabación empieza unos segundos después de avisar: se ajusta con la imagen. Al
    # tocar "Iniciar viaje" la hoja se va y cambia toda la pantalla.
    tap = marks["iniciar"][0]
    stats = subprocess.run(["ffmpeg", "-v", "error", "-ss", str(tap - 6), "-t", "7", "-i", str(RAW), "-vf",
                            f"fps={FPS},scale=104:224,signalstats,metadata=print:key=lavfi.signalstats.YDIF:file=-",
                            "-f", "null", "-"], capture_output=True, text=True, check=True).stdout
    changes = [(float(value), float(when)) for when, value in re.findall(r"pts_time:([\d.]+)\n.*?=([\d.]+)", stats)]
    late = 6 - (max(changes)[1] - 0.1)

    def at(name, offset=0.0):
        return marks[name][0] - late + offset

    # (de, a, segundos en el video, texto, efecto)
    shots = [
        (at("buscar", -0.9), at("elegir", 0.6), 5.0, "Busca tu parada", None),
        (at("elegir", 0.6), at("iniciar", 0.5), 4.5, "Elige cuándo te despierto", None),
        (at("iniciar", 0.5), at("dormir"), 4.0, "Te guío al camión", None),
        (at("dormir"), at("suena", -1.5), 6.0, "Duerme", "noche"),
        (at("suena", -0.5), at("despierto", 0.4), None, "Te despierto antes", "alarma"),
        (at("despierto", 0.4), at("fin", -0.5), 5.0, "Y llegas", None),
    ]
    taps = ["buscar", "elegir", "avisar", "iniciar"]

    filters, captions, clock = [], [], 0.0
    ring = 96
    filters.append(f"color=white:s={ring}x{ring}:r={FPS},format=rgba,"
                   f"geq=r=255:g=255:b=255:a='255*(0.45*lt(hypot(X-{ring/2},Y-{ring/2}),{ring/2-6})"
                   f"+0.5*between(hypot(X-{ring/2},Y-{ring/2}),{ring/2-6},{ring/2-2}))',"
                   f"split={len(taps)}" + "".join(f"[ring{i}]" for i in range(len(taps))))
    base = f"[0:v]fps={FPS},scale={WIDTH}:{HEIGHT}:flags=lanczos,setsar=1"
    for i, name in enumerate(taps):
        _, x, y = marks[name]
        when = at(name)
        scale = WIDTH / POINTS
        base += (f"[b{i}];[b{i}][ring{i}]overlay=x={x*scale-ring/2:.0f}:y={y*scale-ring/2:.0f}:"
                 f"enable='between(t,{when-0.35:.2f},{when+0.2:.2f})':shortest=0")
    filters.append(base + f",split={len(shots)}" + "".join(f"[s{i}]" for i in range(len(shots))))
    for i, (begin, end, length, text, effect) in enumerate(shots):
        length = length or end - begin
        chain = f"[s{i}]trim={begin:.3f}:{end:.3f},setpts=(PTS-STARTPTS)*{length/(end-begin):.6f},fps={FPS}"
        if effect == "noche":  # Los ojos se cierran y queda un momento a oscuras.
            chain += f",fade=t=out:st={length-3:.2f}:d=2.4:color=0x060B1A"
        if effect == "alarma":
            chain += ",fade=t=in:st=0:d=0.25:color=0x060B1A"
        filters.append(chain + f",trim=duration={length:.3f}[v{i}]")
        captions.append({"at": round(clock, 2), "text": text})
        clock += length
    filters.append("".join(f"[v{i}]" for i in range(len(shots))) + f"concat=n={len(shots)}:v=1:a=0,format=yuv420p[out]")

    OUT.mkdir(parents=True, exist_ok=True)
    subprocess.run(["ffmpeg", "-v", "error", "-y", "-i", str(RAW), "-filter_complex", ";".join(filters),
                    "-map", "[out]", "-an", "-c:v", "libx264", "-preset", "slow", "-crf", "24", "-r", str(FPS),
                    "-movflags", "+faststart", "-map_metadata", "-1", str(OUT / f"{NAME}.mp4")], check=True)
    (OUT / f"{NAME}.json").write_text(json.dumps(captions, ensure_ascii=False, indent=2) + "\n")
    print(f"{clock:.1f} s, desfase {late:.2f} s, {(OUT / f'{NAME}.mp4').stat().st_size / 1e6:.1f} MB")


if "--armar" not in sys.argv:
    record()
edit()
