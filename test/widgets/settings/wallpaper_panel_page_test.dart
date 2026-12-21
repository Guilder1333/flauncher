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

import 'package:flauncher/providers/settings_service.dart';
import 'package:flauncher/providers/wallpaper_service.dart';
import 'package:flauncher/widgets/settings/gradient_panel_page.dart';
import 'package:flauncher/widgets/settings/unsplash_panel_page.dart';
import 'package:flauncher/widgets/settings/wallhaven_panel_page.dart';
import 'package:flauncher/widgets/settings/wallpaper_panel_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mockito/mockito.dart';
import 'package:provider/provider.dart';

import '../../mocks.mocks.dart';

void main() {
  setUpAll(() async {
    final binding = TestWidgetsFlutterBinding.ensureInitialized();
    binding.window.physicalSizeTestValue = Size(1280, 720);
    binding.window.devicePixelRatioTestValue = 1.0;
    // Scale-down the font size because the font 'Ahem' used when running tests is much wider than Roboto
    binding.platformDispatcher.textScaleFactorTestValue = 0.8;
  });

  testWidgets("'Unsplash' navigates to UnsplashPanelPage", (tester) async {
    final settingsService = MockSettingsService();
    when(settingsService.wallpaperSource).thenReturn(null);
    final wallpaperService = MockWallpaperService();
    when(settingsService.unsplashEnabled).thenReturn(true);
    when(settingsService.wallhavenEnabled).thenReturn(false);
    when(settingsService.wallhavenLink).thenReturn(null);
    when(settingsService.unsplashAuthor).thenReturn('{"username": "John Doe", "link": "https://localhost"}');

    await _pumpWidgetWithProviders(tester, settingsService, wallpaperService);

    expect(find.text("Photo by John Doe on Unsplash"), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(find.byKey(Key("UnsplashPanelPage")), findsOneWidget);
  });

  testWidgets("the daily change is not shown while it is off", (tester) async {
    final settingsService = MockSettingsService();
    when(settingsService.unsplashEnabled).thenReturn(false);
    when(settingsService.wallhavenEnabled).thenReturn(false);
    when(settingsService.unsplashAuthor).thenReturn(null);
    when(settingsService.wallhavenLink).thenReturn(null);
    when(settingsService.wallpaperSource).thenReturn("unsplash");
    when(settingsService.dailyWallpaperEnabled).thenReturn(false);

    await _pumpWidgetWithProviders(tester, settingsService, MockWallpaperService());

    expect(find.textContaining("every day"), findsNothing);
    expect(find.byType(CheckboxListTile), findsNothing);
  });

  testWidgets("the daily change is noted while it is on", (tester) async {
    final settingsService = MockSettingsService();
    when(settingsService.unsplashEnabled).thenReturn(false);
    when(settingsService.wallhavenEnabled).thenReturn(false);
    when(settingsService.unsplashAuthor).thenReturn(null);
    when(settingsService.wallhavenLink).thenReturn(null);
    when(settingsService.wallpaperSource).thenReturn("wallhaven");
    when(settingsService.wallpaperQuery).thenReturn("nature, space");
    when(settingsService.dailyWallpaperEnabled).thenReturn(true);

    await _pumpWidgetWithProviders(tester, settingsService, MockWallpaperService());

    expect(find.text("New random wallpaper every day from Wallhaven: nature, space"), findsOneWidget);
    expect(find.byType(CheckboxListTile), findsNothing);
  });

  testWidgets("the daily change note has no dangling colon without tags", (tester) async {
    final settingsService = MockSettingsService();
    when(settingsService.unsplashEnabled).thenReturn(false);
    when(settingsService.wallhavenEnabled).thenReturn(false);
    when(settingsService.unsplashAuthor).thenReturn(null);
    when(settingsService.wallhavenLink).thenReturn(null);
    when(settingsService.wallpaperSource).thenReturn("wallhaven");
    when(settingsService.wallpaperQuery).thenReturn("");
    when(settingsService.dailyWallpaperEnabled).thenReturn(true);

    await _pumpWidgetWithProviders(tester, settingsService, MockWallpaperService());

    expect(find.text("New random wallpaper every day from Wallhaven"), findsOneWidget);
  });

  testWidgets("'Wallhaven' is hidden without API key", (tester) async {
    final settingsService = MockSettingsService();
    when(settingsService.wallpaperSource).thenReturn(null);
    when(settingsService.unsplashEnabled).thenReturn(false);
    when(settingsService.wallhavenEnabled).thenReturn(false);
    when(settingsService.unsplashAuthor).thenReturn(null);
    when(settingsService.wallhavenLink).thenReturn(null);

    await _pumpWidgetWithProviders(tester, settingsService, MockWallpaperService());

    expect(find.text("Wallhaven"), findsNothing);
  });

  testWidgets("'Wallhaven' navigates to WallhavenPanelPage and shows attribution", (tester) async {
    final settingsService = MockSettingsService();
    when(settingsService.wallpaperSource).thenReturn(null);
    when(settingsService.unsplashEnabled).thenReturn(false);
    when(settingsService.wallhavenEnabled).thenReturn(true);
    when(settingsService.unsplashAuthor).thenReturn(null);
    when(settingsService.wallhavenLink).thenReturn("https://wallhaven.cc/w/94x38z");

    await _pumpWidgetWithProviders(tester, settingsService, MockWallpaperService());

    expect(find.text("Wallpaper from Wallhaven"), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(find.byKey(Key("WallhavenPanelPage")), findsOneWidget);
  });

  testWidgets("'Gradient' navigates to GradientPanelPage", (tester) async {
    final settingsService = MockSettingsService();
    when(settingsService.wallpaperSource).thenReturn(null);
    final wallpaperService = MockWallpaperService();
    when(settingsService.unsplashEnabled).thenReturn(true);
    when(settingsService.wallhavenEnabled).thenReturn(false);
    when(settingsService.wallhavenLink).thenReturn(null);
    when(settingsService.unsplashAuthor).thenReturn(null);

    await _pumpWidgetWithProviders(tester, settingsService, wallpaperService);

    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(find.byKey(Key("GradientPanelPage")), findsOneWidget);
  });

  group("'Custom'", () {
    testWidgets("opens file explorer if available", (tester) async {
      final settingsService = MockSettingsService();
      when(settingsService.wallpaperSource).thenReturn(null);
      final wallpaperService = MockWallpaperService();
      when(settingsService.unsplashEnabled).thenReturn(true);
      when(settingsService.wallhavenEnabled).thenReturn(false);
      when(settingsService.wallhavenLink).thenReturn(null);
      when(settingsService.unsplashAuthor).thenReturn(null);

      await _pumpWidgetWithProviders(tester, settingsService, wallpaperService);

      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      verify(wallpaperService.pickWallpaper());
    });

    testWidgets("shows snack bar if not file explorer available", (tester) async {
      final settingsService = MockSettingsService();
      when(settingsService.wallpaperSource).thenReturn(null);
      final wallpaperService = MockWallpaperService();
      when(settingsService.unsplashEnabled).thenReturn(true);
      when(settingsService.wallhavenEnabled).thenReturn(false);
      when(settingsService.wallhavenLink).thenReturn(null);
      when(wallpaperService.pickWallpaper()).thenThrow(NoFileExplorerException());
      when(settingsService.unsplashAuthor).thenReturn(null);

      await _pumpWidgetWithProviders(tester, settingsService, wallpaperService);

      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      expect(find.byType(SnackBar), findsOneWidget);
      expect(find.text("Please install a file explorer in order to pick an image."), findsOneWidget);
    });
  });
}

Future<void> _pumpWidgetWithProviders(
  WidgetTester tester,
  SettingsService settingsService,
  WallpaperService wallpaperService,
) async {
  await tester.pumpWidget(
    MultiProvider(
      providers: [
        ChangeNotifierProvider<SettingsService>.value(value: settingsService),
        ChangeNotifierProvider<WallpaperService>.value(value: wallpaperService),
      ],
      builder: (_, __) => MaterialApp(
        routes: {
          UnsplashPanelPage.routeName: (_) => Container(key: Key("UnsplashPanelPage")),
          WallhavenPanelPage.routeName: (_) => Container(key: Key("WallhavenPanelPage")),
          GradientPanelPage.routeName: (_) => Container(key: Key("GradientPanelPage")),
        },
        home: Scaffold(body: WallpaperPanelPage()),
      ),
    ),
  );
  await tester.pumpAndSettle();
}
