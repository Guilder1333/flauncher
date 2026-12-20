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
import 'dart:ui';

import 'package:flauncher/wallhaven_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart';
import 'package:http/testing.dart';

const _response = {
  "data": [
    {
      "id": "94x38z",
      "url": "https://wallhaven.cc/w/94x38z",
      "path": "https://w.wallhaven.cc/full/94/wallhaven-94x38z.jpg",
      "resolution": "3840x2160",
      "thumbs": {
        "large": "https://th.wallhaven.cc/lg/94/94x38z.jpg",
        "original": "https://th.wallhaven.cc/orig/94/94x38z.jpg",
        "small": "https://th.wallhaven.cc/small/94/94x38z.jpg",
      },
    }
  ]
};

void main() {
  group("searchWallpapers", () {
    test("asks for sfw random wallpapers fitting the screen", () async {
      late Request request;
      final service = WallhavenService(
        MockClient((req) async {
          request = req;
          return Response(jsonEncode(_response), 200);
        }),
        () => "secret",
        screenSize: () => Size(1920, 1080),
      );

      final wallpapers = await service.searchWallpapers(["mountain", "snow"]);

      expect(request.url.host, "wallhaven.cc");
      expect(request.url.path, "/api/v1/search");
      expect(request.url.queryParameters, {
        "q": "mountain snow",
        "categories": "111",
        "purity": "100",
        "sorting": "random",
        "atleast": "1920x1080",
        "ratios": "16x9",
      });
      expect(request.headers["X-API-Key"], "secret");
      expect(wallpapers, hasLength(1));
      expect(wallpapers.first.id, "94x38z");
      expect(wallpapers.first.resolution, "3840x2160");
      expect(wallpapers.first.thumbnail.toString(), "https://th.wallhaven.cc/lg/94/94x38z.jpg");
      expect(wallpapers.first.path.toString(), "https://w.wallhaven.cc/full/94/wallhaven-94x38z.jpg");
      expect(wallpapers.first.url.toString(), "https://wallhaven.cc/w/94x38z");
    });

    test("omits the query without tags and the API key header when there is no key", () async {
      late Request request;
      final service = WallhavenService(
        MockClient((req) async {
          request = req;
          return Response(jsonEncode(_response), 200);
        }),
        () => "",
        screenSize: () => Size(1920, 1080),
      );

      await service.searchWallpapers([]);

      expect(request.url.queryParameters.containsKey("q"), isFalse);
      expect(request.headers.containsKey("X-API-Key"), isFalse);
    });

    test("reads the API key when the request is made", () async {
      var key = "";
      late Request request;
      final service = WallhavenService(
        MockClient((req) async {
          request = req;
          return Response(jsonEncode(_response), 200);
        }),
        () => key,
        screenSize: () => Size(1920, 1080),
      );
      key = "fetched later";

      await service.searchWallpapers([]);

      expect(request.headers["X-API-Key"], "fetched later");
    });

    test("throws on error responses", () async {
      final service = WallhavenService(
        MockClient((_) async => Response("{}", 429)),
        () => "",
        screenSize: () => Size(1920, 1080),
      );

      expect(
        () => service.searchWallpapers([]),
        throwsA(isA<WallhavenException>().having((e) => e.statusCode, "statusCode", 429)),
      );
    });
  });

  test("randomWallpaper returns the first result", () async {
    final service = WallhavenService(
      MockClient((_) async => Response(jsonEncode(_response), 200)),
      () => "",
      screenSize: () => Size(1920, 1080),
    );

    expect((await service.randomWallpaper(["a"])).id, "94x38z");
  });

  test("randomWallpaper throws when nothing matches", () async {
    final service = WallhavenService(
      MockClient((_) async => Response(jsonEncode({"data": []}), 200)),
      () => "",
      screenSize: () => Size(1920, 1080),
    );

    expect(() => service.randomWallpaper(["a"]), throwsA(isA<NoWallpapersFoundException>()));
  });

  test("downloadWallpaper downloads the full size image", () async {
    late Request request;
    final service = WallhavenService(
      MockClient((req) async {
        request = req;
        return Response.bytes([1, 2, 3], 200);
      }),
      () => "",
    );
    final wallpaper = Wallpaper(
      "94x38z",
      "3840x2160",
      Uri.parse("https://th.wallhaven.cc/lg/94/94x38z.jpg"),
      Uri.parse("https://w.wallhaven.cc/full/94/wallhaven-94x38z.jpg"),
      Uri.parse("https://wallhaven.cc/w/94x38z"),
    );

    expect(await service.downloadWallpaper(wallpaper), [1, 2, 3]);
    expect(request.url, wallpaper.path);
  });

  group("wallhavenRatio", () {
    test("common TV sizes", () {
      expect(wallhavenRatio(Size(1920, 1080)), "16x9");
      expect(wallhavenRatio(Size(3840, 2160)), "16x9");
      expect(wallhavenRatio(Size(1366, 768)), "16x9");
      expect(wallhavenRatio(Size(1280, 800)), "16x10");
      expect(wallhavenRatio(Size(2560, 1080)), "21x9");
    });
  });

  group("parseWallhavenTags", () {
    test("splits on spaces", () => expect(parseWallhavenTags("mountain  snow"), ["mountain", "snow"]));

    test("splits on commas and keeps multi-word tags",
        () => expect(parseWallhavenTags("black hole, space ,"), ["black hole", "space"]));

    test("empty input", () => expect(parseWallhavenTags("  "), isEmpty));
  });
}
