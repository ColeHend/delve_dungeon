# Bundled fonts

Static font files that `google_fonts` would otherwise download at runtime, so
the app and the tests work offline and a release Android build needs no
INTERNET permission. `google_fonts` finds them by file name
(`<Family>-<Weight>.ttf`); nothing in the code refers to these paths.

| File | Used for |
|---|---|
| `Inter-Regular.ttf` | body text (`bodyLarge`, `bodyMedium`, `bodySmall`), inputs, tooltips, snack bars |
| `Inter-Medium.ttf` | the design's weight-500 row labels (modifier and grid rows) |
| `Inter-SemiBold.ttf` | titles, labels, chips, buttons, `DelveText.overline` |
| `Inter-Bold.ttf` | `FilledButton` text, the unused display slots of the text theme |
| `JetBrainsMono-Regular.ttf` | `DelveText.mono` default (map coordinates, seeds, ranges) |
| `JetBrainsMono-Medium.ttf`, `JetBrainsMono-SemiBold.ttf` | secondary numbers and effect labels |
| `JetBrainsMono-Bold.ttf` | big numbers, room labels on the map |

Fraunces is not here: the display type uses the variable font in
`assets/fonts/` (see the README there), which `google_fonts` cannot serve.

Each file is byte-identical to the one `google_fonts` 6.3.3 fetches (sha256 and
length checked against its tables). To add a weight, take its hash and length
from `google_fonts/lib/src/google_fonts_parts/part_*.g.dart`, download
`https://fonts.gstatic.com/s/a/<sha256>.ttf`, verify both, and save it under
the `<Family>-<Weight>.ttf` name.

| File | sha256 | Bytes |
|---|---|---|
| `Inter-Regular.ttf` | `ecdb53099b1a68cd24c6900ea5beeafec81bd3c8cb9d0f3c51b9986583ba3982` | 303384 |
| `Inter-Medium.ttf` | `492dec3bc33255f9d81bd5fb18704ad72f96f9b9318e4171bc9f9be9dd4bf44b` | 308288 |
| `Inter-SemiBold.ttf` | `d7ba633bab7f40576e539a7e934a1301d7618dceea59c743de477c2c493462fc` | 309376 |
| `Inter-Bold.ttf` | `b7e339223d56e8c4210c86f1ba87b3d43d6c47e03956ea56f0a7a938ae61b2a3` | 309732 |
| `JetBrainsMono-Regular.ttf` | `fc34426314d00825ccc768a0c4b1178fe704f04bd947882ef10c2b71b7e355e7` | 112148 |
| `JetBrainsMono-Medium.ttf` | `ba10286722bd7dc2274b817575046e39ee816d6ba1e2ace48e22bcd068576941` | 112180 |
| `JetBrainsMono-SemiBold.ttf` | `f833596d98e0e021dd43d993254658d0f32318f82f08afee0fc2e41c16ce9571` | 112136 |
| `JetBrainsMono-Bold.ttf` | `b43a7dfebfb8816fb3859f6a7932824f594e115538ccd3f1ebc0ffc231b0acab` | 112068 |

## Licenses

Both families are licensed under the SIL Open Font License 1.1
(https://openfontlicense.org), which allows bundling and redistribution.

- Inter: Copyright 2020 The Inter Project Authors (https://github.com/rsms/inter)
- JetBrains Mono: Copyright 2020 The JetBrains Mono Project Authors (https://github.com/JetBrains/JetBrainsMono)

The copyright lines are read from each font file's own name table. Keep this
file with the fonts when redistributing them.
