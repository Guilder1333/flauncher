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

import 'package:firebase_analytics/firebase_analytics.dart';
import 'package:firebase_crashlytics/firebase_crashlytics.dart';
import 'package:firebase_remote_config/firebase_remote_config.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _crashReportsEnabledKey = "crash_reports_enabled";
const _analyticsEnabledKey = "analytics_enabled";
const _use24HourTimeFormatKey = "use_24_hour_time_format";
const _watchNextEnabledKey = "watch_next_enabled";
const _appHighlightAnimationEnabledKey = "app_highlight_animation_enabled";
const _gradientUuidKey = "gradient_uuid";
const _unsplashEnabledKey = "unsplash_enabled";
const _unsplashAuthorKey = "unsplash_author";
const _wallhavenKeyKey = "wallhaven_key";
const _wallhavenLinkKey = "wallhaven_link";
const _wallpaperSourceKey = "wallpaper_source";
const _wallpaperQueryKey = "wallpaper_query";
const _dailyWallpaperEnabledKey = "daily_wallpaper_enabled";
const _dailyWallpaperLastChangeKey = "daily_wallpaper_last_change";

class SettingsService extends ChangeNotifier {
  final SharedPreferences _sharedPreferences;
  final FirebaseCrashlytics _firebaseCrashlytics;
  final FirebaseAnalytics _firebaseAnalytics;
  final FirebaseRemoteConfig _firebaseRemoteConfig;
  late final Timer _remoteConfigRefreshTimer;

  bool get crashReportsEnabled => _sharedPreferences.getBool(_crashReportsEnabledKey) ?? false;

  bool get analyticsEnabled => _sharedPreferences.getBool(_analyticsEnabledKey) ?? false;

  bool get use24HourTimeFormat => _sharedPreferences.getBool(_use24HourTimeFormatKey) ?? true;

  bool get appHighlightAnimationEnabled => _sharedPreferences.getBool(_appHighlightAnimationEnabledKey) ?? true;

  bool get watchNextEnabled => _sharedPreferences.getBool(_watchNextEnabledKey) ?? true;

  String? get gradientUuid => _sharedPreferences.getString(_gradientUuidKey);

  bool get unsplashEnabled => _firebaseRemoteConfig.getBool(_unsplashEnabledKey);

  String? get unsplashAuthor => _sharedPreferences.getString(_unsplashAuthorKey);

  /// Wallhaven is available as soon as an API key is provided through Remote Config
  bool get wallhavenEnabled => _firebaseRemoteConfig.getString(_wallhavenKeyKey).isNotEmpty;

  /// Page of the current Wallhaven wallpaper, null when the wallpaper does not come from Wallhaven
  String? get wallhavenLink => _sharedPreferences.getString(_wallhavenLinkKey);

  /// Where the current wallpaper comes from, "unsplash" or "wallhaven"; null for gradients and custom images
  String? get wallpaperSource => _sharedPreferences.getString(_wallpaperSourceKey);

  /// The query (Unsplash) or tags (Wallhaven) the current online wallpaper was found with
  String? get wallpaperQuery => _sharedPreferences.getString(_wallpaperQueryKey);

  /// Whether a new random wallpaper from [wallpaperSource] and [wallpaperQuery] is loaded every day
  bool get dailyWallpaperEnabled => _sharedPreferences.getBool(_dailyWallpaperEnabledKey) ?? false;

  /// When the wallpaper was last changed from an online source
  DateTime? get dailyWallpaperLastChange {
    final millis = _sharedPreferences.getInt(_dailyWallpaperLastChangeKey);
    return millis == null ? null : DateTime.fromMillisecondsSinceEpoch(millis);
  }

  SettingsService(
    this._sharedPreferences,
    this._firebaseCrashlytics,
    this._firebaseAnalytics,
    this._firebaseRemoteConfig,
  ) {
    _firebaseCrashlytics.setCrashlyticsCollectionEnabled(kReleaseMode && crashReportsEnabled);
    _firebaseAnalytics.setAnalyticsCollectionEnabled(kReleaseMode && analyticsEnabled);
    _remoteConfigRefreshTimer = Timer.periodic(Duration(hours: 6, minutes: 1), (_) => _refreshFirebaseRemoteConfig());
  }

  @override
  void dispose() {
    _remoteConfigRefreshTimer.cancel();
    super.dispose();
  }

  Future<void> setCrashReportsEnabled(bool value) async {
    _firebaseCrashlytics.setCrashlyticsCollectionEnabled(kReleaseMode && value);
    await _sharedPreferences.setBool(_crashReportsEnabledKey, value);
    notifyListeners();
  }

  Future<void> setAnalyticsEnabled(bool value) async {
    _firebaseAnalytics.setAnalyticsCollectionEnabled(kReleaseMode && value);
    await _sharedPreferences.setBool(_analyticsEnabledKey, value);
    notifyListeners();
  }

  Future<void> setUse24HourTimeFormat(bool value) async {
    await _sharedPreferences.setBool(_use24HourTimeFormatKey, value);
    notifyListeners();
  }

  Future<void> setAppHighlightAnimationEnabled(bool value) async {
    await _sharedPreferences.setBool(_appHighlightAnimationEnabledKey, value);
    notifyListeners();
  }

  Future<void> setWatchNextEnabled(bool value) async {
    await _sharedPreferences.setBool(_watchNextEnabledKey, value);
    notifyListeners();
  }

  Future<void> setGradientUuid(String value) async {
    await _sharedPreferences.setString(_gradientUuidKey, value);
    notifyListeners();
  }

  Future<void> setWallpaperOrigin(String? source, String? query) async {
    if (source == null || query == null) {
      await _sharedPreferences.remove(_wallpaperSourceKey);
      await _sharedPreferences.remove(_wallpaperQueryKey);
    } else {
      await _sharedPreferences.setString(_wallpaperSourceKey, source);
      await _sharedPreferences.setString(_wallpaperQueryKey, query);
    }
    notifyListeners();
  }

  Future<void> setDailyWallpaperEnabled(bool value) async {
    await _sharedPreferences.setBool(_dailyWallpaperEnabledKey, value);
    if (value) {
      // the next change is a day from now
      await _sharedPreferences.setInt(_dailyWallpaperLastChangeKey, DateTime.now().millisecondsSinceEpoch);
    }
    notifyListeners();
  }

  Future<void> setDailyWallpaperLastChange(DateTime value) async {
    await _sharedPreferences.setInt(_dailyWallpaperLastChangeKey, value.millisecondsSinceEpoch);
  }

  Future<void> setWallhavenLink(String? value) async {
    if (value == null) {
      await _sharedPreferences.remove(_wallhavenLinkKey);
    } else {
      await _sharedPreferences.setString(_wallhavenLinkKey, value);
    }
    notifyListeners();
  }

  Future<void> setUnsplashAuthor(String? value) async {
    if (value == null) {
      await _sharedPreferences.remove(_unsplashAuthorKey);
    } else {
      await _sharedPreferences.setString(_unsplashAuthorKey, value);
    }
    notifyListeners();
  }

  Future<void> _refreshFirebaseRemoteConfig() async {
    bool updated = false;
    try {
      updated = await _firebaseRemoteConfig.fetchAndActivate();
    } catch (e) {
      debugPrint("Could not refresh Firebase Remote Config: $e");
    }
    if (updated) {
      notifyListeners();
    }
  }
}
