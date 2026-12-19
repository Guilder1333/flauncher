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

  WatchNextProgram(
    this.id,
    this.packageName,
    this.title,
    this.imageUri,
    this.intentUri,
    this.playbackPositionMillis,
    this.durationMillis,
  );

  factory WatchNextProgram.fromMap(Map<dynamic, dynamic> map) => WatchNextProgram(
        map["id"],
        map["packageName"] ?? "",
        map["title"] ?? "",
        map["imageUri"],
        map["intentUri"],
        map["playbackPositionMillis"] ?? 0,
        map["durationMillis"] ?? 0,
      );

  /// Between 0 and 1, or null when the program has no known progress
  double? get progress => durationMillis > 0 && playbackPositionMillis > 0
      ? (playbackPositionMillis / durationMillis).clamp(0.0, 1.0)
      : null;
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
    _permissionGranted = await _fLauncherChannel.hasWatchNextPermission();
    _programs = _permissionGranted
        ? (await _fLauncherChannel.getWatchNextPrograms()).map((map) => WatchNextProgram.fromMap(map)).toList()
        : [];
    notifyListeners();
  }

  Future<void> requestPermission() async {
    await _fLauncherChannel.requestWatchNextPermission();
    await refresh();
  }

  Future<void> launchProgram(WatchNextProgram program) => _fLauncherChannel.launchWatchNextProgram(program.intentUri);

  Future<Uint8List?> loadImage(String uri) => _fLauncherChannel.loadImage(uri);
}
