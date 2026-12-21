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

import 'package:flauncher/providers/wallpaper_service.dart';
import 'package:flauncher/wallhaven_service.dart';
import 'package:flauncher/widgets/settings/wallhaven_panel_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mockito/mockito.dart';
import 'package:network_image_mock/network_image_mock.dart';
import 'package:provider/provider.dart';

import '../../mocks.mocks.dart';

final _wallpaper = Wallpaper(
  "94x38z",
  "3840x2160",
  Uri.parse("http://localhost/thumb.jpg"),
  Uri.parse("http://localhost/full.jpg"),
  Uri.parse("http://localhost/w/94x38z"),
);

void main() {
  setUpAll(() async {
    final binding = TestWidgetsFlutterBinding.ensureInitialized();
    binding.window.physicalSizeTestValue = Size(1280, 720);
    binding.window.devicePixelRatioTestValue = 1.0;
    // Scale-down the font size because the font 'Ahem' used when running tests is much wider than Roboto
    binding.platformDispatcher.textScaleFactorTestValue = 0.8;
  });

  testWidgets("'Random wallpaper now' calls WallpaperService with the tags", (tester) async {
    final wallpaperService = MockWallpaperService();
    when(wallpaperService.randomFromWallhaven(any, daily: anyNamed("daily"))).thenAnswer((_) async {});

    await _pumpWidgetWithProviders(tester, wallpaperService);
    await tester.enterText(find.byType(TextField), "black hole, space");
    await tester.tap(find.text("Random wallpaper now"));
    await tester.pumpAndSettle();

    verify(wallpaperService.randomFromWallhaven(["black hole", "space"], daily: false));
  });

  testWidgets("'New random one every day' calls WallpaperService with daily", (tester) async {
    final wallpaperService = MockWallpaperService();
    when(wallpaperService.randomFromWallhaven(any, daily: anyNamed("daily"))).thenAnswer((_) async {});

    await _pumpWidgetWithProviders(tester, wallpaperService);
    await tester.enterText(find.byType(TextField), "nature");
    await tester.tap(find.text("New random one every day"));
    await tester.pumpAndSettle();

    verify(wallpaperService.randomFromWallhaven(["nature"], daily: true));
  });

  testWidgets("Searching shows results and calls WallpaperService on selection", (tester) async {
    await mockNetworkImagesFor(() async {
      final wallpaperService = MockWallpaperService();
      when(wallpaperService.searchFromWallhaven(["cat"])).thenAnswer((_) async => [_wallpaper]);
      when(wallpaperService.setFromWallhaven(_wallpaper, tags: anyNamed("tags"))).thenAnswer((_) async {});

      await _pumpWidgetWithProviders(tester, wallpaperService);
      await tester.enterText(find.byType(TextField), "cat");
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();

      verify(wallpaperService.searchFromWallhaven(["cat"]));
      expect(find.text("3840x2160"), findsOneWidget);
      await tester.tap(find.byType(InkWell).last);
      await tester.pumpAndSettle();
      verify(wallpaperService.setFromWallhaven(_wallpaper, tags: anyNamed("tags")));
    });
  });

  testWidgets("Shows a message when nothing matches", (tester) async {
    final wallpaperService = MockWallpaperService();
    when(wallpaperService.randomFromWallhaven(any, daily: anyNamed("daily"))).thenThrow(NoWallpapersFoundException());

    await _pumpWidgetWithProviders(tester, wallpaperService);
    await tester.tap(find.text("Random wallpaper now"));
    await tester.pumpAndSettle();

    expect(find.text("No wallpapers found for these tags."), findsOneWidget);
  });

  testWidgets("Shows a message when Wallhaven rejects the request", (tester) async {
    final wallpaperService = MockWallpaperService();
    when(wallpaperService.randomFromWallhaven(any, daily: anyNamed("daily"))).thenThrow(WallhavenException(429, ""));

    await _pumpWidgetWithProviders(tester, wallpaperService);
    await tester.tap(find.text("Random wallpaper now"));
    await tester.pumpAndSettle();

    expect(find.text("Too many requests, please try again in a minute."), findsOneWidget);
  });
}

Future<void> _pumpWidgetWithProviders(WidgetTester tester, WallpaperService wallpaperService) async {
  await tester.pumpWidget(
    MultiProvider(
      providers: [
        ChangeNotifierProvider<WallpaperService>.value(value: wallpaperService),
      ],
      builder: (_, __) => MaterialApp(home: Scaffold(body: WallhavenPanelPage())),
    ),
  );
  await tester.pumpAndSettle();
}
