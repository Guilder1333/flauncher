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
import 'package:flauncher/widgets/ensure_visible.dart';
import 'package:flauncher/widgets/focus_keyboard_listener.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

class WallhavenPanelPage extends StatefulWidget {
  static const String routeName = "wallhaven_panel";

  @override
  State<WallhavenPanelPage> createState() => _WallhavenPanelPageState();
}

class _WallhavenPanelPageState extends State<WallhavenPanelPage> {
  final _tagsController = TextEditingController();
  bool _enabled = true;
  List<Wallpaper> _searchResults = [];

  @override
  void dispose() {
    _tagsController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Column(
        children: [
          Text("Wallhaven", style: Theme.of(context).textTheme.titleLarge),
          Divider(),
          Padding(
            padding: EdgeInsets.fromLTRB(4, 0, 4, 8),
            child: FocusKeyboardListener(
              onPressed: (key) {
                if (key == LogicalKeyboardKey.arrowDown) {
                  FocusScope.of(context).nextFocus();
                  return KeyEventResult.handled;
                }
                if (key == LogicalKeyboardKey.arrowUp) {
                  FocusScope.of(context).previousFocus();
                  return KeyEventResult.handled;
                }
                return KeyEventResult.ignored;
              },
              builder: (context) => TextField(
                controller: _tagsController,
                autofocus: true,
                decoration: InputDecoration(labelText: "Tags (comma separated)", isDense: true),
                keyboardType: TextInputType.text,
                onSubmitted: (_) => _search(),
              ),
            ),
          ),
          TextButton(
            child: Row(
              children: [
                Icon(Icons.image_outlined),
                SizedBox(width: 8),
                Text("Random wallpaper now", style: Theme.of(context).textTheme.bodyMedium),
              ],
            ),
            onPressed: () => _random(daily: false),
          ),
          TextButton(
            child: Row(
              children: [
                Icon(Icons.update),
                SizedBox(width: 8),
                Text("New random one every day", style: Theme.of(context).textTheme.bodyMedium),
              ],
            ),
            onPressed: () => _random(daily: true),
          ),
          SizedBox(height: 8),
          Expanded(
            child: GridView.count(
              shrinkWrap: true,
              crossAxisCount: 2,
              childAspectRatio: 16 / 11,
              mainAxisSpacing: 8,
              crossAxisSpacing: 8,
              children: _searchResults
                  .map((wallpaper) => EnsureVisible(alignment: 0.5, child: _searchResultCard(wallpaper)))
                  .toList(),
            ),
          ),
        ],
      );

  List<String> get _tags => parseWallhavenTags(_tagsController.text);

  Future<void> _search() => _run(() async {
        setState(() => _searchResults = []);
        final results = await context.read<WallpaperService>().searchFromWallhaven(_tags);
        setState(() => _searchResults = results);
        if (results.isEmpty) {
          throw NoWallpapersFoundException();
        }
      });

  Future<void> _random({required bool daily}) =>
      _run(() => context.read<WallpaperService>().randomFromWallhaven(_tags, daily: daily));

  Future<void> _set(Wallpaper wallpaper) =>
      _run(() => context.read<WallpaperService>().setFromWallhaven(wallpaper, tags: _tags));

  Future<void> _run(Future<void> Function() action) async {
    if (!_enabled) {
      return;
    }
    setState(() => _enabled = false);
    try {
      await action();
    } on NoWallpapersFoundException {
      _showError("No wallpapers found for these tags.");
    } on WallhavenException catch (e) {
      _showError(e.statusCode == 429
          ? "Too many requests, please try again in a minute."
          : "Wallhaven error (${e.statusCode}).");
    } catch (_) {
      _showError("Unable to reach Wallhaven.");
    } finally {
      if (mounted) {
        setState(() => _enabled = true);
      }
    }
  }

  void _showError(String message) {
    if (!mounted) {
      return;
    }
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        duration: Duration(seconds: 6),
        content: Row(
          children: [
            Icon(Icons.error_outline, color: Colors.red),
            SizedBox(width: 8),
            Flexible(child: Text(message)),
          ],
        ),
      ),
    );
  }

  Widget _searchResultCard(Wallpaper wallpaper) => Focus(
        canRequestFocus: false,
        child: Builder(
          builder: (context) => Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    Card(
                      clipBehavior: Clip.antiAlias,
                      shape: _cardBorder(Focus.of(context).hasFocus),
                      child: InkWell(
                        focusColor: Colors.transparent,
                        onTap: () => _set(wallpaper),
                        child: Ink.image(image: NetworkImage(wallpaper.thumbnail.toString()), fit: BoxFit.cover),
                      ),
                    ),
                    if (!_enabled && Focus.of(context).hasFocus) Center(child: CircularProgressIndicator()),
                  ],
                ),
              ),
              Padding(
                padding: EdgeInsets.symmetric(horizontal: 4),
                child: Text(
                  wallpaper.resolution,
                  style: Theme.of(context).textTheme.bodySmall,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
        ),
      );

  ShapeBorder? _cardBorder(bool hasFocus) => hasFocus
      ? RoundedRectangleBorder(side: BorderSide(color: Colors.white, width: 2), borderRadius: BorderRadius.circular(4))
      : null;
}
