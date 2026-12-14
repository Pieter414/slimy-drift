# Editor and Codex tools

The shipped client and the Go server run without these tools. The editor
plugin is enabled in this project. Use the trusted local project and keep
editor control ports private. After an install, reopen the project in Godot
and start a fresh Codex session in the repository.

## Godot AI

[Godot AI 4.6.1](https://github.com/hi-godot/godot-ai/tree/711622f67ebf01a606f199987f270d8c777bf0c9)
is vendored in [addons/godot_ai](../addons/godot_ai) under its
[MIT license](../addons/godot_ai/LICENSE). The release plugin ZIP SHA-256
is `ddc1b5740f470c70b0a29e58b3d8755e1728acc9a455734dae43505d26caf6a5`.
Keep its Python package and editor plugin on the same version. Review an
upstream update before replacing the directory.

For a new machine install `uv` and make sure `uvx` is on PATH. In the
repository's ignored `.codex/config.toml`, add the following block once.
The editor can also generate its own client configuration. Avoid duplicate
entries. Use the absolute path to `uvx` if the desktop app has a different PATH.

```toml
[mcp_servers.godot-ai]
command = "uvx"
args = [
  "--isolated", "--no-config", "--no-env-file", "--no-sources", "--no-build",
  "--exclude-newer", "2026-12-14T02:07:27Z", "--exclude-newer-package", "godot-ai=false",
  "--python", ">=3.11,<3.15", "--from", "godot-ai==4.6.1",
  "godot-ai", "attach", "--port", "8642", "--ws-port", "9500", "--disable-telemetry"
]
startup_timeout_sec = 90
tool_timeout_sec = 360
enabled = true
```

1. Open the project and confirm **Project Settings → Plugins → Godot AI** is
   enabled. Check the Godot AI dock for its connection status.
2. Run `codex mcp get godot-ai` in this directory to check the client entry.
   In a new Codex session, use the scene tree tool to check the open scene.
3. If a client attaches to the wrong project, select the correct editor
   session. Check for a second editor or plugin version mismatch before
   changing any ports.

The MCP command disables its telemetry. The editor plugin has a separate
`godot_ai/telemetry_enabled` setting. Set `GODOT_AI_DISABLE_TELEMETRY=1` in the
environment that launches Godot to disable it there too. The project helper
sets that variable for its own processes.

The plugin registers a debug game helper while editing. Export presets exclude
its directory and the plugin strips the helper autoload at export. When
updating the plugin, launch an exported client and check its logs and pack
contents. Never make the multiplayer server depend on editor control.

## Godogen

The project-scoped [Godogen snapshot](https://github.com/htdt/godogen/tree/07eaa1d11e82dc15bfdee1fcda994ec09cb6d965)
supplies [engine-guide](../.agents/skills/engine-guide/SKILL.md) and
[asset-gen](../.agents/skills/asset-gen/SKILL.md) under the
[MIT license](../.agents/skills/GODOGEN-LICENSE.md). The game does not
require image generation services or API keys. To prepare the optional asset
scripts in a fresh checkout on Windows, run the following.

```powershell
uv venv --python 3.12 .venv-godogen
uv pip install --python .venv-godogen/Scripts/python.exe -r .agents/skills/asset-gen/scripts/requirements.txt
uv pip check --python .venv-godogen/Scripts/python.exe
.venv-godogen/Scripts/python.exe .agents/skills/asset-gen/scripts/asset_gen.py --help
```

On Linux and macOS use `.venv-godogen/bin/python` for the interpreter.
Keep the environment and all provider credentials outside Git. Review any
paid API request before running it. The original game audio and geometry
are generated from the project source without paid services.
