extends RefCounted
## As cores das peças do HUD da partida desenhadas em código, as mesmas do tema
## (tools/build_ui_theme.gd). De dia, papel e tinta; nos Atos II e III, papel noturno.
## Sem class_name (usar por preload).

const PAPER := Color("#f5efe4")
const PAPER_PRESSED := Color("#e6dbc8")
const INK := Color("#1a120c")
const NIGHT := Color("#241c16")
const NIGHT_PRESSED := Color("#3a2d23")
## Contorno secundário no papel noturno.
const SOFT_PAPER := Color("#cfc4b2")
const AMBER := Color("#ffd27a")
