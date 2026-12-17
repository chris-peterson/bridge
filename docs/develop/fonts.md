# Bundled fonts

Bridge ships two terminal fonts inside the app, so the settings page offers them
whether or not they're installed (BUILD-07). JetBrains Mono is Bridge's default
font ([why](decisions.md?id=jetbrains-mono-is-the-default-font)). The files live in
[`fonts/`](https://github.com/chris-peterson/bridge/tree/main/fonts), one folder per
family with its license. `scripts/bundle.sh` copies the folder into
`Contents/Resources/Fonts`, and the app's `ATSApplicationFontsPath` registers the
fonts for Bridge alone, so nothing else on the Mac sees them. Why these two, and
why only these, is in [the decision](decisions.md?id=jetbrains-mono-and-fira-code-ship-in-the-app).

| Family | Version | Faces | Size in the app | License |
|:---|:---|:---|---:|:---|
| [JetBrains Mono](#jetbrains-mono) | 2.304 | Regular, Bold, Italic, Bold Italic | 1,082 KB | SIL OFL 1.1 |
| [Fira Code](#fira-code) | 6.2 | Regular, Bold | 595 KB | SIL OFL 1.1 |

Together they add about 1.7 MB to an app of about 83 MB, most of which is zellij.

## JetBrains Mono

- **Source:** [JetBrains/JetBrainsMono](https://github.com/JetBrains/JetBrainsMono),
  from the [v2.304 release](https://github.com/JetBrains/JetBrainsMono/releases/tag/v2.304)
  zip's `fonts/ttf` folder.
- **License:** SIL Open Font License 1.1, copyright 2020 The JetBrains Mono Project
  Authors, in [`fonts/JetBrainsMono/OFL.txt`](https://github.com/chris-peterson/bridge/blob/main/fonts/JetBrainsMono/OFL.txt).
  It declares no Reserved Font Name.
- **PostScript name for `config.kdl`:** `JetBrainsMono-Regular`.

| File | Size |
|:---|---:|
| `JetBrainsMono-Regular.ttf` | 274 KB |
| `JetBrainsMono-Bold.ttf` | 278 KB |
| `JetBrainsMono-Italic.ttf` | 277 KB |
| `JetBrainsMono-BoldItalic.ttf` | 280 KB |

The release also has Thin through ExtraBold weights and an `NL` cut without
ligatures. A terminal draws only regular and bold, upright and italic, so the rest
stay out.

## Fira Code

- **Source:** [tonsky/FiraCode](https://github.com/tonsky/FiraCode), from the
  [6.2 release](https://github.com/tonsky/FiraCode/releases/tag/6.2) zip's `ttf`
  folder; the license is the repository's
  [`LICENSE`](https://github.com/tonsky/FiraCode/blob/6.2/LICENSE) at that tag.
- **License:** SIL Open Font License 1.1, copyright 2014 The Fira Code Project
  Authors, in [`fonts/FiraCode/OFL.txt`](https://github.com/chris-peterson/bridge/blob/main/fonts/FiraCode/OFL.txt).
  It declares no Reserved Font Name.
- **PostScript name for `config.kdl`:** `FiraCode-Regular`.

| File | Size |
|:---|---:|
| `FiraCode-Regular.ttf` | 290 KB |
| `FiraCode-Bold.ttf` | 319 KB |

Fira Code has no italic; macOS slants the regular face where the terminal asks for
one. The release's Light, Medium, SemiBold, and Retina weights stay out.

## Ligatures

Both fonts join sequences like `->` and `!=` into one glyph through OpenType's
contextual alternates, and SwiftTerm draws them joined. The settings page's
Ligatures switch (SETTINGS-10) appears for any font that does this, found by
shaping a few such sequences rather than by the font's name. Turning it off
sets the font's descriptor to turn off common ligatures and contextual
alternates; the bold and italic faces SwiftTerm derives from it keep those
settings. That's why the bundled files are the regular cuts rather than the
`NL` (no ligatures) ones.

## What the license asks of Bridge

Both fonts are under the [SIL Open Font License 1.1](https://openfontlicense.org/open-font-license-official-text/),
which allows bundling a font with software, free or sold, on these terms:

- **Ship the license with the font.** Each family's `OFL.txt`, with its copyright
  line, sits beside its files in `fonts/` and is copied into the app with them.
- **Don't sell the font by itself.** Selling Bridge with the font inside is fine.
- **A changed font gets a new name.** Bridge ships the release files unchanged. If
  a font is ever subset or patched (a Nerd Font build, say), it must not be called
  by its original name, and the license still applies to the result.

## Adding or updating a font

1. Take the files from the family's own release, not a mirror, and only the faces
   a terminal draws: regular and bold, plus italics where the family has them.
2. Put them in `fonts/<Family>/` with the license file the release ships,
   named `OFL.txt` for an OFL font.
3. Add the family to the table and a section on this page, with its version,
   source, license, and each file's size; update BUILD-07 in `SPEC.md` and its
   row in `STATUS.md`.
4. Check it in Bridge Dev (`just dev`): the font shows in the settings page's
   font menu, and choosing it writes its PostScript name to `config.kdl`.
