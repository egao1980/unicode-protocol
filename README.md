# unicode-protocol

Lispy **CLOS** Unicode for [cl-stack](https://github.com/egao1980/cl-stack) — ICU-shaped, not a cl-unicode export mirror.

| System | Nick | Role |
|--------|------|------|
| `unicode-protocol` | `stack-unicode` | Properties, Normalizer2, case, IDNA/UTS#46, BreakIterator, UnicodeSet |

**Not here:** MessageFormat / locales / collation / number·date format → [`i18n-protocol`](https://github.com/egao1980/i18n-protocol) + [`l10n-protocol`](https://github.com/egao1980/l10n-protocol). Octets↔string stays **Babel** ([text-unicode](https://github.com/egao1980/cl-stack/blob/main/docs/capabilities/text-unicode.md)).

## Shape

| ICU | This protocol |
|-----|----------------|
| `u_hasBinaryProperty` / `UCharacter.hasBinaryProperty` | `binary-property-p` / `alphabetic-p` … |
| `u_getIntPropertyValue` | `int-property` / `general-category` / `script` |
| `Normalizer2` | `normalize` / `normalized-p` / `quick-check` (`:nfc`…`:nfkc-casefold`) |
| `u_strFoldCase` (root) | `casefold` / `downcase` / `upcase` / `titlecase` |
| `IDNA` / UTS #46 | `idna-name-to-ascii` / `idna-map` … |
| `BreakIterator` | `make-break-iterator` / `map-breaks` |
| `UnicodeSet` | `make-unicode-set` / `uset-contains-p` / `uset-span` |

```lisp
(asdf:load-system "unicode-backend-icu")   ; forthcoming
(stack-unicode:normalize "é" :form :nfc)
(stack-unicode:alphabetic-p #\A)
(stack-unicode:idna-name-to-ascii "bücher.de")
```

Backends (planned): `unicode-backend-icu` (ICU4C overlays), `unicode-backend-cl-unicode`, `unicode-backend-sbcl`.

`cl-idna` will rearrange onto this protocol later.

## Contracts (0.1.3)

Stated in the docstrings; the shared suite `unicode-protocol/conformance` checks them (backends set `*test-backend-maker*` and run it).

- **`idna-map`:** UTS #46 Map step only (no normalization, no Punycode, no label checks). A disallowed code point signals `unicode-idna-error`; it is not kept for a later step. `:std3 t` also signals for ASCII outside `a-z A-Z 0-9 - .`. `(idna-map "a/b")` → `"a/b"`; `(idna-map "a/b" :std3 t)` and `(idna-map "⒈")` signal. `:transitional t` maps deviations (`ß` → `ss`).
- **Property names:** the long name from PropertyAliases.txt, downcased, `_` → `-` (`:white-space`, `:word-break`).
- **Property values:** General_Category, Bidi_Class and East_Asian_Width use the short alias (`:lu`, `:l`, `:na`); Canonical_Combining_Class is an integer; every other enumerated property uses the long alias from PropertyValueAliases.txt, downcased, `_` and space → `-`: `(unicode-block #\A)` → `:basic-latin`, `(script #x1400)` → `:canadian-aboriginal`, Word_Break of `'` → `:single-quote`.
- **Unknown properties:** `binary-property-p` / `int-property` on a property the backend cannot answer signal `unicode-unsupported` with capability `:properties`, never `nil` or an implementation error.
- **Simple case mappings:** `simple-casefold` is CaseFolding.txt status C + S only; with no such row the code point maps to itself (`#xDF` → `#xDF`, `#xFB00` → `#xFB00`, `#x1E9E` → `#xDF`).

## License

MIT
