;;; early-init.el --- Early startup settings -*- lexical-binding: t; -*-

;; Keep package activation under init.el control.
(setq package-enable-at-startup nil)

;; Set the initial graphical frame geometry before it is created.
(setq frame-resize-pixelwise t)
(setf (alist-get 'width initial-frame-alist) 160
      (alist-get 'height initial-frame-alist) 35)

(provide 'early-init)
;;; early-init.el ends here
