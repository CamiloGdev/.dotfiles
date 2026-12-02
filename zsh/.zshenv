# asdf configuration (Go version) - Universal
export PATH="$HOME/.asdf/shims:$HOME/.asdf/bin:$PATH"

# User-local binaries (herdr, oc-*, mcp-doctor, etc.) for every zsh shell,
# including non-interactive ones launched by terminals/desktop entries.
case ":$PATH:" in
  *":$HOME/.local/bin:"*) ;;
  *) export PATH="$HOME/.local/bin:$PATH" ;;
esac

# asdf locations for tools that resolve versions themselves (notably the
# Mason elixir-ls launcher used by Neovim's ElixirLS: without these it
# picks the wrong Elixir and project deps fail to load).
export ASDF_DIR="/opt/homebrew/opt/asdf"
export ASDF_DATA_DIR="$HOME/.asdf"

# New Relic MCP credentials for processes started from any zsh shell.
[[ -f "$HOME/.config/newrelic/nerdgraph.env" ]] && source "$HOME/.config/newrelic/nerdgraph.env"

# Herdr config: macOS keeps the default config.toml; Linux/Arch uses the
# Linux-specific file. Both live in the herdr dotfiles package.
if [[ "${OSTYPE:-}" == darwin* ]]; then
  unset HERDR_CONFIG_PATH
else
  export HERDR_CONFIG_PATH="$HOME/.config/herdr/config.linux.toml"
fi
