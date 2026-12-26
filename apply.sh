#!/usr/bin/env bash
#
# Применить новые dotfiles: одна транзакция stow, локальный starship.toml и проверка.
#
#   ./apply.sh                  определить host по наличию батареи
#   ./apply.sh pc               явно домашний ПК
#   ./apply.sh laptop           явно ноутбук
#   ./apply.sh pc --reset-starship
#                               принять общую структуру starship.toml,
#                               сохранив палитру (старый файл — рядом .bak)
#
set -euo pipefail

dots="${DOTFILES_DIR:-$HOME/.dotfiles}"
cd "$dots"
dots_real=$(pwd -P)

host=""
reset_starship=0
for arg in "$@"; do
  case "$arg" in
    pc|laptop)
      if [ -n "$host" ]; then
        printf 'apply.sh: машина указана дважды: «%s» и «%s»\n' "$host" "$arg" >&2
        exit 2
      fi
      host=$arg
      ;;
    --reset-starship) reset_starship=1 ;;
    -h|--help)
      printf 'Использование: apply.sh [pc|laptop] [--reset-starship]\n'
      exit 0
      ;;
    *)
      printf 'apply.sh: неизвестный аргумент «%s» (pc|laptop|--reset-starship)\n' "$arg" >&2
      exit 2
      ;;
  esac
done

if [ -z "$host" ]; then
  if compgen -G "/sys/class/power_supply/BAT*" >/dev/null; then
    host=laptop
  else
    host=pc
  fi
fi

case "$host" in
  pc|laptop) ;;
  *) printf 'apply.sh: неизвестная машина «%s» (pc|laptop)\n' "$host" >&2; exit 2 ;;
esac

# Рабочий путь Starship — тот же, что проверяет dotfiles-check:
# STARSHIP_CONFIG (с ~) или $XDG_CONFIG_HOME/starship.toml.
starship_path() {
  case "${STARSHIP_CONFIG:-}" in
    '') printf '%s/starship.toml' "${XDG_CONFIG_HOME:-$HOME/.config}" ;;
    '~') printf '%s' "$HOME" ;;
    '~/'*) printf '%s/%s' "$HOME" "${STARSHIP_CONFIG#'~/'}" ;;
    *) printf '%s' "$STARSHIP_CONFIG" ;;
  esac
}
starship_live=$(starship_path)
case "$starship_live" in
  /*) ;;
  *)
    printf 'apply.sh: ошибка: STARSHIP_CONFIG должен быть абсолютным или начинаться с ~/: %s\n' \
      "${STARSHIP_CONFIG:-}" >&2
    exit 2
    ;;
esac
# Внутрь репозитория писать нельзя, кроме прежней stow-ссылки: её apply
# мигрирует ниже в обычный локальный файл.
starship_old_rel='home/.config/starship.toml'
case "$(readlink -m -- "$starship_live" 2>/dev/null || true)" in
  "$dots_real/$starship_old_rel") ;;
  "$dots_real"/*)
    printf 'apply.sh: ошибка: STARSHIP_CONFIG указывает внутрь репозитория (%s); несовместимый override\n' \
      "$starship_live" >&2
    exit 2
    ;;
esac

# --- Starship: общая структура + локальная палитра Noctalia -----------------
#
# В Git лежит только структура (starship/starship.toml). Рабочий
# ~/.config/starship.toml — обычный файл: apply.sh переносит в него структуру,
# сохраняя блок палитры, который пишет Noctalia. Раньше файл был stow-ссылкой;
# такую ссылку заменяем обычным файлом, в том числе если после git pull её
# цель уже удалена (палитра тогда берётся из кэша Noctalia).

starship_begin='# >>> NOCTALIA STARSHIP PALETTE >>>'
starship_end='# <<< NOCTALIA STARSHIP PALETTE <<<'
starship_hash_tag='# dotfiles-template-sha256:'

# Структура файла: без служебной строки хэша, блока палитры, строки
# palette = (Noctalia переписывает её и пробелы вокруг) и хвостовых пустых строк.
starship_body() {
  awk -v begin="$starship_begin" -v end="$starship_end" -v tag="$starship_hash_tag" '
    $0 == begin { in_palette = 1; next }
    in_palette { if ($0 == end) in_palette = 0; next }
    index($0, tag) == 1 { next }
    $0 ~ /^palette[[:space:]]*=/ { next }
    { line[++n] = $0 }
    END {
      while (n > 0 && line[n] ~ /^[[:space:]]*$/) n--
      for (i = 1; i <= n; i++) print line[i]
    }' "$1"
}

starship_palette() {
  awk -v begin="$starship_begin" -v end="$starship_end" '
    $0 == begin { in_palette = 1; next }
    in_palette && $0 == end { in_palette = 0; next }
    in_palette { print }' "$1"
}

starship_body_hash() {
  starship_body "$1" | sha256sum | cut -d' ' -f1
}

starship_has_colors() {
  printf '%s\n' "$1" | grep -qE '^[[:space:]]*[a-z0-9_]+[[:space:]]*=[[:space:]]*"'
}

# Состояние маркеров: "begin end внутри_блока ошибка".
starship_block_state() {
  awk -v begin="$starship_begin" -v end="$starship_end" '
    $0 == begin { bcount++; if (in_block) bad = 1; in_block = 1; next }
    $0 == end { ecount++; if (!in_block) bad = 1; in_block = 0; next }
    END { print bcount + 0, ecount + 0, in_block + 0, bad + 0 }' "$1"
}

starship_write() { # live tpl palette
  local live=$1 tpl=$2 palette=$3 tmp mode
  mkdir -p -- "$(dirname -- "$live")"
  tmp=$(mktemp "$live.tmp.XXXXXX")
  {
    printf '%s %s\n' "$starship_hash_tag" "$tpl_hash"
    # Шаблон пишем как есть: starship_body() нужен только для сравнения
    # структуры и вырезает строку palette =.
    cat -- "$tpl"
    printf '\n%s\n%s\n%s\n' "$starship_begin" "$palette" "$starship_end"
  } >"$tmp"

  if [ -f "$live" ] && [ ! -L "$live" ]; then
    if cmp -s -- "$tmp" "$live"; then
      rm -f -- "$tmp"
      return 0
    fi
    # Права не расширяем: сохраняем режим существующего файла.
    mode=$(stat -c '%a' -- "$live")
    chmod "$mode" -- "$tmp"
  else
    chmod 644 -- "$tmp"
  fi
  mv -f -- "$tmp" "$live"
}

starship_prepare() {
  local live tpl cache palette="" body live_hash recorded backup
  local link_target bcount ecount in_block malformed fresh latest
  live=$starship_live
  tpl="$dots/starship/starship.toml"
  cache="${XDG_CACHE_HOME:-$HOME/.cache}/noctalia/starship-palette.toml"

  # Шаблон обязателен: без него структуру не обновить и файл не проверить.
  if [ ! -f "$tpl" ]; then
    printf 'apply.sh: ошибка: нет шаблона структуры %s\n' "$tpl" >&2
    return 1
  fi
  tpl_hash=$(starship_body_hash "$tpl")

  if [ -L "$live" ]; then
    link_target=$(readlink -m -- "$live" 2>/dev/null || true)
    if [ "$link_target" != "$dots_real/$starship_old_rel" ]; then
      printf 'apply.sh: ошибка: %s — симлинк не на прежний путь %s (сейчас %s); не перезаписываю\n' \
        "$live" "$dots/$starship_old_rel" "${link_target:-?}" >&2
      return 1
    fi
    # Цель могла исчезнуть после git pull (прежний путь удалён из пакета).
    if [ -f "$live" ]; then
      palette=$(starship_palette "$live")
    fi
    printf 'apply.sh: starship.toml: заменяю stow-ссылку обычным файлом\n'
  elif [ -d "$live" ]; then
    printf 'apply.sh: ошибка: %s — каталог, ожидается файл; не перезаписываю\n' "$live" >&2
    return 1
  elif [ -e "$live" ] && [ ! -f "$live" ]; then
    printf 'apply.sh: ошибка: %s — не обычный файл; не перезаписываю\n' "$live" >&2
    return 1
  fi

  if [ -f "$live" ]; then
    read -r bcount ecount in_block malformed <<<"$(starship_block_state "$live")"
    if [ "$malformed" -ne 0 ] || [ "$in_block" -ne 0 ] \
      || [ "$bcount" -ne "$ecount" ] || [ "$bcount" -gt 1 ]; then
      printf 'apply.sh: ошибка: в %s некорректные маркеры блока палитры; не перезаписываю\n' \
        "$live" >&2
      return 1
    fi
    palette=$(starship_palette "$live")
  fi

  if [ -z "$palette" ] && [ -f "$cache" ]; then
    palette=$(cat -- "$cache")
  fi
  if ! starship_has_colors "$palette"; then
    palette='# Noctalia Starship Palette
# Generated by Noctalia - do not edit manually
# Палитра ещё не доставлена. Примени тему Noctalia (например,
# `noctalia msg color-scheme-set builtin Nord`) — блок заполнится сам.
[palettes.noctalia]'
  fi

  # body пуст, если Noctalia успела создать файл только с palette и блоком:
  # это не чужая структура, её можно дополнить шаблоном.
  body=""
  live_hash=""
  recorded=""
  if [ -f "$live" ]; then
    body=$(starship_body "$live")
    live_hash=$(starship_body_hash "$live")
    recorded=$(awk -v tag="$starship_hash_tag" \
      'index($0, tag) == 1 { print substr($0, length(tag) + 2); exit }' "$live")
  fi

  # Хэш в шапке записан apply.sh: структура не менялась с прошлой установки.
  # Иначе при непустой структуре это ручные правки — не теряем их.
  if [ -n "$body" ] && [ "$live_hash" != "$tpl_hash" ] \
    && { [ -z "$recorded" ] || [ "$recorded" != "$live_hash" ]; }; then
    if [ "$reset_starship" -eq 1 ]; then
      backup="$live.bak-$(date +%Y%m%d-%H%M%S)-$$"
      cp -p -- "$live" "$backup"
      printf 'apply.sh: starship.toml: копия %s\n' "$backup"
    else
      printf 'apply.sh: ОШИБКА: структура %s отличается от шаблона\n' "$live" >&2
      printf '  файл не изменён (возможны ручные правки); сравнить: diff -u %s %s\n' "$tpl" "$live" >&2
      printf '  принять общую структуру с сохранением палитры: ./apply.sh %s --reset-starship\n' "$host" >&2
      return 1
    fi
  fi

  starship_write "$live" "$tpl" "$palette"

  # Смена темы Noctalia могла произойти, пока мы читали палитру. Кэш пишется
  # хуком до starship.toml, поэтому один раз сверяемся с ним и повторяем
  # запись свежей палитрой; расхождение остаётся только предупреждением.
  if [ -f "$cache" ]; then
    fresh=$(cat -- "$cache" 2>/dev/null || true)
    if [ -n "$fresh" ] && [ "$fresh" != "$palette" ] && starship_has_colors "$fresh"; then
      starship_write "$live" "$tpl" "$fresh"
      latest=$(cat -- "$cache" 2>/dev/null || true)
      if [ "$latest" != "$fresh" ]; then
        printf 'apply.sh: ВНИМАНИЕ: палитра Noctalia менялась во время apply; повтори apply\n' >&2
      fi
    fi
  fi
  printf 'apply.sh: starship.toml: структура общая, палитра локальная\n'
}

command -v stow >/dev/null 2>&1 || {
  printf 'apply.sh: stow не установлен\n' >&2
  exit 1
}

packages=(
  umbriel noctalia luciole home pipewire
  fish foot mc nvim ranger scripts tmux wallp "host-$host"
)
if [ "$host" = pc ]; then other=laptop; else other=pc; fi

# Одна транзакция: снять профиль другой машины и разложить все пакеты.
# Preflight (-n) считает ровно те же действия и не трогает $HOME, поэтому
# конфликт виден до снятия действующего профиля. Ссылки, оставшиеся от
# прежнего расположения файла в другом пакете, stow переключает сам.
# Папка `system/` в host-пакетах предназначена для ручного развёртывания в /
# (например, /etc/nftables.conf), а не в $HOME. Точное совпадение не затрагивает
# `.config/systemd` и другие обычные пользовательские конфиги.
restic_ignore=()
if [ "$host" = laptop ]; then
  # Restic is managed on the PC only. Keep the PC's existing Stow paths stable.
  restic_ignore=(--ignore='(^|/)restic-(backup|maintenance|failure)([.@].*)?$')
fi
stow_ops=(-t "$HOME" --no-folding --ignore='^system$' "${restic_ignore[@]}" -D "host-$other" -S "${packages[@]}")

# Only unlink managed links in real HOME directories, never through a symlink.
home_real=$(cd "$HOME" && pwd -P)
local_parent() {
  local link=$1 parent
  parent=$(dirname -- "$link")
  [ "$(readlink -m -- "$parent")" = "$home_real/${parent#"$HOME"/}" ]
}
remove_managed_want() {
  local unit=$1 link target unit_link
  link="$HOME/.config/systemd/user/timers.target.wants/$unit"
  target="$dots_real/scripts/.config/systemd/user/$unit"
  unit_link="$HOME/.config/systemd/user/$unit"
  if local_parent "$link" && [ -L "$link" ] && [ "$(readlink -m -- "$link")" = "$target" ]; then
    # A local unit with the same name must never be stopped.
    if local_parent "$unit_link" && [ -L "$unit_link" ] &&
      [ "$(readlink -m -- "$unit_link")" = "$target" ] &&
      command -v systemctl >/dev/null && systemctl --user show-environment >/dev/null 2>&1; then
      systemctl --user stop "$unit" || return 1
    fi
    rm -- "$link"
  fi
}
remove_laptop_restic_links() {
  local rel target link unit
  local -a paths=(
    .local/bin/restic-backup .local/bin/restic-maintenance
    .config/systemd/user/restic-backup.service
    .config/systemd/user/restic-backup.timer
    .config/systemd/user/restic-maintenance.service
    .config/systemd/user/restic-maintenance.timer
    .config/systemd/user/restic-failure@.service
  )
  for unit in restic-backup.timer restic-maintenance.timer; do
    remove_managed_want "$unit" || return 1
  done
  for rel in "${paths[@]}"; do
    target="$dots_real/scripts/$rel"
    link="$HOME/$rel"
    if local_parent "$link" && [ -L "$link" ] && [ "$(readlink -m -- "$link")" = "$target" ]; then
      rm -- "$link"
    fi
  done
}

printf 'apply.sh: preflight stow\n'
if ! stow_out=$(stow -n "${stow_ops[@]}" 2>&1); then
  printf '%s\n' "$stow_out" >&2
  printf 'apply.sh: stow нашёл конфликты — $HOME не изменён; убери/переименуй цели и повтори\n' >&2
  exit 1
fi

printf 'apply.sh: stow umbriel noctalia luciole home pipewire + общие + host-%s\n' "$host"
if [ "$host" = laptop ]; then
  remove_laptop_restic_links
fi
stow "${stow_ops[@]}"

# Миграция starship — после stow: конфликт выше не оставляет HOME наполовину
# изменённым, а действующий stow-симлинк не мешает транзакции.
printf 'apply.sh: starship.toml (общая структура + локальная палитра)\n'
starship_prepare

printf 'apply.sh: проверка конфигов\n'
if command -v umbriel >/dev/null; then
  umbriel config validate
else
  printf '  umbriel не установлен — пропускаю\n' >&2
fi
if command -v noctalia >/dev/null; then
  noctalia config validate
else
  printf '  noctalia не установлен — пропускаю\n' >&2
fi

printf 'apply.sh: пользовательские сервисы\n'
if command -v systemctl >/dev/null && systemctl --user show-environment >/dev/null 2>&1; then
  systemctl --user daemon-reload \
    || { printf '  systemd: не удалось выполнить daemon-reload\n' >&2; exit 1; }
  # xembsni живёт только в host-pc (Lesta/Wine); на ноутбуке юнита нет.
  if [ "$host" = pc ] && [ -f "$HOME/.config/systemd/user/xembsni.service" ]; then
    if [ -x "$HOME/.local/bin/xembsni" ]; then
      systemctl --user enable xembsni.service >/dev/null \
        || { printf '  xembsni: не удалось включить службу\n' >&2; exit 1; }
      # start, а не restart: при каждом apply уже работающую службу не трогаем.
      if systemctl --user is-active --quiet graphical-session.target; then
        systemctl --user start xembsni.service >/dev/null \
          || { printf '  xembsni: не удалось запустить службу\n' >&2; exit 1; }
      fi
    else
      printf '  xembsni: нет ~/.local/bin/xembsni — служба не включена\n' >&2
    fi
  fi
  if [ "$host" = pc ]; then
    restic_ready=0
    if command -v restic >/dev/null 2>&1 && [ -r "$HOME/.config/restic/password" ]; then
      restic_ready=1
    fi
    for unit in restic-backup.timer restic-maintenance.timer; do
      if [ -f "$HOME/.config/systemd/user/$unit" ]; then
        if [ "$restic_ready" -eq 1 ]; then
          systemctl --user enable --now "$unit" >/dev/null \
            || { printf '  %s: не удалось включить\n' "$unit" >&2; exit 1; }
        else
          printf '  %s: пропущено (нет restic или ~/.config/restic/password)\n' "$unit"
          remove_managed_want "$unit"
        fi
      fi
    done
  fi
else
  printf '  systemd --user недоступен — пропускаю сервисы\n' >&2
fi

if [ -x "$HOME/.local/bin/dotfiles-check" ]; then
  check_rc=0
  "$HOME/.local/bin/dotfiles-check" || check_rc=$?
  if [ "$check_rc" -ne 0 ]; then
    printf 'apply.sh: dotfiles-check нашёл ошибки (код %s)\n' "$check_rc" >&2
    exit "$check_rc"
  fi
else
  printf '  dotfiles-check: не установлен — пропускаю\n' >&2
fi

printf 'apply.sh: готово (%s)\n' "$host"
