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

import 'package:flauncher/database.dart';
import 'package:flauncher/providers/settings_service.dart';
import 'package:flauncher/providers/watch_next_service.dart';
import 'package:flauncher/widgets/watch_next_row.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mockito/mockito.dart';
import 'package:provider/provider.dart';

import '../mocks.dart';
import '../mocks.mocks.dart';

Future<void> _pump(WidgetTester tester, MockFLauncherChannel channel, {bool enabled = true}) async {
  final settingsService = MockSettingsService();
  when(settingsService.watchNextEnabled).thenReturn(enabled);
  await tester.pumpWidget(
    MultiProvider(
      providers: [
        ChangeNotifierProvider(create: (_) => WatchNextService(channel)),
        ChangeNotifierProvider<SettingsService>.value(value: settingsService),
      ],
      child: MaterialApp(
        home: Scaffold(
          body: WatchNextRow(category: fakeCategory(name: "Continue", type: CategoryType.watchNext)),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets("WatchNextRow asks for permission when it is not granted", (tester) async {
    final channel = MockFLauncherChannel();
    when(channel.hasWatchNextPermission()).thenAnswer((_) async => false);
    when(channel.requestWatchNextPermission()).thenAnswer((_) async => false);

    await _pump(tester, channel);
    await tester.tap(find.text("Allow access to show Watch Next"));
    await tester.pumpAndSettle();

    verify(channel.requestWatchNextPermission());
  });

  testWidgets("WatchNextRow is hidden when disabled in settings", (tester) async {
    final channel = MockFLauncherChannel();
    when(channel.hasWatchNextPermission()).thenAnswer((_) async => true);
    when(channel.getWatchNextPrograms()).thenAnswer((_) async => [
          {"id": 1, "packageName": "a", "title": "Some show", "intentUri": "intent://play"}
        ]);

    await _pump(tester, channel, enabled: false);

    expect(find.text("Continue"), findsNothing);
    expect(find.text("Some show"), findsNothing);
  });

  testWidgets("WatchNextRow is hidden when there are no programs", (tester) async {
    final channel = MockFLauncherChannel();
    when(channel.hasWatchNextPermission()).thenAnswer((_) async => true);
    when(channel.getWatchNextPrograms()).thenAnswer((_) async => []);

    await _pump(tester, channel);

    expect(find.text("Continue"), findsNothing);
  });

  testWidgets("WatchNextRow shows programs and launches the selected one", (tester) async {
    final channel = MockFLauncherChannel();
    when(channel.hasWatchNextPermission()).thenAnswer((_) async => true);
    when(channel.getWatchNextPrograms()).thenAnswer((_) async => [
          {
            "id": 1,
            "packageName": "com.example",
            "title": "Some show",
            "imageUri": null,
            "intentUri": "intent://play",
            "playbackPositionMillis": 1830000,
            "durationMillis": 6100000,
            "season": "1",
            "episode": "9",
          }
        ]);
    when(channel.launchWatchNextProgram("intent://play")).thenAnswer((_) async => true);

    await _pump(tester, channel);
    expect(find.text("Continue"), findsOneWidget);
    expect(find.text("Some show"), findsOneWidget);
    expect(find.text("S1 E9 · 1h 11m left"), findsOneWidget);
    expect(tester.widget<LinearProgressIndicator>(find.byType(LinearProgressIndicator)).value, 0.3);

    await tester.tap(find.text("Some show"));

    verify(channel.launchWatchNextProgram("intent://play"));
  });
}
