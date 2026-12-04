# Prompt: minimal monochrome starship.
{ ... }:

let
  # Icons written as \u escapes (decoded by fromJSON) so they survive any editor / copy.
  icon = code: builtins.fromJSON ''"\u${code}"'';
  arrow = icon "276f"; # ❯  prompt arrow
  branch = icon "e0a0"; # Nerd Font: git branch
  nix = icon "f313"; # Nerd Font: NixOS snowflake
in
{
  programs.starship = {
    enable = true;
    settings = {
      add_newline = true;
      format = "$directory$git_branch$git_status$nix_shell$cmd_duration$line_break$character";
      directory = {
        style = "bold #fafafa";
        truncation_length = 3;
        truncate_to_repo = true;
        read_only = " ro";
        format = "[$path]($style)[$read_only]($read_only_style) ";
      };
      git_branch = {
        symbol = "${branch} ";
        style = "#a1a1aa";
        format = "[$symbol$branch]($style) ";
      };
      git_status = {
        style = "#71717a";
        format = "([$all_status$ahead_behind]($style) )";
      };
      nix_shell = {
        symbol = "${nix} ";
        style = "#a1a1aa";
        format = "[$symbol$state]($style) ";
      };
      cmd_duration = {
        min_time = 2000;
        style = "#52525b";
        format = "[$duration]($style) ";
      };
      character = {
        success_symbol = "[${arrow}](bold #fafafa)";
        error_symbol = "[${arrow}](bold #52525b)";
        vimcmd_symbol = "[${arrow}](bold #a1a1aa)";
      };
    };
  };
}
