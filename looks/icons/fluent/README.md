# Fluent System Icons

Microsoft's icons (MIT, `LICENSE` here), from https://github.com/microsoft/fluentui-system-icons at commit
`acc9fdaa5aa29883ff9acf9b5c944c18d2eb7331`. The Skylight look shows them for its actions, settings pages, toolbar,
menu rows and quick settings. The two fonts are upstream's icon fonts cut down to the icons named in `names.txt`,
the filled font's glyphs moved to the regular font's code points.

A look's file writes an icon as a sign: `@f6a8` is the regular glyph, filled where the key is the chosen one;
`@f6a8!` is filled at rest too. `codes.txt` names each code. To add an icon, add its `name_size` to `names.txt`,
run `fetch.sh` and take its code from `codes.txt`.
