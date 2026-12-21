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

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flauncher/flauncher_channel.dart';
import 'package:flauncher/gradients.dart';
import 'package:flauncher/providers/settings_service.dart';
import 'package:flauncher/unsplash_service.dart';
import 'package:flauncher/wallhaven_service.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart' show WidgetsBinding;
import 'package:image_picker/image_picker.dart';
import 'package:path_provider/path_provider.dart';

class WallpaperService extends ChangeNotifier {
  final ImagePicker _imagePicker;
  final FLauncherChannel _fLauncherChannel;
  final UnsplashService _unsplashService;
  final WallhavenService _wallhavenService;
  late SettingsService _settingsService;

  final DateTime Function() _clock;
  Timer? _firstCheckTimer;
  Timer? _dailyTimer;
  bool _refreshingDaily = false;
  late final Future<void> _initialized;

  late final File _wallpaperFile;
  Uint8List? _wallpaper;

  Uint8List? get wallpaperBytes => _wallpaper;

  FLauncherGradient get gradient => FLauncherGradients.all.firstWhere(
        (gradient) => gradient.uuid == _settingsService.gradientUuid,
        orElse: () => FLauncherGradients.greatWhale,
      );

  set settingsService(SettingsService settingsService) => _settingsService = settingsService;

  WallpaperService(
    this._imagePicker,
    this._fLauncherChannel,
    this._unsplashService,
    this._wallhavenService, {
    DateTime Function()? clock,
  }) : _clock = clock ?? (() => DateTime.now()) {
    _initialized = _init();
    // not at once, to keep the startup fast; the check is repeated, as the launcher stays open for days
    _firstCheckTimer = Timer(Duration(seconds: 30), refreshDailyWallpaperIfDue);
    _dailyTimer = Timer.periodic(Duration(minutes: 15), (_) => refreshDailyWallpaperIfDue());
  }

  @override
  void dispose() {
    _firstCheckTimer?.cancel();
    _dailyTimer?.cancel();
    super.dispose();
  }

  /// Loads a new random wallpaper from the current online source when the daily change is on and a day has passed.
  /// Failures (no network, rate limits) are ignored: it is tried again later.
  Future<void> refreshDailyWallpaperIfDue() async {
    if (_refreshingDaily) {
      return;
    }
    _refreshingDaily = true;
    try {
      await _initialized;
      if (!_settingsService.dailyWallpaperEnabled) {
        return;
      }
      final source = _settingsService.wallpaperSource;
      final query = _settingsService.wallpaperQuery;
      if (source == null || query == null) {
        return;
      }
      final lastChange = _settingsService.dailyWallpaperLastChange;
      if (lastChange != null && _clock().difference(lastChange) < Duration(hours: 24)) {
        return;
      }
      if (source == "unsplash") {
        await randomFromUnsplash(query, daily: true);
      } else if (source == "wallhaven") {
        await randomFromWallhaven(parseWallhavenTags(query), daily: true);
      }
    } catch (e) {
      debugPrint("Could not load the daily wallpaper: $e");
    } finally {
      _refreshingDaily = false;
    }
  }

  Future<void> _rememberOrigin(String source, String query) async {
    await _settingsService.setWallpaperOrigin(source, query);
    await _settingsService.setDailyWallpaperLastChange(_clock());
  }

  Future<void> _init() async {
    final directory = await getApplicationDocumentsDirectory();
    _wallpaperFile = File("${directory.path}/wallpaper");
    if (await _wallpaperFile.exists()) {
      final bytes = await _wallpaperFile.readAsBytes();
      _wallpaper = bytes;
      notifyListeners();
      // wallpapers saved before they were scaled when set: do it once, so the next startups decode less
      final fitted = await _fitToScreen(bytes);
      if (!identical(fitted, bytes)) {
        await _wallpaperFile.writeAsBytes(fitted);
        _wallpaper = fitted;
        notifyListeners();
      }
    }
  }

  /// The image scaled to exactly cover the screen, so it is stored and decoded at the size it is displayed at. The
  /// image itself when it is not larger than the screen or cannot be scaled.
  Future<Uint8List> _fitToScreen(Uint8List bytes) async {
    try {
      final size = WidgetsBinding.instance.window.physicalSize;
      if (size.isEmpty) {
        return bytes;
      }
      return await _fLauncherChannel.scaleImage(bytes, size.width.round(), size.height.round()) ?? bytes;
    } catch (_) {
      return bytes;
    }
  }

  Future<void> pickWallpaper() async {
    if (!await _fLauncherChannel.checkForGetContentAvailability()) {
      throw NoFileExplorerException();
    }
    final pickedFile = await _imagePicker.pickImage(source: ImageSource.gallery);
    if (pickedFile != null) {
      final bytes = await _fitToScreen(await pickedFile.readAsBytes());
      await _wallpaperFile.writeAsBytes(bytes);
      _wallpaper = bytes;
      await _settingsService.setUnsplashAuthor(null);
      await _settingsService.setWallhavenLink(null);
      await _settingsService.setWallpaperOrigin(null, null);
      await _settingsService.setDailyWallpaperEnabled(false);
      notifyListeners();
    }
  }

  /// A random photo for [query]; with [daily] a new one is loaded every day, otherwise this one stays.
  Future<void> randomFromUnsplash(String query, {bool daily = false}) async {
    final photo = await _unsplashService.randomPhoto(query);
    await setFromUnsplash(photo, query: query);
    if (daily) {
      await _settingsService.setDailyWallpaperEnabled(true);
    }
  }

  Future<List<Photo>> searchFromUnsplash(String query) => _unsplashService.searchPhotos(query);

  Future<void> setFromUnsplash(Photo photo, {required String query}) async {
    final bytes = await _fitToScreen(await _unsplashService.downloadPhoto(photo));
    await _wallpaperFile.writeAsBytes(bytes);
    _wallpaper = bytes;
    await _settingsService.setWallhavenLink(null);
    await _settingsService
        .setUnsplashAuthor(jsonEncode({"username": photo.username, "link": photo.userLink.toString()}));
    await _rememberOrigin("unsplash", query);
    await _settingsService.setDailyWallpaperEnabled(false);
    notifyListeners();
  }

  /// A random wallpaper for [tags]; with [daily] a new one is loaded every day, otherwise this one stays.
  Future<void> randomFromWallhaven(List<String> tags, {bool daily = false}) async {
    final wallpaper = await _wallhavenService.randomWallpaper(tags);
    await setFromWallhaven(wallpaper, tags: tags);
    if (daily) {
      await _settingsService.setDailyWallpaperEnabled(true);
    }
  }

  Future<List<Wallpaper>> searchFromWallhaven(List<String> tags) => _wallhavenService.searchWallpapers(tags);

  Future<void> setFromWallhaven(Wallpaper wallpaper, {required List<String> tags}) async {
    final bytes = await _fitToScreen(await _wallhavenService.downloadWallpaper(wallpaper));
    await _wallpaperFile.writeAsBytes(bytes);
    _wallpaper = bytes;
    await _settingsService.setUnsplashAuthor(null);
    await _settingsService.setWallhavenLink(wallpaper.url.toString());
    await _rememberOrigin("wallhaven", tags.join(", "));
    await _settingsService.setDailyWallpaperEnabled(false);
    notifyListeners();
  }

  Future<void> setGradient(FLauncherGradient fLauncherGradient) async {
    if (await _wallpaperFile.exists()) {
      await _wallpaperFile.delete();
    }
    _wallpaper = null;
    _settingsService.setUnsplashAuthor(null);
    _settingsService.setWallhavenLink(null);
    _settingsService.setWallpaperOrigin(null, null);
    _settingsService.setDailyWallpaperEnabled(false);
    _settingsService.setGradientUuid(fLauncherGradient.uuid);
    notifyListeners();
  }
}

class NoFileExplorerException implements Exception {}
