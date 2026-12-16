"""Ícone do BlindTuner, desenhado por código (pixel art, sem imagem de IA).

O símbolo é um diapasão (o broche de lapela do Sr. Arthur) com ondas de som: o som como luz no
escuro. Vive numa grade de 32x32 células e é ampliado só por múltiplos inteiros (nearest), para
manter o pixel uniforme. Cores: tokens de docs/style.md.

Saídas (em --saida, por padrão godot/assets/icon):
  icon_512.png                          ícone do projeto (Godot, favicon do Web)
  launcher_main_192.png                 ícone legado do Android (antes do 8.0)
  launcher_adaptive_background_432.png  camada de fundo do ícone adaptativo
  launcher_adaptive_foreground_432.png  camada do símbolo (cabe no círculo seguro de 264 px)
  launcher_adaptive_monochrome_432.png  silhueta para o ícone temático do Android 13+

Uso:
  python tools/icone/desenha_icone.py --variante escuro          # padrão
  python tools/icone/desenha_icone.py --variante papel
  python tools/icone/desenha_icone.py --folha scratch/folha.png  # compara as variantes
"""
import math
import sys
from pathlib import Path

from PIL import Image, ImageDraw

G = 32  # grade do símbolo (células)
AX = 16.0  # eixo de simetria (entre as células 15 e 16)


def hx(s, a=255):
    s = s.lstrip("#")
    return tuple(int(s[i:i + 2], 16) for i in (0, 2, 4)) + (a,)


VOID = hx("1B1821")
ESPRESSO = hx("1A120C")
INK2 = hx("4E3D30")
PAPER = hx("F5EFE4")
PAPER_HI = hx("FFF9EE")
STAFF = hx("D8CFC0")
PAPER_SH = hx("C9C4BD")
AMBER = hx("FFD27A")
AMBER_D = hx("E6B85C")
AMBER_DD = hx("B98A3A")
WINE = hx("8E1B2C")
WINE_D = hx("6F1522")
CYAN = hx("00E5FF")
CANE_RED = hx("C8372D")
NIGHT = hx("241C16")


# ---------- formas (conjuntos de células) ----------
def mirror(cells):
    out = set(cells)
    for (x, y) in cells:
        out.add((G - 1 - x, y))
    return out


FORK = {"gap": 4, "tine": 3, "top": 3, "tine_bottom": 18, "stem": 4, "stem_len": 4, "knob": True}


def fork_body(fp=None):
    fp = fp or FORK
    gap, tw, top, bot = fp["gap"], fp["tine"], fp["top"], fp["tine_bottom"]
    inner = G // 2 - gap // 2  # primeira célula do lado direito do vão, no espelho
    half = set()
    left_x0 = inner - tw  # haste esquerda: left_x0 .. inner-1
    for y in range(top, bot + 1):
        for x in range(left_x0, inner):
            half.add((x, y))
    # fundo do U, afinando até o cabo
    y = bot + 1
    x0 = left_x0
    stem_half = fp["stem"] // 2
    stem_x0 = G // 2 - stem_half
    while x0 < stem_x0:
        for x in range(x0, G // 2):
            half.add((x, y))
        x0 += 1
        y += 1
    for yy in range(y, y + fp["stem_len"]):
        for x in range(stem_x0, G // 2):
            half.add((x, yy))
    if fp.get("knob"):
        yy = y + fp["stem_len"]
        for x in range(stem_x0 + 1, G // 2):
            half.add((x, yy))
    return mirror(half)


def arcs(cy, radii, half_angle_deg, width=0.6):
    cells = {}
    for y in range(G):
        for x in range(G):
            dx = (x + 0.5) - AX
            dy = (y + 0.5) - cy
            r = math.hypot(dx, dy)
            ang = math.degrees(math.atan2(abs(dy), abs(dx)))
            for i, R in enumerate(radii):
                if abs(r - R) <= width and ang <= half_angle_deg and abs(dx) >= 3:
                    cells[(x, y)] = i
    return cells


def _anel_isometrico(cx, cy, a, width=0.55):
    """Anel isométrico (elipse 2:1) como conjunto de células."""
    out = set()
    b = a / 2.0
    for y in range(G):
        for x in range(G):
            dx = (x + 0.5) - cx
            dy = (y + 0.5) - cy
            v = math.hypot(dx / a, dy / b)
            # distância aproximada à elipse, em células
            if abs(v - 1.0) * (a * 0.62) <= width:
                out.add((x, y))
    return out


def new_sprite():
    return Image.new("RGBA", (G, G), (0, 0, 0, 0))


def put(img, cells, color):
    for (x, y) in cells:
        if 0 <= x < G and 0 <= y < G:
            img.putpixel((x, y), color)


def shaded_fork(img, base, hi, sh, outline=None):
    body = fork_body()
    if outline is not None:
        edge = set()
        for (x, y) in body:
            for dx in (-1, 0, 1):
                for dy in (-1, 0, 1):
                    c = (x + dx, y + dy)
                    if c not in body:
                        edge.add(c)
        put(img, edge, outline)
    for (x, y) in body:
        left = (x - 1, y) not in body
        right = (x + 1, y) not in body
        col = base
        if left:
            col = hi
        elif right:
            col = sh
        img.putpixel((x, y), col)
    # fundo do U e pé em sombra
    for (x, y) in body:
        if y >= 18 and (x, y + 1) not in body:
            img.putpixel((x, y), sh)


# ---------- candidatos: símbolo + fundo ----------
HALO = [(9, hx("3A2F38")), (14, hx("2F2634")), (19, hx("261F2D")), (999, VOID)]


def cand_a():
    """Escuro: diapasão creme + ondas âmbar, anéis suaves no fundo."""
    s = new_sprite()
    shaded_fork(s, PAPER, PAPER_HI, PAPER_SH)
    for (c, i) in arcs(11.5, [8.0, 12.0], 42).items():
        put(s, [c], AMBER if i == 0 else AMBER_D)
    return s, ("halo", VOID, HALO)


def cand_b():
    """Papel: diapasão espresso, ondas vinho, pauta no fundo."""
    s = new_sprite()
    shaded_fork(s, ESPRESSO, INK2, ESPRESSO)
    for y in range(G):
        for x in range(G):
            pass
    for (c, i) in arcs(11.5, [8.0, 12.0], 42).items():
        put(s, [c], WINE if i == 0 else WINE_D)
    return s, ("staff", PAPER, [STAFF])


VARIANTES = {"escuro": cand_a, "papel": cand_b}


# ---------- fundos ----------
def background(kind, base, tones, size, cell):
    n = size // cell
    img = Image.new("RGBA", (size, size), base)
    px = img.load()
    mid = (n - 1) / 2.0
    for j in range(n):
        for i in range(n):
            col = None
            if kind == "rings":
                r = math.hypot(i - mid, j - mid)
                for k, R in enumerate((12, 18, 24)):
                    if abs(r - R) <= 0.6:
                        col = tones[min(k, len(tones) - 1)]
            elif kind == "halo":
                r = math.hypot(i - mid, j - mid)
                col = None
                for R, c in tones:
                    if r < R:
                        col = c
                        break
            elif kind == "staff":
                # cinco linhas de pauta com 1 célula, espaçadas de 4, centradas
                for L in range(5):
                    yy = int(round(mid)) - 8 + L * 4
                    if j == yy:
                        col = tones[0]
            if col:
                for dy in range(cell):
                    for dx in range(cell):
                        px[i * cell + dx, j * cell + dy] = col
    return img


def scale(img, k):
    return img.resize((img.width * k, img.height * k), Image.NEAREST)


def centered(sprite, canvas, k):
    big = scale(sprite, k)
    out = Image.new("RGBA", (canvas, canvas), (0, 0, 0, 0))
    o = (canvas - big.width) // 2
    out.alpha_composite(big, (o, o))
    return out


def mono_of(sprite, ref=PAPER):
    m = Image.new("RGBA", sprite.size, (0, 0, 0, 0))
    for y in range(sprite.height):
        for x in range(sprite.width):
            if sprite.getpixel((x, y))[3] > 0:
                m.putpixel((x, y), (255, 255, 255, 255))
    return m


def circle_mask(size, diameter):
    m = Image.new("L", (size * 4, size * 4), 0)
    d = ImageDraw.Draw(m)
    o = (size * 4 - diameter * 4) // 2
    d.ellipse([o, o, o + diameter * 4 - 1, o + diameter * 4 - 1], fill=255)
    return m.resize((size, size), Image.LANCZOS)


def rounded_mask(size, radius):
    m = Image.new("L", (size * 4, size * 4), 0)
    ImageDraw.Draw(m).rounded_rectangle([0, 0, size * 4 - 1, size * 4 - 1], radius=radius * 4, fill=255)
    return m.resize((size, size), Image.LANCZOS)


def outside_safe(sprite, k, canvas=432, safe=264):
    """Quantos pixels do símbolo caem fora do círculo seguro (diâmetro 264 de 432)?"""
    big = centered(sprite, canvas, k)
    c = canvas / 2.0
    bad = 0
    for y in range(canvas):
        for x in range(canvas):
            if big.getpixel((x, y))[3] > 0 and math.hypot(x + 0.5 - c, y + 0.5 - c) > safe / 2.0:
                bad += 1
    return bad


def sheet(items, out):
    cols = len(items)
    W = 300 * cols
    H = 330 + 220 + 120
    sh = Image.new("RGBA", (W, H), hx("3A3A3A"))
    for n, (name, full, leg) in enumerate(items):
        x0 = n * 300
        # adaptativo em máscara circular (72dp de 108 = 288 de 432)
        crop = full.crop((72, 72, 360, 360))
        crop.putalpha(circle_mask(288, 288))
        sh.alpha_composite(crop.resize((256, 256), Image.LANCZOS), (x0 + 22, 14))
        # legado
        sh.alpha_composite(leg.resize((192, 192), Image.LANCZOS), (x0 + 54, 290))
        # tamanhos de tela: 96, 64, 48 (máscara circular)
        for k, s_ in enumerate((96, 64, 48)):
            c = full.crop((72, 72, 360, 360))
            c.putalpha(circle_mask(288, 288))
            sh.alpha_composite(c.resize((s_, s_), Image.LANCZOS), (x0 + 20 + k * 100, 510 + (96 - s_) // 2))
        ImageDraw.Draw(sh).text((x0 + 22, 640), name, fill=(255, 255, 255, 255))
    sh.convert("RGB").save(out / "folha.png")


def exporta(nome, saida):
    """Grava as cinco imagens da variante `nome` em `saida`. Recusa símbolo fora da zona segura."""
    sprite, (kind, base, tones) = VARIANTES[nome]()
    fora = outside_safe(sprite, 8)
    if fora:
        raise SystemExit("o símbolo passa da zona segura do ícone adaptativo (%d px)" % fora)
    saida.mkdir(parents=True, exist_ok=True)
    bg432 = background(kind, base, tones, 432, 8)
    fg432 = centered(sprite, 432, 8)
    centered(mono_of(sprite), 432, 8).save(saida / "launcher_adaptive_monochrome_432.png")
    bg432.save(saida / "launcher_adaptive_background_432.png")
    fg432.save(saida / "launcher_adaptive_foreground_432.png")
    # legado: fundo com célula de 4 px, símbolo x5, cantos arredondados
    leg = background(kind, base, tones, 192, 4)
    leg.alpha_composite(centered(sprite, 192, 5))
    leg.putalpha(rounded_mask(192, 40))
    leg.save(saida / "launcher_main_192.png")
    # projeto: fundo com célula de 8 px, símbolo x10, cantos arredondados
    proj = background(kind, base, tones, 512, 8)
    proj.alpha_composite(centered(sprite, 512, 10))
    proj.putalpha(rounded_mask(512, 100))
    proj.save(saida / "icon_512.png")
    return bg432, fg432, leg


def folha(destino):
    itens = []
    for nome, fn in VARIANTES.items():
        sprite, (kind, base, tones) = fn()
        bg = background(kind, base, tones, 432, 8)
        full = bg.copy()
        full.alpha_composite(centered(sprite, 432, 8))
        leg = background(kind, base, tones, 192, 4)
        leg.alpha_composite(centered(sprite, 192, 5))
        leg.putalpha(rounded_mask(192, 40))
        itens.append((nome, full, leg))
    sheet(itens, destino)


if __name__ == "__main__":
    import argparse

    ap = argparse.ArgumentParser()
    ap.add_argument("--variante", choices=sorted(VARIANTES), default="escuro")
    ap.add_argument("--saida", default=str(Path(__file__).resolve().parents[2] / "godot" / "assets" / "icon"))
    ap.add_argument("--folha", help="grava uma folha comparando as variantes e sai")
    args = ap.parse_args()
    if args.folha:
        destino = Path(args.folha)
        destino.parent.mkdir(parents=True, exist_ok=True)
        folha(destino.parent)
        print("folha em", destino.parent / "folha.png")
    else:
        exporta(args.variante, Path(args.saida))
        print("ícone", args.variante, "gravado em", args.saida)
