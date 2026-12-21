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

import 'package:flutter/material.dart';

/// Asks whether to set one wallpaper now or a new random one every day. Pops `false` for one now, `true` for every
/// day, and null when cancelled.
class WallpaperModeDialog extends StatelessWidget {
  final String title;

  const WallpaperModeDialog({Key? key, required this.title}) : super(key: key);

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: Text(title, style: Theme.of(context).textTheme.titleMedium),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            TextButton.icon(
              autofocus: true,
              icon: Icon(Icons.image_outlined),
              label: Text("Set one now"),
              onPressed: () => Navigator.of(context).pop(false),
            ),
            TextButton.icon(
              icon: Icon(Icons.update),
              label: Text("New one every day"),
              onPressed: () => Navigator.of(context).pop(true),
            ),
          ],
        ),
      );
}
