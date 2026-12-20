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

const _apiHost = "api.unsplash.com";

class UnsplashService {
  final Client _client;
  final String _accessKey;

  UnsplashService(this._client, this._accessKey);

  Map<String, String> get _headers => {"Accept-Version": "v1", "Authorization": "Client-ID $_accessKey"};

  Future<Photo> randomPhoto(String query) async => (await _random(query, 1)).first;

  Future<List<Photo>> searchPhotos(String query) => _random(query, 30);

  Future<List<Photo>> _random(String query, int count) async {
    final uri = Uri.https(_apiHost, "/photos/random", {
      "query": query,
      "orientation": "landscape",
      "count": count.toString(),
    });
    final response = await _client.get(uri, headers: _headers);
    _checkResponse(response);
    final json = jsonDecode(response.body);
    final photos = json is List ? json : [json];
    return photos.map((photo) => _buildPhoto(photo as Map<String, dynamic>)).toList();
  }

  Future<Uint8List> downloadPhoto(Photo photo) async {
    final size = window.physicalSize;
    // Unsplash API guidelines: trigger the download endpoint when a photo is used
    await _client.get(Uri.https(_apiHost, "/photos/${photo.id}/download"), headers: _headers);
    final uri = photo.raw.replace(queryParameters: {
      ...photo.raw.queryParameters,
      "w": size.width.toInt().toString(),
      "h": size.height.toInt().toString(),
      "fit": "clip",
      "fm": "jpg",
      "q": "75",
    });
    final response = await _client.get(uri);
    _checkResponse(response);
    return response.bodyBytes;
  }

  void _checkResponse(Response response) {
    if (response.statusCode != 200) {
      throw UnsplashException(response.statusCode, response.body);
    }
  }

  Photo _buildPhoto(Map<String, dynamic> json) {
    final user = json["user"] as Map<String, dynamic>;
    final urls = json["urls"] as Map<String, dynamic>;
    return Photo(
      json["id"] as String,
      user["name"] as String,
      Uri.parse(urls["small"] as String),
      Uri.parse(urls["raw"] as String),
      Uri.parse((user["links"] as Map<String, dynamic>)["html"] as String)
          .replace(queryParameters: {"utm_source": "flauncher", "utm_medium": "referral"}),
    );
  }
}

class UnsplashException implements Exception {
  final int statusCode;
  final String body;

  UnsplashException(this.statusCode, this.body);

  @override
  String toString() => "UnsplashException: $statusCode $body";
}

class Photo {
  final String id;
  final String username;
  final Uri small;
  final Uri raw;
  final Uri userLink;

  Photo(this.id, this.username, this.small, this.raw, this.userLink);
}
