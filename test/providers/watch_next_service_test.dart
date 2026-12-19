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

import 'package:flauncher/providers/watch_next_service.dart';
import 'package:flutter_test/flutter_test.dart';

WatchNextProgram _program({int position = 0, int duration = 0, String? season, String? episode}) =>
    WatchNextProgram(1, "pkg", "Title", null, "intent://play", position, duration, season, episode);

void main() {
  group("WatchNextProgram", () {
    test("episode label with season and episode", () {
      expect(_program(season: "2", episode: "5").episodeLabel, "S2 E5");
    });

    test("episode label with episode only", () {
      expect(_program(episode: "5").episodeLabel, "E5");
    });

    test("no episode label without episode", () {
      expect(_program(season: "2").episodeLabel, isNull);
      expect(_program().episodeLabel, isNull);
    });

    test("time left in minutes and hours", () {
      expect(_program(position: 60000, duration: 16 * 60000 + 60000).timeLeftLabel, "16 min left");
      expect(_program(position: 1000, duration: 3600000 + 5 * 60000 + 1000).timeLeftLabel, "1h 5m left");
    });

    test("no time left when unknown or finished", () {
      expect(_program().timeLeftLabel, isNull);
      expect(_program(position: 0, duration: 1000000).timeLeftLabel, isNull);
      expect(_program(position: 1000000, duration: 1000000 + 30000).timeLeftLabel, isNull);
    });

    test("subtitle combines episode and time left", () {
      expect(_program(season: "1", episode: "9", position: 1000, duration: 1000 + 16 * 60000).subtitle,
          "S1 E9 · 16 min left");
      expect(_program(position: 1000, duration: 1000 + 16 * 60000).subtitle, "16 min left");
      expect(_program(season: "1", episode: "9").subtitle, "S1 E9");
      expect(_program().subtitle, isNull);
    });

    test("blank season and episode are ignored", () {
      final program = WatchNextProgram.fromMap({"id": 1, "intentUri": "i", "season": " ", "episode": ""});
      expect(program.episodeLabel, isNull);
    });
  });
}
