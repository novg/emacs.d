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
