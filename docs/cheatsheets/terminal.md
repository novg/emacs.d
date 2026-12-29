# Терминал, сборка и тестирование

Памятка для host-native конфигурации Emacs на Debian с Bash, mise и .NET.

## Терминалы

| Команда | Действие |
|---|---|
| `M-x eat` | Основной интерактивный терминал |
| `C-u M-x eat` | Запросить новую терминальную сессию |
| `M-x eshell` | Встроенная оболочка Emacs Lisp |
| `M-x shell` | Внешняя оболочка в Comint |
| `M-x eat-semi-char-mode` | Обычная интерактивная работа |
| `M-x eat-emacs-mode` | Навигация, выделение и копирование |
| `M-x eat-char-mode` | Передача клавиш терминальному приложению |

Открывай терминал из файла нужного проекта. Проверка окружения:

```bash
pwd
echo "$BASH_VERSION"
mise current
dotnet --version
command -v codex
git branch --show-current
```

Bash, Starship и mise настраиваются на хосте. Emacs добавляет пути toolchain через config/init-core.el. Eat — терминал, agent-shell — интерфейс агента.

## Сборка

| Команда | Действие |
|---|---|
| `C-x p c` (`M-x project-compile`) | Выполнить команду из корня проекта |
| `M-x compile` | Выполнить команду из текущего рабочего каталога |
| `M-x recompile` | Повторить последнюю команду сборки |
| `M-g n` / `M-g p` | Следующая / предыдущая распознанная ошибка |
| `M-g e` | Consult Compile Error |
| `RET` в Compilation | Перейти к распознанной диагностике |
| `g` в Compilation | Повторить сборку |
| `q` в Compilation | Скрыть окно |
| `M-p` / `M-n` при вводе команды | История команд |

```bash
dotnet build
dotnet test
```

Если в корне несколько решений, укажи нужный .sln или .csproj. Перед запуском сохрани исходные файлы. Compilation Mode позволяет перейти к строке ошибки, если её формат распознаётся.

Если проект уже содержит штатные задачи `mise`, `make` или `just`, используй соответствующую команду через `C-x p c` (например `mise run build`, только если такая задача существует). Для диагностики можно вызвать нативный инструмент напрямую. Перед тестами проверь целевое окружение и тестовую БД. [Работа с проектами](projects.md).

## Тестирование .NET

Примеры рассчитаны на VSTest; названия проектов и методов условные.

```bash
dotnet test
dotnet test tests/My.Tests/My.Tests.csproj
dotnet test --filter 'FullyQualifiedName~ServiceTests'
dotnet test --filter 'FullyQualifiedName~ShouldSaveParameter'
dotnet test --no-build
dotnet test --logger 'console;verbosity=detailed'
```

`--no-build` используй только после актуальной сборки. Некоторые stack trace упавших тестов Compilation Mode не распознаёт: тогда перейди в файл вручную. Для Microsoft.Testing.Platform параметры могут отличаться.

Цикл: изменение → сохранение → сборка/тест → анализ ошибки → исправление → recompile → Magit.

## Docker Compose

Из каталога с нужным Compose-файлом:

```bash
docker compose ps
docker compose config
docker compose up -d
docker compose logs --tail=100
docker compose logs -f
docker compose logs -f postgres
docker compose stats
docker compose stop
```

Подставь фактическое имя сервиса. Запускай и останавливай только нужное окружение разработки. Не используй down -v без осознанного решения удалить тома. Для прерывания просмотра логов отправь Ctrl+C в терминал Eat в интерактивном режиме.

## Поиск и копирование логов

В Eat переключись в `M-x eat-emacs-mode`. `C-s` / `C-r` — обычный инкрементальный поиск, `C-c s l` — Consult Line, `C-SPC` начинает выделение, `M-w` копирует, `M-<` / `M->` переходят к началу/концу буфера. Вернись в `M-x eat-semi-char-mode` для ввода команд.

Удобно держать отдельную вкладку Infrastructure: два терминала для управления и логов, рядом Compose-файл. `C-x t 2` создаёт вкладку, `C-x t r` переименовывает, `C-x t o` переключает. Не передавай секреты из логов агенту.

## Разделение инструментов

Eat — интерактивные CLI и Docker; Compilation Mode — сборка и тесты; Eglot — навигация и диагностика; Magit — Git и ревью; Agent Shell — агентная работа. Отладчик C# будет описан отдельно после настройки DAP.
