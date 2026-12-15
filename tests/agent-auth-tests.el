;;; agent-auth-tests.el --- Agent authentication regression tests -*- lexical-binding: t; -*-

(require 'ert)
(require 'map)
(require 'use-package)

;; Load the real configuration and installed adapter, without starting an agent.
;; Defer unrelated packages and suppress installation during this test.
(let ((use-package-always-ensure nil)
      (use-package-always-defer t)
      (use-package-ensure-function #'ignore))
  (require 'init-agents))
(require 'agent-shell-qwen)

(ert-deftest my/qwen-authentication-uses-environment ()
  (let ((process-environment (copy-sequence process-environment)))
    (setenv "DASHSCOPE_API_KEY" "test-key-not-a-secret")
    (let ((provider (map-elt agent-shell-qwen-authentication :openai-api-key)))
      (should (functionp provider))
      (should-not (map-elt agent-shell-qwen-authentication :login))
      (should (equal (funcall provider) "test-key-not-a-secret")))))

(ert-deftest my/qwen-authentication-reads-key-lazily ()
  (let ((process-environment (copy-sequence process-environment))
        (provider (map-elt agent-shell-qwen-authentication :openai-api-key)))
    (should (functionp provider))
    (setenv "DASHSCOPE_API_KEY" "first-test-key")
    (should (equal (funcall provider) "first-test-key"))
    (setenv "DASHSCOPE_API_KEY" "second-test-key")
    (should (equal (funcall provider) "second-test-key"))))

(ert-deftest my/qwen-authentication-missing-key ()
  (let ((process-environment (copy-sequence process-environment)))
    (setenv "DASHSCOPE_API_KEY" nil)
    (let ((provider (map-elt agent-shell-qwen-authentication :openai-api-key)))
      (should (functionp provider))
      (should-not (funcall provider)))))

;;; agent-auth-tests.el ends here
