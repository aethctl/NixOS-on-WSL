# Greeting: fastfetch with the regular NixOS logo, sized to fit the window.
# `fetch` picks the biggest layout that fits; `FETCH_DEBUG=1 fetch` shows why.
{ pkgs, ... }:

{
  programs.zsh.interactiveShellInit = ''
    # fetch: picks the biggest fastfetch layout that fits this window without clipping.
    #   regular logo (43x20) + info beside it  ->  regular logo + info below
    #   -> small logo (14x7) + info beside it  ->  info only
    fetch() {
      setopt local_options extended_glob
      local d=/etc/xdg/fastfetch line size prev="" r c iw=0 ih i
      # wait for the tiler to finish sizing a brand-new window (stable for 2 reads, max ~0.5s)
      for i in {1..6}; do
        size=$(stty size 2>/dev/null) || break
        [[ $size == $prev ]] && break
        prev=$size; sleep 0.08
      done
      r=''${size%% *}; c=''${size##* }
      [[ -z $r || -z $c ]] && { r=''${LINES:-24}; c=''${COLUMNS:-80}; }
      # measure the info column as it will actually render
      local -a info
      info=("''${(@f)$(fastfetch --pipe -c $d/info.jsonc 2>/dev/null)}")
      for line in "''${info[@]}"; do
        line=''${line//$'\e'\[[0-9;]#[A-Za-z]/}
        (( ''${#line} > iw )) && iw=''${#line}
      done
      ih=''${#info}
      # Rendered widths (measured in a real pty): side = iw+50, top = max(44, iw+6),
      # small = iw+20, info = iw+6. +4 rows keeps the prompt on screen under the greeting.
      local layout=info wtop=$(( iw + 6 > 44 ? iw + 6 : 44 ))
      if   (( c >= iw + 50 && r >= 20 + 4 ));       then layout=side
      elif (( c >= wtop    && r >= 20 + ih + 4 ));  then layout=top
      elif (( c >= iw + 20 && r >= ih + 4 ));       then layout=small
      fi
      [[ -n $FETCH_DEBUG ]] && print "fetch: window ''${c}x''${r}, info ''${iw}x''${ih} -> $layout"
      fastfetch -c $d/$layout.jsonc
    }
    # greeting: only in the first shell of a terminal window, not nested shells / ssh commands
    if [[ -o login || -z "$TERM_GREETED" ]] && [[ -t 1 ]]; then
      export TERM_GREETED=1
      fetch
    fi
  '';

  # fastfetch layouts (monochrome). `fetch` in zsh picks whichever fits the window.
  environment.etc =
    let
      display = {
        separator = "  ";
        color = {
          keys = "90";
          title = "white";
        };
        key = {
          width = 8;
        };
      };
      info = [
        {
          type = "title";
          format = "{user-name}@{host-name}";
        }
        {
          type = "os";
          key = "os";
          format = "{name} {version-id}";
        }
        {
          type = "kernel";
          key = "kernel";
          format = "{release:9} wsl2";
        }
        {
          type = "shell";
          key = "shell";
        }
        {
          type = "packages";
          key = "pkgs";
        }
        {
          type = "memory";
          key = "mem";
        }
        {
          type = "uptime";
          key = "up";
        }
        "break"
        {
          type = "colors";
          symbol = "circle";
        }
      ];
      logoColor = {
        "1" = "white";
        "2" = "90";
      };
      # blank lines above the info column so it sits centred beside the 20-row logo
      centre = n: builtins.genList (_: "break") n;
      mk = logo: modules: builtins.toJSON { inherit logo display modules; };
      side = mk {
        type = "builtin";
        source = "nixos";
        color = logoColor;
        padding = {
          left = 1;
          right = 4;
          top = 0;
        };
      } (centre 5 ++ info);
    in
    {
      "xdg/fastfetch/side.jsonc".text = side;
      "xdg/fastfetch/top.jsonc".text = mk {
        type = "builtin";
        source = "nixos";
        color = logoColor;
        position = "top";
        padding = {
          left = 1;
          top = 0;
        };
      } info;
      "xdg/fastfetch/small.jsonc".text = mk {
        type = "builtin";
        source = "nixos_small";
        color = logoColor;
        padding = {
          left = 1;
          right = 3;
          top = 0;
        };
      } info;
      "xdg/fastfetch/info.jsonc".text = mk { type = "none"; } info;
      # plain `fastfetch` uses the big side-by-side layout
      "xdg/fastfetch/config.jsonc".text = side;
    };

  environment.systemPackages = [ pkgs.fastfetch ];
}
