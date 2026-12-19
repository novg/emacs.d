# emacs.d

Небольшая конфигурация Emacs для эксперимента с agent-first C# workflow.

## Архитектура

Emacs работает полностью на хосте. Никаких `devcontainer exec`, `alma-dev-instance`
или контейнерных wrapper-ов больше нет.

```text
Emacs
├── Magit -> host Git / GPG / SSH
├── Eglot -> host csharp-ls
├── Codex -> host codex -> mise Codex
├── Claude Code -> host Claude CLI
├── Antigravity (agent-shell) -> agy-proxy acp -> mise agy
├── OpenCode (agent-shell) -> opencode acp
└── Qwen Code (agent-shell) -> qwen --acp

Docker
└── db / adminneo / saa / saa-front
    управляются отдельным novg/alma-dev
```

Toolchain и инфраструктуру предоставляет `novg/alma-dev`. Этот репозиторий отвечает только
за Emacs.

## Структура конфигурации

`init.el` загружает модули из `config/` в исходном порядке инициализации.
Настройки и сочетания клавиш находятся рядом с соответствующими пакетами.

| Модуль | Назначение |
| --- | --- |
| `config/init-core.el` | Окружение хоста, базовые настройки, кеш, package.el, custom.el и Emacs Server |
| `config/init-completion.el` | Completion и поиск |
| `config/init-ui.el` | Темы и иконки |
| `config/init-dired.el` | Dired и Git-статусы |
| `config/init-modeline.el` | Doom Modeline и ветка Git |
| `config/init-help.el` | Which-key и Helpful |
| `config/init-diff-hl.el` | Diff-hl и интеграция с Magit |
| `config/init-markdown.el` | Markdown и mpls |
| `config/init-navigation.el` | Avy, Expand Region, Ace Window, Wgrep |
| `config/init-keyboard.el` | Раскладки, меню команд и подтверждения |
| `config/init-editing.el` | Редактирование и рабочие пространства |
| `config/init-git.el` | Magit |
| `config/init-blame.el` | Git Blame и ссылки в коммитах |
| `config/init-terminal.el` | Eat |
| `config/init-lsp.el` | C# и Eglot |
| `config/init-agents.el` | Codex, Claude и Agent Shell |
| `config/init-agent-notifications.el` | Системные уведомления Agent Shell |
| `config/init-docs.el` | Памятки |
| `config/init-packages.el` | Обслуживание и резервное копирование пакетов |

При добавлении модуля зарегистрируй его через `require` в `init.el` и заверши файл соответствующим `provide`. Не меняй порядок загрузки без проверки зависимостей.

## Emacs Server

При интерактивном запуске Emacs запускает сервер на стандартном локальном Unix-сокете, если сервер ещё не работает. В режиме `--daemon` сервер запускает сам Emacs. В режиме `--batch` автозапуск отключён.

Проверить подключение можно командой `emacsclient --eval '(emacs-pid)'`. Команда `emacsclient -c -n` открывает новый фрейм и сразу возвращает управление терминалу.

## Requirements

- Emacs 30+;
- выполненный `alma-dev/bootstrap.sh`;
- `~/.local/bin` и mise toolchain, созданные `alma-dev`;
- `csharp-ls` для C#;
- Codex и Claude Code из того же mise toolchain.

GUI Emacs сам добавляет mise shims и `~/.local/bin` в `exec-path`, поэтому не зависит от
запуска из терминала. Простые переменные из `~/.config/alma-dev/env` тоже подхватываются
напрямую.

## Интерфейс и навигация

Пакеты устанавливаются автоматически через package.el. При ошибке 404 от MELPA
выполни `M-x package-refresh-contents` и перезапусти Emacs.

- Vertico, Orderless, Consult, Marginalia, Embark и Embark Consult: стандартный completion API вместо Helm.
- Corfu и Cape: автодополнение в программных буферах, включая Eglot и дополнительные CAPF.
- Diff-hl: индикаторы изменений Git и обновление после операций Magit.
- Modus Themes: встроенная светлая тема modus-operandi по умолчанию, если пользователь не выбрал другую.
- Doom Modeline, Nerd Icons, Nerd Icons Completion и Nerd Icons Dired: строка состояния и иконки.
- Which-key и Helpful: подсказки клавиш и расширенная справка.
- Savehist и Recentf: история minibuffer и недавние файлы в ~/.cache/emacs/.

Для корректного отображения иконок один раз выполни `M-x nerd-icons-install-fonts`,
затем перезапусти Emacs. Для поиска через Consult Ripgrep нужен `rg` на хосте
(в Debian: `sudo apt install ripgrep`). Тему можно выбрать через `M-x load-theme`,
например modus-vivendi для тёмного оформления.

| Клавиши | Действие |
| --- | --- |
| M-x | Выбор команды |
| C-x C-f | Открыть файл |
| C-x b | Consult Buffer |
| C-x p f | Файл проекта |
| C-s / C-r | Инкрементальный поиск вперёд / назад |
| C-c s l | Consult Line |
| C-c s L | Consult Line Multi |
| M-g g | Перейти к строке |
| M-g i | Символы буфера |
| M-g e | Ошибки компиляции |
| M-y | История kill-ring |
| C-c s r | Ripgrep |
| C-c s f | Поиск файлов |
| C-c s h | История minibuffer |
| C-. | Embark Act |
| C-; | Embark DWIM |
| C-h f / v / k / x | Helpful |
| C-c h | Открыть памятку |
| C-c a | Agent Shell |
| C-c A | Agent Shell Manager |
| C-c U | Обслуживание пакетов |
| C-c x | Codex |
| C-c C-' | Claude Code |
| C-x g | Magit |
| C-x C-j | Dired: каталог текущего файла |
| C-c g b | Переключить Git Blame |
| C-c g m | Коммит текущей строки в Magit |

Orderless позволяет вводить несколько частей имени через пробел в произвольном порядке.
Проверка после обновления: запусти Emacs, открой C# файл, проверь completion Eglot,
Consult Ripgrep, Dired, Magit и все три агентных интерфейса.

## Сочетания клавиш в русской раскладке

При запуске Emacs включает [reverse-im](https://github.com/a13/reverse-im.el).
Пакет использует таблицу `russian-computer`, чтобы команды работали на тех же
физических клавишах в русской и английской раскладках. Системную раскладку
по-прежнему переключает Caps Lock. Настройки метода ввода Emacs сохраняются.
Команда `M-x reverse-im-mode` отключает режим до повторного вызова или перезапуска.

Модуль `config/init-keyboard.el` использует таблицу reverse-im из родительской
карты `function-key-map`. Общий обработчик в `key-translation-map` распознаёт
помеченные карты выбора. Существующие трансляции и явные привязки кириллицы
имеют приоритет. Поиск, обычный минибуфер и свободный ввод символа сохраняют
кириллицу.

- В Transient и меню действий `project-switch-project` работают русские
  эквиваленты английских клавиш. Меню Transient принимает их ещё до появления
  подсказки. При приостановке меню можно снова вводить текст.
- В запросах `y-or-n-p` переводятся только `н`, `т`, `Н`, `Т` в `y`, `n`, `Y`, `N`.
  Это касается и вопроса о выходе с несохранёнными изменениями.
- В `read-char-choice` и `read-char-from-minibuffer` перевод доступен только
  для символов, которые Emacs явно назначил допустимыми ответами.

Запрос `Save file` читает событие напрямую через `map-y-or-n-p`. Для него
действуют отдельные условные ответы в `query-replace-map`. Диалоги KDE и
интерактивная замена текста не меняются. При выключении reverse-im все
дополнительные переводы отключаются.

### Ручная проверка в KDE Plasma 6, Wayland и Emacs 30.1 PGTK

1. Перезапусти Emacs. В английской раскладке выполни `M-: reverse-im-mode RET`.
   Ожидается `t`. Открой новый временный файл и оставь метод ввода Emacs выключенным.
2. Переключись на русский через Caps Lock. Набери «Привет» и проверь сочетания по таблице.
   В минибуфере закрой каждый запрос через `C-п` перед следующей проверкой.

| Русская | Английская | Ожидаемый результат |
| --- | --- | --- |
| `C-ч C-ы` | `C-x C-s` | Файл сохранён, текст остался кириллическим |
| `C-ч C-а` | `C-x C-f` | Открывается запрос имени файла, в нём можно набрать «тест» |
| `C-п` | `C-g` | Запрос закрывается |
| `M-ч` | `M-x` | Открывается выбор команды |
| `C-с г` | `C-c u` | После добавления символа undo-fu отменяет изменение |
| `C-M-а` | `C-M-f` | В начале выражения `(abc)` курсор перемещается за закрывающую скобку |

3. Верни английскую раскладку через Caps Lock и повтори проверки во втором столбце.
4. Нажми `C-\`. Проверь, что Emacs, как и раньше, включает выбранный метод ввода
   или предлагает его выбрать. Верни исходное состояние.

#### Меню, ввод текста и сохранение

Выполняй проверки в отдельном Emacs с временным файлом. В примерах указаны
английские надписи на физических клавишах. Повтори проверки на обеих раскладках,
переключая их через Caps Lock.

| Действие | Ожидаемый результат |
| --- | --- |
| Быстро нажми `C-c E e`, не дожидаясь подсказки | Откроется Eshell проекта. В русской раскладке последняя клавиша даёт `у` |
| В меню `C-c E` нажми `C-z`, набери `утёнок` в текстовом буфере, вызови `M-x transient-resume` и нажми `e` | Пока меню приостановлено, вводится текст. После возобновления открывается Eshell |
| В Git-репозитории вызови `M-x magit-dispatch`, нажми `c`, затем `-a` | Откроется Commit, переключится `--all`. Верни параметр и выйди через `C-g`, не выполняя коммит |
| Повтори с `l` и `-p` | В Log переключится `--patch`. Верни параметр и закрой меню |
| В Dired нажми `e` на файле, в Magit Status нажми `c` | Откроются файл и меню Commit соответственно |
| Набери `утёнок` в тексте, Agent Shell, поиске `C-s` и запросе имени файла | Сохраняется кириллица. Отмени запросы, сообщение агенту не отправляй |
| Из внешнего редактора открой Emacs Everywhere, набери `утёнок` и заверши ввод через `C-c C-c` | Текст вернётся в исходное окно без изменения раскладки |
| Выключи `M-x reverse-im-mode`, затем снова включи и повтори проверку Eshell | Русские альтернативы действуют только при включённом режиме |
| В тексте `утка утка` вызови `M-x query-replace`, замени `утка` на `гусь`, ответь английскими `n`, `y` | Получится `утка гусь` |
| Измени файл, нажми `C-x s`, ответь `т`, затем повтори с `C-g` | В первом случае сохранение пропущено, во втором запрос отменён. Изменения остаются в буфере |
| Нажми `C-x C-c`, ответь `н` в запросе `Save file` | Emacs завершится, после повторного открытия видны изменения. Повтори с английской `y` |

Для команд через `M-x` набирай имя на английском и переключай раскладку
перед проверкой меню.

#### Выбор действия и выход без сохранения

1. Нажми `C-x p p`. Проверь свободный ввод кириллицы при поиске проекта.
   После выбора проекта проверь по очереди `а` (файл), `п` (поиск), `в` (каталог),
   `м` (VC-Dir), `у` (Eshell), `щ` (другая команда). Для каждого действия заново
   открой меню. При необходимости отмени следующую команду через `C-g`.
2. Выполни `M-: (read-char-choice "Pick f/e: " '(?f ?e)) RET`.
   Русская `а` должна вернуть код `f` (102), `у` — код `e` (101).
3. В отдельном Emacs измени только временный файл. Нажми `C-x C-c`, ответь
   `т` на `Save file`, затем `т` на `Modified buffers exist; exit anyway?`.
   Emacs останется открыт, правка останется в буфере.
4. Повтори выход с ответами `т`, затем `н`. Emacs закроется без сохранения
   правки. Снова открой файл и проверь исходный текст. Для английской
   раскладки соответствующие пары — `n n` и `n y`.

Из корня конфигурации запусти проверки в отдельных процессах Emacs.

```sh
emacs -Q --batch -L config \
  --eval '(progn (require (quote package)) (package-initialize))' \
  -l tests/editing-tests.el -l tests/keyboard-tests.el \
  -f ert-run-tests-batch-and-exit
```

## Редактирование и рабочие пространства

- Markdown Mode: планы, документация и памятки.
- Avy, Expand Region и Ace Window: быстрая навигация, выделение и выбор окон.
- Wgrep: редактирование экспортированных результатов поиска.
- Undo-fu и Undo-fu-session: отмена, повтор и сохранение истории отмены в ~/.cache/emacs/undo/.
- Indent Bars и Rainbow Delimiters: визуальные подсказки в программных буферах.
- Встроенные Winner, Repeat, Save Place, Electric Pair, Show Paren, Pixel Scroll Precision и Tab Bar.
- Electric Pair включается локально в программных буферах, плавная прокрутка — только в графическом Emacs.

| Клавиши | Действие |
| --- | --- |
| C-c j | Avy: перейти к видимому тексту |
| C-c e | Расширить выделение |
| M-o | Выбрать окно |
| C-c u | Undo |
| C-c r | Redo |
| C-c Left / Right | Winner: предыдущая / следующая конфигурация окон |
| C-x t 2 | Новая вкладка |
| C-x t o | Следующая вкладка |
| C-x t 0 | Закрыть вкладку |

Подробнее: [памятка по редактированию и рабочим пространствам](docs/cheatsheets/editing.md).

## Emacs Everywhere

Проверено на Debian 13, KDE Plasma 6.3.6 (Wayland) и Emacs 30.1 PGTK.
При первом запуске конфигурация устанавливает пакет из MELPA через
`use-package`. Библиотека загружается при первом вызове. Обновления доступны
через меню обслуживания пакетов. Платформу и внешние команды пакет выбирает
самостоятельно. В проверенном окружении он использует dotool для вставки,
wl-copy для копирования и kdotool для работы с окнами.

По умолчанию Emacs Everywhere открывает временный буфер в режиме Markdown
(`markdown-mode`) вместо Org. Действуют существующие настройки Markdown
из `config/init-markdown.el`.

### Системные зависимости

Установите wl-clipboard, Pandoc, kdotool и инструменты сборки dotool.
Команда для kdotool предполагает установленный mise.

```sh
sudo apt install wl-clipboard pandoc git golang-go build-essential pkg-config libxkbcommon-dev
mise use -g github:jinliu/kdotool@0.3.0
```

Соберите [dotool](https://git.sr.ht/~geb/dotool) из проверенного тега
`1.6`. Для загрузки модулей Go нужен доступ к сети.

```sh
git clone --branch 1.6 --depth 1 https://git.sr.ht/~geb/dotool
cd dotool
./build.sh
install -Dm755 dotool "$HOME/.local/bin/dotool"
```

Устанавливается только бинарный файл dotool. Не запускайте
`./build.sh install` — в версии 1.6 он также устанавливает dotoold,
dotoolc и правило udev. Генератор документации scdoc для сборки
бинарного файла не нужен.

### Доступ к /dev/uinput

Через [uinput](https://docs.kernel.org/input/uinput.html) процесс может
создавать виртуальные устройства ввода. Любая программа с правами группы
`uinput` сможет имитировать нажатия клавиш и действия мыши, в том числе
вводить команды в активном терминале. Доступ распространяется на все
процессы пользователя с этой группой, включая недоверенный код.
Предоставляйте его только доверенным пользователям. Группа `input` не нужна.

Для первичной настройки создайте отдельную группу, если её ещё нет,
и добавьте в неё свою учётную запись.

```sh
getent group uinput || sudo groupadd --system uinput
sudo usermod -aG uinput "$USER"
```

Поместите в `/etc/udev/rules.d/80-dotool.rules` строку

```udev
KERNEL=="uinput", GROUP="uinput", MODE="0620", OPTIONS+="static_node=uinput"
```

Перезагрузите систему для применения правила и обновления состава групп.
Проверьте через `id` и `ls -l /dev/uinput`, что сеанс получил группу
`uinput`, а устройство принадлежит `root:uinput` с правами `crw--w----`.
Если доступ уже настроен, повторять эти действия не нужно.

### Редактирование

В запущенном Emacs проверьте пути через `M-:` и выражение
`(mapcar #'executable-find '("dotool" "wl-copy" "kdotool" "pandoc"))`.
Значение `nil` означает, что соответствующая программа не найдена.

Установите курсор в поле ввода и нажмите глобальное сочетание KDE `Meta+E`.
Для вызова Emacs Everywhere через запущенный Emacs Server можно также
выполнить команду, сохранив фокус в целевом окне.

```sh
emacsclient --eval '(emacs-everywhere)'
```

Во временном фрейме нажмите `C-c C-c`, чтобы завершить редактирование
и вставить текст в исходное окно, или `C-c C-k`, чтобы отменить ввод.

В версии 0.3.0 ([коммит 09a6a64](https://github.com/tecosaur/emacs-everywhere/commit/09a6a64))
команда `M-x emacs-everywhere-check-health` выводит
`Some capabilities are missing` даже при успешных проверках. В ветке
`(consp cmd)` она устанавливает `missing-capability` в `t` и одновременно
выводит ✓. Проверяйте каждую строку отчёта. В последующих версиях
поведение может измениться.

В нашем окружении возврат фокуса в Firefox и вставка многострочного
текста с кириллицей прошли успешно. Активировать Yakuake через kdotool
при проверке не удалось.

## Markdown Preview

Установка mpls через mise:

```sh
mise use -g go@latest
mise use -g 'go:github.com/mhersson/mpls@0.24.0'
mpls --version
```

- `C-c m` — подключить Eglot к mpls и открыть живой предпросмотр всего Markdown-документа в браузере; повторный вызов открывает предпросмотр снова.
- `C-c C-c p` — резервный предпросмотр через Pandoc с подсветкой кода.
- `C-c C-c l` — стандартный живой предпросмотр EWW (без JavaScript/Mermaid).
- `M-x eglot-shutdown` — остановить LSP-сервер текущего Markdown-проекта.

mpls поддерживает Mermaid внутри документа, подсветку кода, GFM и локальные изображения. Предпросмотр запускается по запросу, а не при каждом открытии Markdown. Для расположения исходника и браузера рядом используй средства оконного менеджера. Тема предпросмотра — light, подсветка кода — github.

Сервер слушает loopback; однако внешние изображения/ссылки и PlantUML могут обращаться к сети, поэтому не используй внешние ресурсы и PlantUML в конфиденциальной документации без отдельной проверки. Для запуска не нужны Mermaid CLI, локальный npm-проект или собственный Python-сервер. Для резервных команд Pandoc устанавливается отдельно: `sudo apt install pandoc`.

Проверка: открой сохранённый Markdown-файл, нажми C-c m, проверь диаграмму Mermaid и блок csharp, затем измени текст без сохранения. При проблеме проверь `M-: (executable-find "mpls")` и `M-x eglot-events-buffer`.

## Обслуживание пакетов

`C-c U` (или `M-x my/package-menu`) открывает Transient-меню. `l` показывает установленные версии, `r` проверяет архивы и Git upstream, `u` обновляет выбранный подтверждённый пакет, `U` — все подтверждённые обновления с одним полным снимком `package-user-dir`. Восстановление выполняется только после закрытия всех процессов Emacs, включая daemon. См. [памятку](docs/cheatsheets/packages.md). Результаты проверки сохраняются на диске на 24 часа; неизвестные состояния не обновляются. Автоматического обновления и удаления старых снимков нет.

## Памятки

- [Обслуживание пакетов](docs/cheatsheets/packages.md)
- [Agent-shell — работа с AI-агентами](docs/cheatsheets/agent-shell.md)
- [Magit — Git и ревью изменений](docs/cheatsheets/magit.md)
- [Редактирование и рабочие пространства](docs/cheatsheets/editing.md)
- [Навигация и поиск — Vertico, Consult, Orderless, Embark](docs/cheatsheets/navigation.md)
- [C# — Eglot, Corfu, Cape](docs/cheatsheets/csharp.md)
- [Markdown — редактирование и предпросмотр](docs/cheatsheets/markdown.md)
- [Терминал, сборка и тестирование](docs/cheatsheets/terminal.md)
- [Окна, буферы и вкладки](docs/cheatsheets/windows.md)
- [Повседневная работа — Dired, справка и оформление](docs/cheatsheets/daily.md)
- [Markdown — редактирование, оглавление и предпросмотр](docs/cheatsheets/markdown.md)

Рекомендуемый порядок обучения: navigation → windows → editing → csharp → daily. Памятки agent-shell и magit описывают основной цикл агентной разработки.

В Emacs нажми `C-c h` (или `M-x my/open-cheatsheet`), выбери памятку через Vertico и нажми `RET`. Новые Markdown-файлы в `docs/cheatsheets/` автоматически появятся в списке после добавления в локальную конфигурацию.

## C#

C# buffers автоматически запускают Eglot с `csharp-ls`.

`C-S-SPC` (Ctrl+Shift+Space) в буфере Eglot открывает подсказку сигнатур и документации через Eldoc Box. Помести курсор внутри скобок вызова метода. Содержимое зависит от ответа языкового сервера. Всплывающее окно вызывается вручную в графическом Emacs; альтернативная команда — `M-x eldoc-doc-buffer`.

```text
M-x eglot
M-x eglot-reconnect
M-x xref-find-definitions
M-x xref-find-references
```

## Agents

```text
M-x codex
C-c x

M-x claude-code-ide-check-status
M-x claude-code-ide
C-c C-'
```

Codex запускается напрямую на хосте через `codex` из mise toolchain.
Claude Code также запускается напрямую на хосте.

### Эксперимент: agent-shell (ACP)

Существующие клиенты Codex и Claude Code сохранены. `agent-shell` устанавливается через MELPA; ACP-адаптеры нужно отдельно установить на хосте с активным mise toolchain:

```sh
mise use -g 'npm:@agentclientprotocol/claude-agent-acp'
mise use -g 'npm:@agentclientprotocol/codex-acp'
mise reshim
command -v claude-agent-acp codex-acp
```

Перезапусти Emacs. Открой файл проекта и вызови `M-x agent-shell`, затем выбери Claude или Codex. `C-u M-x agent-shell` создаёт новую сессию. Проверь, что оба адаптера доступны через `M-: (executable-find "claude-agent-acp")` и аналогично для `codex-acp`. При необходимости настрой аутентификацию согласно [документации agent-shell](https://github.com/xenodium/agent-shell); доступ по подписке и возможные расходы зависят от провайдера и адаптера.

### OpenCode и Qwen Code (ACP)

Проверено 15 декабря 2026 года: Agent Shell 1.0.5, OpenCode 2.5.1 и Qwen Code 0.30.0. Используются штатные модули agent-shell и команды `opencode acp`, `qwen --acp`; отдельные адаптеры не нужны. Установка CLI через mise:

```sh
mise use -g 'npm:opencode-ai@latest'
mise use -g 'npm:@qwen-code/qwen-code@latest'
mise reshim
opencode --version
qwen --version
```

В `alma-dev` CLI входят в общий toolchain; для опционального подключения MCP выполни из его checkout `bash host/setup-agents.sh` (или `bash bootstrap.sh --agents` при развёртывании).

Для Alibaba Model Studio Standard (Singapore) добавь локально `DASHSCOPE_API_KEY` в `~/.config/alma-dev/env`. Qwen ACP использует `agent-shell-qwen-authentication` с отложенным чтением переменной через `:openai-api-key`; OAuth для этого сценария не нужен. OpenCode использует собственную конфигурацию провайдера Alibaba (international, не Alibaba CN). Не записывай ключи в Git или JSON с настройками. После изменения окружения перезапусти Emacs и агентские процессы.

Открой учебный проект, нажми `C-c a` и выбери OpenCode или Qwen Code. Для модели и режима используй заголовок буфера или Manager (`C-c A`, `M` и `m`). Проверены qwen4-max и kimi-k3, в том числе Low. Для контролируемой работы OpenCode использует Build с правилами edit/shell → ask, Qwen — Default. Проверены запросы разрешений, diff, отказ, отложенные разрешения и уведомления. Не считай эти механизмы изоляцией данных.

Глобальные MCP-конфиги: `~/.config/opencode/opencode.json` (с учётом XDG_CONFIG_HOME) и `~/.qwen/settings.json`. Проверены Context7, Microsoft Learn и Roslyn Navigator; Context7 получает ключ из `CONTEXT7_API_KEY`. Оба агента обнаруживают общие skills в `~/.agents/skills` без дополнительных симлинков. Перед использованием внешних моделей проверяй доступность корпоративных skills, MCP и данных: разрешение редактирования не предотвращает передачу контекста провайдеру. Используй только одобренные проекты и данные.

В OpenCode 2.5.1 первый `opencode mcp list` в новом каталоге иногда показывает пустой список; повтори проверку через несколько секунд. Qwen ACP может выдавать предупреждение `craft/drainMidTurnQueue`, не препятствовавшее проверенным сценариям. Причины этих особенностей окончательно не установлены.

Для контроля расходов проверяй Free Quota и Cost в Model Studio и оставляй Stop-on-Exhaust включённым для моделей с бесплатной квотой. Контекст в заголовке Agent Shell не является остатком квоты. Для независимых задач создавай новые сессии.

Регрессионные тесты авторизации без сетевых запросов:

```sh
emacs -Q --batch -L config \
  --eval '(progn (require (quote package)) (package-initialize))' \
  -l tests/agent-auth-tests.el \
  -f ert-run-tests-batch-and-exit
```

### Agent Shell Manager

`C-c A` открывает или закрывает диспетчер сессий в нижней части фрейма. Пакет `agent-shell-manager` устанавливается через `package-vc` с GitHub. Список обновляется автоматически; `RET` переключается на выбранную сессию и скрывает диспетчер. `g` обновляет список, `q` закрывает окно. Подробные команды приведены в памятке Agent Shell.

### Permission Transient

Пакет `agent-shell-permission-transient` включён по умолчанию после загрузки Agent Shell. Требуются Emacs 30.1+, agent-shell 0.60.2+ и transient 0.11.0+. Меню разрешений открывается в выбранном окне запрашивающего агента. `C-c C-p` в буфере агента открывает отложенные разрешения. Интеграция сохраняет системные уведомления KDE и счётчик разрешений диспетчера. Для возврата к штатному интерфейсу разреши или отклони все ожидающие запросы и вызови `M-x agent-shell-permission-transient-mode`. Подробности в памятке Agent Shell.

### Уведомления Agent Shell

Системные уведомления включены по умолчанию: завершение ответа, ожидание разрешения и ошибка ACP. Если буфер агента виден в активном фрейме Emacs, уведомление не показывается. Уведомления используют встроенный `notifications.el` (D-Bus), сохраняются в истории KDE при включённом Show in history. Нажатие на тело уведомления открывают буфер агента, если сервер уведомлений поддерживает действия. В KDE Wayland окно активируется через KWin Scripting API по PID экземпляра Emacs (при наличии qdbus6); в остальных окружениях используется штатная активация Emacs. При нескольких фреймах одного процесса точный выбор окна KWin не гарантируется. Отдельной кнопки Open session нет. Для диагностики вызови `M-x my/agent-notifications-test-activation` и переключись в другое приложение в течение пяти секунд; ошибки записываются в `*Messages*`. Для отключения используй `M-x customize-option RET my/agent-notifications-enabled RET`. После обновления перезапусти Emacs и создай новую сессию Agent Shell. Дополнительные пакеты не нужны.

### Antigravity (ACP)

Antigravity CLI 1.5.20 поддерживает нативный сервер `agy acp`. Установи CLI через mise и проверь `agy --version`. Конфигурация Emacs использует локальный исполняемый скрипт `~/.local/bin/agy-proxy`, который должен передавать аргументы CLI без изменений. Настрой его локально с нужными сетевыми параметрами; глобальное окружение Emacs не меняется. Проверь `agy-proxy --version` и обычную интерактивную сессию вне Emacs.

Открой файл тестового проекта, вызови `C-c a` и выбери Antigravity. При ошибке запуска проверь `M-: (file-executable-p "~/.local/bin/agy-proxy")` и значение `agent-shell-antigravity-acp-command`. Обнови agent-shell, если Antigravity отсутствует в списке. Отдельный ACP-адаптер не требуется. Проверяй доступ к рабочим данным согласно разрешениям организации.

Для сравнения с существующими клиентами проверь получение задачи, вызов скиллов, планирование, редактирование, подтверждение действий и просмотр diff в Magit. Не запускай одновременно пишущих агентов в одном рабочем дереве.

## Editing defaults

Auto Revert обновляет неизменённые в Emacs файловые буферы после внешнего редактирования. Несохранённые изменения автоматически не перезаписываются; перед работой агента сохраняй буферы. Относительные номера строк включены только в `prog-mode`.

## Git

`C-x g` открывает Magit. Git, SSH и GPG полностью host-native, поэтому подписанные commits и
credentials используют обычную конфигурацию пользователя без forwarding в контейнер.


## Git Blame

Blamer показывает автора, давность и сообщение коммита текущей строки после 500 мс бездействия. Наведение показывает одну стандартную подсказку Emacs с метаданными и темой коммита. В графическом PGTK используются собственные подсказки Emacs с цветами текущей темы и внутренними отступами. Левая или правая кнопка мыши на аннотации либо `C-c g m` открывает коммит в Magit (описание, ссылки, файлы и diff); `q` закрывает представление Magit. `C-c g b` или `M-x blamer-mode` переключает аннотацию в текущем буфере, `M-x global-blamer-mode` — глобально. Для клавиатурного просмотра коммита сохрани исходный файл. Ссылки доступны, если присутствуют в локальном сообщении коммита. GitLab API и Tracker API не используются.

## Philosophy

Редактор и development toolchain находятся на одной стороне границы — на хосте.
Контейнеры используются только как runtime infrastructure.
