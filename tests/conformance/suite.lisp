(in-package #:unicode-protocol/conformance)

;;; Shared smoke — backends set *TEST-BACKEND-MAKER* then
;;; (rove:run (asdf:find-system "unicode-protocol/conformance")).

(defun %s (&rest cps)
  (map 'string #'code-char cps))

(deftest capabilities-nonempty
  (with-test-backend (backend)
    (ok (consp (backend-capabilities backend)))
    (ok (every #'keywordp (backend-capabilities backend)))))

(deftest backend-registered-with-a-tier
  ;; 0.2.0: loading a backend registers it; it names its tier (cl-stack#932).
  (with-test-backend (backend)
    (ok (member (backend-tier backend) *unicode-backend-tier-order*)
        "tier is one of *unicode-backend-tier-order*")
    (ok (find (class-of backend) (unicode-backends) :key #'class-of)
        "the backend's class is registered")
    (ok (backend-available-p backend) "available where the suite runs")))

(deftest properties-ascii
  (capability-or-skip :properties
    (ok (eq (general-category #\A) :lu))
    (ok (eq (general-category #\a) :ll))
    (ok (eq (general-category #\1) :nd))
    (ok (alphabetic-p #\A))
    (ok (not (alphabetic-p #\1)))
    (ok (uppercase-p #\A))
    (ok (lowercase-p #\a))
    (ok (whitespace-p #\Space))
    (ok (= (numeric-value #\5) 5))))

(deftest script-latin
  (capability-or-skip :script
    (ok (eq (script #\A) :latin))))

(deftest char-name-latin-a
  (capability-or-skip :char-name
    (ok (search "LATIN CAPITAL LETTER A" (unicode-name #\A)))
    (ok (= (lookup-name "LATIN CAPITAL LETTER A") #x0041))))

(deftest normalize-nfc-nfd
  (capability-or-skip :normalize
    (let* ((decomp (%s #x65 #x301))
           (comp (string (code-char #x00E9))))
      (ok (string= (normalize decomp :form :nfc) comp))
      (ok (string= (normalize comp :form :nfd) decomp))
      (ok (normalized-p comp :form :nfc)))))

(deftest normalize-nfkc-ligature
  (capability-or-skip :normalize
    (ok (string= (normalize (string (code-char #xFB01)) :form :nfkc) "fi"))))

(deftest casefold-strasse
  (capability-or-skip :casefold
    (ok (string= (casefold "ß") "ss"))
    (ok (string= (casefold "Straße") "strasse"))
    (ok (string= (downcase "AbC") "abc"))
    (ok (string= (upcase "AbC") "ABC"))))

(deftest idna-bucher
  (capability-or-skip :idna
    (ok (string= (idna-name-to-ascii "bücher.de") "xn--bcher-kva.de"))
    (ok (string= (idna-name-to-unicode "xn--bcher-kva.de") "bücher.de"))))

(deftest idna-opt-in-checks
  (capability-or-skip :idna
    (flet ((check (label option)
             (dolist (convert (list #'idna-name-to-ascii #'idna-label-to-ascii
                                    #'idna-name-to-unicode #'idna-label-to-unicode))
               (ok (stringp (funcall convert label)))
               (ok (signals (funcall convert label :options (list option))
                            'unicode-idna-error)
                   (symbol-name option)))))
      (check "a_b" :std3)
      (check (format nil "~Ca" (code-char #x05D0)) :check-bidi)
      (check (format nil "a~Cb" (code-char #x200D)) :check-contextj))))

;;; Contracts stated in the docstrings (egao1980/unicode-protocol#11).

(deftest idna-map-contract
  ;; IDNA-MAP: disallowed code points and, with :STD3, non-LDH ASCII signal.
  (capability-or-skip :idna
    (ok (signals (idna-map "a/b" :std3 t) 'unicode-idna-error) "std3: a/b signals")
    (ok (signals (idna-map (string (code-char #x2488))) 'unicode-idna-error)
        "disallowed U+2488 signals")
    (ok (equal "a/b" (idna-map "a/b")) "without std3 a/b is kept")
    (ok (equal "a.b" (idna-map "A.b")) "mapped: A -> a")))

(deftest property-value-spelling
  (capability-or-skip :properties
    (ok (eq :basic-latin (unicode-block #\A)) "Block: long alias, hyphenated")
    (ok (eq :single-quote (int-property #x27 :word-break)) "Word_Break: Single_Quote")
    (ok (eq :midnumlet (int-property #x2019 :word-break)) "Word_Break: MidNumLet")
    (ok (eq :lu (general-category #\A)) "General_Category: short alias")
    (ok (eq :l (bidi-class #\A)) "Bidi_Class: short alias")
    (ok (eq :na (east-asian-width #\A)) "East_Asian_Width: short alias")))

(deftest joining-type-values
  ;; DerivedJoiningType.txt: one code point of each value, and the default
  (capability-or-skip :joining-type
    (loop for (code-point value) in '((#xA872 :l)   ; PHAGS-PA SUPERFIXED LETTER RA
                                      (#x0628 :d)   ; ARABIC LETTER BEH
                                      (#x0627 :r)   ; ARABIC LETTER ALEF
                                      (#x0640 :c)   ; ARABIC TATWEEL
                                      (#x064B :t)   ; ARABIC FATHATAN
                                      (#x200D :c)   ; ZERO WIDTH JOINER
                                      (#x200C :u)   ; ZERO WIDTH NON-JOINER
                                      (#x0041 :u)
                                      (#x0378 :u))  ; unassigned
          do (ok (eq value (joining-type code-point)) (format nil "U+~4,'0X ~(~A~)" code-point value))
             (ok (eq value (int-property code-point :joining-type))))))

(deftest script-value-spelling
  (capability-or-skip :script
    (ok (eq :canadian-aboriginal (script #x1400)) "Script: long alias, hyphenated")))

(deftest unknown-property-signals-unsupported
  (capability-or-skip :properties
    (flet ((unsupported-p (thunk)
             (handler-case (progn (funcall thunk) nil)
               (unicode-unsupported (c) (eq :properties (unicode-error-capability c)))
               (error () nil))))
      (ok (unsupported-p (lambda () (binary-property-p #\A :no-such-property)))
          "binary-property-p: unknown property -> unicode-unsupported :properties")
      (ok (unsupported-p (lambda () (int-property #\A :no-such-property)))
          "int-property: unknown property -> unicode-unsupported :properties"))))

(deftest simple-case-mappings
  ;; UnicodeData.txt simple mappings; CaseFolding.txt status C + S.
  (capability-or-skip :casefold
    (ok (= #x69 (simple-downcase #x130)) "simple-downcase U+0130")
    (ok (= #x1F88 (simple-upcase #x1F80)) "simple-upcase U+1F80")
    (ok (= #xDF (simple-casefold #x1E9E)) "simple-casefold U+1E9E -> U+00DF (S)")
    (ok (= #xDF (simple-casefold #xDF)) "simple-casefold U+00DF stays (F only)")
    (ok (= #xFB00 (simple-casefold #xFB00)) "simple-casefold U+FB00 stays (F only)")))

(deftest casefold-cherokee
  (capability-or-skip :casefold
    (ok (string= (string (code-char #x13A0)) (casefold (string (code-char #x13A0)))))
    (ok (string= (string (code-char #x13A0)) (casefold (string (code-char #xAB70)))))))
