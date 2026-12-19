;;; editing-tests.el --- Editing configuration tests -*- lexical-binding: t; -*-

(require 'ert)

(ert-deftest my/emacs-everywhere-deferred-without-tools ()
  (let ((config (file-name-directory (locate-library "init-editing"))))
    (with-temp-buffer
      (let ((status
             (call-process
              (expand-file-name invocation-name invocation-directory)
              nil t nil "-Q" "--batch" "-L" config "--eval"
              (prin1-to-string
               '(progn
                  (require 'package)
                  (package-initialize)
                  (require 'use-package)
                  (require 'ert)
                  (defvar my/cache-directory temporary-file-directory)
                  (let ((exec-path nil)
                        (process-environment '("PATH=")))
                    (require 'init-editing))
                  (should (commandp 'emacs-everywhere-check-health))
                  (should-not (featurep 'emacs-everywhere))
                  (dolist (command '(emacs-everywhere emacs-everywhere-check-health))
                    (should (fboundp command))
                    (should (autoloadp (symbol-function command)))))))))
        (unless (equal status 0)
          (ert-fail (buffer-string)))))))

;;; editing-tests.el ends here
