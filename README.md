# vimdroid

Neovide-inspired Neovim frontend for Android, written in Flutter.

Package name: `com.vimdroid.app`

## What it does

- Local Vim engine that works immediately on Android (Normal, Insert, Replace, Visual, Command-line).
- Open-pinch anywhere on the editor to raise a combination-lock decoder. Slide the vertical drums to line up Vim commands (`:` `w` `q` `!`, `d` `i` `w`, `<Space>` leader maps). Each drum shows large high-contrast glyphs, and the preview bar names the command in plain English before Execute.
- Insert-entry commands (`i`, `a`, `o`, `O`, `cw`, …) open the Android soft keyboard. `:`, motions, `d`/`y`, and `<Space>` leader maps never open it. ESC (floating pill, statusline, or hardware Escape) returns to Normal mode.
- Single-tap anywhere on the editor grid places the cursor on that line and column. In Normal mode the tap moves the cursor only and does not open the keyboard.
- Quit commands (`:q`, `:q!`, `:wq`, `:wq!`, `:qa`, `:qa!`, `:x`, `:x!`, `ZZ`, `ZQ`) exit the Android app when they succeed. `:q` / `:qa` on a modified buffer shows `E37: No write since last change (add ! to override)` and stays open.
- Tokyo Night (`style = "night"`) grid, line numbers, lualine-style statusline, and an animated cursor.
- Optional Neovim backend over TCP msgpack-RPC (`nvim --headless --listen host:port`) using `nvim_ui_attach` / `ext_linegrid`.
- The user's Neovim config is bundled at `assets/nvim/init.lua` and `assets/nvim/lazy-lock.json` and extracted to app-private `XDG_CONFIG_HOME/nvim`.

## Run

```bash
flutter pub get
flutter test
flutter run
flutter build apk --release
```

## Connect to Neovim

From the connection sheet:

1. **Local engine** (default) mirrors the bundled config.
2. **Launch local nvim** looks for a bundled, Termux, or PATH `nvim` and starts `--headless --listen 127.0.0.1:41777`.
3. **Connect TCP** attaches to any reachable `nvim --listen host:port`.

See [docs/ANDROID_NVIM.md](docs/ANDROID_NVIM.md) for bundling an arm64-v8a Neovim runtime into the APK.

## Leader maps

`<Space>` is the leader, matching `init.lua`:

- `<leader>ff` / `fg` / `fb` / `fh` — find files, live grep, buffers, help
- `<leader>y` / `Y` / `p` — clipboard yank and paste
- `gd`, `gr`, `K`, `<leader>rn`, `<leader>ca`, `<leader>d`, `<leader>q`, `[d`, `]d`
- `<leader>ll` / `lv` / `lc` / `le` / `lt` — VimTeX
- `gcc` / `gc` — comments
