;;; early-init.el --- Early startup settings -*- lexical-binding: t; -*-

;; Keep package activation under init.el control.
(setq package-enable-at-startup nil)

(setq frame-resize-pixelwise t)

;; Keep TTY defaults intact and let explicit frame parameters take precedence.
(let ((pgtk (alist-get 'pgtk window-system-default-frame-alist)))
  ;; A daemon has no initial GUI frame.  Size each PGTK client instead.
  (dolist (param '((width . 160) (height . 35)))
    (if (daemonp)
        (setf (alist-get (car param) pgtk) (cdr param))
      (setf (alist-get (car param) initial-frame-alist) (cdr param))))
  (setf (alist-get 'pgtk window-system-default-frame-alist) pgtk))

(provide 'early-init)
;;; early-init.el ends here
