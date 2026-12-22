# vimdroid

Neovide-inspired Neovim frontend for Android, written in Flutter.

Package name: `com.vimdroid.app`

## What it does

- Local Vim engine that works immediately on Android (Normal, Insert, Replace, Visual, Command-line).
- Open-pinch anywhere on the editor to raise a radial decoder ring. The ring walks Vim command trees (`:` → `w` → `q` → `!`, `d` → `i` → `w`, `<Space>` leader maps).
- Insert-entry commands (`i`, `a`, `o`, `O`, `cw`, …) open the Android soft keyboard. ESC (floating pill, statusline, or hardware Escape) returns to Normal mode.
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
