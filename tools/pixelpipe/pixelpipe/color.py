"""Matemática de cor: sRGB <-> CIE L*a*b* (D65), diferenças de cor e contraste WCAG.

Convenções: RGB são valores 0-255 com o último eixo = 3 canais; Lab é float64
(L* 0-100). `delta_e76`/`delta_e2000` recebem arrays **Lab**, não RGB.
"""

import re

import numpy as np

# sRGB (primárias Rec.709, iluminante D65) -> XYZ linear.
_M = np.array(
    [
        [0.4124564, 0.3575761, 0.1804375],
        [0.2126729, 0.7151522, 0.0721750],
        [0.0193339, 0.1191920, 0.9503041],
    ]
)
_M_INV = np.linalg.inv(_M)
# Branco de referência derivado da própria matriz: o eixo cinza fica com a* = b* = 0.
_WHITE = _M @ np.ones(3)

_DELTA = 6.0 / 29.0
_HEX_RE = re.compile(r"#[0-9a-fA-F]{6}")


def _srgb_to_linear(rgb: np.ndarray) -> np.ndarray:
    c = np.asarray(rgb, dtype=np.float64) / 255.0
    return np.where(c <= 0.04045, c / 12.92, ((c + 0.055) / 1.055) ** 2.4)


def _linear_to_srgb(lin: np.ndarray) -> np.ndarray:
    c = np.clip(lin, 0.0, 1.0)
    return np.where(c <= 0.0031308, c * 12.92, 1.055 * np.power(c, 1.0 / 2.4) - 0.055)


def _lab_f(t: np.ndarray) -> np.ndarray:
    return np.where(t > _DELTA**3, np.cbrt(t), t / (3.0 * _DELTA**2) + 4.0 / 29.0)


def _lab_f_inv(f: np.ndarray) -> np.ndarray:
    return np.where(f > _DELTA, f**3, 3.0 * _DELTA**2 * (f - 4.0 / 29.0))


def srgb_to_lab(rgb: np.ndarray) -> np.ndarray:
    """sRGB 0-255 (..., 3) -> Lab float64 (..., 3), iluminante D65."""
    xyz = _srgb_to_linear(rgb) @ _M.T / _WHITE
    f = _lab_f(xyz)
    return np.stack(
        [116.0 * f[..., 1] - 16.0, 500.0 * (f[..., 0] - f[..., 1]), 200.0 * (f[..., 1] - f[..., 2])],
        axis=-1,
    )


def lab_to_srgb(lab: np.ndarray) -> np.ndarray:
    """Lab (..., 3) -> sRGB uint8 (..., 3); cores fora da gama são recortadas."""
    lab = np.asarray(lab, dtype=np.float64)
    fy = (lab[..., 0] + 16.0) / 116.0
    fx = fy + lab[..., 1] / 500.0
    fz = fy - lab[..., 2] / 200.0
    xyz = _lab_f_inv(np.stack([fx, fy, fz], axis=-1)) * _WHITE
    srgb = _linear_to_srgb(xyz @ _M_INV.T)
    return np.clip(np.rint(srgb * 255.0), 0, 255).astype(np.uint8)


def lightness(rgb: np.ndarray) -> np.ndarray:
    """L* (0-100) de cores sRGB 0-255 (..., 3)."""
    return srgb_to_lab(rgb)[..., 0]


def delta_e76(a, b) -> np.ndarray:
    """CIE76: distância euclidiana entre cores Lab (com broadcast)."""
    d = np.asarray(a, dtype=np.float64) - np.asarray(b, dtype=np.float64)
    return np.sqrt((d * d).sum(axis=-1))


def delta_e2000(a, b) -> np.ndarray:
    """CIEDE2000 (Sharma, Wu, Dalal 2005) entre cores Lab, kL = kC = kH = 1."""
    a = np.asarray(a, dtype=np.float64)
    b = np.asarray(b, dtype=np.float64)
    l1, a1, b1 = a[..., 0], a[..., 1], a[..., 2]
    l2, a2, b2 = b[..., 0], b[..., 1], b[..., 2]

    c_bar = (np.hypot(a1, b1) + np.hypot(a2, b2)) / 2.0
    g = 0.5 * (1.0 - np.sqrt(c_bar**7 / (c_bar**7 + 25.0**7)))
    a1p, a2p = (1.0 + g) * a1, (1.0 + g) * a2
    c1p, c2p = np.hypot(a1p, b1), np.hypot(a2p, b2)
    h1p = np.degrees(np.arctan2(b1, a1p)) % 360.0
    h2p = np.degrees(np.arctan2(b2, a2p)) % 360.0

    chroma_prod = c1p * c2p
    achromatic = chroma_prod == 0.0

    d_l = l2 - l1
    d_c = c2p - c1p
    dh = h2p - h1p
    dh = np.where(dh > 180.0, dh - 360.0, np.where(dh < -180.0, dh + 360.0, dh))
    dh = np.where(achromatic, 0.0, dh)
    d_h = 2.0 * np.sqrt(chroma_prod) * np.sin(np.radians(dh / 2.0))

    l_bar = (l1 + l2) / 2.0
    c_bar_p = (c1p + c2p) / 2.0
    h_sum = h1p + h2p
    h_bar = np.where(
        achromatic,
        h_sum,
        np.where(
            np.abs(h1p - h2p) <= 180.0,
            h_sum / 2.0,
            np.where(h_sum < 360.0, (h_sum + 360.0) / 2.0, (h_sum - 360.0) / 2.0),
        ),
    )

    t = (
        1.0
        - 0.17 * np.cos(np.radians(h_bar - 30.0))
        + 0.24 * np.cos(np.radians(2.0 * h_bar))
        + 0.32 * np.cos(np.radians(3.0 * h_bar + 6.0))
        - 0.20 * np.cos(np.radians(4.0 * h_bar - 63.0))
    )
    d_theta = 30.0 * np.exp(-(((h_bar - 275.0) / 25.0) ** 2))
    r_c = 2.0 * np.sqrt(c_bar_p**7 / (c_bar_p**7 + 25.0**7))
    s_l = 1.0 + 0.015 * (l_bar - 50.0) ** 2 / np.sqrt(20.0 + (l_bar - 50.0) ** 2)
    s_c = 1.0 + 0.045 * c_bar_p
    s_h = 1.0 + 0.015 * c_bar_p * t
    r_t = -np.sin(np.radians(2.0 * d_theta)) * r_c

    term_l = d_l / s_l
    term_c = d_c / s_c
    term_h = d_h / s_h
    return np.sqrt(term_l**2 + term_c**2 + term_h**2 + r_t * term_c * term_h)


def hex_to_rgb(s: str) -> tuple[int, int, int]:
    """`#RRGGBB` (maiúsculas ou minúsculas) -> (r, g, b) de ints."""
    if not isinstance(s, str) or _HEX_RE.fullmatch(s) is None:
        raise ValueError(f"cor hexadecimal inválida: {s!r} (esperado #RRGGBB)")
    return int(s[1:3], 16), int(s[3:5], 16), int(s[5:7], 16)


def rgb_to_hex(rgb) -> str:
    """(r, g, b) -> `#RRGGBB` maiúsculo."""
    channels = [int(c) for c in rgb]
    if len(channels) != 3 or not all(0 <= c <= 255 for c in channels):
        raise ValueError(f"RGB inválido: {tuple(channels)!r} (esperado 3 canais de 0 a 255)")
    return "#{:02X}{:02X}{:02X}".format(*channels)


def _relative_luminance(c) -> float:
    rgb = hex_to_rgb(c) if isinstance(c, str) else tuple(int(v) for v in c)
    lin = _srgb_to_linear(np.array(rgb))
    return float(lin @ _M[1])


def wcag_contrast(a: str | tuple, b: str | tuple) -> float:
    """Razão de contraste WCAG 2.x (1 a 21) entre duas cores (`#RRGGBB` ou (r, g, b))."""
    la, lb = _relative_luminance(a), _relative_luminance(b)
    hi, lo = max(la, lb), min(la, lb)
    return (hi + 0.05) / (lo + 0.05)
