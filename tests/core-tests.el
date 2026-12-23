;;; core-tests.el --- Core configuration tests -*- lexical-binding: t; -*-

(require 'ert)
(require 'cl-lib)
(require 'package)
(require 'server)

(cl-letf (((symbol-function 'package-refresh-contents) #'ignore))
  (require 'init-core))

(defmacro my/with-test-paths (path exec &rest body)
  "Run BODY with isolated search paths and three existing tool directories."
  (declare (indent 2))
  `(let* ((process-environment (copy-sequence process-environment))
          (exec-path ,exec)
          (dirs (mapcar #'expand-file-name
                         '("~/.local/bin" "~/.local/share/mise/shims" "~/.dotnet/tools"))))
     (setenv "PATH" ,path)
     (cl-letf (((symbol-function 'file-directory-p)
                (lambda (dir) (member dir dirs))))
       (my/setup-executable-paths)
       ,@body)))

(ert-deftest my/paths-priority ()
  (my/with-test-paths (expand-file-name "~/.local/share/mise/shims")
      (list (expand-file-name "~/.dotnet/tools"))
    (should (equal exec-path dirs))
    (should (equal (getenv "PATH") (string-join dirs path-separator)))))

(ert-deftest my/paths-deduplicate ()
  (let ((tools (expand-file-name "~/.dotnet/tools")))
    (my/with-test-paths (concat tools "/:" tools ":/bin/:/bin") (list (concat tools "/") tools)
      (should (equal exec-path dirs))
      (should (equal (getenv "PATH") (concat (string-join dirs path-separator) ":/bin/"))))))

(ert-deftest my/paths-idempotent ()
  (my/with-test-paths "/bin:rel:" '("/bin" nil)
    (let ((before (copy-sequence exec-path))
          (path (getenv "PATH")))
      (my/setup-executable-paths)
      (should (equal exec-path before))
      (should (equal (getenv "PATH") path)))))

(ert-deftest my/paths-missing-directory ()
  (let ((process-environment (copy-sequence process-environment))
        (exec-path '("/bin"))
        (bin (expand-file-name "~/.local/bin")))
    (setenv "PATH" "/usr/bin")
    (cl-letf (((symbol-function 'file-directory-p) (lambda (dir) (equal dir bin))))
      (my/setup-executable-paths))
    (should (equal exec-path (list bin "/bin")))
    (should (equal (getenv "PATH") (concat bin ":/usr/bin")))))

(ert-deftest my/paths-preserve-other-entries ()
  (my/with-test-paths "/usr/bin::./tools:../bin:/bin" '("/usr/bin" nil "./tools" "../bin" "/bin")
    (should (equal (getenv "PATH")
                   (concat (string-join dirs path-separator) ":/usr/bin::./tools:../bin:/bin")))
    (should (equal exec-path (append dirs '("/usr/bin" nil "./tools" "../bin" "/bin"))))))

(ert-deftest my/paths-preserve-exec-directory ()
  (my/with-test-paths "/bin" (list "/bin" exec-directory)
    (should (equal exec-path (append dirs (list "/bin" exec-directory))))
    (should-not (member exec-directory (split-string (getenv "PATH") path-separator)))))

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

(defconst my/test-early-init-file
  (expand-file-name "../early-init.el" (file-name-directory load-file-name)))

(defmacro my/with-frame-settings (daemon &rest body)
  "Load early-init with isolated frame defaults and DAEMON as the daemonp result."
  (declare (indent 1))
  `(let ((initial-frame-alist nil)
         (default-frame-alist (list (cons 'background-color "black")))
         (window-system-default-frame-alist
          (copy-tree '((pgtk (cursor-type . box))
                       (nil (menu-bar-lines . 1))
                       (x (width . 90)))))
         (frame-resize-pixelwise nil)
         (package-enable-at-startup nil)
         (features (copy-sequence features)))
     (cl-letf (((symbol-function 'daemonp) (lambda () ,daemon)))
       (load my/test-early-init-file nil t)
       ,@body)))

(ert-deftest my/frame-normal-startup-geometry ()
  (my/with-frame-settings nil
    (should (equal (alist-get 'width initial-frame-alist) 160))
    (should (equal (alist-get 'height initial-frame-alist) 35))
    (should frame-resize-pixelwise)))

(ert-deftest my/frame-daemon-geometry ()
  (my/with-frame-settings "named"
    (let ((params (alist-get 'pgtk window-system-default-frame-alist)))
      (should (equal (list (alist-get 'width params) (alist-get 'height params))
                     '(160 35))))))

(defmacro my/with-bar-startup (kind &rest body)
  "Run BODY in a fresh batch Emacs after a GUI, daemon or TTY startup.
Use (daemon :tty-menu N) or (daemon :scroll-bars SIDE) to seed overrides.
Only the startup predicates and package network access are simulated."
  (declare (indent 1))
  `(let* ((home (make-temp-file "emacs-bars-" t))
          (process-environment (copy-sequence process-environment))
          (config (file-name-directory (locate-library "init-core")))
          (form
           (list 'progn
                 '(require 'cl-lib)
                 '(require 'ert)
                 '(require 'package)
                 '(require 'tool-bar)
                 '(require 'scroll-bar)
                 ;; Batch startup disables menu and tool bars.  Recreate the
                 ;; enabled defaults before loading the actual configuration.
                 '(tool-bar-mode 1)
                 '(menu-bar-mode 1)
                 '(scroll-bar-mode 1)
                 '(setq default-frame-alist '((background-color . "black"))
                        window-system-default-frame-alist
                        (copy-tree '((pgtk (cursor-type . box))
                                     (nil (background-mode . dark))
                                     (x (width . 90)))))
                 ,(pcase kind
                    (`(daemon :tty-menu ,lines)
                     `'(setf (alist-get 'menu-bar-lines
                                        (alist-get nil window-system-default-frame-alist))
                             ,lines))
                    (`(daemon :scroll-bars ,side)
                     `'(dolist (system window-system-default-frame-alist)
                         (push (cons 'vertical-scroll-bars ',side) (cdr system)))))
                 '(defvar test-menu-events 0)
                 '(defun test-other-menu-hook () (cl-incf test-menu-events))
                 '(add-hook 'menu-bar-mode-hook #'test-other-menu-hook)
                 (list 'defun 'test-load-settings nil
                       (list 'load my/test-early-init-file nil t)
                       (list 'load (expand-file-name "init-core.el" config) nil t))
                 (append
                  '(cl-letf (((symbol-function 'package-refresh-contents) #'ignore)
                             ((symbol-function 'daemonp)
                              (lambda () (and (eq ',(if (consp kind) (car kind) kind) 'daemon) "named")))
                             ((symbol-function 'display-graphic-p)
                              (lambda (&optional _) (eq ',kind 'gui)))))
                  '((test-load-settings) ,@body)))))
     (unwind-protect
         (with-temp-buffer
           (setenv "HOME" home)
           (setenv "TMPDIR" home)
           (dolist (var '("XDG_CACHE_HOME" "XDG_DATA_HOME" "XDG_CONFIG_HOME"
                          "XDG_STATE_HOME" "XDG_RUNTIME_DIR"))
             (setenv var nil))
           (make-directory (expand-file-name ".emacs.d" home))
           (let ((status (call-process
                          (expand-file-name invocation-name invocation-directory)
                          nil t nil "-Q" "--batch" "-L" config
                          "--eval" (prin1-to-string form))))
             (unless (equal status 0)
               (ert-fail (buffer-string)))))
       (delete-directory home t))))

(ert-deftest my/frame-pgtk-bars-disabled ()
  (my/with-bar-startup daemon
    (should (equal (mapcar (lambda (key) (frame-parameter nil key))
                           '(tool-bar-lines menu-bar-lines))
                   '(0 0)))
    ;; A terminal frame cannot display a vertical scroll bar.
    (should (equal (assq 'vertical-scroll-bars default-frame-alist)
                   '(vertical-scroll-bars . nil)))))

(ert-deftest my/frame-tty-defaults-preserved ()
  (my/with-bar-startup daemon
    (should (equal (alist-get 'background-color default-frame-alist) "black"))
    (dolist (params (list default-frame-alist
                          (alist-get nil window-system-default-frame-alist)))
      (dolist (key '(width height))
        (should-not (assq key params))))
    (let ((tty (alist-get nil window-system-default-frame-alist)))
      (should (eq (alist-get 'background-mode tty) 'dark))
      (should-not (assq 'menu-bar-lines tty)))))

(ert-deftest my/frame-gui-bar-modes-initially-disabled ()
  (my/with-bar-startup gui
    (should (equal (list tool-bar-mode menu-bar-mode scroll-bar-mode)
                   '(nil nil nil)))
    (dolist (key '(tool-bar-lines menu-bar-lines vertical-scroll-bars))
      (should-not (assq key (alist-get 'pgtk window-system-default-frame-alist))))
    (should-not (assq 'menu-bar-lines (alist-get nil window-system-default-frame-alist)))))

(ert-deftest my/frame-daemon-bar-modes-initially-disabled ()
  (my/with-bar-startup daemon
    (should (equal (list tool-bar-mode menu-bar-mode scroll-bar-mode)
                   '(nil nil nil)))))

(ert-deftest my/frame-no-conflicting-pgtk-bar-defaults ()
  (my/with-bar-startup daemon
    (let ((params (alist-get 'pgtk window-system-default-frame-alist)))
      (should (eq (alist-get 'cursor-type params) 'box))
      (dolist (key '(tool-bar-lines menu-bar-lines vertical-scroll-bars))
        (should-not (assq key params))))))

(ert-deftest my/frame-tty-bar-modes-initially-disabled ()
  (my/with-bar-startup tty
    (should (equal (list tool-bar-mode menu-bar-mode scroll-bar-mode)
                   '(nil nil nil)))
    (should (= test-menu-events 1))
    (should (equal (frame-parameter nil 'menu-bar-lines) 0))
    (should-not (assq 'menu-bar-lines (alist-get nil window-system-default-frame-alist)))))

(ert-deftest my/frame-daemon-initial-tty-menu ()
  (my/with-bar-startup daemon
    (should-not menu-bar-mode)
    (should (= (alist-get 'menu-bar-lines default-frame-alist 0) 0))
    (should-not (assq 'menu-bar-lines (alist-get nil window-system-default-frame-alist)))))

(ert-deftest my/frame-tty-menu-first-toggle ()
  (my/with-bar-startup tty
    (call-interactively #'menu-bar-mode)
    (should menu-bar-mode)
    (should (= (frame-parameter nil 'menu-bar-lines) 1))
    (call-interactively #'menu-bar-mode)
    (should-not menu-bar-mode)
    (should (= (frame-parameter nil 'menu-bar-lines) 0))))

(ert-deftest my/frame-tty-bars-reload-after-toggle ()
  (my/with-bar-startup tty
    (menu-bar-mode 1)
    (tool-bar-mode -1)
    (scroll-bar-mode 1)
    (let ((before test-menu-events))
      (test-load-settings)
      (should (= before test-menu-events))
      (should (equal (list tool-bar-mode menu-bar-mode scroll-bar-mode)
                     '(nil t right)))
      (should (= (frame-parameter nil 'menu-bar-lines) 1))
      (should (equal menu-bar-mode-hook '(test-other-menu-hook))))))

(ert-deftest my/frame-scroll-bar-clears-only-scroll-overrides ()
  (my/with-bar-startup (daemon :scroll-bars left)
    (let ((pgtk (alist-get 'pgtk window-system-default-frame-alist)))
      (should (= (alist-get 'width pgtk) 160))
      (should (= (alist-get 'height pgtk) 35))
      (should (eq (alist-get 'cursor-type pgtk) 'box)))
    (should (eq (alist-get 'background-mode (alist-get nil window-system-default-frame-alist))
                'dark))
    (should (= (alist-get 'width (alist-get 'x window-system-default-frame-alist)) 90))
    (should (equal (assq 'vertical-scroll-bars default-frame-alist)
                   '(vertical-scroll-bars . nil)))
    (dolist (system window-system-default-frame-alist)
      (should-not (assq 'vertical-scroll-bars (cdr system))))))

(ert-deftest my/frame-tool-bar-enabled-default ()
  (my/with-bar-startup daemon
    (tool-bar-mode 1)
    (should tool-bar-mode)
    (should (= (frame-parameter nil 'tool-bar-lines) 1))
    (should-not (assq 'tool-bar-lines (alist-get 'pgtk window-system-default-frame-alist)))
    (should (= (alist-get 'tool-bar-lines default-frame-alist 1) 1))
    (tool-bar-mode -1)
    (should-not tool-bar-mode)
    (should (= (alist-get 'tool-bar-lines default-frame-alist 0) 0))
    (should-not (assq 'tool-bar-lines (alist-get 'pgtk window-system-default-frame-alist)))))

(ert-deftest my/frame-menu-enabled-default ()
  (my/with-bar-startup daemon
    (menu-bar-mode 1)
    (should menu-bar-mode)
    (should (= (frame-parameter nil 'menu-bar-lines) 1))
    (should-not (assq 'menu-bar-lines (alist-get 'pgtk window-system-default-frame-alist)))
    (should (= (alist-get 'menu-bar-lines default-frame-alist 1) 1))
    (menu-bar-mode -1)
    (should-not menu-bar-mode)
    (should (= (alist-get 'menu-bar-lines default-frame-alist 0) 0))
    (should-not (assq 'menu-bar-lines (alist-get 'pgtk window-system-default-frame-alist)))))

(ert-deftest my/frame-menu-first-toggle ()
  (my/with-bar-startup daemon
    (call-interactively #'menu-bar-mode)
    (should menu-bar-mode)
    (should (= (frame-parameter nil 'menu-bar-lines) 1))
    (call-interactively #'menu-bar-mode)
    (should-not menu-bar-mode)
    (should (= (frame-parameter nil 'menu-bar-lines) 0))))

(ert-deftest my/frame-tool-bar-first-toggle ()
  (my/with-bar-startup daemon
    (call-interactively #'tool-bar-mode)
    (should tool-bar-mode)
    (should (= (frame-parameter nil 'tool-bar-lines) 1))
    (call-interactively #'tool-bar-mode)
    (should-not tool-bar-mode)
    (should (= (frame-parameter nil 'tool-bar-lines) 0))))

(ert-deftest my/frame-scroll-bar-first-toggle ()
  (my/with-bar-startup daemon
    (call-interactively #'scroll-bar-mode)
    (should (eq scroll-bar-mode 'right))
    (should (eq (alist-get 'vertical-scroll-bars default-frame-alist) 'right))
    (should-not (assq 'vertical-scroll-bars (alist-get 'pgtk window-system-default-frame-alist)))
    (call-interactively #'scroll-bar-mode)
    (should-not scroll-bar-mode)
    (should-not (assq 'vertical-scroll-bars (alist-get 'pgtk window-system-default-frame-alist)))
    (should (equal (assq 'vertical-scroll-bars default-frame-alist)
                   '(vertical-scroll-bars . nil)))))

(ert-deftest my/frame-menu-preserves-other-tty-parameters ()
  (my/with-bar-startup daemon
    (menu-bar-mode 1)
    (should (equal (alist-get nil window-system-default-frame-alist)
                   '((background-mode . dark))))
    (should (equal (alist-get 'x window-system-default-frame-alist)
                   '((width . 90))))))

(ert-deftest my/frame-bars-repeated-initialization ()
  (my/with-bar-startup daemon
    (tool-bar-mode 1)
    (scroll-bar-mode 1)
    (let ((before test-menu-events)
          (hooks (copy-sequence menu-bar-mode-hook))
          (systems (copy-tree window-system-default-frame-alist)))
      (test-load-settings)
      (should (= test-menu-events before))
      (should (equal hooks menu-bar-mode-hook))
      (should (equal systems window-system-default-frame-alist))
      (should (and tool-bar-mode (eq scroll-bar-mode 'right)))
      (should-not menu-bar-mode)
      (should (equal hooks '(test-other-menu-hook)))
      (menu-bar-mode 1)
      (should (= test-menu-events (1+ before)))
      (should (equal hooks menu-bar-mode-hook))
      (should-not (assq 'menu-bar-lines (alist-get nil window-system-default-frame-alist))))))

(ert-deftest my/frame-bars-reload-after-toggle ()
  (my/with-bar-startup daemon
    (menu-bar-mode 1)
    (tool-bar-mode 1)
    (scroll-bar-mode 1)
    (let ((before test-menu-events))
      (test-load-settings)
      (should (= before test-menu-events))
      (should (equal (list tool-bar-mode menu-bar-mode scroll-bar-mode) '(t t right)))
      (should (equal menu-bar-mode-hook '(test-other-menu-hook)))
      (should-not (assq 'menu-bar-lines (alist-get nil window-system-default-frame-alist)))
      (should-not (assq 'menu-bar-lines (alist-get 'pgtk window-system-default-frame-alist))))))

(ert-deftest my/frame-menu-preserves-existing-tty-default ()
  (my/with-bar-startup (daemon :tty-menu 1)
    (should-not menu-bar-mode)
    (should (= (alist-get 'menu-bar-lines (alist-get nil window-system-default-frame-alist)) 1))
    (let ((tty (alist-get nil window-system-default-frame-alist)))
      (should (= (cl-count 'menu-bar-lines tty :key #'car) 1)))
    (menu-bar-mode -1)
    (should (equal (alist-get 'menu-bar-lines (alist-get nil window-system-default-frame-alist))
                   1))))

(ert-deftest my/frame-menu-reload-after-explicit-disable ()
  (my/with-bar-startup daemon
    (menu-bar-mode -1)
    (let ((before test-menu-events))
      (test-load-settings)
      (should (= before test-menu-events))
      (should-not menu-bar-mode)
      (should-not (assq 'menu-bar-lines (alist-get nil window-system-default-frame-alist)))
      (should (equal menu-bar-mode-hook '(test-other-menu-hook))))))

(ert-deftest my/frame-preserves-other-parameters ()
  (my/with-frame-settings "named"
    (should (eq (alist-get 'cursor-type
                           (alist-get 'pgtk window-system-default-frame-alist))
                'box))))

(ert-deftest my/frame-preserves-other-window-systems ()
  (my/with-frame-settings "named"
    (should (equal (alist-get 'x window-system-default-frame-alist)
                   '((width . 90))))))

(ert-deftest my/frame-settings-idempotent ()
  (dolist (daemon '(nil "named"))
    (my/with-frame-settings daemon
      (let ((initial (copy-tree initial-frame-alist))
            (systems (copy-tree window-system-default-frame-alist)))
        (load my/test-early-init-file nil t)
        (should (equal initial-frame-alist initial))
        (should (equal window-system-default-frame-alist systems))))))

(ert-deftest my/frame-normal-additional-geometry ()
  (my/with-frame-settings nil
    (let ((params (alist-get 'pgtk window-system-default-frame-alist)))
      (dolist (key '(width height))
        (should-not (assq key params))
        (should-not (assq key default-frame-alist))))))

;;; core-tests.el ends here
