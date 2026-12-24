;;; tasks-tests.el --- Task storage tests -*- lexical-binding: t; -*-

(require 'ert)
(require 'init-tasks)

(defmacro my/task-test-tree (&rest body)
  "Run BODY in a disposable tree with an isolated home."
  (declare (indent 0))
  `(let* ((tree (file-truename (make-temp-file "tasks-" t)))
          (home (expand-file-name "home" tree))
          (alma (expand-file-name "Documents/repos/alma" home))
          (repo (expand-file-name "apps/app/" alma))
          (local (expand-file-name ".workflows" repo))
          (shared (expand-file-name ".workflows" alma))
          (truename (symbol-function 'file-truename)))
     (unwind-protect
         (progn
           (make-directory repo t)
           (cl-letf (((symbol-function 'file-truename)
                      (lambda (path &rest args)
                        (if (equal path "~/") home
                          (apply truename path args)))))
             ,@body))
       (delete-directory tree t))))

(ert-deftest my/task-standalone ()
  (my/task-test-tree
    (should (equal (my/task--workflows-root repo) local))
    (should-not (file-exists-p local))
    (make-directory local)
    (should (equal (my/task--workflows-root repo) local))))

(ert-deftest my/task-nearest ()
  (my/task-test-tree
    (let ((other (expand-file-name "libs/lib" alma))
          (near (expand-file-name "apps/.workflows" alma)))
      (make-directory other t)
      (make-directory shared)
      (should (equal (my/task--workflows-root repo) shared))
      (make-directory near)
      (should (equal (my/task--workflows-root repo) near))
      (make-directory local)
      (should (equal (my/task--workflows-root repo) local))
      (should (equal (my/task--workflows-root other) shared)))))

(ert-deftest my/task-home-boundary ()
  (my/task-test-tree
    (make-directory (expand-file-name ".workflows" tree))
    (should (equal (my/task--workflows-root repo) local))
    (let ((top (expand-file-name ".workflows" home))
          (outside (expand-file-name "home2/app" tree)))
      (make-directory top)
      (should (equal (my/task--workflows-root repo) top))
      (make-directory outside t)
      (make-directory (expand-file-name "home2/.workflows" tree))
      (should (equal (my/task--workflows-root outside)
                     (expand-file-name ".workflows" outside))))))

(ert-deftest my/task-invalid-storage ()
  (my/task-test-tree
    (make-directory shared)
    (dolist (target (list shared (expand-file-name "missing" tree) nil))
      (if target (make-symbolic-link target local) (write-region "" nil local nil 'silent))
      (should-error (my/task--workflows-root repo) :type 'user-error)
      (delete-file local))))

(ert-deftest my/task-git-and-alias ()
  (my/task-test-tree
    (make-directory shared)
    (make-symbolic-link (expand-file-name "Documents/repos" home)
                        (expand-file-name "repos" home))
    (let ((default-directory (expand-file-name "repos/alma/apps/app/src/" home)))
      (make-directory default-directory)
      (should (zerop (process-file "git" nil nil nil "init" "-q" repo)))
      (should (equal (my/task--root) repo))
      (should (equal (my/task--workflows-root (expand-file-name "../")) shared)))))

(ert-deftest my/task-browse-shared ()
  (my/task-test-tree
    (let* ((dir (expand-file-name "tasks/current/AB-1/" shared))
           (issue (expand-file-name "tracker/[AB-1]_example.md" dir))
           (page (expand-file-name "wiki/page.md" dir)))
      (dolist (path (list issue page))
        (make-directory (file-name-directory path) t)
        (write-region "" nil path nil 'silent))
      (cl-letf (((symbol-function 'my/task--root) (lambda () repo))
                ((symbol-function 'my/task--current-key) (lambda (root) (should (equal root repo)) "AB-1"))
                ((symbol-function 'dired) #'identity)
                ((symbol-function 'find-file) #'identity)
                ((symbol-function 'completing-read) (lambda (_ choices &rest _) (car choices))))
        (should (equal (my/task-browse) dir))
        (should (equal (my/task-open-issue) issue))
        (should (equal (my/task-open-wiki) page))
        (dolist (file (list issue page))
          (delete-file file)
          (make-symbolic-link "/dev/null" file))
        (should-error (my/task-open-issue) :type 'user-error)
        (should-error (my/task-open-wiki) :type 'user-error)
        (make-directory local)
        (should-error (my/task-browse) :type 'user-error)
        (make-symbolic-link (expand-file-name "tasks" shared) (expand-file-name "tasks" local))
        (should-error (my/task-browse) :type 'user-error)))))

(ert-deftest my/task-download-from-repository ()
  (my/task-test-tree
    (make-directory shared)
    (let ((my/task-fetch-script (locate-library "init-tasks"))
          calls buffers)
      (unwind-protect
          (cl-letf (((symbol-function 'my/task--root) (lambda () repo))
                    ((symbol-function 'my/task--current-key) (lambda (_) "AB-1"))
                    ((symbol-function 'pop-to-buffer) (lambda (buffer) (push buffer buffers)))
                    ((symbol-function 'make-process)
                     (lambda (&rest args)
                       (should (equal default-directory repo))
                       (push (cddr (plist-get args :command)) calls))))
            (my/task-fetch)
            (my/task-refresh)
            (my/task-fetch-key "AB-2")
            (should (equal (reverse calls) '(("AB-1") ("AB-1" "--refresh") ("AB-2")))))
        (mapc #'kill-buffer buffers)))))

(provide 'tasks-tests)
;;; tasks-tests.el ends here
