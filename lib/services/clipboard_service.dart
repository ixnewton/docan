import 'dart:io';
import 'package:flutter/foundation.dart' show debugPrint;
import 'package:flutter/services.dart';

class ClipboardService {
  static bool? _isWayland;
  
  /// Detect if running on Wayland
  static bool _isRunningOnWayland() {
    if (_isWayland != null) return _isWayland!;
    
    // Check WAYLAND_DISPLAY environment variable (most reliable)
    final waylandDisplay = Platform.environment['WAYLAND_DISPLAY'];
    if (waylandDisplay != null && waylandDisplay.isNotEmpty) {
      _isWayland = true;
      return true;
    }
    
    // Check XDG_SESSION_TYPE
    final sessionType = Platform.environment['XDG_SESSION_TYPE'];
    if (sessionType == 'wayland') {
      _isWayland = true;
      return true;
    }
    
    // Check if XDG_SESSION_TYPE is explicitly x11 (definitely not Wayland)
    if (sessionType == 'x11') {
      _isWayland = false;
      return false;
    }
    
    // Fallback: check DISPLAY (X11 indicator)
    final display = Platform.environment['DISPLAY'];
    if (display != null && display.isNotEmpty) {
      _isWayland = false;
      return false;
    }
    
    // Default to false if unsure (X11/xclip is more commonly available)
    _isWayland = false;
    return false;
  }
  
  /// Sets text to both CLIPBOARD and PRIMARY selections on Linux
  /// Uses appropriate tool for display server (xclip for X11, wl-copy for Wayland)
  static Future<void> setText(String text) async {
    // Always set standard clipboard (Ctrl+C / Ctrl+V)
    await Clipboard.setData(ClipboardData(text: text));

    // On Linux, also set PRIMARY selection for middle-click paste
    if (Platform.isLinux) {
      await _setLinuxSelection(text, primary: false);
    }
  }

  /// Sets only the PRIMARY selection on Linux (middle-click paste) without
  /// touching the CLIPBOARD, so mere text selection never overwrites the
  /// user's copied content.
  static Future<void> setPrimary(String text) async {
    if (!Platform.isLinux) return;
    await _setLinuxSelection(text, primary: true);
  }

  static Future<void> _setLinuxSelection(
    String text, {
    required bool primary,
  }) async {
    final attempted = <String>[];
    if (_isRunningOnWayland()) {
      attempted.add('wl-copy');
      if (await _tryWlCopy(text, primary)) return;
      // Fall back to the X11 tool via XWayland, which bridges the
      // PRIMARY selection to Wayland clients
      attempted.add('xclip');
      if (await _tryXClip(text, primary)) return;
    } else {
      attempted.add('xclip');
      if (await _tryXClip(text, primary)) return;
      attempted.add('wl-copy');
      if (await _tryWlCopy(text, primary)) return;
    }
    debugPrint(
      '[ClipboardService] Failed to set ${primary ? 'PRIMARY' : 'CLIPBOARD'} '
      'selection: tried ${attempted.join(', ')} — install wl-clipboard '
      '(Wayland) or xclip (X11)',
    );
  }

  static Future<bool> _tryWlCopy(String text, bool primary) async {
    try {
      final args = primary ? ['--primary'] : <String>[];
      final process = await Process.start('wl-copy', args, runInShell: true);
      process.stdin.write(text);
      await process.stdin.close();
      await process.exitCode.timeout(
        const Duration(seconds: 2),
        onTimeout: () {
          process.kill();
          return -1;
        },
      );
      return true;
    } catch (e) {
      return false;
    }
  }

  static Future<bool> _tryXClip(String text, bool primary) async {
    try {
      final args = primary
          ? ['-selection', 'primary']
          : ['-selection', 'clipboard'];
      final process = await Process.start('xclip', args, runInShell: true);
      process.stdin.write(text);
      await process.stdin.close();
      await process.exitCode.timeout(
        const Duration(seconds: 2),
        onTimeout: () {
          process.kill();
          return -1;
        },
      );
      return true;
    } catch (e) {
      return false;
    }
  }
}
