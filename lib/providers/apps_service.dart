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
import 'dart:collection';

import 'package:drift/drift.dart';
import 'package:flauncher/database.dart';
import 'package:flauncher/flauncher_channel.dart';
import 'package:flutter/foundation.dart' hide Category;

class PairedBluetoothDevice {
  final String name;
  final String address;

  /// "audio", "input" or "other"
  final String type;

  final bool connected;

  PairedBluetoothDevice({required this.name, required this.address, required this.type, this.connected = false});
}

class AppsService extends ChangeNotifier {
  final FLauncherChannel _fLauncherChannel;
  final FLauncherDatabase _database;
  bool _initialized = false;

  List<App> _applications = [];
  List<CategoryWithApps> _categoriesWithApps = [];

  bool get initialized => _initialized;

  List<App> get applications => UnmodifiableListView(_applications);

  List<CategoryWithApps> get categoriesWithApps => _categoriesWithApps
      .map((item) => CategoryWithApps(item.category, UnmodifiableListView(item.applications)))
      .toList(growable: false);

  AppsService(this._fLauncherChannel, this._database) {
    _init();
  }

  Future<void> _init() async {
    // Show what was known at the last run right away, the system is checked for changes afterwards
    await _loadState();
    if (!_database.wasCreated && _categoriesWithApps.isNotEmpty) {
      _initialized = true;
      notifyListeners();
    }
    await _refreshState(shouldNotifyListeners: false);
    if (_database.wasCreated) {
      await _initDefaultCategories();
    }
    await _ensureWatchNextCategory();
    _fLauncherChannel.addAppsChangedListener((event) async {
      switch (event["action"]) {
        case "PACKAGE_ADDED":
        case "PACKAGE_CHANGED":
          await _database.persistApps([_buildAppCompanion(event["activitiyInfo"])]);
          break;
        case "PACKAGES_AVAILABLE":
          await _database.persistApps((event["activitiesInfo"] as List<dynamic>).map(_buildAppCompanion).toList());
          break;
        case "PACKAGE_REMOVED":
          await _database.deleteApps([event["packageName"]]);
          break;
      }
      _categoriesWithApps = await _database.listCategoriesWithVisibleApps();
      _applications = await _database.listApplications();
      notifyListeners();
    });
    _initialized = true;
    notifyListeners();
  }

  /// [images] overrides the images of [data], when null the images of [data] are used if present. Without any images,
  /// the stored ones are left untouched.
  AppsCompanion _buildAppCompanion(dynamic data, {Map<dynamic, dynamic>? images}) => AppsCompanion(
        packageName: Value(data["packageName"]),
        name: Value(data["name"]),
        version: Value(data["version"] ?? "(unknown)"),
        banner: _imageValue(images ?? data, "banner"),
        icon: _imageValue(images ?? data, "icon"),
        hidden: Value.absent(),
        sideloaded: Value(data["sideloaded"]),
      );

  Value<Uint8List?> _imageValue(Map<dynamic, dynamic> source, String key) =>
      source.containsKey(key) ? Value(source[key]) : Value.absent();

  Future<void> _initDefaultCategories() => _database.transaction(() async {
        final tvApplications = _applications.where((element) => element.sideloaded == false);
        final nonTvApplications = _applications.where((element) => element.sideloaded == true);
        if (tvApplications.isNotEmpty) {
          await addCategory("TV Applications", shouldNotifyListeners: false);
          final tvAppsCategory =
              _categoriesWithApps.map((e) => e.category).firstWhere((element) => element.name == "TV Applications");
          await setCategoryType(
            tvAppsCategory,
            CategoryType.grid,
            shouldNotifyListeners: false,
          );
          for (final app in tvApplications) {
            await addToCategory(app, tvAppsCategory, shouldNotifyListeners: false);
          }
        }
        if (nonTvApplications.isNotEmpty) {
          await addCategory(
            "Non-TV Applications",
            shouldNotifyListeners: false,
          );
          final nonTvAppsCategory =
              _categoriesWithApps.map((e) => e.category).firstWhere((element) => element.name == "Non-TV Applications");
          for (final app in nonTvApplications) {
            await addToCategory(
              app,
              nonTvAppsCategory,
              shouldNotifyListeners: false,
            );
          }
        }
        _categoriesWithApps = await _database.listCategoriesWithVisibleApps();
      });

  /// The Watch Next category is special: it exists exactly once, can be renamed, moved and hidden but not deleted.
  Future<void> _ensureWatchNextCategory() async {
    if (_categoriesWithApps.any((item) => item.category.type == CategoryType.watchNext)) {
      return;
    }
    await addCategory("Watch Next", type: CategoryType.watchNext, shouldNotifyListeners: false);
  }

  Future<void> _loadState() async {
    _categoriesWithApps = await _database.listCategoriesWithVisibleApps();
    _applications = await _database.listApplications();
  }

  /// Synchronises the database with the installed apps. Only the apps that are new or whose version changed have
  /// their images fetched and written, rendering them is by far the most expensive part of the startup.
  /// Returns whether the database changed.
  Future<bool> _refreshState({bool shouldNotifyListeners = true}) async {
    var changed = false;
    await _database.transaction(() async {
      final appsFromSystem = await _fLauncherChannel.getApplications();
      final knownApps = {for (final app in await _database.listApplicationSummaries()) app.packageName: app};

      final systemPackageNames = appsFromSystem.map((app) => app["packageName"] as String).toSet();
      final appsRemovedFromSystem = knownApps.keys.where((packageName) => !systemPackageNames.contains(packageName));

      final newOrUpdatedPackages = <String>[];
      final changedApps = <dynamic>[];
      for (final app in appsFromSystem) {
        final known = knownApps[app["packageName"]];
        final version = app["version"] ?? "(unknown)";
        if (known == null || known.version != version) {
          newOrUpdatedPackages.add(app["packageName"]);
          changedApps.add(app);
        } else if (known.name != app["name"] || known.sideloaded != app["sideloaded"]) {
          changedApps.add(app);
        }
      }
      final images = newOrUpdatedPackages.isEmpty
          ? <String, dynamic>{}
          : await _fLauncherChannel.getApplicationImages(newOrUpdatedPackages);
      final appsToPersist = changedApps
          .map((app) => _buildAppCompanion(app,
              images: newOrUpdatedPackages.contains(app["packageName"]) ? images[app["packageName"]] ?? {} : null))
          .toList();

      final List<String> uninstalledApplications = [];
      await Future.forEach(appsRemovedFromSystem, (String packageName) async {
        if (!(await _fLauncherChannel.applicationExists(packageName))) {
          uninstalledApplications.add(packageName);
        }
      });

      if (appsToPersist.isNotEmpty) {
        await _database.persistApps(appsToPersist);
      }
      if (uninstalledApplications.isNotEmpty) {
        await _database.deleteApps(uninstalledApplications);
      }

      changed = appsToPersist.isNotEmpty || uninstalledApplications.isNotEmpty;
      if (changed) {
        await _loadState();
      }
    });
    if (shouldNotifyListeners) {
      notifyListeners();
    }
    return changed;
  }

  /// Renders the banner and icon of every app again, for when they changed without the app version changing.
  Future<void> refreshApplicationImages() async {
    final applications = List<App>.of(_applications);
    final images = await _fLauncherChannel.getApplicationImages(applications.map((app) => app.packageName).toList());
    final companions = applications.where((app) => images.containsKey(app.packageName)).map((app) {
      final appImages = images[app.packageName] as Map<dynamic, dynamic>;
      return AppsCompanion(
        packageName: Value(app.packageName),
        name: Value(app.name),
        version: Value(app.version),
        sideloaded: Value(app.sideloaded),
        banner: _imageValue(appImages, "banner"),
        icon: _imageValue(appImages, "icon"),
      );
    }).toList();
    await _database.persistApps(companions);
    await _loadState();
    notifyListeners();
  }

  Future<void> launchApp(App app) => _fLauncherChannel.launchApp(app.packageName);

  Future<void> openAppInfo(App app) => _fLauncherChannel.openAppInfo(app.packageName);

  Future<void> uninstallApp(App app) => _fLauncherChannel.uninstallApp(app.packageName);

  Future<void> openSettings() => _fLauncherChannel.openSettings();

  Future<List<PairedBluetoothDevice>?> getPairedBluetoothDevices() async =>
      (await _fLauncherChannel.getPairedBluetoothDevices())
          ?.map((device) => PairedBluetoothDevice(
                name: device["name"] as String,
                address: device["address"] as String,
                type: device["type"] as String,
                connected: device["connected"] as bool? ?? false,
              ))
          .toList();

  Future<bool> connectBluetoothDevice(String address) => _fLauncherChannel.connectBluetoothDevice(address);

  Future<bool> openAccessoriesSettings() => _fLauncherChannel.openAccessoriesSettings();

  Future<void> openBluetoothSettings() => _fLauncherChannel.openBluetoothSettings();

  Future<bool> isDefaultLauncher() => _fLauncherChannel.isDefaultLauncher();

  Future<void> startAmbientMode() => _fLauncherChannel.startAmbientMode();

  Future<void> addToCategory(App app, Category category, {bool shouldNotifyListeners = true}) async {
    int index = await _database.nextAppCategoryOrder(category.id) ?? 0;
    await _database.insertAppsCategories([
      AppsCategoriesCompanion.insert(
        categoryId: category.id,
        appPackageName: app.packageName,
        order: index,
      )
    ]);
    _categoriesWithApps = await _database.listCategoriesWithVisibleApps();
    if (shouldNotifyListeners) {
      notifyListeners();
    }
  }

  Future<void> removeFromCategory(App app, Category category) async {
    await _database.deleteAppCategory(category.id, app.packageName);
    _categoriesWithApps = await _database.listCategoriesWithVisibleApps();
    notifyListeners();
  }

  Future<void> saveOrderInCategory(Category category) async {
    final applications = _categoriesWithApps.firstWhere((element) => element.category.id == category.id).applications;
    final orderedAppCategories = <AppsCategoriesCompanion>[];
    for (int i = 0; i < applications.length; ++i) {
      orderedAppCategories.add(AppsCategoriesCompanion(
        categoryId: Value(category.id),
        appPackageName: Value(applications[i].packageName),
        order: Value(i),
      ));
    }
    await _database.replaceAppsCategories(orderedAppCategories);
    _categoriesWithApps = await _database.listCategoriesWithVisibleApps();
    notifyListeners();
  }

  void reorderApplication(Category category, int oldIndex, int newIndex) {
    final applications = _categoriesWithApps.firstWhere((element) => element.category.id == category.id).applications;
    final application = applications.removeAt(oldIndex);
    applications.insert(newIndex, application);
    notifyListeners();
  }

  Future<void> addCategory(
    String categoryName, {
    CategoryType type = CategoryType.row,
    bool shouldNotifyListeners = true,
  }) async {
    final orderedCategories = <CategoriesCompanion>[];
    for (int i = 0; i < _categoriesWithApps.length; ++i) {
      final category = _categoriesWithApps[i].category;
      orderedCategories.add(CategoriesCompanion(id: Value(category.id), order: Value(i + 1)));
    }
    await _database.insertCategory(CategoriesCompanion.insert(
      name: categoryName,
      type: type == CategoryType.row ? Value.absent() : Value(type),
      order: 0,
    ));
    await _database.updateCategories(orderedCategories);
    _categoriesWithApps = await _database.listCategoriesWithVisibleApps();
    if (shouldNotifyListeners) {
      notifyListeners();
    }
  }

  Future<void> renameCategory(Category category, String categoryName) async {
    await _database.updateCategory(category.id, CategoriesCompanion(name: Value(categoryName)));
    _categoriesWithApps = await _database.listCategoriesWithVisibleApps();
    notifyListeners();
  }

  Future<void> deleteCategory(Category category) async {
    if (category.type == CategoryType.watchNext) {
      return;
    }
    await _database.deleteCategory(category.id);
    _categoriesWithApps = await _database.listCategoriesWithVisibleApps();
    notifyListeners();
  }

  Future<void> moveCategory(int oldIndex, int newIndex) async {
    final categoryWithApps = _categoriesWithApps.removeAt(oldIndex);
    _categoriesWithApps.insert(newIndex, categoryWithApps);
    final orderedCategories = <CategoriesCompanion>[];
    for (int i = 0; i < _categoriesWithApps.length; ++i) {
      final category = _categoriesWithApps[i].category;
      orderedCategories.add(CategoriesCompanion(id: Value(category.id), order: Value(i)));
    }
    await _database.updateCategories(orderedCategories);
    _categoriesWithApps = await _database.listCategoriesWithVisibleApps();
    notifyListeners();
  }

  Future<void> hideApplication(App application) async {
    await _database.updateApp(application.packageName, AppsCompanion(hidden: Value(true)));
    _categoriesWithApps = await _database.listCategoriesWithVisibleApps();
    _applications = await _database.listApplications();
    notifyListeners();
  }

  Future<void> unHideApplication(App application) async {
    await _database.updateApp(application.packageName, AppsCompanion(hidden: Value(false)));
    _categoriesWithApps = await _database.listCategoriesWithVisibleApps();
    _applications = await _database.listApplications();
    notifyListeners();
  }

  Future<void> setCategoryType(Category category, CategoryType type, {bool shouldNotifyListeners = true}) async {
    await _database.updateCategory(category.id, CategoriesCompanion(type: Value(type)));
    _categoriesWithApps = await _database.listCategoriesWithVisibleApps();
    if (shouldNotifyListeners) {
      notifyListeners();
    }
  }

  Future<void> setCategorySort(Category category, CategorySort sort) async {
    await _database.updateCategory(category.id, CategoriesCompanion(sort: Value(sort)));
    _categoriesWithApps = await _database.listCategoriesWithVisibleApps();
    notifyListeners();
  }

  Future<void> setCategoryColumnsCount(Category category, int columnsCount) async {
    await _database.updateCategory(category.id, CategoriesCompanion(columnsCount: Value(columnsCount)));
    _categoriesWithApps = await _database.listCategoriesWithVisibleApps();
    notifyListeners();
  }

  Future<void> setCategoryRowHeight(Category category, int rowHeight) async {
    await _database.updateCategory(category.id, CategoriesCompanion(rowHeight: Value(rowHeight)));
    _categoriesWithApps = await _database.listCategoriesWithVisibleApps();
    notifyListeners();
  }
}
