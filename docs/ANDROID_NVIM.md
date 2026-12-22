# Bundling Neovim into the vimdroid APK

vimdroid always ships the user's config:

- `assets/nvim/init.lua`
- `assets/nvim/lazy-lock.json`

On first launch the runtime manager extracts those files to:

```
<app-support>/xdg_config/nvim/init.lua
<app-support>/xdg_config/nvim/lazy-lock.json
```

and sets `XDG_CONFIG_HOME` / `XDG_DATA_HOME` before starting Neovim.

The Flutter UI can then attach with msgpack-RPC in either of these ways:

1. TCP: `nvim --headless --listen 127.0.0.1:<port> -u <extracted init.lua>`
2. Embed: `nvim --embed -u <extracted init.lua>` (stdio msgpack)

A real `nvim` binary is **not** required for the app to work. The built-in local Vim engine mirrors the same options, languages, and leader maps.

## Add an arm64-v8a runtime

1. Obtain an Android/bionic `nvim` build for `arm64-v8a`, plus its runtime files (`runtime/`, parsers, and any LSP servers you want).
2. Place the executable where the runtime manager looks first:

```
<app-support>/nvim/bin/nvim
```

   or package it in the APK and extract it on first launch:

```
android/app/src/main/jniLibs/arm64-v8a/libnvim.so
```

   Android only extracts `jniLibs` entries named `lib*.so`. After install, copy/chmod that file to `nvim/bin/nvim` inside app storage.

3. Copy the Neovim runtime tree next to the binary:

```
<app-support>/nvim/share/nvim/runtime
```

4. Optional language tools (treesitter parsers, `clangd`, `lua-language-server`, and so on) belong on the same private prefix and should be prepended to `PATH`.

5. Helper script:

```bash
./scripts/bundle_nvim_android.sh /path/to/nvim-android-arm64
```

## Termux

If Termux is installed, vimdroid also probes:

```
/data/data/com.termux/files/usr/bin/nvim
```

Android app sandboxes often block that path. Prefer a binary extracted into vimdroid's own storage.

## Remote Neovim

```bash
nvim --headless --listen 0.0.0.0:6666
```

Then use **Connect TCP** in the app. Cleartext TCP is enabled for this development/sideload build.
