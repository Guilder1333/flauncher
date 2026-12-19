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

import 'dart:typed_data';

import 'package:flauncher/database.dart';
import 'package:flauncher/providers/settings_service.dart';
import 'package:flauncher/providers/watch_next_service.dart';
import 'package:flauncher/widgets/ensure_visible.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

class WatchNextRow extends StatelessWidget {
  final Category category;

  WatchNextRow({Key? key, required this.category}) : super(key: key);

  @override
  Widget build(BuildContext context) => Consumer2<WatchNextService, SettingsService>(
        builder: (context, service, settings, _) {
          if (!settings.watchNextEnabled || (service.permissionGranted && service.programs.isEmpty)) {
            return SizedBox.shrink();
          }
          return Padding(
            padding: EdgeInsets.symmetric(vertical: 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: EdgeInsets.only(left: 16, bottom: 8),
                  child: Text(category.name,
                      style: Theme.of(context)
                          .textTheme
                          .titleLarge!
                          .copyWith(shadows: [Shadow(color: Colors.black54, offset: Offset(1, 1), blurRadius: 8)])),
                ),
                SizedBox(
                  height: category.rowHeight.toDouble(),
                  child: service.permissionGranted ? _programs(service) : _permissionCard(context, service),
                ),
              ],
            ),
          );
        },
      );

  Widget _programs(WatchNextService service) => ListView.builder(
        padding: EdgeInsets.all(8),
        scrollDirection: Axis.horizontal,
        itemCount: service.programs.length,
        itemBuilder: (context, index) => EnsureVisible(
          key: Key("watch-next-${service.programs[index].id}"),
          alignment: 0.1,
          child: Padding(
            padding: EdgeInsets.symmetric(horizontal: 8),
            child: _ProgramCard(service.programs[index], autofocus: index == 0),
          ),
        ),
      );

  Widget _permissionCard(BuildContext context, WatchNextService service) => ListView(
        padding: EdgeInsets.all(8),
        scrollDirection: Axis.horizontal,
        children: [
          EnsureVisible(
            alignment: 0.1,
            child: Padding(
              padding: EdgeInsets.symmetric(horizontal: 8),
              child: AspectRatio(
                aspectRatio: 16 / 9,
                child: Card(
                  clipBehavior: Clip.antiAlias,
                  child: InkWell(
                    autofocus: true,
                    onTap: service.requestPermission,
                    child: Padding(
                      padding: EdgeInsets.all(8),
                      child: Center(child: Text("Allow access to show Watch Next", textAlign: TextAlign.center)),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      );
}

class _ProgramCard extends StatefulWidget {
  final WatchNextProgram program;
  final bool autofocus;

  _ProgramCard(this.program, {this.autofocus = false});

  @override
  State<_ProgramCard> createState() => _ProgramCardState();
}

class _ProgramCardState extends State<_ProgramCard> {
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    final progress = widget.program.progress;
    final subtitle = widget.program.subtitle;
    return AnimatedScale(
      scale: _focused ? 1.1 : 1.0,
      duration: Duration(milliseconds: 150),
      child: AspectRatio(
        aspectRatio: 16 / 9,
        child: Card(
          clipBehavior: Clip.antiAlias,
          shape: RoundedRectangleBorder(
            side: _focused ? BorderSide(color: Colors.white, width: 2) : BorderSide.none,
            borderRadius: BorderRadius.circular(8),
          ),
          child: InkWell(
            autofocus: widget.autofocus,
            onFocusChange: (focused) => setState(() => _focused = focused),
            onTap: () => context.read<WatchNextService>().launchProgram(widget.program),
            child: Stack(
              fit: StackFit.expand,
              children: [
                _image(context),
                DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [Colors.black12, Colors.black],
                      stops: [0.25, 1],
                    ),
                  ),
                ),
                Align(
                  alignment: Alignment.bottomLeft,
                  child: Padding(
                    padding: EdgeInsets.fromLTRB(8, 0, 8, progress != null ? 10 : 6),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          widget.program.title,
                          maxLines: subtitle != null ? 1 : 2,
                          overflow: TextOverflow.ellipsis,
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                        if (subtitle != null)
                          Text(
                            subtitle,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: Theme.of(context).textTheme.bodySmall!.copyWith(color: Colors.white70, fontSize: 11),
                          ),
                      ],
                    ),
                  ),
                ),
                if (progress != null)
                  Align(
                    alignment: Alignment.bottomCenter,
                    child: LinearProgressIndicator(value: progress, minHeight: 4),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _image(BuildContext context) {
    final uri = widget.program.imageUri;
    if (uri == null) {
      return _placeholder();
    }
    if (uri.startsWith("http")) {
      return Image.network(uri, fit: BoxFit.cover, errorBuilder: (_, __, ___) => _placeholder());
    }
    return FutureBuilder<Uint8List?>(
      future: context.read<WatchNextService>().loadImage(uri),
      builder: (_, snapshot) => snapshot.data != null
          ? Image.memory(snapshot.data!, fit: BoxFit.cover, errorBuilder: (_, __, ___) => _placeholder())
          : _placeholder(),
    );
  }

  Widget _placeholder() => Container(color: Colors.black26, child: Icon(Icons.play_circle_outline, size: 32));
}
