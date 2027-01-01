(in-package #:unicode-protocol/conformance)

;;; Positions are indices into the Lisp string, whatever the backend works in,
;;; and the units cover the whole string (egao1980/unicode-protocol#17).
;;; Expected positions come from the lengths of the pieces, so the cases hold on
;;; a Lisp whose strings are UTF-16 (a piece is longer there) as well.

(defun %text (code-points)
  "CODE-POINTS as a string of this Lisp: a surrogate pair for a code point above
CHAR-CODE-LIMIT."
  (coerce (loop for cp in code-points
                if (< cp char-code-limit)
                  collect (code-char cp)
                else
                  collect (code-char (+ #xD800 (ash (- cp #x10000) -10)))
                  and collect (code-char (+ #xDC00 (logand (- cp #x10000) #x3FF))))
          'string))

(defun %join (pieces)
  (%text (apply #'append pieces)))

(defun %boundaries (pieces)
  "0 and the end of each piece, as string indices."
  (loop for piece in (cons '() pieces)
        sum (length (%text piece)) into end
        collect end))

(defun %units (pieces)
  (let ((boundaries (%boundaries pieces)))
    (mapcar #'list boundaries (rest boundaries))))

(defun %map-units (text kind)
  (let ((units '()))
    (map-breaks (lambda (start end) (push (list start end) units)) text :kind kind)
    (nreverse units)))

(defun %walk (step)
  "What the function STEP answers until it answers no position."
  (loop for position = (funcall step)
        while (and position (not (minusp position)))
        collect position))

(deftest-parametrize breaks-are-string-indices
    ((kind pieces) :ids ("grapheme-emoji" "grapheme-two-emoji" "grapheme-only-emoji"
                         "grapheme-empty" "grapheme-combining" "grapheme-astral-mark"
                         "grapheme-zwj-family" "grapheme-skin-tone" "grapheme-flags"
                         "grapheme-odd-flag" "grapheme-crlf" "grapheme-nul"
                         "word-emoji" "word-astral-letters" "line-astral"
                         "sentence-astral")
     (:grapheme '((#x61) (#x1F600) (#x62) (#x63)))
     (:grapheme '((#x1F600) (#x1F600) (#x7A)))
     (:grapheme '((#x1F600)))
     (:grapheme '())
     (:grapheme '((#x1F600) (#x65 #x301) (#x62)))
     (:grapheme '((#x1D157 #x1D165) (#x62) (#x63)))
     (:grapheme '((#x61) (#x1F468 #x200D #x1F469 #x200D #x1F467) (#x62) (#x63)))
     (:grapheme '((#x1F44D #x1F3FD) (#x62)))
     (:grapheme '((#x1F1E9 #x1F1EA) (#x1F1EB #x1F1F7) (#x7A)))
     (:grapheme '((#x1F1E9 #x1F1EA) (#x1F1EB) (#x7A)))
     (:grapheme '((#x1F600) (#xD #xA) (#x62)))
     (:grapheme '((#x61) (#x0) (#x1F600) (#x62)))
     (:word '((#x1F600) (#x20) (#x61 #x62) (#x20) (#x1F600) (#x63 #x64)))
     (:word '((#x10428 #x10429) (#x20) (#x61 #x62)))
     (:line '((#x10428 #x10429 #x20) (#x1F600 #x20) (#x62 #x63)))
     (:sentence '((#x1F600 #x2E #x20) (#x41 #x62 #x2E #x20) (#x43 #x1F600))))
  (capability-or-skip :breaks
    (if (member kind (backend-break-kinds backend))
        (ok (equal (%units pieces) (%map-units (%join pieces) kind)))
        (skip (format nil "backend has no ~s breaks" kind)))))

(deftest missing-break-kinds-signal-unsupported
  (capability-or-skip :breaks
    (let ((missing (set-difference '(:grapheme :word :line :sentence)
                                   (backend-break-kinds backend))))
      (if missing
          (dolist (kind missing)
            (ok (eq :breaks (handler-case (make-break-iterator kind)
                              (unicode-unsupported (condition)
                                (unicode-error-capability condition))))
                (format nil "~s" kind)))
          (skip "backend has every kind")))))

(deftest breaks-cover-a-lone-surrogate
  (capability-or-skip :breaks
    (if (code-char #xD800)
        (let ((pieces '((#x61) (#xD800) (#x1F600) (#x62))))
          (ok (equal (%units pieces) (%map-units (%join pieces) :grapheme))))
        (skip "this Lisp has no surrogate characters"))))

(deftest break-iterator-positions
  (capability-or-skip :breaks
    (let* ((pieces '((#x61) (#x1F468 #x200D #x1F469) (#x1F1E9 #x1F1EA) (#x62) (#x1F600)))
           (text (%join pieces))
           (boundaries (%boundaries pieces))
           (it (make-break-iterator :grapheme)))
      (break-set-text it text)
      (ok (eql 0 (break-first it)))
      (ok (equal (rest boundaries) (%walk (lambda () (break-next it)))))
      (ok (eql (length text) (break-last it)))
      (ok (eql (length text) (break-current it)))
      (ok (equal (rest (reverse boundaries)) (%walk (lambda () (break-previous it)))))
      (ok (loop for index from 0 to (length text)
                always (eq (and (member index boundaries) t)
                           (and (break-is-boundary-p it index) t))))
      (ok (loop for index from 0 below (length text)
                always (eql (find index boundaries :test #'<) (break-following it index))))
      (ok (loop for index from 1 to (length text)
                always (eql (find index boundaries :test #'> :from-end t)
                            (break-preceding it index)))))))

(deftest break-iterator-takes-a-new-text
  (capability-or-skip :breaks
    (let ((it (make-break-iterator :grapheme)))
      (break-set-text it (%text '(#x1F600 #x61)))
      (break-last it)
      (break-set-text it "xyz")
      (ok (eql 0 (break-first it)))
      (ok (equal '(1 2 3) (%walk (lambda () (break-next it))))))))

(deftest uset-span-positions
  (capability-or-skip :uset
    (let* ((set (make-unicode-set))
           (emoji (length (%text '(#x1F600))))
           (head (%text '(#x1F600 #x61 #x62)))
           (tail (%text '(#x62 #x1F600 #x61))))
      (uset-add set #x1F600)
      (uset-add set #x61)
      (testing "uset-span answers the end of the span"
        (ok (eql (1+ emoji) (uset-span set head)))
        (ok (eql (length tail) (uset-span set tail :start 1)))
        (ok (eql 1 (uset-span set tail :start 1 :end 1)))
        (ok (eql 2 (uset-span set "aaaa" :end 2)))
        (ok (eql 1 (uset-span set tail :contained nil)))
        (ok (eql 0 (uset-span set ""))))
      (testing "uset-span-back answers the start of the span"
        (ok (eql 1 (uset-span-back set tail)))
        (ok (eql (+ 2 emoji) (uset-span-back set head)))
        (ok (eql 0 (uset-span-back set head :end (1+ emoji))))
        (ok (eql emoji (uset-span-back set head :start emoji :end (1+ emoji))))
        (ok (eql (1+ emoji) (uset-span-back set head :contained nil)))))))

(deftest string-operations-keep-the-whole-text
  (capability-or-skip :normalize
    (ok (string= (%text '(#x1F600 #xE9 #x1F600 #x62))
                 (normalize (%text '(#x1F600 #x65 #x301 #x1F600 #x62)) :form :nfc)))
    (ok (string= (%text '(#x61 #x0 #x62)) (normalize (%text '(#x61 #x0 #x62)) :form :nfc))))
  (capability-or-skip :casefold
    (ok (string= (%text '(#x53 #x53 #x1F600 #x10400 #x42))
                 (upcase (%text '(#xDF #x1F600 #x10428 #x62)))))
    (ok (string= (%text '(#x41 #x0 #x42)) (upcase (%text '(#x61 #x0 #x62)))))
    (ok (string= (%text '(#x61 #x0 #x10428)) (downcase (%text '(#x41 #x0 #x10400)))))))
