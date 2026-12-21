;;; init-keyboard.el --- System keyboard layouts -*- lexical-binding: t; -*-

(use-package reverse-im
  :ensure t
  :demand t
  :custom
  (reverse-im-input-methods '("russian-computer"))
  :config
  (unless reverse-im-mode (reverse-im-mode 1)))

(provide 'init-keyboard)
;;; init-keyboard.el ends here
