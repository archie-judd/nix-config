{ pkgs, ... }:

let
  remindme = pkgs.writeShellApplication {
    name = "remindme";
    runtimeInputs = [
      pkgs.fzf
      pkgs.libnotify
      pkgs.coreutils
      pkgs.gawk
      pkgs.jq
      pkgs.systemd
    ];
    text = ''
      pick() {
        local out
        mapfile -t out < <(fzf --print-query "$@" || true)
        [ "''${#out[@]}" -gt 0 ] || return 1
        printf '%s\n' "''${out[-1]}"
      }

      if [ "''${1:-}" = "--cancel" ] || [ "''${1:-}" = "-c" ] || [ "''${1:-}" = "--list" ] || [ "''${1:-}" = "-l" ]; then
        entries=$(systemctl --user list-timers 'remind-*' --all --output=json |
          jq -r '.[] | [.unit, (.next / 1000000 | floor)] | @tsv' |
          while IFS=$'\t' read -r unit next; do
            desc=$(systemctl --user show "''${unit%.timer}.service" -p Description --value)
            printf '%s\t%s\t%s\n' "$unit" "$(date -d "@$next" '+%a %F %H:%M')" "$desc"
          done)
        if [ -z "$entries" ]; then
          echo "remindme: no pending reminders" >&2
          exit 0
        fi
        if [ "''${1:-}" = "--list" ] || [ "''${1:-}" = "-l" ]; then
          cut -f2- <<<"$entries"
          exit 0
        fi
        selected=$(fzf --multi --delimiter=$'\t' --with-nth=2.. --prompt="Cancel: " <<<"$entries" | cut -f1 || true)
        [ -n "$selected" ] || exit 0
        xargs systemctl --user stop <<<"$selected"
        exit 0
      fi

      if [ $# -gt 0 ]; then
        message="$*"
      else
        read -r -p "Remind me to: " message
      fi
      [ -n "$message" ] || exit 1

      preview='[ -n {q} ] && { date -d {q} "+%a %d %b %Y %H:%M" 2>/dev/null || echo "no preview"; }'

      day=$(for i in $(seq 0 29); do date -d "+$i day" "+%a %F"; done |
        pick --prompt="Date: " --preview="$preview" --preview-window=down,1)
      if [[ "$day" =~ ^[A-Za-z]{3}\ [0-9-]+$ ]]; then
        day=$(awk '{print $2}' <<<"$day")
      fi

      clock=$(for h in $(seq -w 0 23); do for m in 00 15 30 45; do echo "$h:$m"; done; done |
        pick --prompt="Time: ")

      when="$day $clock"
      target=$(date -d "$when" +%s) || { echo "remindme: cannot parse '$when'" >&2; exit 1; }
      if [ "$target" -le "$(date +%s)" ]; then
        echo "remindme: '$when' is in the past" >&2
        exit 1
      fi

      systemd-run --user --collect --unit="remind-$(date +%s)" \
        --description="$message" \
        --timer-property=AccuracySec=1s \
        --on-calendar="$(date -d "@$target" '+%F %T')" \
        notify-send --urgency=critical "Reminder" "$message"
    '';
  };
in
{
  home.packages = [ remindme ];
}
