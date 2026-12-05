# Studio translations

Each `<code>.json` is `{ "key": "text" }`. Set `"locale": "<code>"` in
`studio_prefs.json` to select a bundled catalog. To override bundled text or add another
language, put `<code>.json` in `~/.zarvan/locales/`; those entries take precedence. A key
left out by both catalogs shows in English.

- `fa.json` — Persian (فارسی). Covers the Home shell, Settings, documentation chrome,
  project, level, graph, code, palette and inspector screens. Untranslated text remains in English.

`test/locales_test.dart` checks that every catalog only uses keys the studio really has.
