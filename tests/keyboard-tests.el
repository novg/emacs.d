;;; keyboard-tests.el --- Layout integration tests -*- lexical-binding: t; -*-

(require 'ert)

;; Run command loops and mode changes in a clean Emacs.  In particular, never
;; send a quit command to the process running the test suite.
(defmacro my/keyboard-test-process (&rest forms)
  (declare (indent 0))
  `(let ((config (file-name-directory (locate-library "init-keyboard"))))
     (with-temp-buffer
       (let ((status
              (call-process
               (expand-file-name invocation-name invocation-directory)
               nil t nil "-Q" "--batch" "-L" config "--eval"
               (prin1-to-string
                '(progn
                   (require 'ert)
                   (require 'package)
                   (package-initialize)
                   (require 'use-package)
                   (require 'transient)
                   (setq transient-show-popup nil
                         transient-save-history nil
                         use-dialog-box nil)
                   (setenv "GIT_OPTIONAL_LOCKS" "0")
                   (defun test-read (keys)
                     (let ((unread-command-events (append (kbd keys) nil)))
                       (read-key-sequence-vector nil)))
                   ,@forms)))))
         (unless (equal status 0)
           (ert-fail (buffer-string)))))))

(ert-deftest my/keyboard-eshell-fast-and-resumed ()
  (my/keyboard-test-process
    (require 'init-keyboard)
    (require 'init-eshell)
    (defvar hits 0)
    (cl-letf (((symbol-function 'project-eshell)
               (lambda () (interactive) (cl-incf hits))))
      (execute-kbd-macro (kbd "C-c E e"))
      (should (= hits 1))
      (my/eshell-menu)
      (dolist (key '("e" "n" "s" "a" "d" "t"))
        (should (commandp (key-binding (kbd key)))))
      (execute-kbd-macro (kbd "C-z"))
      (should (equal (test-read "у") [?у]))
      (transient-resume)
      (execute-kbd-macro (kbd "e"))
      (should (= hits 2))
      (should (equal (test-read "у") [?у])))))

(ert-deftest my/keyboard-transient-preserves-suffix-identity ()
  (my/keyboard-test-process
    (require 'init-keyboard)
    (defvar hits nil)
    (transient-define-suffix test-hit ()
      (interactive)
      (push (oref (transient-suffix-object) key) hits))
    (transient-define-prefix test-menu ()
      [["Test"
        ("e" "First" test-hit)
        ("c" "Second" test-hit)
        ("U" "Uppercase" test-hit)
        ("с" "Explicit" test-hit)
        ("l a" "Two letters" test-hit)
        ("-e" "Compound" test-hit)
        ("-c" "Latin" test-hit)
        ("-с" "Explicit compound" test-hit)]])
    (global-set-key (kbd "<f9>") #'test-menu)
    (execute-kbd-macro (kbd "<f9> e <f9> c <f9> U <f9> с <f9> l a <f9> -e <f9> -с"))
    (should (equal (nreverse hits) '("e" "c" "U" "с" "l a" "-e" "-с")))))

(ert-deftest my/keyboard-magit-nested-menus-and-arguments ()
  (my/keyboard-test-process
    (require 'init-keyboard)
    (require 'magit)
    (let ((default-directory
           (file-name-as-directory (make-temp-file "keyboard-magit-" t))))
      (unwind-protect
          (progn
            (should (zerop (call-process "git" nil nil nil "init" "-q")))
            (global-set-key (kbd "<f9>") #'magit-dispatch)
            (defvar commit-args nil)
            (defvar log-args nil)
            ;; Stop at the command boundary.  Never stage files or create a commit.
            (cl-letf (((symbol-function 'magit-commit-create)
                       (lambda () (interactive)
                         (setq commit-args (transient-args 'magit-commit))))
                      ((symbol-function 'magit-log-current)
                       (lambda () (interactive)
                         (setq log-args (transient-args 'magit-log)))))
              (execute-kbd-macro (kbd "<f9> c -a c"))
              (should (member "--all" commit-args))
              (execute-kbd-macro (kbd "<f9> l -p l"))
              (should (member "--patch" (flatten-tree log-args)))))
        (delete-directory default-directory t)))))

(ert-deftest my/keyboard-project-choices ()
  (my/keyboard-test-process
    (require 'init-keyboard)
    (require 'project)
    (defvar selected nil)
    ;; Stub only the final actions in this isolated process.
    (dolist (row project-switch-commands)
      (fset (car row) `(lambda () (interactive) (setq selected ',(car row)))))
    (let ((project-list-file (make-temp-file "keyboard-projects-")))
      (unwind-protect
          (progn
            (with-temp-file project-list-file (insert "nil"))
            (dolist (pair '(("f" project-find-file) ("g" project-find-regexp)
                            ("d" project-find-dir) ("v" project-vc-dir)
                            ("e" project-eshell) ("o" project-any-command)))
              (let ((unread-command-events (list (aref (car pair) 0) ?\C-g)))
                (setq selected nil)
                (project-switch-project default-directory)
                (should (eq selected (cadr pair)))
                (should (equal unread-command-events '(?\C-g))))))
        (delete-file project-list-file)))
    (let ((overriding-local-map (make-sparse-keymap)))
      (define-key overriding-local-map "e" #'ignore)
      (should (equal (test-read "у") [?у]))
      (set-keymap-parent overriding-local-map project-prefix-map)
      (define-key overriding-local-map "у" #'forward-char)
      (should (equal (test-read "у") [?у])))))

(ert-deftest my/keyboard-preserves-standard-maps ()
  (my/keyboard-test-process
    (require 'project)
    (defun test-maps ()
      (list transient-map project-prefix-map y-or-n-p-map
            read-char-from-minibuffer-map key-translation-map query-replace-map))
    (let ((before (mapcar #'copy-keymap (test-maps))))
      (require 'init-keyboard)
      (should (equal before (test-maps))))))

(ert-deftest my/keyboard-preserves-standard-punctuation ()
  (my/keyboard-test-process
    (require 'init-keyboard)
    (dolist (case '(("M-/" dabbrev-expand) ("M-." xref-find-definitions)
                    ("M-," xref-go-back) ("M-?" xref-find-references)))
      (should (eq (key-binding (test-read (car case))) (cadr case))))))

(ert-deftest my/keyboard-command-modes ()
  (my/keyboard-test-process
    (require 'init-keyboard)
    (require 'magit)
    (require 'dired)
    (dolist (case '((dired-mode "у" dired-find-file)
                    (magit-status-mode "с" magit-commit)))
      (with-temp-buffer
        (switch-to-buffer (current-buffer))
        (funcall (car case))
        (should (eq (key-binding (test-read (cadr case))) (caddr case)))))))

(ert-deftest my/keyboard-text-and-search ()
  (my/keyboard-test-process
    (require 'init-keyboard)
    (require 'agent-shell)
    (require 'emacs-everywhere)
    (dolist (mode '(text-mode agent-shell-mode emacs-everywhere-mode))
      (with-temp-buffer
        (switch-to-buffer (current-buffer))
        (funcall mode)
        (execute-kbd-macro "Привет, утёнок")
        (should (equal (buffer-string) "Привет, утёнок"))))
    (with-temp-buffer
      (switch-to-buffer (current-buffer))
      (insert "ввод утёнок конец")
      (goto-char (point-min))
      (execute-kbd-macro (kbd "C-s у т ё н о к RET"))
      (should (looking-back "утёнок" (point-min))))
    (require 'init-eshell)
    (my/eshell-menu)
    (let ((isearch-mode t))
      (should (equal (test-read "у") [?у])))
    ;; Suspend the command menu before testing ordinary minibuffer input.
    (execute-kbd-macro (kbd "C-z"))
    (with-current-buffer (window-buffer (minibuffer-window))
      (should (minibufferp))
      (let ((overriding-local-map minibuffer-local-map))
        (should (equal (test-read "у") [?у]))))))

(ert-deftest my/keyboard-reload-and-toggle ()
  (my/keyboard-test-process
    (define-key key-translation-map "ж" [?x])
    (define-key query-replace-map "Н" 'help)
    (require 'init-keyboard)
    (require 'init-eshell)
    (let* ((maps (list transient-map project-prefix-map y-or-n-p-map
                       read-char-from-minibuffer-map key-translation-map
                       query-replace-map))
           (before (mapcar #'copy-keymap maps)))
      (dotimes (_ 2)
        (load "init-keyboard" nil t)
        (should (equal before maps))
        (should (equal (test-read "ж") [?x]))
        (should (eq (lookup-key query-replace-map "Н") 'help))))
    (dotimes (_ 2)
      (reverse-im-mode -1)
      (should-not reverse-im-mode)
      (should (equal (test-read "M-ч") (vconcat (kbd "M-ч"))))
      (reverse-im-mode 1)
      (should (equal (test-read "M-ч") (vconcat (kbd "M-x")))))))

(ert-deftest my/keyboard-save-answers-and-query-replace ()
  (my/keyboard-test-process
    (require 'init-keyboard)
    (dolist (this-command '(save-some-buffers save-buffers-kill-terminal
                            save-buffers-kill-emacs handle-delete-frame))
      (dolist (key '(?y ?Y ?n ?N))
        (let ((unread-command-events (list key ?q)))
          (should (= (map-y-or-n-p "Save %s?" #'ignore '(file))
                     (if (memq key '(?y ?Y)) 1 0)))
          (should (equal unread-command-events '(?q))))))
    (let ((this-command 'save-some-buffers)
          (unread-command-events (list ?\C-g ?q)))
      (should (condition-case nil
                  (progn (map-y-or-n-p "Save %s?" #'ignore '(file)) nil)
                (quit t))))
    (let ((this-command 'query-replace))
      (dolist (key '("н" "т" "Н" "Т"))
        (should-not (lookup-key query-replace-map key)))
      (with-temp-buffer
        (switch-to-buffer (current-buffer))
        (insert "утка утка")
        (goto-char (point-min))
        (let ((unread-command-events '(?n ?y)))
          (query-replace "утка" "гусь"))
        (should (equal (buffer-string) "утка гусь"))))))

(ert-deftest my/keyboard-exit-saves-file ()
  (let ((file (make-temp-file "keyboard-test-"))
        (process-environment (copy-sequence process-environment)))
    (setenv "TEST_SAVE_FILE" file)
    (unwind-protect
        (progn
          (my/keyboard-test-process
            (require 'init-keyboard)
            (setq make-backup-files nil require-final-newline nil)
            (find-file (getenv "TEST_SAVE_FILE"))
            (insert "сохранено")
            (execute-kbd-macro (kbd "C-x C-c y"))
            (ert-fail "Emacs did not exit"))
          (with-temp-buffer
            (insert-file-contents file)
            (should (equal (buffer-string) "сохранено"))))
      (delete-file file))))

;;; keyboard-tests.el ends here
