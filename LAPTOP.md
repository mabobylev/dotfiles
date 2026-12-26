# Инструкция агенту: перенос окружения на ноутбук

Прочитай этот файл целиком и выполни шаги по порядку. Не переносай старый
SwayFX/Waybar: на ноутбуке должно быть то же новое окружение, что на ПК —
Umbriel + Noctalia + Luciole.

## Цель и ограничения

- Ноутбук: Lenovo B50-45, AMD A4-6210, Radeon R3, экран `eDP-1`
  1366x768, батарея, тачпад.
- Никаких PortProton, Steam, Wine-игр и игровых правил окон. Пакеты и
  плагины, нужные только для игр, не ставить.
- Старый стек (`swayfx`, `waybar`, `swaync`, `fuzzel`, `swaylock`,
  `swayidle`, `swaybg`, `cliphist`, `pcmanfm`, `polkit-gnome`) не
  устанавливать. Темизацию делает только Noctalia, `theme-apply` больше нет.
- Слабый APU: размытие и тени выключены (это уже описано в
  `host-laptop/.config/umbriel/host.d/20-performance.toml`).
- Не менять CapsLock-переключение раскладки и не добавлять второй способ.
- Не включать `new_toward_cursor` и не менять `dwindle` без просьбы.

## 0. Проверить контекст

```sh
whoami
cat /etc/os-release | head -3
ls /sys/class/power_supply
command -v paru || command -v yay || echo "нужен AUR-помощник"
```

Ожидается Arch Linux, пользователь с sudo, батарея `BAT*`, интернет.
Если AUR-помощника нет — установить `paru` по инструкции Arch Wiki, не
изобретать свой.

## 1. Пакеты

Установить из official-репозиториев:

```sh
sudo pacman -S --needed --noconfirm \
  base-devel git stow \
  noctalia adw-gtk-theme wtype upower brightnessctl \
  python-dbus python-gobject rtkit \
  fzf jq ncdu smartmontools udiskie udisks2 slurp \
  pacman-contrib zenity imagemagick \
  tmux bat lsd starship tree-sitter-cli \
  gvfs glycin ffmpeg poppler 7zip xdg-terminal-exec just pipewire-libcamera
```

Из official-репозиториев (раньше были в AUR):

```sh
sudo pacman -S --needed --noconfirm \
  umbriel xdg-desktop-portal-umbriel luciole
```

Не устанавливать: `gpu-screen-recorder-git` (запись экрана на этом APU не
нужна), `codexbar-cli` (если на ноутбуке нет `~/.codex/auth.json`),
`win2xcur`/`python-wand` (только если реально нужен плагин курсоров).

Если `~/.codex/auth.json` уже есть и пользователь хочет Codex-метр —
дополнительно:

```sh
paru -S --needed --noconfirm codexbar-cli
```

Проверить базу: `pipewire`, `wireplumber`, `networkmanager`, `bluez`
должны быть установлены и включены (это стандартный Arch, не ломать).

## 2. Репозитории

Основной репозиторий (на ПК уже есть remote):

```sh
git clone git@github.com:mabobylev/dotfiles.git ~/.dotfiles
```

Если SSH-ключ на ноутбуке ещё не настроен — клонировать по HTTPS
(`https://github.com/mabobylev/dotfiles.git`) после `gh auth login`.

Не копировать чужие SSH-ключи и токены.

## 3. Stow

Применить новый репозиторий:

```sh
cd ~/.dotfiles
./apply.sh laptop
```

`apply.sh` сам снимает предыдущий host-пакет, проверяет конфиги и включает
конфиги Umbriel и Noctalia. Restic и его таймеры устанавливаются только на ПК.
При обновлении ноутбука скрипт убирает старые управляемые ссылки Restic,
сохраняя локальные файлы. `xembsni` на ноутбуке не нужен:
скрипт его не трогает (для tray-иконок Lesta/Wine на ПК — раздел про
`xembsni` в `README.md`).

На уже настроенном ноутбуке предпочтения из GUI имеют приоритет. Если
после применения вид отличается от профиля, посмотреть действующие значения:

```sh
noctalia config export merged --credentials omit
```

Не очищать `settings.toml` при обновлении и не переносить его с ПК. Менять
локальное предпочтение или закреплять его в `host-laptop` только по желанию.

Если на ноутбуке остались битые ссылки на старый `~/.dotfiles-legacy`
(например, в `~/.config/REAPER`), их нужно убрать:

```sh
find ~/.config -xtype l -print
```

Конфиг REAPER в репозиторий не входит: он хранится локально в
`~/.config/REAPER`. На ноутбуке эти файлы не резервируются Restic автоматически.
Конфиг opencode тоже локальный.

### Обновление старой установки Starship

До обновления `~/.config/starship.toml` был Stow-ссылкой. Noctalia меняет в
нём палитру, поэтому Git может считать старый отслеживаемый файл изменённым и
отказать `pull`. Выполни **до** `git pull`, из `~/.dotfiles`. Сначала сохрани
действующий файл как обычный:

```bash
old=home/.config/starship.toml
live="$HOME/.config/starship.toml"
if [[ -L "$live" && "$live" -ef "$old" ]]; then
  tmp=$(mktemp "$HOME/.config/starship-migrate.XXXXXX") &&
    cp -pL -- "$live" "$tmp" && mv -T -- "$tmp" "$live" &&
    git stash push -m 'Starship до разделения палитры' -- "$old"
fi
```

Затем `git pull --ff-only`. Старую версию в stash не накладывать: новый
`apply.sh` сам перенесёт локальную палитру в новый формат. Если `git status`
показывает другие локальные правки, не прячь их в stash без разбора.

Проверить, что ссылки не свёрнуты в каталоги:

```sh
for d in ~/.config/fish ~/.config/nvim ~/.config/tmux ~/.config/foot; do
  [ -L "$d" ] && echo "СВЁРНУТО: $d"
done
```

Если что-то вывелось — перестowить этот пакет с `--no-folding`.

## 4. Первый запуск и экран

Дисплейный менеджер не используется. Выйти на tty1 и войти пользователем;
`~/.bash_profile` сам запустит `start-umbriel` после проверки конфига.

После входа узнать реальные режимы:

```sh
umbriel outputs
```

Записать в `~/.dotfiles/host-laptop/.config/umbriel/host.d/10-output.toml`
точный режим (обычно 1366x768@60), например:

```toml
# host-laptop: встроенный экран

[output.eDP-1]
mode = "1366x768@60"
position = [0, 0]
scale = 1.0
workspaces = 9
```

Для внешнего монитора добавить второй `[output.<connector>]`. VRR на
встроенной панели не включать (`vrr` не указывать).

Применить без перезапуска:

```sh
umbriel msg config-reload
umbriel outputs | sed -n '1,20p'
```

Убедиться, что текущая частота соответствует выбранному режиму.

Тачпад и производительность уже лежат в
`host-laptop/.config/umbriel/host.d/{20-performance,30-input}.toml`:
размытие/тени выключены, tap-to-click и disable-while-typing включены.
Если тачпад ведёт себя иначе — править только `30-input.toml`, не общий
конфиг.

## 5. Noctalia: плагины и шаблоны

Общие параметры виджетов, обоев, погоды, ночного света и шаблонов — в
`config.toml`. Состав бара и весь список включённых плагинов ноутбука —
в `host-laptop/.config/noctalia/zz-host.toml`.
Проверить результат: `noctalia msg plugins list`. Не включать плагины
повторно через GUI, если профиль уже их включает.

Не включать:

- `weinguyen/opencode-companion` — несовместим с OpenCode v2;
- `noctalia/screen_recorder` — не ставить `gpu-screen-recorder` на этот APU;
- `salemsayed/codexbar-meter` — только если установлен `codexbar-cli` и
  есть `~/.codex/auth.json`.

Бар на ноутбуке повторяет раскладку ПК (`host-pc/.../zz-host.toml`):
слева погода, `umbriel_companion`, `file_search`, `notes`, `taskbar`;
по центру `workspaces`; справа медиа, `arch_updater`, `udiskie`,
раскладка, системные виджеты, батарея, часы и сессия. Отличия ноутбука:
`codex_meter` отсутствует (нет `codexbar-cli`/авторизации), добавлена
`battery`, а `global_menu` отключён, как и на ПК. Если на ноутбуке
всё-таки нужен Codex-метр — установить `codexbar-cli`, включить плагин
и добавить `[widget.codex_meter]` плюс `"codex_meter"` в `host-laptop/.../zz-host.toml`.

На Noctalia 5.6.0 `umbriel-companion` и `screen_recorder` не закреплены.
Если появится `held-back`, сначала проверить совместимость plugin API, а не
считать это нормальным для текущей версии.

Применить шаблоны и проверить:

```sh
noctalia msg templates-apply
noctalia config validate
noctalia msg plugins list | grep ' enabled$'
xdg-mime default dev.noctalia.luciole.desktop inode/directory
```

Шаблоны должны создать:
`~/.config/foot/themes/noctalia`, `~/.config/bat/themes/noctalia.tmTheme`,
`~/.config/lsd/colors.yaml`, `~/.config/tmux/themes/noctalia.conf`,
`~/.config/fzf/themes/noctalia.*`, `~/.config/nvim/lua/matugen.lua`,
`~/.config/opencode/themes/matugen.json`, GTK/Qt-палитры и палитровый блок
в локальном `~/.config/starship.toml`. Симлинк в Git не нужен.

GTK: если `~/.config/gtk-4.0/gtk.css` — симлинк на старую тему, заменить
его обычным файлом с одной строкой:

```css
@import url("noctalia.css");
```

То же для `gtk-dark.css`. `gtk-theme` должен быть `adw-gtk3-dark`
(шаблон gtk3/gtk4 выставляет его сам).

## 6. Питание и яркость

Установить хелпер яркости при работе от батареи:

```sh
sudo install -Dm755 ~/.dotfiles/host-laptop/system/bin/power-brightness \
  /usr/local/bin/power-brightness
sudo install -Dm644 ~/.dotfiles/host-laptop/system/udev/99-power-brightness.rules \
  /etc/udev/rules.d/99-power-brightness.rules
sudo udevadm control --reload-rules
sudo udevadm trigger --subsystem-match=power_supply
```

Проверить: `upower -d` видит батарею, `brightnessctl info` работает,
`XF86MonBrightnessUp/Down` меняют яркость (бинды уже в конфиге Umbriel).

Файрвол с ПК (`/etc/nftables.conf`) на ноутбук не копировать автоматически:
если нужен — взять `host-pc/system/etc/nftables.conf` и адаптировать
интерфейсы.

## 7. Проверки после установки

```sh
umbriel config validate
noctalia config validate
foot -C
nvim --headless -c 'lua print(pcall(require,"matugen"))' -c 'qa!'
command -v tree-sitter
luciole --version
xdg-mime query default inode/directory
dotfiles-check
```

Ожидается `dev.noctalia.luciole.desktop`.

Проверить руками:

- бар не переполнен на 1366 px: раскладка повторяет ПК (без Codex-метра,
  `screen_recorder` и `global_menu`); если станет тесно — добавить
  per-monitor override `[bar.main.monitor.edp1]` с `match = "eDP-1"` и
  укороченными `start`/`center`/`end`;
- PortProton/игры не проверять — их нет;
- CapsLock переключает US/RU, индикатор в баре кликабелен;
- скриншоты (`Print`, `Shift+Print`), блокировка (`Mod+Shift+L`),
  автоблокировка через 30 минут, отключение экрана через час бездействия;
- polkit: `pkexec true` не должен ругаться на отсутствие агента;
- foot полупрозрачный (alpha 0.8), палитра совпадает с темой;
- starship и nvim используют цвета Noctalia;
- звук, Wi-Fi, Bluetooth, батарея и яркость.

Если окно открылось тайлом, а должно плавать — посмотреть его `app_id`:

```sh
umbriel windows --json | jq -r '.[] | [.app_id,.title,(.xwayland|tostring)] | @tsv'
```

Правило только для ноутбука добавляй в подключённый файл профиля
`host-laptop/.config/umbriel/host.d/`, не в общий конфиг. У Umbriel нет
селектора «все XWayland», поэтому правила перечисляют app_id явно.

## 8. Зафиксировать результат

Пример для изменения только экрана ноутбука (для другой правки выбери её
точные пути). Общий пакет или `host-pc/` в такой коммит не включать:

```sh
cd ~/.dotfiles
git add -- host-laptop/.config/umbriel/host.d/10-output.toml
git diff --cached --name-only
git diff --cached
tools/check-change laptop && git commit -m "Configure laptop display" && git push
```

На уже настроенном ПК для чисто ноутбучного коммита достаточно:

```sh
cd ~/.dotfiles && git pull --ff-only
```

## Частые ошибки

- Noctalia пишет GUI-настройки в
  `~/.local/state/noctalia/settings.toml`; они приоритетнее
  `config.toml`. Менять их руками только осознанно.
- Не возвращать `STARSHIP_CONFIG` на
  `~/.local/state/theme/starship.toml`: палитру ведёт Noctalia в
  `~/.config/starship.toml`.
- Не запускать `theme-apply`: его больше нет.
- Не добавлять второй polkit-агент: у Noctalia свой
  (`polkit_agent = true`).
- Не ставить `gpu-screen-recorder`, игры и PortProton.
- При слабом APU не включать обратно blur/shadows в
  `20-performance.toml`.
- Если приехали общие изменения или изменения своего профиля: `git pull --ff-only`,
  затем из корня репозитория `./apply.sh laptop` на ноутбуке (`pc` на ПК)
  и `umbriel msg config-reload`, `noctalia msg config-reload`. Для изменений
  только в чужом `host-*` ничего переприменять не нужно.
