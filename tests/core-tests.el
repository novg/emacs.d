;;; core-tests.el --- Core configuration tests -*- lexical-binding: t; -*-

(require 'ert)
(require 'cl-lib)
(require 'package)
(require 'server)

(cl-letf (((symbol-function 'package-refresh-contents) #'ignore))
  (require 'init-core))

(ert-deftest my/server-startup-hook ()
  (should (memq #'my/start-emacs-server emacs-startup-hook)))

(ert-deftest my/server-starts-once ()
  (let ((noninteractive nil)
        (starts 0))
    (cl-letf (((symbol-function 'daemonp) #'ignore)
              ((symbol-function 'server-running-p) (lambda () (> starts 0)))
              ((symbol-function 'server-start) (lambda () (cl-incf starts))))
      (my/start-emacs-server)
      (should (= starts 1))
      (my/start-emacs-server)
      (should (= starts 1)))))

(ert-deftest my/server-preserves-running-server ()
  (let ((noninteractive nil))
    (cl-letf (((symbol-function 'daemonp) #'ignore)
              ((symbol-function 'server-running-p) (lambda () t))
              ((symbol-function 'server-start) (lambda () (ert-fail "Server restarted"))))
      (my/start-emacs-server))))

(ert-deftest my/server-skips-batch-and-daemon ()
  (cl-letf (((symbol-function 'server-running-p) (lambda () (ert-fail "Server probed")))
            ((symbol-function 'server-start) (lambda () (ert-fail "Server started"))))
    (let ((noninteractive t))
      (cl-letf (((symbol-function 'daemonp) #'ignore))
        (my/start-emacs-server)))
    (let ((noninteractive nil))
      (cl-letf (((symbol-function 'daemonp) (lambda () "named")))
        (my/start-emacs-server)))))

;;; core-tests.el ends here
