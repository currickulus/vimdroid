import 'dart:io';

import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';

/// Extracts the bundled Neovim config and locates a local `nvim` binary.
class NvimRuntime {
  NvimRuntime({
    this.assetLoader,
    this.supportDirectory,
  });

  final Future<String> Function(String asset)? assetLoader;
  final Future<Directory> Function()? supportDirectory;

  Directory? configHome;
  Directory? dataHome;
  String? extractedInit;
  String? lastError;
  Process? process;
  int listenPort = 41777;

  static const List<String> candidateBinaries = <String>[
    'nvim',
    '/data/data/com.termux/files/usr/bin/nvim',
    '/data/user/0/com.termux/files/usr/bin/nvim',
  ];

  Future<String> _loadAsset(String asset) {
    if (assetLoader != null) {
      return assetLoader!(asset);
    }
    return rootBundle.loadString(asset);
  }

  Future<Directory> _supportDir() async {
    if (supportDirectory != null) {
      return supportDirectory!();
    }
    return getApplicationSupportDirectory();
  }

  /// Unpack `init.lua` and `lazy-lock.json` into app-private XDG_CONFIG_HOME/nvim.
  Future<Directory> extractConfig() async {
    final Directory support = await _supportDir();
    final Directory xdgConfig = Directory('${support.path}/xdg_config');
    final Directory nvim = Directory('${xdgConfig.path}/nvim');
    final Directory xdgData = Directory('${support.path}/xdg_data');
    await nvim.create(recursive: true);
    await Directory('${xdgData.path}/nvim/undo').create(recursive: true);
    final String init = await _loadAsset('assets/nvim/init.lua');
    final String lock = await _loadAsset('assets/nvim/lazy-lock.json');
    final File initFile = File('${nvim.path}/init.lua');
    final File lockFile = File('${nvim.path}/lazy-lock.json');
    await initFile.writeAsString(init);
    await lockFile.writeAsString(lock);
    configHome = xdgConfig;
    dataHome = xdgData;
    extractedInit = initFile.path;
    return nvim;
  }

  Future<String?> findNvimBinary() async {
    final Directory support = await _supportDir();
    final List<String> paths = <String>[
      '${support.path}/nvim/bin/nvim',
      ...candidateBinaries,
    ];
    for (final String path in paths) {
      if (path == 'nvim') {
        try {
          final ProcessResult result = await Process.run('nvim', <String>['--version']);
          if (result.exitCode == 0) {
            return 'nvim';
          }
        } on ProcessException {
          continue;
        }
      } else if (File(path).existsSync()) {
        return path;
      }
    }
    return null;
  }

  Map<String, String> environment() {
    return <String, String>{
      if (configHome != null) 'XDG_CONFIG_HOME': configHome!.path,
      if (dataHome != null) 'XDG_DATA_HOME': dataHome!.path,
      'VIMDROID': '1',
    };
  }

  /// Launch `nvim --headless --listen 127.0.0.1:port` with the extracted config.
  Future<bool> launchHeadless({int? port}) async {
    lastError = null;
    await extractConfig();
    final String? binary = await findNvimBinary();
    if (binary == null) {
      lastError =
          'No nvim binary found. Bundle arm64-v8a nvim or install it in Termux.';
      return false;
    }
    listenPort = port ?? listenPort;
    try {
      process = await Process.start(
        binary,
        <String>[
          '--headless',
          '--listen',
          '127.0.0.1:$listenPort',
          '-u',
          extractedInit ?? 'NONE',
        ],
        environment: environment(),
        includeParentEnvironment: true,
      );
      return true;
    } on ProcessException catch (error) {
      lastError = error.message;
      return false;
    }
  }

  /// Documented embed entrypoint: `nvim --embed` speaks msgpack on stdio.
  List<String> embedArgs() {
    return <String>[
      '--embed',
      '-u',
      extractedInit ?? 'NONE',
    ];
  }

  Future<void> stop() async {
    process?.kill();
    process = null;
  }
}
