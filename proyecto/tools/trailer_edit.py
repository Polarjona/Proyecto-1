#!/usr/bin/env python3
"""Monta y exporta el trailer de Tumble Rush con FilmCraft.

Lee los frames que deja `tools/trailer_capture.gd` en `%TEMP%\\tumble_trailer`,
crea un proyecto de FilmCraft, coloca los planos, la musica, los SFX, los
rotulos (PNG con la tipografia del juego), el viñeteado y el titulo final, y
exporta el MP4 a `proyecto/exports/trailer/`.

Uso, desde `proyecto/`:

    python tools/trailer_edit.py

Requiere FilmCraft y Pillow. El CLI de FilmCraft se busca en `FILMCRAFT` o en
su ruta por defecto de Windows. La musica del trailer es CC0 y vive en
`exports/trailer/audio/trailer_bed.mp3`; sin ella usa `audio/music/menu_theme.wav`.
No forma parte de la bateria de tests.
"""

from __future__ import annotations

import json
import os
import shutil
import subprocess
import sys
from pathlib import Path

from PIL import Image, ImageDraw, ImageFont

CLI = os.environ.get("FILMCRAFT", r"C:/Program Files/FilmCraft/filmcraft-cli.exe")
PHOTOCRAFT = os.environ.get("PHOTOCRAFT", r"C:/Program Files/PhotoCraft/photocraft-cli.exe")

ROOT = Path(__file__).resolve().parents[1]
FONT = ROOT / "ui" / "fonts" / "LilitaOne-Regular.ttf"
BANNER = ROOT.parent / "documentacion" / "banner.jpg"
MUSIC = ROOT / "audio" / "music" / "menu_theme.wav"
BED = ROOT / "exports" / "trailer" / "audio" / "trailer_bed.mp3"
SFX = ROOT / "audio" / "sfx"

WORK = Path(os.environ.get("TEMP", ".")) / "tumble_trailer"
FRAMES = WORK / "frames"
TITLES = WORK / "titles"
PROJECT = WORK / "trailer.fcproj"
EXPORT = ROOT / "exports" / "trailer" / "TumbleRush_trailer_1080p.mp4"
THUMB = ROOT / "exports" / "trailer" / "TumbleRush_thumbnail_1280x720.png"

FPS = 30
WIDTH = 1920
HEIGHT = 1080
TICKS = 254_016_000_000

SHOT_ORDER = [
    "03_grid",
    "04_sweeper",
    "05_pendulum",
    "06_spin",
    "07_crumble",
    "08_glacier",
    "09_abyss",
    "10_lava",
    "11_lan",
    "12_hero",
]

# Fotogramas descartados al principio (un bot pegado a la cámara en el barrido
# y el abisal, y columnas rojas en lava) y al final (un bot pegado a la cámara
# en glaciar y abisal).
SHOT_TRIM = {"04_sweeper": 30, "09_abyss": 20, "10_lava": 24}
SHOT_KEEP = {"04_sweeper": 120, "08_glacier": 124, "09_abyss": 104, "10_lava": 122}

INTRO_FRAMES = 54

WHITE = (255, 248, 240, 255)
INK = (24, 14, 46, 255)


def frame_ticks(frames: int) -> int:
    return int(round(frames * TICKS / FPS))


def shot_plan(name: str) -> tuple[int, int]:
    """(frames descartados al inicio, frames que se usan)."""
    total = len(sorted(FRAMES.glob(f"{name}_*.jpg")))
    skip = SHOT_TRIM.get(name, 0)
    keep = min(SHOT_KEEP.get(name, total), total - skip)
    return skip, keep


def shot_frames() -> dict[str, int]:
    counts: dict[str, int] = {}
    for name in SHOT_ORDER:
        files = sorted(FRAMES.glob(f"{name}_*.jpg"))
        if not files:
            raise SystemExit(f"Faltan frames del plano {name} en {FRAMES}")
        counts[name] = shot_plan(name)[1]
    return counts


def prepared_first(name: str) -> Path:
    """Primer frame de la secuencia, recortada y renumerada si toca."""
    files = sorted(FRAMES.glob(f"{name}_*.jpg"))
    skip, keep = shot_plan(name)
    if skip == 0 and keep == len(files):
        return files[0]
    out = WORK / "trim" / name
    if out.exists():
        shutil.rmtree(out)
    out.mkdir(parents=True)
    for i, source in enumerate(files[skip:skip + keep]):
        shutil.copyfile(source, out / f"{name}_{i:04d}.jpg")
    return out / f"{name}_0000.jpg"


def exec_cmd(command_id: str, params: dict) -> dict:
    cmd = [CLI, "--project", str(PROJECT), "--save", "exec", command_id, json.dumps(params)]
    result = subprocess.run(cmd, capture_output=True, text=True, timeout=600)
    if result.returncode != 0:
        raise SystemExit(f"FilmCraft fallo en {command_id}:\n{result.stderr}\n{result.stdout}")
    text = result.stdout.strip()
    try:
        return json.loads(text) if text else {}
    except json.JSONDecodeError:
        return {"raw": text}


def new_project() -> None:
    if PROJECT.exists():
        PROJECT.unlink()
    result = subprocess.run(
        [
            CLI,
            "--save-as",
            str(PROJECT),
            "exec",
            "file.newProject",
            json.dumps({"name": "Tumble Rush Trailer"}),
        ],
        capture_output=True,
        text=True,
        timeout=600,
    )
    if result.returncode != 0:
        raise SystemExit(f"No se pudo crear el proyecto:\n{result.stderr}\n{result.stdout}")


def import_media(path: Path) -> int | None:
    result = exec_cmd("file.import", {"path": str(path)})
    items = result.get("items") or []
    if items:
        item = items[0]
        return item.get("item") if isinstance(item, dict) else item
    return result.get("item") if isinstance(result.get("item"), int) else None


def import_sequence(path: Path) -> int | None:
    result = exec_cmd("file.importImageSequence", {"path": str(path)})
    sequences = result.get("imageSequences") or []
    if sequences:
        return sequences[0].get("item")
    items = result.get("items") or []
    return items[0] if items else None


def place(item: int, track: str, frame: int, duration: int | None = None) -> int | None:
    params: dict = {"item": item, "track": track, "frame": frame}
    if duration is not None:
        params["duration"] = duration
    result = exec_cmd("timeline.place", params)
    clips = result.get("clips") or []
    return clips[0] if clips else None


# --- Graficos ---------------------------------------------------------------


def font(size: int) -> ImageFont.FreeTypeFont:
    return ImageFont.truetype(str(FONT), size)


def tracked_width(text: str, fnt: ImageFont.FreeTypeFont, tracking: int) -> int:
    return int(sum(fnt.getlength(ch) for ch in text) + tracking * max(0, len(text) - 1))


def draw_tracked(
    draw: ImageDraw.ImageDraw,
    at: tuple[int, int],
    text: str,
    fnt: ImageFont.FreeTypeFont,
    fill,
    stroke: int,
    stroke_fill,
    tracking: int,
    anchor: str = "left",
) -> None:
    x, y = at
    if anchor == "right":
        x -= tracked_width(text, fnt, tracking)
    elif anchor == "center":
        x -= tracked_width(text, fnt, tracking) // 2
    for ch in text:
        draw.text((x, y), ch, font=fnt, fill=fill, stroke_width=stroke,
                  stroke_fill=stroke_fill, anchor="ls")
        x += int(fnt.getlength(ch)) + tracking


def new_canvas() -> tuple[Image.Image, ImageDraw.ImageDraw]:
    TITLES.mkdir(parents=True, exist_ok=True)
    image = Image.new("RGBA", (WIDTH, HEIGHT), (0, 0, 0, 0))
    return image, ImageDraw.Draw(image)


def draw_title_block(
    draw: ImageDraw.ImageDraw,
    title: str,
    subtitle: str,
    accent,
    x: int,
    baseline: int,
) -> None:
    draw.rectangle([x + 2, baseline - 132, x + 70, baseline - 125], fill=accent)
    fnt = font(92)
    draw.text((x + 4, baseline + 5), title, font=fnt, fill=(0, 0, 0, 120),
              stroke_width=8, stroke_fill=(0, 0, 0, 120), anchor="ls")
    draw.text((x, baseline), title, font=fnt, fill=WHITE, stroke_width=8,
              stroke_fill=INK, anchor="ls")
    draw_tracked(draw, (x + 2, baseline + 76), subtitle, font(31), (255, 244, 226, 235),
                 4, INK, 3)


def title_card(name: str, title: str, subtitle: str, accent, x: int = 120) -> Path:
    image, draw = new_canvas()
    draw_title_block(draw, title, subtitle, accent, x, 930)
    path = TITLES / f"{name}.png"
    image.save(path)
    return path


def lan_caption() -> Path:
    """Leyenda para el hueco libre del panel LAN: jugar con amigos."""
    image, draw = new_canvas()
    accent = (163, 140, 255, 255)
    draw.rectangle([250, 548, 257, 706], fill=accent)
    draw.text((286, 594), "JUEGA CON TUS AMIGOS", font=font(54), fill=(0, 0, 0, 130),
              stroke_width=7, stroke_fill=(0, 0, 0, 130), anchor="ls")
    draw.text((282, 588), "JUEGA CON TUS AMIGOS", font=font(54), fill=WHITE,
              stroke_width=7, stroke_fill=INK, anchor="ls")
    draw_tracked(draw, (284, 648), "CREA UNA SALA O ÚNETE A LA DE TU RED",
                 font(25), (255, 246, 230, 235), 2, INK, 2)
    path = TITLES / "lan.png"
    image.save(path)
    return path


def intro_card() -> Path:
    image, draw = new_canvas()
    draw.rectangle([912, 405, 1008, 411], fill=(255, 210, 63, 255))
    fnt = font(76)
    for i, line in enumerate(["CORRE. CAE.", "VUELVE A LEVANTARTE."]):
        y = 525 + i * 96
        draw.text((963, y + 5), line, font=fnt, fill=(0, 0, 0, 120),
                  stroke_width=7, stroke_fill=(0, 0, 0, 120), anchor="ms")
        draw.text((960, y), line, font=fnt, fill=WHITE, stroke_width=7,
                  stroke_fill=INK, anchor="ms")
    path = TITLES / "intro.png"
    image.save(path)
    return path


def hero_card() -> Path:
    image, draw = new_canvas()
    gradient = Image.new("RGBA", (WIDTH, 460), (0, 0, 0, 0))
    gdraw = ImageDraw.Draw(gradient)
    for row in range(460):
        alpha = int(232 * (row / 459) ** 1.3)
        gdraw.line([(0, row), (WIDTH, row)], fill=(8, 4, 24, alpha))
    image.alpha_composite(gradient, (0, HEIGHT - 460))
    draw = ImageDraw.Draw(image)
    draw.rectangle([912, 800, 1008, 805], fill=(255, 210, 63, 255))
    title_font = font(112)
    draw.text((963, 906), "TUMBLE RUSH", font=title_font, fill=(0, 0, 0, 120),
              stroke_width=9, stroke_fill=(0, 0, 0, 120), anchor="ms")
    draw.text((960, 900), "TUMBLE RUSH", font=title_font, fill=WHITE,
              stroke_width=9, stroke_fill=INK, anchor="ms")
    draw_tracked(draw, (960, 968), "5 CIRCUITOS · TORNEO · LAN", font(38), WHITE,
                 5, INK, 3, anchor="center")
    draw_tracked(draw, (960, 1018), "WINDOWS · LINUX", font(27), (255, 238, 214, 235),
                 4, (0, 0, 0, 180), 8, anchor="center")
    path = TITLES / "hero.png"
    image.save(path)
    return path


def vignette() -> Path:
    image = Image.new("RGBA", (WIDTH, HEIGHT), (0, 0, 0, 0))
    draw = ImageDraw.Draw(image)
    cx, cy = WIDTH / 2, HEIGHT / 2
    max_d = (cx ** 2 + cy ** 2) ** 0.5
    step = 4
    for y in range(0, HEIGHT, step):
        for x in range(0, WIDTH, step):
            d = ((x - cx) ** 2 + (y - cy) ** 2) ** 0.5 / max_d
            alpha = int(95 * max(0.0, (d - 0.55) / 0.45) ** 1.6)
            if alpha:
                draw.rectangle([x, y, x + step, y + step], fill=(4, 2, 12, alpha))
    path = TITLES / "vignette.png"
    image.save(path)
    return path


# --- FilmCraft --------------------------------------------------------------


def overlay(path: Path, track: str, start_frame: int, frames: int) -> int | None:
    item = import_media(path)
    if item is None:
        print(f"  aviso: no se pudo importar {path.name}")
        return None
    clip = place(item, track, start_frame, duration=frame_ticks(frames))
    if clip is None:
        print(f"  aviso: no se pudo colocar {path.name}")
    return clip


def push_in(clip: int, start: int, end: int, start_scale: float = 100.0, end_scale: float = 105.0) -> None:
    """Zoom lento sobre un plano fijo (movimiento de cámara falso)."""
    try:
        exec_cmd("effects.apply", {"clips": [clip], "effect": "motion"})
        for frame, value in ((start, start_scale), (end, end_scale)):
            exec_cmd(
                "effects.setParam",
                {
                    "clip": clip,
                    "effect": "motion",
                    "param": "scale",
                    "value": value,
                    "time": frame_ticks(frame),
                    "keyframe": True,
                },
            )
    except SystemExit as error:
        print("  aviso: sin zoom:", str(error).splitlines()[0])


def fade(clip: int, start: int, end: int, fade_in: int = 6, fade_out: int = 8) -> None:
    """Aparicion y desaparicion suave del clip (opacidad con keyframes)."""
    try:
        exec_cmd("effects.apply", {"clips": [clip], "effect": "opacity"})
        for frame, value in (
            (start, 0),
            (start + fade_in, 100),
            (max(start + fade_in + 1, end - fade_out), 100),
            (end - 1, 0),
        ):
            exec_cmd(
                "effects.setParam",
                {
                    "clip": clip,
                    "effect": "opacity",
                    "param": "opacity",
                    "value": value,
                    "time": frame_ticks(frame),
                    "keyframe": True,
                },
            )
    except SystemExit as error:
        print("  aviso: sin fundido de rotulo:", str(error).splitlines()[0])


def main() -> int:
    counts = shot_frames()
    print("Planos:", counts, "total", sum(counts.values()), "frames")

    new_project()
    exec_cmd(
        "file.newSequence",
        {"name": "Trailer", "width": WIDTH, "height": HEIGHT, "fps": FPS},
    )

    # 1. Entrada: texto sobre negro y, despues, los planos de juego.
    intro = overlay(intro_card(), "V3", 0, INTRO_FRAMES)
    if intro is not None:
        fade(intro, 0, INTRO_FRAMES, fade_in=12, fade_out=6)

    cursor = INTRO_FRAMES
    clips: dict[str, dict] = {}
    for name in SHOT_ORDER:
        item = import_sequence(prepared_first(name))
        if item is None:
            raise SystemExit(f"No se pudo importar la secuencia {name}")
        clip = place(item, "V1", cursor)
        if clip is None:
            raise SystemExit(f"No se pudo colocar {name}")
        clips[name] = {"clip": clip, "start": cursor, "frames": counts[name]}
        if name == "11_lan":
            push_in(clip, cursor, cursor + counts[name], 100.0, 105.0)
        cursor += counts[name]
    end_frame = cursor
    print("Cortes:", {k: (v["start"], v["start"] + v["frames"]) for k, v in clips.items()})

    # 2. Musica: pista de trailer recortada, con el cierre cuando entra el titulo.
    if BED.exists():
        bed_item = import_media(BED)
        if bed_item is not None:
            bed_clip = place(bed_item, "A1", 0, duration=frame_ticks(end_frame))
            if bed_clip is not None:
                exec_cmd("clip.audioGain", {"clips": [bed_clip], "mode": "set", "db": -3.0})
    else:
        menu_item = import_media(MUSIC)
        if menu_item is not None:
            place(menu_item, "A1", 0, duration=frame_ticks(end_frame))

    # 3. SFX del propio juego.
    hero_start = clips["12_hero"]["start"]
    sfx_plan = [
        ("countdown.wav", clips["03_grid"]["start"] + 4, -7.0),
        ("impact.wav", clips["05_pendulum"]["start"] + 55, -8.0),
        ("whoosh.wav", clips["06_spin"]["start"] - 2, -13.0),
        ("whoosh.wav", clips["07_crumble"]["start"] - 2, -14.0),
        ("whoosh.wav", clips["08_glacier"]["start"] - 2, -12.0),
        ("wind.wav", clips["09_abyss"]["start"], -20.0),
        ("whoosh.wav", clips["10_lava"]["start"] - 2, -12.0),
        ("whoosh.wav", clips["11_lan"]["start"] - 4, -13.0),
        ("whoosh.wav", hero_start - 4, -10.0),
        ("finish.wav", hero_start, -11.0),
    ]
    for name, frame, gain in sfx_plan:
        source = SFX / name
        if not source.exists():
            continue
        item = import_media(source)
        if item is None:
            continue
        clip = place(item, "A3", frame)
        if clip is not None:
            try:
                exec_cmd("clip.audioGain", {"clips": [clip], "mode": "set", "db": gain})
            except SystemExit:
                pass

    # 4. Rotulos con Lilita One y viñeteado de cine.
    overlay(vignette(), "V2", 0, end_frame)
    cards = [
        (
            "circuitos",
            "5 CIRCUITOS",
            "PIVOT PUSH · SPIN GO ROUND · GLACIER GALLOP · ABYSS RUN · LAVA VORTEX",
            (255, 210, 63, 255),
            clips["03_grid"]["start"] + 10,
            102,
        ),
        (
            "rivales",
            "23 RIVALES",
            "TORNEO CON BOTS",
            (255, 122, 184, 255),
            clips["04_sweeper"]["start"] + 10,
            102,
        ),
        (
            "pivot",
            "PIVOT PUSH",
            "ESQUIVA Y SALTA · 368 M · 9 CHECKPOINTS",
            (255, 210, 63, 255),
            clips["05_pendulum"]["start"] + 10,
            102,
        ),
        (
            "spin",
            "SPIN GO ROUND",
            "GIRA Y NO CAIGAS · 339 M · 10 CHECKPOINTS",
            (255, 122, 184, 255),
            clips["06_spin"]["start"] + 8,
            102,
        ),
        (
            "glacier",
            "GLACIER GALLOP",
            "HIELO Y PINCHOS · 367 M · 9 CHECKPOINTS",
            (180, 236, 255, 255),
            clips["08_glacier"]["start"] + 8,
            102,
        ),
        (
            "abyss",
            "ABYSS RUN",
            "NADA Y BUCEA · 428 M · 6 CHECKPOINTS",
            (143, 240, 255, 255),
            clips["09_abyss"]["start"] + 8,
            88,
        ),
        (
            "lava",
            "LAVA VORTEX",
            "LA LAVA SUBE · 510 M · 0 CHECKPOINTS",
            (255, 176, 87, 255),
            clips["10_lava"]["start"] + 8,
            98,
        ),
    ]
    for name, title, subtitle, accent, start, length in cards:
        clip = overlay(title_card(name, title, subtitle, accent), "V3", start, length)
        if clip is not None:
            fade(clip, start, start + length)

    # Sting de victoria bajo el cierre: el panel de resultados ya no existe, la
    # carrera termina en el plano del corredor.
    victory = ROOT / "exports" / "trailer" / "audio" / "victory_close.mp3"
    if victory.exists():
        item = import_media(victory)
        if item is not None:
            clip = place(item, "A2", hero_start, duration=frame_ticks(150))
            if clip is not None:
                try:
                    exec_cmd("clip.audioGain", {"clips": [clip], "mode": "set", "db": -12.0})
                except SystemExit:
                    pass

    lan_start = clips["11_lan"]["start"]
    lan_text = overlay(lan_caption(), "V3", lan_start + 10, 96)
    if lan_text is not None:
        fade(lan_text, lan_start + 10, lan_start + 10 + 96, fade_in=8, fade_out=6)

    title_start = hero_start + 36
    hero_title = overlay(hero_card(), "V3", title_start, end_frame - title_start)
    if hero_title is not None:
        # El titulo se apaga a la vez que el fundido a negro del plano héroe.
        fade(hero_title, title_start, end_frame, fade_in=14, fade_out=18)

    # 5. Fundido de entrada y salida a negro, y disolvencia del panel LAN al
    # plano del corredor.
    exec_cmd(
        "sequence.applyVideoTransition",
        {"clip": clips[SHOT_ORDER[0]]["clip"], "effect": "dip_to_black", "frames": 14, "edge": "in"},
    )
    exec_cmd(
        "sequence.applyVideoTransition",
        {"clip": clips["12_hero"]["clip"], "effect": "cross_dissolve", "frames": 8, "edge": "in"},
    )
    exec_cmd(
        "sequence.applyVideoTransition",
        {"clip": clips["12_hero"]["clip"], "effect": "dip_to_black", "frames": 18, "edge": "out"},
    )

    # 6. Exportacion.
    EXPORT.parent.mkdir(parents=True, exist_ok=True)
    try:
        result = exec_cmd(
            "file.exportMedia",
            {
                "path": str(EXPORT),
                "format": "h264",
                "width": WIDTH,
                "height": HEIGHT,
                "fps": FPS,
                "quality": 78,
                "audioCodec": "aac",
                "wait": True,
            },
        )
        print("Export:", json.dumps(result)[:400])
    except SystemExit as error:
        print(error, file=sys.stderr)
        return 1
    print("Duracion prevista:", round(end_frame / FPS, 2), "s")

    thumbnail()
    print("TRAILER:", EXPORT)
    return 0


def thumbnail() -> None:
    if not BANNER.exists():
        return
    THUMB.parent.mkdir(parents=True, exist_ok=True)
    result = subprocess.run(
        [
            PHOTOCRAFT,
            "run",
            str(BANNER),
            "--cmd",
            "image.imageSize",
            "--params",
            json.dumps({"width": 1280, "height": 720, "scaleStyles": False}),
            "--out",
            str(THUMB),
        ],
        capture_output=True,
        text=True,
        timeout=600,
    )
    if result.returncode != 0:
        print("  aviso: miniatura no generada:", result.stderr[-300:])


if __name__ == "__main__":
    raise SystemExit(main())
