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

import 'dart:convert';
import 'dart:typed_data';
import 'dart:ui';

import 'package:http/http.dart';

const _apiHost = "wallhaven.cc";
const _minimumResolution = "1920x1080";

/// Ratios understood by the Wallhaven search API
const _supportedRatios = {
  "16x9": 16 / 9,
  "16x10": 16 / 10,
  "21x9": 21 / 9,
  "32x9": 32 / 9,
  "48x9": 48 / 9,
  "4x3": 4 / 3,
  "5x4": 5 / 4,
  "3x2": 3 / 2,
  "1x1": 1.0,
  "9x16": 9 / 16,
  "10x16": 10 / 16,
};

class WallhavenService {
  final Client _client;
  final String Function() _apiKey;
  final Size Function() _screenSize;

  /// [apiKey] is a function so that a key fetched after the service was built (Remote Config) is still used.
  WallhavenService(this._client, this._apiKey, {Size Function()? screenSize})
      : _screenSize = screenSize ?? (() => window.physicalSize);

  Future<Wallpaper> randomWallpaper(List<String> tags) async {
    final wallpapers = await searchWallpapers(tags);
    if (wallpapers.isEmpty) {
      throw NoWallpapersFoundException();
    }
    return wallpapers.first;
  }

  /// Safe for work wallpapers, in random order, matching the TV aspect ratio and at least 1920x1080
  Future<List<Wallpaper>> searchWallpapers(List<String> tags) async {
    final uri = Uri.https(_apiHost, "/api/v1/search", {
      if (tags.isNotEmpty) "q": tags.join(" "),
      "categories": "111",
      "purity": "100",
      "sorting": "random",
      "atleast": _minimumResolution,
      "ratios": wallhavenRatio(_screenSize()),
    });
    final response = await _client.get(uri, headers: _headers);
    _checkResponse(response);
    final data = jsonDecode(response.body)["data"] as List<dynamic>;
    return data.map((item) => _buildWallpaper(item as Map<String, dynamic>)).toList();
  }

  Future<Uint8List> downloadWallpaper(Wallpaper wallpaper) async {
    final response = await _client.get(wallpaper.path);
    _checkResponse(response);
    return response.bodyBytes;
  }

  Map<String, String> get _headers {
    final key = _apiKey();
    return {if (key.isNotEmpty) "X-API-Key": key};
  }

  void _checkResponse(Response response) {
    if (response.statusCode != 200) {
      throw WallhavenException(response.statusCode, response.body);
    }
  }

  Wallpaper _buildWallpaper(Map<String, dynamic> json) => Wallpaper(
        json["id"] as String,
        json["resolution"] as String,
        Uri.parse((json["thumbs"] as Map<String, dynamic>)["large"] as String),
        Uri.parse(json["path"] as String),
        Uri.parse(json["url"] as String),
      );
}

/// Aspect ratio of [size] as understood by Wallhaven, e.g. "16x9". Unusual sizes (1366x768, ...) are snapped to
/// the closest supported ratio.
String wallhavenRatio(Size size) {
  final ratio = size.width / size.height;
  return _supportedRatios.entries.reduce((a, b) => (a.value - ratio).abs() <= (b.value - ratio).abs() ? a : b).key;
}

/// "mountain, snow" or "mountain snow" -> ["mountain", "snow"]. Commas win over spaces so multi-word tags are kept.
List<String> parseWallhavenTags(String input) {
  final separator = input.contains(",") ? RegExp(",") : RegExp(r"\s+");
  return input.split(separator).map((tag) => tag.trim()).where((tag) => tag.isNotEmpty).toList();
}

class Wallpaper {
  final String id;
  final String resolution;
  final Uri thumbnail;

  /// Full size image
  final Uri path;

  /// Wallhaven page of the wallpaper
  final Uri url;

  Wallpaper(this.id, this.resolution, this.thumbnail, this.path, this.url);
}

class WallhavenException implements Exception {
  final int statusCode;
  final String body;

  WallhavenException(this.statusCode, this.body);

  @override
  String toString() => "WallhavenException: $statusCode $body";
}

class NoWallpapersFoundException implements Exception {}
