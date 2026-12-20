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
                    (should (autoloadp (symbol-function command))))
                  (require 'emacs-everywhere)
                  (with-temp-buffer
                    (emacs-everywhere-apply-major-mode)
                    (should (eq major-mode 'markdown-mode))))))))
        (unless (equal status 0)
          (ert-fail (buffer-string)))))))

(ert-deftest my/editing-keeps-standard-scroll-in-graphical-startup ()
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
                  (require 'cl-lib)
                  (require 'ert)
                  (defvar my/cache-directory temporary-file-directory)
                  (cl-letf (((symbol-function 'display-graphic-p)
                             (lambda (&optional _) t)))
                    (require 'init-editing))
                  (should-not (bound-and-true-p pixel-scroll-precision-mode))
                  (should-not (bound-and-true-p pixel-scroll-mode))
                  (should (eq (key-binding (kbd "<next>")) 'scroll-up-command))
                  (should (eq (key-binding (kbd "<prior>")) 'scroll-down-command)))))))
        (unless (equal status 0)
          (ert-fail (buffer-string)))))))

(ert-deftest my/reverse-im-russian-shortcuts ()
  ;; Loading these modules changes global modes and the function-key-map parent.
  (let ((config (file-name-directory (locate-library "init-editing"))))
    (with-temp-buffer
      (unless
          (equal
           0 (call-process
              (expand-file-name invocation-name invocation-directory)
              nil t nil "-Q" "--batch" "-L" config "--eval"
              (prin1-to-string
               '(progn
                  (require 'package)
                  (package-initialize)
                  (require 'use-package)
                  (require 'ert)
                  (defvar my/cache-directory temporary-file-directory)
                  (let ((method current-input-method)
                        (default-method default-input-method))
                    (require 'init-keyboard)
                    (require 'init-editing)
                    (should (equal method current-input-method))
                    (should (equal default-method default-input-method)))
                  (should reverse-im-mode)
                  (should (equal reverse-im-input-methods '("russian-computer")))
                  (dolist (case '(("C-ч C-а" "C-x C-f" find-file)
                                  ("C-ч C-ы" "C-x C-s" save-buffer)
                                  ("M-ч" "M-x" execute-extended-command)
                                  ("C-с г" "C-c u" undo-fu-only-undo)
                                  ("C-п" "C-g" keyboard-quit)
                                  ("C-M-а" "C-M-f" forward-sexp)
                                  ("г" "г" self-insert-command)))
                    (dolist (keys (delete-dups (list (car case) (cadr case))))
                      (let* ((unread-command-events (append (kbd keys) nil))
                             (actual (read-key-sequence-vector nil)))
                        (should (equal actual (vconcat (kbd (cadr case)))))
                        (should (eq (key-binding actual) (caddr case))))))))))
        (ert-fail (buffer-string))))))

;;; editing-tests.el ends here
