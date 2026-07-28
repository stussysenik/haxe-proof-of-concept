# Prebaked MSDF atlas

`inter.png` + `inter.json` are a **prebaked** multi-channel signed-distance-field
atlas. They are committed on purpose: the PoC has a font *asset*, not a font
*pipeline*. Nothing in the repo generates them at build time.

- Face: **Inter Regular** — © The Inter Project Authors, SIL Open Font License 1.1
  (<https://github.com/rsms/inter>). The OFL permits redistributing derived
  bitmaps like this one.
- Charset: printable ASCII, `U+0020`–`U+007E` (95 glyphs).
- Bake: 42 px/em, MSDF, distance range 4, 2 px padding, 512×256 page.

Regenerate with (any machine with node):

```sh
node -e 'let s="";for(let c=32;c<127;c++)s+=String.fromCharCode(c);require("fs").writeFileSync("charset.txt",s)'
npx -y msdf-bmfont-xml@2.7.0 -f json -o inter.png -i charset.txt \
    -s 42 -r 4 -p 2 -t msdf -d 4 --pot --smart-size Inter-Regular.ttf
```

The generator's BMFont JSON is committed **verbatim** (minus the charset echo and
the unused kerning table). Normalising it to em lives in `BmfAtlas`, which is pure
and unit-tested on all three targets — so a re-bake shows up as a failing golden
metric in `tests/platform/AtlasTest.hx` rather than as silently shifted text.

## `inter-ascii.woff2` — the same face, for emitted pages

The atlas is how the *GPU* draws Inter; this is how a *browser* does. Emitted
pages inline it as a `data:` URI, because a page that names a font it does not
ship is measured with whatever the reading machine has installed — and then the
geometry the solver resolved is not the geometry the page has. It is the same
face, subset to the same 95 glyphs (5.8 KB):

```sh
npm pack @fontsource/inter@5.2.6            # Inter Regular, latin subset
pyftsubset inter-latin-400-normal.woff2 --unicodes=U+0020-007E --flavor=woff2 \
    --layout-features='' --no-hinting --desubroutinize --output-file=inter-ascii.woff2
```

94 of the 95 glyph advances agree with `inter.json` to 1e-6 em (only `5` differs,
by 0.015 em). Nothing enforces that by hand: if the two ever stop being the same
font, `scripts/fidelity.mjs` fails, because the browser stops agreeing with the
solver about how wide the text is.
