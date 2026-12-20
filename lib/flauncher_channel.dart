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

import 'package:flutter/services.dart';

class FLauncherChannel {
  static const _methodChannel = MethodChannel('me.efesser.flauncher/method');
  static const _eventChannel = EventChannel('me.efesser.flauncher/event');

  Future<List<dynamic>> getApplications() async => (await _methodChannel.invokeListMethod('getApplications'))!;

  /// Banner and icon of the given packages: { packageName: { "banner": bytes?, "icon": bytes? } }
  Future<Map<String, dynamic>> getApplicationImages(List<String> packageNames) async =>
      (await _methodChannel.invokeMapMethod<String, dynamic>('getApplicationImages', packageNames))!;

  Future<bool> applicationExists(String packageName) async =>
      await _methodChannel.invokeMethod('applicationExists', packageName);

  Future<void> launchApp(String packageName) async => await _methodChannel.invokeMethod('launchApp', packageName);

  Future<void> openSettings() async => await _methodChannel.invokeMethod('openSettings');

  /// Paired Bluetooth devices ({ name, address, type: audio | input | other, connected }), null if they cannot be read.
  Future<List<dynamic>?> getPairedBluetoothDevices() async =>
      await _methodChannel.invokeListMethod('getPairedBluetoothDevices');

  Future<bool> connectBluetoothDevice(String address) async =>
      await _methodChannel.invokeMethod('connectBluetoothDevice', address);

  /// Opens the TV's own "Remotes & accessories" screen. False when the TV does not have it.
  Future<bool> openAccessoriesSettings() async => await _methodChannel.invokeMethod('openAccessoriesSettings');

  Future<void> openBluetoothSettings() async => await _methodChannel.invokeMethod('openBluetoothSettings');

  Future<void> openAppInfo(String packageName) async => await _methodChannel.invokeMethod('openAppInfo', packageName);

  Future<void> uninstallApp(String packageName) async => await _methodChannel.invokeMethod('uninstallApp', packageName);

  Future<bool> isDefaultLauncher() async => await _methodChannel.invokeMethod('isDefaultLauncher');

  Future<bool> checkForGetContentAvailability() async =>
      await _methodChannel.invokeMethod("checkForGetContentAvailability");

  Future<void> startAmbientMode() async => await _methodChannel.invokeMethod("startAmbientMode");

  Future<bool> hasWatchNextPermission() async => await _methodChannel.invokeMethod('hasWatchNextPermission');

  Future<bool> requestWatchNextPermission() async => await _methodChannel.invokeMethod('requestWatchNextPermission');

  Future<List<dynamic>> getWatchNextPrograms() async =>
      (await _methodChannel.invokeListMethod('getWatchNextPrograms'))!;

  Future<bool> launchWatchNextProgram(String intentUri) async =>
      await _methodChannel.invokeMethod('launchWatchNextProgram', intentUri);

  Future<Uint8List?> loadImage(String uri) async => await _methodChannel.invokeMethod('loadImage', uri);

  /// Scales the image down so it covers exactly [width] x [height] (centre-cropped), null when it is not larger or
  /// cannot be decoded.
  Future<Uint8List?> scaleImage(Uint8List bytes, int width, int height) async =>
      await _methodChannel.invokeMethod('scaleImage', {"bytes": bytes, "width": width, "height": height});

  void addAppsChangedListener(void Function(Map<dynamic, dynamic>) listener) =>
      _eventChannel.receiveBroadcastStream().listen((event) => listener(event));
}
