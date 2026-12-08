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

(ert-deftest my/eshell-status-face ()
  (with-temp-buffer
    (let ((eshell-highlight-prompt t)
          (eshell-last-command-status 1))
      (insert (propertize "~/test [1] $ " 'field 'prompt
                          'font-lock-face 'eshell-prompt))
      (my/eshell-color-status)
      (should (equal (get-text-property 8 'font-lock-face)
                     '(error eshell-prompt)))
      (should (eq (get-text-property 1 'font-lock-face) 'eshell-prompt)))))
