(in-package #:unicode-protocol)

;;; ICU BreakIterator — grapheme / word / line / sentence.

(defclass break-iterator ()
  ((kind :initarg :kind :reader break-kind
         :documentation "One of :grapheme :word :line :sentence.")
   (raw :initarg :raw :accessor break-raw :initform nil
        :documentation "Backend handle / state (e.g. ICU UBreakIterator + text buffer)."))
  (:documentation "Text boundary iterator (UAX #29 / ICU BreakIterator). Every position it
takes or answers is an index of the text as a Lisp string, 0 to its length,
whatever the backend works in."))

(defgeneric backend-break-kinds (backend)
  (:documentation "The kinds BACKEND's break iterators come in: a subset of
(:grapheme :word :line :sentence). MAKE-BREAK-ITERATOR refuses the others.
It matters only for a backend with the capability :BREAKS; the default is all
four.")
  (:method ((backend unicode-backend)) '(:grapheme :word :line :sentence)))

(defgeneric backend-make-break-iterator (backend kind &key locale)
  (:documentation "→ break-iterator. LOCALE reserved; locale-sensitive word/line may need l10n data."))

(defgeneric backend-break-set-text (backend iterator text)
  (:documentation "Bind TEXT, a string, into ITERATOR. The positions the other
BACKEND-BREAK- functions take and answer are indices of TEXT: a backend that
works in UTF-16 or UTF-8 converts them."))

(defgeneric backend-break-first (backend iterator))
(defgeneric backend-break-last (backend iterator))
(defgeneric backend-break-next (backend iterator))
(defgeneric backend-break-previous (backend iterator))
(defgeneric backend-break-current (backend iterator))
(defgeneric backend-break-following (backend iterator offset))
(defgeneric backend-break-preceding (backend iterator offset))
(defgeneric backend-break-is-boundary-p (backend iterator offset))

(defun make-break-iterator (kind &key locale (backend *unicode-backend*))
  "KIND ∈ (:grapheme :word :line :sentence). :grapheme = extended grapheme clusters.
Signals UNICODE-UNSUPPORTED when the backend lacks :BREAKS, or KIND is not one
of its BACKEND-BREAK-KINDS."
  (check-type kind (member :grapheme :word :line :sentence))
  (let ((backend (require-capability :breaks backend)))
    (unless (member kind (backend-break-kinds backend) :test #'eq)
      (error 'unicode-unsupported
             :capability :breaks
             :message (format nil "backend ~a has no ~s breaks" backend kind)))
    (backend-make-break-iterator backend kind :locale locale)))

(defun break-set-text (iterator text &key (backend *unicode-backend*))
  (backend-break-set-text (ensure-unicode-backend backend :breaks) iterator (string text))
  iterator)

(defun break-first (iterator &key (backend *unicode-backend*))
  (backend-break-first (ensure-unicode-backend backend :breaks) iterator))

(defun break-last (iterator &key (backend *unicode-backend*))
  (backend-break-last (ensure-unicode-backend backend :breaks) iterator))

(defun break-next (iterator &key (backend *unicode-backend*))
  (backend-break-next (ensure-unicode-backend backend :breaks) iterator))

(defun break-previous (iterator &key (backend *unicode-backend*))
  (backend-break-previous (ensure-unicode-backend backend :breaks) iterator))

(defun break-current (iterator &key (backend *unicode-backend*))
  (backend-break-current (ensure-unicode-backend backend :breaks) iterator))

(defun break-following (iterator offset &key (backend *unicode-backend*))
  (backend-break-following (ensure-unicode-backend backend :breaks) iterator offset))

(defun break-preceding (iterator offset &key (backend *unicode-backend*))
  (backend-break-preceding (ensure-unicode-backend backend :breaks) iterator offset))

(defun break-is-boundary-p (iterator offset &key (backend *unicode-backend*))
  (backend-break-is-boundary-p (ensure-unicode-backend backend :breaks) iterator offset))

(defun map-breaks (function text &key (kind :grapheme) locale (backend *unicode-backend*))
  "Call FUNCTION with (start end) for each break unit in TEXT. Returns NIL.
Start and end are bounding indices of TEXT, as SUBSEQ takes them; the units
follow each other and cover the whole of TEXT."
  (let* ((b (ensure-unicode-backend backend :breaks))
         (it (make-break-iterator kind :locale locale :backend b))
         (s (string text)))
    (break-set-text it s :backend b)
    (loop with start = (break-first it :backend b)
          for end = (break-next it :backend b)
          until (or (null end) (eql end -1) (>= end (length s)))
          do (funcall function start end)
             (setf start end)
          finally (when (and start (< start (length s)))
                    (funcall function start (length s))))
    nil))
