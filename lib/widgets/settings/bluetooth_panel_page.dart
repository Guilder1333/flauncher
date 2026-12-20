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
import 'package:flauncher/widgets/ensure_visible.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

class BluetoothPanelPage extends StatefulWidget {
  static const String routeName = "bluetooth_panel";

  @override
  State<BluetoothPanelPage> createState() => _BluetoothPanelPageState();
}

class _BluetoothPanelPageState extends State<BluetoothPanelPage> with WidgetsBindingObserver {
  late Future<List<PairedBluetoothDevice>?> _devices;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _devices = context.read<AppsService>().getPairedBluetoothDevices();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  /// Coming back from the pairing screen: show the newly paired device.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      setState(() {
        _devices = context.read<AppsService>().getPairedBluetoothDevices();
      });
    }
  }

  @override
  Widget build(BuildContext context) => Column(
        children: [
          Text("Bluetooth devices", style: Theme.of(context).textTheme.titleLarge),
          Divider(),
          EnsureVisible(
            alignment: 0.5,
            child: TextButton.icon(
              autofocus: true,
              icon: Icon(Icons.bluetooth_searching),
              label: Text("Pair new device"),
              onPressed: _pairNewDevice,
            ),
          ),
          Divider(),
          Expanded(
            child: FutureBuilder<List<PairedBluetoothDevice>?>(
              future: _devices,
              builder: (context, snapshot) {
                if (snapshot.connectionState != ConnectionState.done) {
                  return Center(child: CircularProgressIndicator());
                }
                final devices = snapshot.data;
                if (devices == null) {
                  return _message(context, "Paired devices cannot be listed on this device.");
                }
                if (devices.isEmpty) {
                  return _message(context, "No paired devices.");
                }
                return SingleChildScrollView(child: Column(children: devices.map(_device).toList()));
              },
            ),
          ),
        ],
      );

  Widget _message(BuildContext context, String text) => Padding(
        padding: EdgeInsets.all(16),
        child: Text(text, textAlign: TextAlign.center, style: Theme.of(context).textTheme.bodySmall),
      );

  Widget _device(PairedBluetoothDevice device) => EnsureVisible(
        key: Key(device.address),
        alignment: 0.5,
        child: TextButton(
          style: TextButton.styleFrom(
            alignment: Alignment.centerLeft,
            padding: EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            minimumSize: Size.fromHeight(56),
          ),
          onPressed: () => _connect(device),
          child: Row(
            children: [
              Icon(_icon(device.type)),
              Container(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(device.name, overflow: TextOverflow.ellipsis, style: Theme.of(context).textTheme.bodyMedium),
                    Text(
                      device.connected ? "Connected" : device.address,
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      );

  IconData _icon(String type) {
    switch (type) {
      case "audio":
        return Icons.headphones;
      case "input":
        return Icons.settings_remote;
      default:
        return Icons.bluetooth;
    }
  }

  Future<void> _connect(PairedBluetoothDevice device) async {
    final appsService = context.read<AppsService>();
    final messenger = ScaffoldMessenger.of(context);
    if (device.connected) {
      messenger.showSnackBar(SnackBar(content: Text("${device.name} is already connected.")));
      return;
    }
    messenger.showSnackBar(SnackBar(content: Text("Connecting to ${device.name}...")));
    final requested = await appsService.connectBluetoothDevice(device.address);
    if (!requested) {
      messenger.hideCurrentSnackBar();
      messenger.showSnackBar(SnackBar(
        content: Text("Could not connect to ${device.name}. Turn it on and in range, or use the system settings."),
      ));
      return;
    }
    // the connection is established asynchronously
    await Future.delayed(Duration(seconds: 3));
    if (mounted) {
      setState(() {
        _devices = appsService.getPairedBluetoothDevices();
      });
    }
  }

  Future<void> _pairNewDevice() async {
    await context.read<AppsService>().openBluetoothSettings();
  }
}
