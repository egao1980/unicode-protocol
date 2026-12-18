(in-package #:unicode-protocol)

;;; ICU IDNA / UTS #46. Full ToASCII/ToUnicode lives here; cl-stack-idna will rearrange later.
;;; Options as keywords (not bitflags): :std3 :transitional :check-bidi :check-contextj …

(defgeneric backend-idna-name-to-ascii (backend name &key options)
  (:documentation "Domain → ACE (A-labels). OPTIONS = list of keywords."))

(defgeneric backend-idna-name-to-unicode (backend name &key options)
  (:documentation "ACE/domain → Unicode (U-labels)."))

(defgeneric backend-idna-label-to-ascii (backend label &key options)
  (:documentation "Single label → A-label."))

(defgeneric backend-idna-label-to-unicode (backend label &key options)
  (:documentation "Single label → U-label."))

(defgeneric backend-idna-map (backend string &key std3 transitional)
  (:documentation "UTS #46 mapping step only (no Punycode). Contract: see IDNA-MAP."))

(defun idna-name-to-ascii (name &key options (backend *unicode-backend*))
  "Convert NAME to ASCII. OPTIONS is a list of independent opt-in keywords.
:STD3 restricts ASCII characters, :CHECK-BIDI checks bidirectional text,
and :CHECK-CONTEXTJ validates joiner context. All three are off by default.
:TRANSITIONAL selects transitional mapping. :VERIFY-DNS-LENGTH checks
label and name lengths on conversion to ASCII."
  (backend-idna-name-to-ascii
   (require-capability :idna backend)
   (string name) :options options))

(defun idna-name-to-unicode (name &key options (backend *unicode-backend*))
  "Convert NAME to Unicode. See IDNA-NAME-TO-ASCII for the validation options."
  (backend-idna-name-to-unicode
   (require-capability :idna backend)
   (string name) :options options))

(defun idna-label-to-ascii (label &key options (backend *unicode-backend*))
  "Convert LABEL to ASCII using the options of IDNA-NAME-TO-ASCII."
  (backend-idna-label-to-ascii
   (require-capability :idna backend)
   (string label) :options options))

(defun idna-label-to-unicode (label &key options (backend *unicode-backend*))
  "Convert LABEL to Unicode using the options of IDNA-NAME-TO-UNICODE."
  (backend-idna-label-to-unicode
   (require-capability :idna backend)
   (string label) :options options))

(defun idna-map (string &key std3 transitional (backend *unicode-backend*))
  "UTS #46 mapping of STRING (UTS #46 section 4, step 1, Map) → the mapped
string. No normalization, no Punycode, no label checks (hyphens, Bidi,
CONTEXTJ).

- Mapped code points are replaced (A → a, U+FF21 → a); ignored ones dropped;
  valid ones kept. Deviations (ß, ς, ZWJ, ZWNJ) are kept, or mapped / dropped
  with TRANSITIONAL T (ß → ss).
- A disallowed code point signals UNICODE-IDNA-ERROR: (idna-map \"⒈\")
  (U+2488) signals. It is not kept in the result for a later step to reject.
- STD3 T also signals UNICODE-IDNA-ERROR for ASCII other than a-z, A-Z, 0-9,
  \"-\" and \".\" (UseSTD3ASCIIRules): (idna-map \"a/b\" :std3 t) signals,
  (idna-map \"a/b\") → \"a/b\".

The conformance suite (system unicode-protocol/conformance) checks these."
  (backend-idna-map
   (require-capability :idna backend)
   (string string) :std3 std3 :transitional transitional))
