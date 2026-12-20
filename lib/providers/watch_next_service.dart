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

import 'package:flauncher/startup_trace.dart';
import 'dart:typed_data';

import 'package:flauncher/flauncher_channel.dart';
import 'package:flutter/widgets.dart';

class WatchNextProgram {
  final int id;
  final String packageName;
  final String title;
  final String? imageUri;
  final String intentUri;
  final int playbackPositionMillis;
  final int durationMillis;
  final String? season;
  final String? episode;

  WatchNextProgram(
    this.id,
    this.packageName,
    this.title,
    this.imageUri,
    this.intentUri,
    this.playbackPositionMillis,
    this.durationMillis,
    this.season,
    this.episode,
  );

  factory WatchNextProgram.fromMap(Map<dynamic, dynamic> map) => WatchNextProgram(
        map["id"],
        map["packageName"] ?? "",
        map["title"] ?? "",
        map["imageUri"],
        map["intentUri"],
        map["playbackPositionMillis"] ?? 0,
        map["durationMillis"] ?? 0,
        _blankToNull(map["season"]),
        _blankToNull(map["episode"]),
      );

  static String? _blankToNull(String? value) => value == null || value.trim().isEmpty ? null : value.trim();

  /// Between 0 and 1, or null when the program has no known progress
  double? get progress => durationMillis > 0 && playbackPositionMillis > 0
      ? (playbackPositionMillis / durationMillis).clamp(0.0, 1.0)
      : null;

  /// "S1 E9", "E9" or null when the program is not an episode
  String? get episodeLabel {
    if (episode == null) {
      return null;
    }
    return season != null ? "S$season E$episode" : "E$episode";
  }

  /// "1h 5m left", "16 min left" or null when unknown or (almost) finished
  String? get timeLeftLabel {
    final remaining = Duration(milliseconds: durationMillis - playbackPositionMillis);
    if (durationMillis <= 0 || playbackPositionMillis <= 0 || remaining.inMinutes < 1) {
      return null;
    }
    return remaining.inHours > 0
        ? "${remaining.inHours}h ${remaining.inMinutes % 60}m left"
        : "${remaining.inMinutes} min left";
  }

  /// Second line of the card, e.g. "S1 E9 · 16 min left"
  String? get subtitle {
    final parts = [episodeLabel, timeLeftLabel].whereType<String>();
    return parts.isEmpty ? null : parts.join(" · ");
  }
}

class WatchNextService extends ChangeNotifier with WidgetsBindingObserver {
  final FLauncherChannel _fLauncherChannel;

  bool _permissionGranted = false;
  List<WatchNextProgram> _programs = [];

  bool get permissionGranted => _permissionGranted;

  List<WatchNextProgram> get programs => _programs;

  WatchNextService(this._fLauncherChannel) {
    WidgetsBinding.instance.addObserver(this);
    refresh();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // programs are published by other apps, so refresh every time the launcher comes back
    if (state == AppLifecycleState.resumed) {
      refresh();
    }
  }

  Future<void> refresh() async {
    StartupTrace.mark("WatchNextService: refresh started");
    _permissionGranted = await _fLauncherChannel.hasWatchNextPermission();
    _programs = _permissionGranted
        ? (await _fLauncherChannel.getWatchNextPrograms()).map((map) => WatchNextProgram.fromMap(map)).toList()
        : [];
    notifyListeners();
    StartupTrace.mark("WatchNextService: refreshed (${_programs.length} programs)");
  }

  Future<void> requestPermission() async {
    await _fLauncherChannel.requestWatchNextPermission();
    await refresh();
  }

  Future<void> launchProgram(WatchNextProgram program) => _fLauncherChannel.launchWatchNextProgram(program.intentUri);

  Future<Uint8List?> loadImage(String uri) => _fLauncherChannel.loadImage(uri);
}
