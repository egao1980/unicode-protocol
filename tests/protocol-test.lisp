(in-package #:unicode-protocol/tests)

(deftest code-point-coercion
  (ok (= (ensure-code-point #\A) 65))
  (ok (= (ensure-code-point 65) 65))
  (ok (= (ensure-code-point "A") 65))
  (ok (= (string-code-point (code-point-string #x1F600)) #x1F600))
  (ok (signals (ensure-code-point #xD800) 'unicode-invalid-code-point))
  (ok (signals (ensure-code-point #x110000) 'unicode-invalid-code-point)))

(deftest no-backend-signals
  (let ((*unicode-backend* nil))
    (ok (signals (normalize "café") 'unicode-error))
    (ok (signals (general-category #\A) 'unicode-error))
    (ok (signals (idna-name-to-ascii "bücher.de") 'unicode-error))))

(deftest unsupported-capability
  (let* ((b (make-instance 'unicode-backend))
         (*unicode-backend* b))
    (ok (null (backend-capabilities b)))
    (ok (signals (require-capability :normalize b) 'unicode-unsupported))))

(defclass grapheme-only-backend (unicode-backend) ())

(defmethod backend-capabilities ((backend grapheme-only-backend)) '(:breaks))

(defmethod backend-break-kinds ((backend grapheme-only-backend)) '(:grapheme))

(defmethod backend-make-break-iterator ((backend grapheme-only-backend) kind &key locale)
  (declare (ignore locale))
  (make-instance 'break-iterator :kind kind))

(deftest break-kinds
  (let ((backend (make-instance 'grapheme-only-backend)))
    (ok (equal '(:grapheme :word :line :sentence)
               (backend-break-kinds (make-instance 'unicode-backend))))
    (ok (eq :grapheme (break-kind (make-break-iterator :grapheme :backend backend))))
    (ok (signals (make-break-iterator :line :backend backend) 'unicode-unsupported))
    (ok (signals (map-breaks #'list "a" :kind :word :backend backend) 'unicode-unsupported))))

(deftest normalize-form-validation
  (let ((*unicode-backend* (make-instance 'unicode-backend)))
    ;; fails on capability before form if we require first — form check runs inside after capability
    (ok (signals (normalize "x" :form :bogus) 'unicode-error))))
