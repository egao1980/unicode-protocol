(in-package #:unicode-protocol)

;;; Backend swap — same shape as json-protocol / crypto-protocol.
;;; Capabilities mirror ICU modules backends may only partially implement.

(defclass unicode-backend () ()
  (:documentation "Base class for unicode-protocol backends (cl-unicode, sb-unicode, ICU4C, …)."))

(defvar *unicode-backend* nil
  "The backend set explicitly (USE-UNICODE-BACKEND, WITH-UNICODE-BACKEND), or
NIL (the default): each call then uses the best registered backend that has
the capability it needs (DEFAULT-UNICODE-BACKEND).")

(defgeneric backend-capabilities (backend)
  (:documentation "List of capability keywords this backend implements.
Known keywords:
  :properties :normalize :casefold :idna :breaks :uset
  :nfkc-casefold :script :emoji :char-name :joining-type
Partial backends (e.g. sb-unicode) omit :idna and :joining-type.")
  (:method ((backend unicode-backend)) '()))

;;; Registry. Loading a backend registers it; the protocol picks, the same
;;; way whatever the load order: *UNICODE-BACKEND-PREFERENCE*, then the tier
;;; in *UNICODE-BACKEND-TIER-ORDER*, then registration order (cl-stack#932).

(defvar *unicode-backend-tier-order* '(:cl-stack :native :pure-lisp)
  "Tiers, best first: a cl-stack backend (ICU4C through cl-stack-icu, ICU4J on
ABCL), then the implementation's own tables, then pure Lisp.")

(defvar *unicode-backend-preference* '()
  "Backend class names or instances tried first, in order, before the tiers.")

(defgeneric backend-tier (backend)
  (:documentation "One of *UNICODE-BACKEND-TIER-ORDER*: :CL-STACK, :NATIVE or
:PURE-LISP (the default).")
  (:method ((backend unicode-backend)) :pure-lisp))

(defgeneric backend-available-p (backend)
  (:documentation "True when BACKEND can answer in this image (default T). A
backend loaded on a Lisp or platform it does not serve returns NIL and is
never chosen by default.")
  (:method ((backend unicode-backend)) t))

(defvar *registered-backends* '()
  "Registered backends, oldest first. Replaced, never modified in place.")

(defvar *default-cache* '()
  "((capability preference . backend) …); emptied when the registry changes.")

(defun register-unicode-backend (backend)
  "Make BACKEND a candidate for the default choice. Replaces a registered
backend of the same class (a reload), keeping its place. Returns BACKEND."
  (check-type backend unicode-backend)
  (let* ((old *registered-backends*)
         (pos (position (class-of backend) old :key #'class-of)))
    (setf *registered-backends*
          (if pos
              (let ((new (copy-list old))) (setf (nth pos new) backend) new)
              (append old (list backend)))
          *default-cache* '()))
  backend)

(defun unregister-unicode-backend (backend-or-class)
  "Remove a registered backend: an instance, or every backend of a class (a
class name or class)."
  (let ((test (etypecase backend-or-class
                (unicode-backend (lambda (b) (eq b backend-or-class)))
                (symbol (lambda (b) (typep b backend-or-class)))
                (class (lambda (b) (typep b backend-or-class))))))
    (setf *registered-backends* (remove-if test *registered-backends*)
          *default-cache* '())
    (values)))

(defun %preference-rank (backend)
  (or (position-if (lambda (p) (if (symbolp p) (typep backend p) (eq p backend)))
                   *unicode-backend-preference*)
      most-positive-fixnum))

(defun %tier-rank (backend)
  (or (position (backend-tier backend) *unicode-backend-tier-order*)
      (length *unicode-backend-tier-order*)))

(defun unicode-backends ()
  "Registered backends in the order the default choice tries them: available
ones first, then by preference, tier and registration order."
  (let ((ranked (loop for b in *registered-backends*
                      for i from 0
                      collect (list b (if (backend-available-p b) 0 1)
                                    (%preference-rank b) (%tier-rank b) i))))
    (mapcar #'first
            (sort ranked (lambda (x y)
                           (loop for a in (rest x) for b in (rest y)
                                 unless (= a b) return (< a b)))))))

(defun default-unicode-backend (&optional capability)
  "The backend a call without an explicit backend uses: the first of
UNICODE-BACKENDS that is available and has CAPABILITY (any, when NIL). NIL
when there is none."
  (let* ((preference *unicode-backend-preference*)
         (cache *default-cache*)
         (hit (find-if (lambda (e) (and (eq (first e) capability)
                                        (eq (second e) preference)))
                       cache)))
    (if hit
        (cddr hit)
        (let ((choice (find-if (lambda (b)
                                 (and (backend-available-p b)
                                      (or (null capability)
                                          (member capability (backend-capabilities b)
                                                  :test #'eq))))
                               (unicode-backends))))
          ;; Keep only entries made under the current preference.
          (setf *default-cache*
                (cons (list* capability preference choice)
                      (remove preference cache :key #'second :test-not #'eq)))
          choice))))

(defun use-unicode-backend (backend)
  "Set BACKEND as *UNICODE-BACKEND*: every call uses it, whatever is
registered. (use-unicode-backend nil) goes back to the registry's choice.
Returns BACKEND."
  (check-type backend (or null unicode-backend))
  (setf *unicode-backend* backend))

(defmacro with-unicode-backend (backend &body body)
  `(let ((*unicode-backend* ,backend))
     ,@body))

(defun ensure-unicode-backend (&optional (backend *unicode-backend*) capability)
  "BACKEND when given; else DEFAULT-UNICODE-BACKEND for CAPABILITY, or when
none has it the overall default (whose call then signals UNICODE-UNSUPPORTED).
Signals UNICODE-ERROR when no backend is registered."
  (or backend
      (and capability (default-unicode-backend capability))
      (default-unicode-backend)
      (error 'unicode-error
             :message "no unicode backend: load cl-stack-unicode or a unicode-backend-* system")))

(defun require-capability (capability &optional (backend *unicode-backend*))
  "The backend to use for CAPABILITY: BACKEND when given, else the best
registered backend that has CAPABILITY. Signals UNICODE-UNSUPPORTED when that
backend lacks CAPABILITY: an explicit BACKEND never falls through to another."
  (let ((backend (ensure-unicode-backend backend capability)))
    (unless (member capability (backend-capabilities backend) :test #'eq)
      (error 'unicode-unsupported
             :capability capability
             :message (format nil "backend ~a lacks ~s" backend capability)))
    backend))
