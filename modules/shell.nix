# Shell: zsh with monochrome syntax highlighting, suggestions, aliases.
{ pkgs, settings, ... }:

let
  flake = "/etc/nixos#${settings.hostname}";
in
{
  programs.zsh = {
    enable = true;
    enableCompletion = true;
    autosuggestions = {
      enable = true;
      highlightStyle = "fg=#52525b";
    };
    syntaxHighlighting = {
      enable = true;
      styles = {
        command = "fg=#fafafa,bold";
        builtin = "fg=#fafafa,bold";
        alias = "fg=#fafafa,bold";
        function = "fg=#fafafa,bold";
        precommand = "fg=#d4d4d8,italic";
        unknown-token = "fg=#71717a,underline";
        path = "fg=#d4d4d8,underline";
        single-quoted-argument = "fg=#a1a1aa";
        double-quoted-argument = "fg=#a1a1aa";
        dollar-quoted-argument = "fg=#a1a1aa";
        single-hyphen-option = "fg=#8e8e96";
        double-hyphen-option = "fg=#8e8e96";
        comment = "fg=#52525b,italic";
        globbing = "fg=#c8c8ce";
        redirection = "fg=#8e8e96";
        commandseparator = "fg=#71717a";
      };
    };
    histSize = 50000;
    setOptions = [
      "HIST_IGNORE_ALL_DUPS"
      "SHARE_HISTORY"
      "AUTO_CD"
      "INTERACTIVE_COMMENTS"
    ];
    shellAliases = {
      ls = "eza --icons=auto --group-directories-first";
      ll = "eza -l --icons=auto --group-directories-first --git";
      la = "eza -la --icons=auto --group-directories-first --git";
      tree = "eza --tree --icons=auto";
      cat = "bat --style=plain --paging=never";
      # The configuration: edit /etc/nixos, then `rebuild`
      nixconf = "cd /etc/nixos";
      rebuild = "sudo nixos-rebuild switch --flake ${flake}";
      # Newer packages: move the flake's inputs forward, then rebuild
      update = "nix flake update --flake /etc/nixos && rebuild";
    };
    interactiveShellInit = ''
      # upgrade: newer configuration from github.com/aethctl/NixOS-on-WSL, then rebuild.
      # local.nix is only marked for git (so the flake sees it), which git cannot stash: unmark it
      # for the pull, then mark it again.
      upgrade() {
        local repo=/etc/nixos rc
        git -C $repo rm --cached -q --ignore-unmatch local.nix
        git -C $repo pull --autostash; rc=$?
        git -C $repo add --intent-to-add --force local.nix
        (( rc == 0 )) && sudo nixos-rebuild switch --flake ${flake}
      }

      # completion menu: monochrome, case-insensitive
      zstyle ':completion:*' menu select
      zstyle ':completion:*' matcher-list 'm:{a-z}={A-Za-z}'
      zstyle ':completion:*' list-colors 'di=1;37' 'ln=0;37' 'ex=1;97'
      bindkey '^[[A' history-search-backward
      bindkey '^[[B' history-search-forward
      export BAT_THEME="ansi"
      export EZA_COLORS="da=90:uu=37:gu=90:sn=37:sb=90:di=1;97:ex=1;37"
    '';
  };

  environment.systemPackages = with pkgs; [
    eza
    bat
    fd
  ];
}
