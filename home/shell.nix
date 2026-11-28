{ pkgs, ... }:

let
  flake = "$HOME/nixos";
in
{
  # this might work now, big if true ~~aliases, not presently working~~
  programs.bash = {
    enable = true;

    shellAliases = {
      nixconf = "$EDITOR ${flake}/configuration.nix";
      homeconf = "$EDITOR ${flake}/home";
      rebuild = "nix flake update --flake ${flake} && sudo nixos-rebuild switch --flake ${flake}";
      fuck = "sudo $(history -p !!)";
    };

    initExtra = ''
      # Terminal context capture for coding agents
      ai-shell() {
        if [[ -n "$AI_TERMINAL_LOG" ]]; then
          return 0
        fi

        local log status
        log=$(mktemp "$XDG_RUNTIME_DIR/ai-terminal.XXXXXX") || return

        AI_TERMINAL_LOG="$log" ${pkgs.util-linux}/bin/script \
          -q -f -e --log-out "$log" -c 'exec bash -i'

        status=$?
        rm -f -- "$log"
        return "$status"
      }

      _ai_mark() {
        printf '\033]1337;AI_PROMPT\007'
      }

      if [[ -n "$AI_TERMINAL_LOG" ]]; then
        PROMPT_COMMAND=("''${PROMPT_COMMAND[@]}" _ai_mark)
      fi

      ai-last() {
        if [[ ! -r "$AI_TERMINAL_LOG" ]]; then
          echo "Terminal capture inactive. Run ai-shell." >&2
          return 1
        fi

        ${pkgs.python3}/bin/python3 - "$AI_TERMINAL_LOG" <<'PY'
      import re, sys

      with open(sys.argv[1], "rb") as f:
          f.seek(0, 2)
          f.seek(max(0, f.tell() - 1048576))
          data = f.read()

      parts = data.split(b"\x1b]1337;AI_PROMPT\x07")

      if len(parts) < 3:
          sys.exit("No preceding command captured.")

      text = parts[-2].decode("utf-8", errors="replace")
      text = re.sub(r"\x1b\][^\x07\x1b]*(?:\x07|\x1b\\)", "", text)
      text = re.sub(r"\x1b\[[0-?]*[ -/]*[@-~]", "", text)
      text = text.replace("\r\n", "\n").replace("\r", "\n")

      if len(text) > 20000:
          text = text[:2000] + "\n[Output truncated]\n" + text[-18000:]

      print(text)
      PY
      }

      _ai_ask() {
        local agent=$1 dir=$2 context
        context=$(ai-last) || return

        (cd "''${dir:-$PWD}" && "$agent" "I have finally, really done it. I have fucked up royally, damning all things to hell.
      Investigate what I fucked up with the preceding terminal command and its output. Make no mistakes.
      Do not invoke privileged commands without my approval.
      $context")
      }

      sam()   { _ai_ask codex  "$1"; }
      dario() { _ai_ask claude "$1"; }

      # Automatically enable capture in local GNOME terminals
      if [[ -t 0 && -t 1 &&
            -n "$VTE_VERSION" &&
            -z "$AI_TERMINAL_LOG" &&
            -z "$SSH_CONNECTION" &&
            -z "$TMUX" ]]; then
        ai-shell
        exit $?
      fi
    '';
  };
}
