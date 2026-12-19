;;; init-keyboard.el --- System keyboard layouts -*- lexical-binding: t; -*-

(require 'project)
(require 'transient)

;; Mark only command maps.  The marker is inherited even before a popup
;; appears, and is absent while a Transient menu is suspended.
(define-key transient-map [my/choice-map] 'transient)
(define-key project-prefix-map [my/choice-map] 'project)
(define-key y-or-n-p-map [my/choice-map] 'yes-no)
(define-key read-char-from-minibuffer-map [my/choice-map] 'character)

(defun my/translate-choice-key (_prompt)
  "Translate unbound Russian keys in recognized command selectors only."
  (when (and reverse-im-mode (not isearch-mode))
    (let* ((mini (minibufferp))
           (map (or overriding-terminal-local-map overriding-local-map
                    (and mini (current-local-map))))
           (kind (and map (lookup-key map [my/choice-map]))))
      (when kind
        (let* ((key (vector last-input-event))
               (keys (if (eq kind 'transient) (this-single-command-keys) key))
               (translations (keymap-parent function-key-map))
               (target (and translations (lookup-key translations key))))
          (when (and (vectorp target)
                     (not (lookup-key map keys))
                     (pcase kind
                       ('yes-no (and mini (memq (aref target 0) '(?y ?n ?Y ?N))))
                       ;; Only listed choices have this explicit binding.
                       ('character
                        (and mini (eq (lookup-key map target)
                                      #'read-char-from-minibuffer-insert-char)))
                       ((or 'project 'transient)
                        (and (not mini)
                             (lookup-key map (vconcat (substring keys 0 -1) target))))))
            target))))))

(defun my/save-response (action)
  "Offer ACTION only in save prompts, leaving query-replace unchanged."
  (and reverse-im-mode
       (memq this-command '(save-some-buffers save-buffers-kill-terminal
                            save-buffers-kill-emacs handle-delete-frame))
       action))

(use-package reverse-im
  :ensure t
  :demand t
  :custom
  (reverse-im-input-methods '("russian-computer"))
  :config
  (unless reverse-im-mode (reverse-im-mode 1))
  ;; reverse-im installs its translations as the parent of function-key-map.
  ;; Leave existing translations (including prefix maps) in place.
  (map-keymap
   (lambda (key _binding)
     (when (and (characterp key)
                (eq (aref char-script-table key) 'cyrillic)
                (memq (lookup-key key-translation-map (vector key))
                      '(nil my/translate-transient-key)))
       (define-key key-translation-map (vector key) #'my/translate-choice-key)))
   (keymap-parent function-key-map))
  (dolist (pair '(("н" . "y") ("Н" . "Y") ("т" . "n") ("Т" . "N")))
    (unless (lookup-key query-replace-map (car pair))
      (define-key query-replace-map (car pair)
                  `(menu-item "" ,(lookup-key query-replace-map (cdr pair))
                              :filter my/save-response)))))

(provide 'init-keyboard)
;;; init-keyboard.el ends here
