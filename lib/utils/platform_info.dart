import 'dart:io';

import 'package:flutter/foundation.dart';

/// Whether the app runs on a desktop platform (window management,
/// desktop-style context menus). Web-safe: short-circuits before any
/// [Platform] access.
bool get isDesktopPlatform =>
    !kIsWeb &&
    (Platform.isWindows || Platform.isMacOS || Platform.isLinux);
