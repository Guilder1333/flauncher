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

import 'package:flauncher/providers/apps_service.dart';
import 'package:flauncher/widgets/settings/bluetooth_panel_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mockito/mockito.dart';
import 'package:provider/provider.dart';

import '../../mocks.mocks.dart';

Future<MockAppsService> _pump(WidgetTester tester, List<PairedBluetoothDevice>? devices) async {
  final appsService = MockAppsService();
  when(appsService.getPairedBluetoothDevices()).thenAnswer((_) async => devices);
  await tester.pumpWidget(
    ChangeNotifierProvider<AppsService>.value(
      value: appsService,
      child: MaterialApp(home: Scaffold(body: BluetoothPanelPage())),
    ),
  );
  await tester.pumpAndSettle();
  return appsService;
}

void main() {
  testWidgets("lists the paired devices", (tester) async {
    await _pump(tester, [
      PairedBluetoothDevice(name: "Living room remote", address: "AA:BB", type: "input"),
      PairedBluetoothDevice(name: "Headphones", address: "CC:DD", type: "audio"),
    ]);

    expect(find.text("Living room remote"), findsOneWidget);
    expect(find.text("AA:BB"), findsOneWidget);
    expect(find.text("Headphones"), findsOneWidget);
  });

  testWidgets("shows a message without paired devices", (tester) async {
    await _pump(tester, []);

    expect(find.text("No paired devices."), findsOneWidget);
  });

  testWidgets("shows a message when devices cannot be read", (tester) async {
    await _pump(tester, null);

    expect(find.text("Paired devices cannot be listed on this device."), findsOneWidget);
  });

  testWidgets("selecting a device connects it", (tester) async {
    final appsService =
        await _pump(tester, [PairedBluetoothDevice(name: "Headphones", address: "AA:BB", type: "audio")]);
    when(appsService.connectBluetoothDevice("AA:BB")).thenAnswer((_) async => true);

    await tester.tap(find.text("Headphones"));
    await tester.pump();
    await tester.pump(Duration(seconds: 4));

    verify(appsService.connectBluetoothDevice("AA:BB"));
    verify(appsService.getPairedBluetoothDevices()).called(2); // reloaded afterwards
  });

  testWidgets("tells when the device cannot be connected", (tester) async {
    final appsService =
        await _pump(tester, [PairedBluetoothDevice(name: "Headphones", address: "AA:BB", type: "audio")]);
    when(appsService.connectBluetoothDevice("AA:BB")).thenAnswer((_) async => false);

    await tester.tap(find.text("Headphones"));
    await tester.pump();
    await tester.pump();

    expect(find.textContaining("Could not connect to Headphones"), findsOneWidget);
  });

  testWidgets("a connected device is shown as connected and is not connected again", (tester) async {
    final appsService =
        await _pump(tester, [PairedBluetoothDevice(name: "Remote", address: "AA:BB", type: "input", connected: true)]);

    expect(find.text("Connected"), findsOneWidget);
    await tester.tap(find.text("Remote"));
    await tester.pump();

    verifyNever(appsService.connectBluetoothDevice(any));
    expect(find.text("Remote is already connected."), findsOneWidget);
  });

  testWidgets("'Pair new device' opens the pairing screen", (tester) async {
    final appsService = await _pump(tester, []);

    await tester.tap(find.text("Pair new device"));
    await tester.pump();

    verify(appsService.openBluetoothSettings());
  });
}
