/*
 * FLauncher
 * Copyright (C) 2021  Étienne Fesser
 *
 * This program is free software: you can redistribute it and/or modify
 * it under the terms of the GNU General Public License as published by
 * the Free Software Foundation, either version 3 of the License, or
 * (at your option) any later version.
 *
 * This program is distributed in the hope that it will be useful,
 * but WITHOUT ANY WARRANTY; without even the implied warranty of
 * MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the
 * GNU General Public License for more details.
 *
 * You should have received a copy of the GNU General Public License
 * along with this program.  If not, see <https://www.gnu.org/licenses/>.
 */

import 'package:flutter/foundation.dart';

/// Debug-only startup timing. Everything is a no-op in profile and release builds.
///
/// Read it with: adb logcat | grep STARTUP
/// Each line is "<ms since main()> ms | +<ms of the step> ms | <step>". The native side logs with the tag STARTUP.
///
/// Temporary: delete this file and the StartupTrace calls once the startup has been analysed.
class StartupTrace {
  static final Stopwatch _sinceMain = Stopwatch();
  static final Set<String> _marked = {};

  static void begin() {
    if (kDebugMode) {
      _sinceMain.start();
      _log("main() started");
    }
  }

  /// Logs that [label] happened now.
  static void mark(String label) {
    if (kDebugMode) {
      _log(label);
    }
  }

  /// Like [mark] but only the first time.
  static void once(String label) {
    if (kDebugMode && _marked.add(label)) {
      _log(label);
    }
  }

  /// Runs [action] and logs how long it took.
  static Future<T> measure<T>(String label, Future<T> Function() action) async {
    if (!kDebugMode) {
      return action();
    }
    final stopwatch = Stopwatch()..start();
    try {
      return await action();
    } finally {
      _log(label, stopwatch.elapsedMilliseconds);
    }
  }

  static void _log(String label, [int? stepMs]) {
    final total = _sinceMain.elapsedMilliseconds.toString().padLeft(6);
    final step = stepMs == null ? "       " : "+${stepMs.toString().padLeft(5)}";
    debugPrint("STARTUP $total ms | $step ms | $label");
  }
}
