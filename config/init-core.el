;;; init-core.el --- core configuration -*- lexical-binding: t; -*-

(require 'package)
(require 'seq)
(require 'subr-x)

;;;; Host environment

(defun my/load-dotenv (file)
  "Load simple NAME=value lines from FILE into Emacs' process environment."
  (when (file-readable-p file)
    (with-temp-buffer
      (insert-file-contents file)
      (dolist (line (split-string (buffer-string) "\n" t))
        (unless (or (string-prefix-p "#" line)
                    (string-empty-p (string-trim line)))
          (when (string-match "\\`\\([A-Za-z_][A-Za-z0-9_]*\\)=\\(.*\\)\\'" line)
            (setenv (match-string 1 line) (match-string 2 line))))))))

(my/load-dotenv (expand-file-name "~/.config/alma-dev/env"))

(defun my/setup-executable-paths ()
  "Prefer local tools in both search paths without resolving symlinks."
  (let* ((dirs (seq-filter #'file-directory-p
                           (mapcar #'expand-file-name
                                   '("~/.local/bin"
                                     "~/.local/share/mise/shims"
                                     "~/.dotnet/tools"))))
         (path (when-let* ((value (getenv "PATH")))
                 (split-string value path-separator)))
         (same-dir (lambda (a b)
                     (equal (and a (directory-file-name a))
                            (and b (directory-file-name b))))))
    (setq exec-path (seq-uniq (append dirs exec-path) same-dir))
    (setenv "PATH" (string-join (seq-uniq (append dirs path) same-dir)
                                path-separator))))

(my/setup-executable-paths)

(setenv "DOTNET_ROOT" (expand-file-name "~/.local/share/mise/dotnet-root"))
(when (file-readable-p "/etc/ssl/certs/ca-certificates.crt")
  (setenv "NODE_EXTRA_CA_CERTS" "/etc/ssl/certs/ca-certificates.crt"))

;; Prototype-render skills use globally installed puppeteer-core. GUI Emacs does
;; not necessarily inherit a login shell's NODE_PATH, so derive it from the same
;; mise-managed npm that is already on exec-path.
(when-let* ((npm (executable-find "npm")))
  (condition-case nil
      (when-let* ((node-path (car (process-lines npm "root" "-g"))))
        (setenv "NODE_PATH" node-path))
    (error nil)))

;;;; Editor appearance

(defvar my/frame-bars-initialized nil)

(unless my/frame-bars-initialized
  (tool-bar-mode -1)
  (menu-bar-mode -1)
  (scroll-bar-mode -1)
  (setq my/frame-bars-initialized t))

(setq inhibit-startup-screen t) ;; disable startup screen
;; (setq frame-title-format "GNU Emacs: %b")
;; (setq ring-bell-function 'ignore)
(setq-default indent-tabs-mode nil
	      tab-width 4) ;; use spaces, not tabs, for indentation

(defalias 'yes-or-no-p 'y-or-n-p)

(setq scroll-step 1
      scroll-margin 1
      scroll-conservatively 10000)

;;;; show line numbers
;; (global-display-line-numbers-mode)
(setq display-line-numbers-type 'relative)
(add-hook 'prog-mode-hook #'display-line-numbers-mode)
(column-number-mode)
(global-hl-line-mode t) ;; Highlight current line


;;;; File visiting

;; Resolve symlinks so project roots and LSP connections are shared.
(setq find-file-visit-truename t)

;; Apply project-specific editing conventions with the built-in EditorConfig.
(editorconfig-mode 1)

;; MSBuild project and configuration files are XML.
(add-to-list 'auto-mode-alist
             '("\\.\\(?:csproj\\|props\\|targets\\)\\'" . nxml-mode))

;;;; Runtime state

(setq create-lockfiles nil)

;; Refresh unmodified file buffers after external agent edits.
(global-auto-revert-mode 1)


(defconst my/cache-directory
  (expand-file-name "~/.cache/emacs/")
  "Directory for mutable Emacs runtime state.")

(defconst my/auto-save-directory
  (expand-file-name "auto-save/" my/cache-directory)
  "Directory for Emacs auto-save files.")

(defconst my/auto-save-list-directory
  (expand-file-name "auto-save-list/" my/cache-directory)
  "Directory for Emacs auto-save session metadata.")

(defconst my/backup-directory
  (expand-file-name "backups/" my/cache-directory)
  "Directory for Emacs backup files.")

(dolist (dir (list my/cache-directory
                   my/auto-save-directory
                   my/auto-save-list-directory
                   my/backup-directory))
  (make-directory dir t))

(setq auto-save-file-name-transforms
      `((".*" ,my/auto-save-directory t))
      auto-save-list-file-prefix
      (expand-file-name ".saves-" my/auto-save-list-directory)
      backup-directory-alist
      `(("." . ,my/backup-directory))
      project-list-file
      (expand-file-name "projects" my/cache-directory))

;;;; Packages

(setq package-archives
      '(("gnu"    . "https://elpa.gnu.org/packages/")
        ("nongnu" . "https://elpa.nongnu.org/nongnu/")
        ("melpa"  . "https://melpa.org/packages/")))

;; Roslyn requires pull diagnostics; the built-in Eglot in Emacs 30.1
;; does not support them. Prefer the tested GNU ELPA release or newer.
(add-to-list 'package-pinned-packages '(eglot . "gnu"))

(package-initialize)
(unless (and package-archive-contents
             (package-installed-p 'eglot '(1 27)))
  (package-refresh-contents))
(unless (package-installed-p 'eglot '(1 27))
  (let ((candidate (seq-find
                    (lambda (desc)
                      (and (equal (package-desc-archive desc) "gnu")
                           (version-list-<= '(1 27) (package-desc-version desc))))
                    (cdr (assq 'eglot package-archive-contents))))
        (package-install-upgrade-built-in t))
    (unless candidate
      (error "Eglot 1.27 or newer is required from GNU ELPA"))
    (package-install candidate 'dont-select)))
(require 'project)
(require 'use-package)

(setq custom-file (locate-user-emacs-file "custom.el"))
(when (file-exists-p custom-file)
  (load custom-file nil 'nomessage))

;; Keep Eglot selected so package-autoremove preserves its dependencies.
(add-to-list 'package-selected-packages 'eglot)

;;;; Emacs Server

(defun my/start-emacs-server ()
  "Start Emacs Server in interactive non-daemon sessions."
  (unless (or noninteractive (daemonp))
    (require 'server)
    (unless (server-running-p)
      (server-start))))

(add-hook 'emacs-startup-hook #'my/start-emacs-server)

(provide 'init-core)
;;; init-core.el ends here
