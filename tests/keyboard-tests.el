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
      (execute-kbd-macro (kbd "C-с У у C-c E e"))
      (should (= hits 2))
      (my/eshell-menu)
      (dolist (pair '(("у" "e") ("т" "n") ("ы" "s")
                      ("ф" "a") ("в" "d") ("е" "t")))
        (should (equal (test-read (car pair)) (test-read (cadr pair)))))
      (execute-kbd-macro (kbd "C-z"))
      (should (equal (test-read "у") [?у]))
      (transient-resume)
      (execute-kbd-macro (kbd "у"))
      (should (= hits 3))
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
    (execute-kbd-macro (kbd "<f9> у <f9> c <f9> Г <f9> с <f9> д ф <f9> -у <f9> -с"))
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
              (execute-kbd-macro (kbd "<f9> с -ф с"))
              (should (member "--all" commit-args))
              (execute-kbd-macro (kbd "<f9> д -з д"))
              (should (member "--patch" (flatten-tree log-args)))))
        (delete-directory default-directory t)))))

(ert-deftest my/keyboard-project-choices ()
  (my/keyboard-test-process
    (require 'init-keyboard)
    (defvar selected nil)
    ;; Stub only the final actions in this isolated process.
    (dolist (row project-switch-commands)
      (fset (car row) `(lambda () (interactive) (setq selected ',(car row)))))
    (let ((project-list-file (make-temp-file "keyboard-projects-")))
      (unwind-protect
          (progn
            (with-temp-file project-list-file (insert "nil"))
            (dolist (pair '(("а" project-find-file) ("п" project-find-regexp)
                            ("в" project-find-dir) ("м" project-vc-dir)
                            ("у" project-eshell) ("щ" project-any-command)))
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

(ert-deftest my/keyboard-minibuffer-choices ()
  (my/keyboard-test-process
    (require 'init-keyboard)
    (should-not reverse-im-read-char-advice-function)
    (should-not y-or-n-p-use-read-key)
    (should-not read-char-choice-use-read-key)
    ;; Batch Emacs normally reads stdin. Capture the maps constructed by
    ;; the interactive readers, then exercise the registered translations.
    (defun test-choice-map (reader &rest args)
      (let ((noninteractive nil))
        (catch 'map
          (cl-letf (((symbol-function 'read-from-minibuffer)
                     (lambda (_prompt _initial map &rest _) (throw 'map map))))
            (apply reader args)))))
    (defun test-choice (map key)
      (with-current-buffer (window-buffer (minibuffer-window))
        (let ((saved (current-local-map))
              (last-input-event key))
          (unwind-protect
              (progn
                (use-local-map map)
                (funcall (lookup-key key-translation-map (vector key)) nil))
            (use-local-map saved)))))
    (let ((yes-no (test-choice-map #'y-or-n-p "Exit?"))
          (limited (test-choice-map #'read-char-choice "Pick" '(?f ?e)))
          (explicit (test-choice-map #'read-char-choice "Pick" '(?у ?e)))
          (free (test-choice-map #'read-char-from-minibuffer "Free")))
      (dolist (pair '((?н ?y) (?Н ?Y) (?т ?n) (?Т ?N)))
        (should (equal (test-choice yes-no (car pair)) (vector (cadr pair)))))
      (should-not (test-choice yes-no ?у))
      (should-not (test-choice yes-no ?й))
      (should (equal (test-choice limited ?а) [?f]))
      (should (equal (test-choice limited ?у) [?e]))
      (should-not (test-choice limited ?в))
      (let ((overriding-local-map (make-sparse-keymap)))
        (should-not (test-choice limited ?у)))
      (should-not (test-choice explicit ?у))
      (should-not (test-choice free ?у))
      (should-not (test-choice minibuffer-local-map ?у))
      (reverse-im-mode -1)
      (should-not (test-choice yes-no ?н))
      (should-not (test-choice limited ?у))
      (reverse-im-mode 1)
      (should (equal (test-choice yes-no ?н) [?y])))))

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
    ;; In batch, read-from-minibuffer consumes stdin instead of keyboard events.
    (with-current-buffer (window-buffer (minibuffer-window))
      (should (minibufferp))
      (let ((last-input-event ?у))
        (should-not (my/translate-choice-key nil))))))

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
    (my/eshell-menu)
    (dotimes (_ 2)
      (reverse-im-mode -1)
      (should (equal (test-read "у") [?у]))
      (let ((this-command 'save-some-buffers))
        (should-not (lookup-key query-replace-map "н")))
      (reverse-im-mode 1)
      (should (equal (test-read "у") [?e]))
      (let ((this-command 'save-some-buffers))
        (should (eq (lookup-key query-replace-map "н") 'act))))))

(ert-deftest my/keyboard-save-answers-and-query-replace ()
  (my/keyboard-test-process
    (require 'init-keyboard)
    (dolist (this-command '(save-some-buffers save-buffers-kill-terminal
                            save-buffers-kill-emacs handle-delete-frame))
      (dolist (key '(?н ?Н ?т ?Т ?y ?Y ?n ?N))
        (let ((unread-command-events (list key ?q)))
          (should (= (map-y-or-n-p "Save %s?" #'ignore '(file))
                     (if (memq key '(?н ?Н ?y ?Y)) 1 0)))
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
            (execute-kbd-macro (kbd "C-x C-c н"))
            (ert-fail "Emacs did not exit"))
          (with-temp-buffer
            (insert-file-contents file)
            (should (equal (buffer-string) "сохранено"))))
      (delete-file file))))

;;; keyboard-tests.el ends here
