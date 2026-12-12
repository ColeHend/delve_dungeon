# Variable Fraunces

`Fraunces-Variable.ttf` is the variable Fraunces font, declared in
`pubspec.yaml` as the package font family `DelveFraunces`. `DelveText.display`
uses it with `fontVariations` for `wght`, `SOFT` 100 (the design's soft look)
and `opsz` set to the font size, which browsers do automatically and Flutter
does not. An app reaches it as `packages/delve_dungeon/DelveFraunces`;
`TextStyle(fontFamily: 'DelveFraunces', package: 'delve_dungeon')` does that.

- Source: https://github.com/google/fonts/raw/main/ofl/fraunces/Fraunces%5BSOFT%2CWONK%2Copsz%2Cwght%5D.ttf
  (`Fraunces[SOFT,WONK,opsz,wght].ttf`, downloaded 2026-12-12)
- sha256: `177ff6c0f14e5550a3c624247cd1189611d4eb65d000b14944c63d967958abbb`
- Size: 360440 bytes
- Axes (from its `fvar` table): `opsz` 9 to 144, `wght` 100 to 900
  (default 900), `SOFT` 0 to 100, `WONK` 0 to 1 (default 1). The design's
  CSS does not set `WONK`, so the code leaves it at the font's default.

## License

SIL Open Font License 1.1 (https://openfontlicense.org), which allows
bundling and redistribution. Copyright 2020 The Fraunces Project Authors
(github.com/undercasetype/Fraunces), as read from the font's name table. Keep
this file with the font when redistributing it.
