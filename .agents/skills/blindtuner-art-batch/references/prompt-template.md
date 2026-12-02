# Modelo de prompt (escrever em inglês)

Anexe sempre: a imagem de estilo, a folha de turnaround do Arthur e, se existir, `palette_swatch.png` (gerada pela ferramenta). Peça PNG se o modelo oferecer. Resolução 2K (K maiúsculo).

## Esqueleto

```text
Generate one image. Resolution: 2K. Aspect ratio: <16:9 | 4:3 | 1:1>. Format: PNG.

Subject: <ONE subject, described precisely>. Exactly one subject, centered, with at
least 15% empty margin on every side.

Background: perfectly flat solid #FF00FF magenta, edge to edge. No floor, no ground,
no cast shadow, no gradient, no vignette, no text, no UI, no watermark.

Style: pixel art made of uniform square pixel blocks, all the same size. No
antialiasing, no gradients, no blur, no mixed pixel sizes. 1-block near-black outline
(#1A120C). Stepped shading with 2-3 flat tones per material. Neutral, even lighting.

Projection: <true 2:1 isometric (26.57 degrees), NOT 30-degree isometric | as in the
attached turnaround sheet>.

References: match the attached style reference and the attached Arthur turnaround
sheet (same character, clothes, palette and pixel grid). Introduce no new colors.
```

Para móveis e adereços use a projeção "true 2:1 isometric (26.57 degrees), NOT 30-degree isometric". Um objeto por imagem (poltrona, cômoda, rádio, espelho de chão, cabideiro, guarda-roupa, cama de solteiro com colcha de retalhos, manta dobrada).

## Arthur, vista NE (3/4 de costas)

```text
Generate one image. Resolution: 2K. Aspect ratio: 16:9. Format: PNG.
Same character and clothes as the attached Arthur turnaround sheet; same pixel grid
(blocks of about 11.5 px). The top of the beret is at the same height as in the other
views (about y = 246 px) and the soles sit on the same baseline. Flat solid #FF00FF
magenta background, 1-block near-black outline. Head seen from behind, turned
up-right, white hair at the nape and the right ear visible. The beret brim is visible
on the right edge of the silhouette (2 to 4 blocks wide). Show the center back seam
and the vent of the coat. Right hand holds the cane on the viewer's right side, tip
on the ground in front and to the right. No new colors. One figure, centered.
```

## Arthur, vista N (de costas)

```text
Same request as the NE view, but seen exactly from behind (north). The beret brim must
still be visible on the right edge of the silhouette (2 to 4 blocks wide): the style
guide requires the directional brim even from behind. Center back seam and coat vent
visible, cane in the right hand on the viewer's right side. No new colors. One figure,
centered.
```
