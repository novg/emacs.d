;;; init-api.el --- API clients -*- lexical-binding: t; -*-

(use-package restclient
  :ensure t
  :mode ("\\.http\\'" . restclient-mode))

(use-package grpclient
  :ensure t
  :mode ("\\.grpc\\'" . grpclient-mode))

(provide 'init-api)
;;; init-api.el ends here
