# Bundled fonts

Static font files that `google_fonts` would otherwise download at runtime, so
the app and the tests work offline and a release Android build needs no
INTERNET permission. `google_fonts` finds them by file name
(`<Family>-<Weight>.ttf`); nothing in the code refers to these paths.

| File | Used for |
|---|---|
| `Fraunces-Bold.ttf` | dungeon names (`DelveText.display`) |
| `JetBrainsMono-Medium.ttf`, `JetBrainsMono-Bold.ttf` | numbers, seeds, map labels (`DelveText.mono`) |
| `Inter-Regular.ttf` | interface text: the theme's text styles carry no weight of their own, so `interTextTheme` resolves them all to Inter w400 |
| `Inter-SemiBold.ttf` | `DelveText.overline` |

Each file is byte-identical to the one `google_fonts` 6.3.3 fetches (sha256 and
length checked against its tables). To add a weight, take its hash and length
from `google_fonts/lib/src/google_fonts_parts/part_*.g.dart`, download
`https://fonts.gstatic.com/s/a/<sha256>.ttf`, verify both, and save it under
the `<Family>-<Weight>.ttf` name.

## Licenses

All three families are licensed under the SIL Open Font License 1.1
(https://openfontlicense.org), which allows bundling and redistribution.

- Fraunces: Copyright 2020 The Fraunces Project Authors (github.com/undercasetype/Fraunces)
- Inter: Copyright 2020 The Inter Project Authors (https://github.com/rsms/inter)
- JetBrains Mono: Copyright 2020 The JetBrains Mono Project Authors (https://github.com/JetBrains/JetBrainsMono)

The copyright lines are read from each font file's own name table. Keep this
file with the fonts when redistributing them.

The README's SOFT-axis Fraunces (variable font plus `fontVariations`) is a
separate piece of work and is not bundled here.
