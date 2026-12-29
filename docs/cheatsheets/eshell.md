# Eshell

## Sessions

| Key | Action |
| --- | --- |
| M-x eshell | Standard Eshell |
| C-u M-x eshell | New session |
| C-x p e | Project Eshell |
| C-c E | Eshell session menu |
| C-x b | Switch buffer |
| C-c s h | Search command history |
| C-s / C-r | Search buffer |
| C-c C-p / C-c C-n | Previous / next prompt |
| M-p / M-n | Previous / next command |
| TAB | Standard completion |
| C-c C-c | Interrupt |
| C-c C-u | Clear input |

## Session menu (C-c E)

| Key | Action |
| --- | --- |
| e | Project Eshell |
| n | Open or reuse a named session in the project root |
| s | Switch between existing Eshell sessions |
| a | New additional Eshell |
| d | Dired |
| t | Eat terminal |

For example, open a project file, use `C-c E n` and enter `build`; repeat with `diagnostics`, then switch with `C-c E s`. A named session is identified by its project root and name. Existing sessions keep their working directory and history.

History: 10,000 entries, consecutive duplicates ignored, append on save.
Existing history and aliases stay under the standard Eshell directory.
Prompt: standard Eshell prompt, including its default nonzero exit status display.

Git pager is disabled in Eshell via buffer-local `GIT_PAGER=cat`.
Git output stays in the Eshell buffer; global Git settings are unchanged.

## Commands

- root, project-info, project-doctor
- dev-info, open-files, modified-files, emacs-processes
- branch, magit, dir, edit

## Examples

```sh
git status --short
git diff > /dev/kill
dotnet --version > /dev/clip
git ls-files > (get-buffer-create "*project-files*")
(with-current-buffer "*project-files*" (buffer-string)) | grep '\.el$'
mise exec -- dotnet --version
```

Use C-x p c for project compilation, Eat for terminal applications.
Use `alias gs 'git status'` to define persistent personal aliases.
Corfu and Bash-style history expansion are not enabled by this configuration.
