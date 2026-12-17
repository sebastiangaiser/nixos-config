{
  config,
  lib,
  pkgs,
  ...
}:
let
  herdr = config.programs.herdr.package;
  hookPath = "${config.home.homeDirectory}/.claude/hooks/herdr-agent-state.sh";

  # The upstream hook silently exits when python3 is not on PATH.
  claudeHook = pkgs.writeText "herdr-agent-state.sh" (
    builtins.replaceStrings [ "python3" ] [ (lib.getExe pkgs.python3) ] (
      builtins.readFile "${herdr}/share/herdr/integrations/claude/herdr-agent-state.sh"
    )
  );

  sessionStartHook = {
    matcher = "^(startup|resume|clear|compact|fork)$";
    hooks = [
      {
        type = "command";
        command = "bash '${hookPath}' session";
        timeout = 10;
      }
    ];
  };
in
{
  programs.herdr = {
    enable = true;
    settings = {
      onboarding = false;
      theme.name = "catppuccin";
      update = {
        version_check = false;
        manifest_check = true;
      };
      keys = {
        next_agent = "prefix+a";
        previous_agent = "prefix+shift+a";
        # Direct ctrl/alt+digit chords collide with Ghostty and GoLand, and JediTerm cannot encode ctrl+digit
        focus_agent = "prefix+1..9";
        switch_tab = "";
        command = [
          {
            key = "prefix+shift+c";
            type = "pane";
            command = "claude";
          }
          {
            key = "prefix+shift+k";
            type = "popup";
            command = "k9s";
            width = "90%";
            height = "90%";
          }
          {
            key = "prefix+ctrl+k";
            type = "popup";
            command = "kubectx";
            width = "60%";
            height = "60%";
          }
          {
            key = "prefix+f";
            type = "popup";
            command = "lf";
            width = "90%";
            height = "90%";
          }
          {
            key = "prefix+t";
            type = "popup";
            command = "btop";
            width = "80%";
            height = "80%";
          }
        ];
      };
      ui = {
        agent_panel_sort = "priority";
        status_indicators = "symbols";
        toast.delivery = "system";
        show_agent_labels_on_pane_borders = true;
        hide_tab_bar_when_single_tab = true;
        prompt_new_workspace_name = true;
        sidebar.agents.rows_by_agent.claude = [
          [
            "state_icon"
            "workspace"
            "tab"
          ]
          [ "terminal_title_stripped" ]
        ];
      };
      session.resume_agents_on_restore = true;
    };
  };

  home.file = {
    ".claude/hooks/herdr-agent-state.sh".source = claudeHook;
    ".claude/skills/herdr".source = "${herdr}/share/skills/herdr/herdr";
  };

  # ~/.claude/settings.json stays writable for Claude Code, so only the hook entry is merged in.
  home.activation.herdrClaudeHook = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
    settings="${config.home.homeDirectory}/.claude/settings.json"
    if [ -f "$settings" ]; then
      tmp="$(mktemp)"
      ${lib.getExe pkgs.jq} --argjson entry ${lib.escapeShellArg (builtins.toJSON sessionStartHook)} '
        .hooks.SessionStart = (
          [ (.hooks.SessionStart // [])[]
            | select(any(.hooks[]?; .command | tostring | contains("herdr-agent-state.sh")) | not) ]
          + [ $entry ]
        )
      ' "$settings" > "$tmp"
      cmp -s "$tmp" "$settings" || run cp "$tmp" "$settings"
      rm -f "$tmp"
    fi
  '';
}
