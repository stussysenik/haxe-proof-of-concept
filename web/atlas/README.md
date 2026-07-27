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
