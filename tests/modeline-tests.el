;;; modeline-tests.el --- Modeline startup tests -*- lexical-binding: t; -*-

(require 'ert)

(ert-deftest my/modeline-headless-start-keeps-icons-height-and-one-git-timer ()
  (let ((config (file-name-directory (locate-library "init-modeline"))))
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
                  (should-not (display-graphic-p))
                  (require 'init-modeline)
                  (should doom-modeline-icon)
                  (should (= doom-modeline-height 22))
                  (let ((timer my/modeline-git-branch-timer))
                    (load "init-modeline" nil t)
                    (should (eq timer my/modeline-git-branch-timer))
                    (should
                     (= 1 (cl-count #'my/modeline-refresh-git-branches timer-list
                                    :key #'timer--function)))))))))
        (unless (equal status 0)
          (ert-fail (buffer-string)))))))

(provide 'modeline-tests)
;;; modeline-tests.el ends here
