;;; eshell-tests.el --- Eshell tests -*- lexical-binding: t; -*-
(require 'ert)
(require 'init-eshell)

(ert-deftest my/eshell-history-settings ()
  (should (= eshell-history-size 10000))
  (should eshell-history-append)
  (should eshell-hist-ignoredups)
  (should eshell-save-history-on-exit))

(ert-deftest my/eshell-session-distinct-projects ()
  (should-not (equal (my/eshell-session-name "/tmp/a/project/" "build")
                     (my/eshell-session-name "/tmp/b/project/" "build"))))

(ert-deftest my/eshell-git-pager-is-local ()
  (let ((process-environment (copy-sequence process-environment)))
    (setenv "GIT_PAGER" "less")
    (with-temp-buffer
      (my/eshell-setup-environment)
      (should (local-variable-p 'process-environment))
      (should (equal (getenv "GIT_PAGER") "cat")))
    (should (equal (getenv "GIT_PAGER") "less"))))

(ert-deftest my/eshell-git-pager-hook-installed ()
  (should (memq #'my/eshell-setup-environment eshell-mode-hook)))
