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
(asdf:load-system "cl-stack-unicode")    ; protocol + the best backend for this Lisp
(stack-unicode:normalize "é" :form :nfc)
(stack-unicode:alphabetic-p #\A)
(stack-unicode:idna-name-to-ascii "bücher.de")
```

Backends, best first: `unicode-backend-icu` (ICU4C through cl-stack-icu; `unicode-backend-icu4j` on ABCL), `unicode-backend-sbcl`, `unicode-backend-cl-unicode`.

IDNA conversions use ICU defaults. STD3, bidirectional and joiner checks are opt-in. Pass `:options '(:std3 :check-bidi :check-contextj)` for all three, or select checks individually. Portable backend versions before 0.6.0 enabled them by default.

## Choosing a backend (0.2.0)

Several backends can be loaded at once. Loading one **registers** it; it does not take over. The protocol picks, the same way whatever the load order:

1. `*unicode-backend*`, when set (`use-unicode-backend`, `with-unicode-backend`, or a `:backend` argument). An explicit backend never falls through: a capability it lacks signals `unicode-unsupported`.
2. Otherwise (`*unicode-backend*` is `nil`, the default) the best **registered, available** backend that has the capability the call needs:
   - `*unicode-backend-preference*`: class names or instances, tried first, in order (empty by default);
   - then the tier, in `*unicode-backend-tier-order*` = `(:cl-stack :native :pure-lisp)`: a cl-stack backend (`unicode-backend-icu`, `unicode-backend-icu4j` on ABCL), then the implementation's own tables (`unicode-backend-sbcl`), then pure Lisp (`unicode-backend-cl-unicode`);
   - same tier: registered first wins.

```lisp
(stack-unicode:unicode-backends)              ; registered, best first
(stack-unicode:default-unicode-backend)       ; what a call without :backend uses
(stack-unicode:default-unicode-backend :idna) ; … for an IDNA call
(let ((stack-unicode:*unicode-backend-preference* '(unicode-backend-cl-unicode:cl-unicode-backend)))
  (stack-unicode:casefold "Straße"))          ; prefer one backend for a while
```

Backend authors: `(register-unicode-backend (make-instance 'my-backend))` at load, and methods on `backend-tier` (`:cl-stack`, `:native` or `:pure-lisp`; the default is `:pure-lisp`) and, when the backend can be loaded but not used here, `backend-available-p`. `unregister-unicode-backend` takes an instance or a class name. Re-registering a class replaces its entry.

Break iterators and Unicode sets: the calls after `make-break-iterator` / `make-unicode-set` choose by `:breaks` / `:uset`, so they reach the backend that made the object while the registry stays the same.

Consumers: depend on [`cl-stack-unicode`](https://github.com/egao1980/cl-stack-unicode), which brings the best backend this Lisp and platform have, instead of naming a backend.

## Contracts (0.1.3)

Stated in the docstrings; the shared suite `unicode-protocol/conformance` checks them (backends set `*test-backend-maker*` and run it).

- **`idna-map`:** UTS #46 Map step only (no normalization, no Punycode, no label checks). A disallowed code point signals `unicode-idna-error`; it is not kept for a later step. `:std3 t` also signals for ASCII outside `a-z A-Z 0-9 - .`. `(idna-map "a/b")` → `"a/b"`; `(idna-map "a/b" :std3 t)` and `(idna-map "⒈")` signal. `:transitional t` maps deviations (`ß` → `ss`).
- **Property names:** the long name from PropertyAliases.txt, downcased, `_` → `-` (`:white-space`, `:word-break`).
- **Property values:** General_Category, Bidi_Class, East_Asian_Width and Joining_Type use the short alias (`:lu`, `:l`, `:na`, `:d`); Canonical_Combining_Class is an integer; every other enumerated property uses the long alias from PropertyValueAliases.txt, downcased, `_` and space → `-`: `(unicode-block #\A)` → `:basic-latin`, `(script #x1400)` → `:canadian-aboriginal`, Word_Break of `'` → `:single-quote`.
- **Unknown properties:** `binary-property-p` / `int-property` on a property the backend cannot answer signal `unicode-unsupported` with capability `:properties`, never `nil` or an implementation error.
- **Joining_Type (0.3.0):** `(joining-type #x628)` → `:d`, also `(int-property cp :joining-type)`; `:l :d :r :c :t`, else `:u`. It has its own capability, `:joining-type`: a backend without the data (`unicode-backend-sbcl`) is passed over for one that has it.
- **Simple case mappings:** `simple-casefold` is CaseFolding.txt status C + S only; with no such row the code point maps to itself (`#xDF` → `#xDF`, `#xFB00` → `#xFB00`, `#x1E9E` → `#xDF`).

## Positions (0.2.2)

Every position is an **index of the Lisp string**, as `char` and `subseq` take it: the `start` and `end` of `map-breaks`, what the break iterator takes and answers, `:start` / `:end` and the answer of `uset-span` / `uset-span-back`. A backend whose library counts UTF-16 or UTF-8 units converts. The units of `map-breaks` cover the whole text.

```lisp
(stack-unicode:map-breaks (lambda (start end) (print (list start end))) "a😀bc")
;; (0 1) (1 2) (2 3) (3 4)
```

An index counts characters of the implementation. Where a character is a code point (SBCL), `😀` is one index, as above. Where strings are UTF-16 (ABCL), it is a surrogate pair and takes two: `(0 1) (1 3) (3 4) (4 5)`. `(subseq text start end)` is the unit on both. The shared suite states its cases by the length of each piece, so it holds on both; this version's own run was on SBCL.

## Break kinds (0.4.0)

`:breaks` is four kinds: `:grapheme` and `:word` (UAX #29), `:sentence`, `:line` (UAX #14). `(backend-break-kinds backend)` lists the ones a backend has; the default is all four. `make-break-iterator` and `map-breaks` signal `unicode-unsupported` with capability `:breaks` for another kind. `unicode-backend-cl-unicode` has `:grapheme` and `:word`.

## License

MIT
