(in-package #:unicode-protocol/tests)

;;; Backend registry and the default choice (cl-stack#932).
;;; The fakes all carry the capability :registry-test, which no real backend
;;; has, so the choices below are made among the fakes alone even when real
;;; backends are registered in the same image.

(defclass fake-backend (unicode-backend)
  ((tier :initarg :tier :initform :pure-lisp)
   (caps :initarg :caps :initform '())
   (available :initarg :available :initform t)))

(defclass fake-stack (fake-backend) () (:default-initargs :tier :cl-stack))
(defclass fake-native (fake-backend) () (:default-initargs :tier :native))
(defclass fake-pure (fake-backend) () (:default-initargs :tier :pure-lisp))

(defmethod backend-tier ((b fake-backend)) (slot-value b 'tier))
(defmethod backend-available-p ((b fake-backend)) (slot-value b 'available))
(defmethod backend-capabilities ((b fake-backend))
  (cons :registry-test (slot-value b 'caps)))

(defmethod backend-idna-map ((b fake-backend) string &key std3 transitional)
  (declare (ignore std3 transitional))
  (format nil "~(~a~):~a" (class-name (class-of b)) string))

(defun %fake (class &rest initargs)
  (apply #'make-instance class initargs))

(defmacro with-fakes ((&rest bindings) &body body)
  "Bind and register the fake backends in BINDINGS (var class initargs…) in
that order; unregister them afterwards."
  `(let* (,@(loop for (var class . initargs) in bindings
                  collect `(,var (%fake ',class ,@initargs)))
          (*unicode-backend* nil)
          (*unicode-backend-preference* '()))
     (unwind-protect
          (progn ,@(loop for (var) in bindings
                         collect `(register-unicode-backend ,var))
                 ,@body)
       ,@(loop for (var) in bindings
               collect `(unregister-unicode-backend ,var)))))

(deftest tier-order-is-the-protocols
  (ok (equal '(:cl-stack :native :pure-lisp) *unicode-backend-tier-order*))
  (ok (eq :pure-lisp (backend-tier (make-instance 'unicode-backend)))
      "a backend that says nothing is the last tier")
  (ok (eq t (backend-available-p (make-instance 'unicode-backend)))))

(deftest best-tier-wins-whatever-the-load-order
  (with-fakes ((p fake-pure) (n fake-native) (s fake-stack))
    (ok (eq s (default-unicode-backend :registry-test))))
  (with-fakes ((s fake-stack) (n fake-native) (p fake-pure))
    (ok (eq s (default-unicode-backend :registry-test))))
  (with-fakes ((p fake-pure) (n fake-native))
    (ok (eq n (default-unicode-backend :registry-test)))))

(deftest same-tier-first-registered-wins
  (let ((a (%fake 'fake-native)) (b (%fake 'fake-pure :tier :native)))
    (with-fakes ()
      (unwind-protect
           (progn (register-unicode-backend a)
                  (register-unicode-backend b)
                  (ok (eq a (default-unicode-backend :registry-test))))
        (unregister-unicode-backend a)
        (unregister-unicode-backend b)))))

(deftest unavailable-backend-is-skipped
  (with-fakes ((s fake-stack :available nil) (p fake-pure))
    (ok (eq p (default-unicode-backend :registry-test)))
    (ok (member s (unicode-backends)) "still listed")))

(deftest capability-picks-the-best-backend-that-has-it
  (with-fakes ((s fake-stack :caps '(:properties))
               (n fake-native :caps '(:properties))
               (p fake-pure :caps '(:properties :idna)))
    (ok (eq s (default-unicode-backend :registry-test)))
    (ok (eq p (default-unicode-backend :idna))
        "only the last tier has :idna")
    (ok (eq p (require-capability :idna nil)))
    (ok (equal "fake-pure:x" (idna-map "x"))
        "protocol functions follow the capability")
    (ok (signals (require-capability :idna s) 'unicode-unsupported)
        "an explicit backend never falls through")
    (ok (signals (idna-map "x" :backend s) 'unicode-unsupported))))

(defmethod backend-int-property ((b fake-backend) code-point property)
  (list (class-name (class-of b)) code-point property))

(deftest joining-type-has-its-own-capability
  ;; #9: sb-unicode has :properties but no Joining_Type data
  (with-fakes ((n fake-native :caps '(:properties))
               (p fake-pure :caps '(:properties :joining-type)))
    (ok (equal '(fake-pure 65 :joining-type) (joining-type #\A)))
    (ok (equal '(fake-pure 65 :joining-type) (int-property #\A :joining-type)))
    (ok (equal '(fake-native 65 :script) (int-property #\A :script)))
    (ok (handler-case (progn (joining-type #\A :backend n) nil)
          (unicode-unsupported (c) (eq :joining-type (unicode-error-capability c))))
        "an explicit backend never falls through")))

(deftest preference-overrides-tier
  (with-fakes ((s fake-stack) (p fake-pure))
    (let ((*unicode-backend-preference* '(fake-pure)))
      (ok (eq p (default-unicode-backend :registry-test))))
    (let ((*unicode-backend-preference* (list p)))
      (ok (eq p (default-unicode-backend :registry-test))
          "an instance works too"))
    (ok (eq s (default-unicode-backend :registry-test))
        "choice follows a rebinding back")))

(deftest explicit-backend-wins
  (with-fakes ((s fake-stack :caps '(:idna)) (p fake-pure :caps '(:idna)))
    (let ((*unicode-backend* p))
      (ok (eq p (ensure-unicode-backend)))
      (ok (equal "fake-pure:x" (idna-map "x"))))
    (with-unicode-backend p
      (ok (eq p (ensure-unicode-backend))))
    (ok (eq s (ensure-unicode-backend nil :registry-test)))))

(deftest re-registering-a-class-replaces-it
  (with-fakes ((p fake-pure))
    (let ((p2 (%fake 'fake-pure)))
      (register-unicode-backend p2)
      (ok (eq p2 (default-unicode-backend :registry-test)))
      (ok (not (member p (unicode-backends))))
      (unregister-unicode-backend 'fake-pure)
      (ok (null (default-unicode-backend :registry-test))))))

(deftest backends-are-listed-best-first
  (with-fakes ((p fake-pure) (s fake-stack :available nil) (n fake-native))
    (let ((mine (remove-if-not (lambda (b) (typep b 'fake-backend))
                               (unicode-backends))))
      (ok (equal (list n p s) mine)
          "available ones by tier, then the unavailable"))))

(deftest nothing-registered-signals
  (with-fakes ()
    (ok (null (default-unicode-backend :registry-test)))
    (if (unicode-backends)
        (skip "real backends are registered in this image")
        (ok (signals (ensure-unicode-backend nil :registry-test) 'unicode-error)))))

(deftest registry-rejects-non-backends
  (ok (signals (register-unicode-backend 42) 'type-error)))
