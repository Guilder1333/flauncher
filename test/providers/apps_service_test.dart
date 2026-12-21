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

import 'package:drift/drift.dart';
import 'package:flauncher/database.dart';
import 'package:flauncher/providers/apps_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mockito/mockito.dart';

import '../mocks.dart';
import '../mocks.mocks.dart';

void main() {
  group("AppsService initialised correctly", () {
    test("with empty database", () async {
      final channel = MockFLauncherChannel();
      final database = MockFLauncherDatabase();
      when(channel.getApplications()).thenAnswer((_) => Future.value([
            {'packageName': 'me.efesser.flauncher', 'name': 'FLauncher', 'version': null, 'sideloaded': false},
            {'packageName': 'me.efesser.flauncher.2', 'name': 'FLauncher 2', 'version': '2.0.0', 'sideloaded': true}
          ]));
      when(channel.getApplicationImages(["me.efesser.flauncher", "me.efesser.flauncher.2"]))
          .thenAnswer((_) => Future.value({
                "me.efesser.flauncher": {"banner": null, "icon": null},
                "me.efesser.flauncher.2": {"banner": null, "icon": null},
              }));
      when(database.listApplicationSummaries()).thenAnswer((_) => Future.value([]));
      when(database.listApplications()).thenAnswer((_) => Future.value([
            fakeApp(
              packageName: "me.efesser.flauncher",
              name: "FLauncher",
              version: "1.0.0",
              banner: null,
              icon: null,
              sideloaded: false,
            ),
            fakeApp(
              packageName: "me.efesser.flauncher.2",
              name: "FLauncher 2",
              version: "2.0.0",
              banner: null,
              icon: null,
              sideloaded: true,
            ),
          ]));
      final tvApplicationsCategory = fakeCategory(name: "TV Applications");
      final nonTvApplicationsCategory = fakeCategory(name: "Non-TV Applications");
      when(database.listCategoriesWithVisibleApps()).thenAnswer((_) => Future.value([
            CategoryWithApps(tvApplicationsCategory, []),
            CategoryWithApps(nonTvApplicationsCategory, []),
          ]));
      when(database.nextAppCategoryOrder(any)).thenAnswer((_) => Future.value(0));
      when(database.transaction(any)).thenAnswer((realInvocation) => realInvocation.positionalArguments[0]());
      when(database.wasCreated).thenReturn(true);
      AppsService(channel, database);
      await untilCalled(channel.addAppsChangedListener(any));

      verifyInOrder([
        database.listCategoriesWithVisibleApps(),
        database.listApplications(),
        database.listApplicationSummaries(),
        database.persistApps([
          AppsCompanion.insert(
            packageName: "me.efesser.flauncher",
            name: "FLauncher",
            version: "(unknown)",
            banner: Value(null),
            icon: Value(null),
            sideloaded: Value(false),
          ),
          AppsCompanion.insert(
            packageName: "me.efesser.flauncher.2",
            name: "FLauncher 2",
            version: "2.0.0",
            banner: Value(null),
            icon: Value(null),
            sideloaded: Value(true),
          ),
        ]),
        database.listCategoriesWithVisibleApps(),
        database.listApplications(),
        database.insertCategory(
          CategoriesCompanion.insert(name: "TV Applications", order: 0),
        ),
        database.updateCategory(
          tvApplicationsCategory.id,
          CategoriesCompanion(type: Value(CategoryType.grid)),
        ),
        database.insertAppsCategories([
          AppsCategoriesCompanion.insert(
            categoryId: tvApplicationsCategory.id,
            appPackageName: "me.efesser.flauncher",
            order: 0,
          )
        ]),
        database.insertCategory(
          CategoriesCompanion.insert(name: "Non-TV Applications", order: 0),
        ),
        database.insertAppsCategories([
          AppsCategoriesCompanion.insert(
            categoryId: nonTvApplicationsCategory.id,
            appPackageName: "me.efesser.flauncher.2",
            order: 0,
          )
        ]),
        database.listCategoriesWithVisibleApps(),
      ]);
    });

    test("with newly installed, uninstalled and existing apps", () async {
      final channel = MockFLauncherChannel();
      final database = MockFLauncherDatabase();
      when(channel.getApplications()).thenAnswer((_) => Future.value([
            {
              'packageName': 'me.efesser.flauncher',
              'name': 'FLauncher',
              'version': '2.0.0',
              'sideloaded': false,
            },
            {
              'packageName': 'me.efesser.flauncher.2',
              'name': 'FLauncher 2',
              'version': '1.0.0',
              'sideloaded': false,
            },
            {
              'packageName': 'renamed.app',
              'name': 'New name',
              'version': '1.0.0',
              'sideloaded': false,
            },
            {
              'packageName': 'unchanged.app',
              'name': 'Unchanged',
              'version': '1.0.0',
              'sideloaded': false,
            }
          ]));
      when(channel.getApplicationImages(["me.efesser.flauncher", "me.efesser.flauncher.2"]))
          .thenAnswer((_) => Future.value({
                "me.efesser.flauncher": {"banner": null, "icon": null},
                "me.efesser.flauncher.2": {"banner": null, "icon": null},
              }));
      when(database.listApplicationSummaries()).thenAnswer((_) => Future.value([
            AppSummary("me.efesser.flauncher", "FLauncher", "1.0.0", false),
            AppSummary("uninstalled.app", "Uninstalled Application", "1.0.0", false),
            AppSummary("not.uninstalled.app", "Not Uninstalled Application", "1.0.0", false),
            AppSummary("renamed.app", "Old name", "1.0.0", false),
            AppSummary("unchanged.app", "Unchanged", "1.0.0", false),
          ]));
      when(channel.applicationExists("uninstalled.app")).thenAnswer((_) => Future.value(false));
      when(channel.applicationExists("not.uninstalled.app")).thenAnswer((_) => Future.value(true));
      when(database.listApplications()).thenAnswer((_) => Future.value([
            fakeApp(packageName: "me.efesser.flauncher", name: "FLauncher", version: "1.0.0"),
            fakeApp(packageName: "uninstalled.app", name: "Uninstalled Application", version: "1.0.0"),
            fakeApp(packageName: "not.uninstalled.app", name: "Not Uninstalled Application", version: "1.0.0")
          ]));
      when(database.listCategoriesWithVisibleApps()).thenAnswer((_) => Future.value([]));
      when(database.transaction(any)).thenAnswer((realInvocation) => realInvocation.positionalArguments[0]());
      when(database.wasCreated).thenReturn(false);
      AppsService(channel, database);
      await untilCalled(channel.addAppsChangedListener(any));

      verifyInOrder([
        database.listApplicationSummaries(),
        database.persistApps([
          AppsCompanion.insert(
            packageName: "me.efesser.flauncher",
            name: "FLauncher",
            version: "2.0.0",
            banner: Value(null),
            icon: Value(null),
            sideloaded: Value(false),
          ),
          AppsCompanion.insert(
            packageName: "me.efesser.flauncher.2",
            name: "FLauncher 2",
            version: "1.0.0",
            banner: Value(null),
            icon: Value(null),
            sideloaded: Value(false),
          ),
          // renamed only: the stored images are left untouched
          AppsCompanion(
            packageName: Value("renamed.app"),
            name: Value("New name"),
            version: Value("1.0.0"),
            sideloaded: Value(false),
          ),
        ]),
        database.deleteApps(["uninstalled.app"]),
        database.listCategoriesWithVisibleApps(),
        database.listApplications(),
      ]);
      verifyNever(channel.getApplicationImages(["me.efesser.flauncher", "me.efesser.flauncher.2", "renamed.app"]));
      verifyNever(channel.getApplicationImages(argThat(contains("unchanged.app"))));
    });

    test("with nothing changed since the last run, nothing is fetched nor written", () async {
      final channel = MockFLauncherChannel();
      final database = MockFLauncherDatabase();
      when(channel.getApplications()).thenAnswer((_) => Future.value([
            {'packageName': 'app', 'name': 'App', 'version': '1.0.0', 'sideloaded': false},
          ]));
      when(database.listApplicationSummaries())
          .thenAnswer((_) => Future.value([AppSummary("app", "App", "1.0.0", false)]));
      when(database.listApplications()).thenAnswer((_) => Future.value([fakeApp(packageName: "app")]));
      when(database.listCategoriesWithVisibleApps())
          .thenAnswer((_) => Future.value([CategoryWithApps(fakeCategory(type: CategoryType.watchNext), [])]));
      when(database.transaction(any)).thenAnswer((realInvocation) => realInvocation.positionalArguments[0]());
      when(database.wasCreated).thenReturn(false);
      final appsService = AppsService(channel, database);
      await untilCalled(channel.addAppsChangedListener(any));

      verifyNever(channel.getApplicationImages(any));
      verifyNever(database.persistApps(any));
      verifyNever(database.deleteApps(any));
      // the database is read once, not once more after the refresh
      verify(database.listCategoriesWithVisibleApps()).called(1);
      verify(database.listApplications()).called(1);
      expect(appsService.initialized, isTrue);
    });

    test("with known apps, they are available before the system has been checked", () async {
      final channel = MockFLauncherChannel();
      final database = MockFLauncherDatabase();
      final systemApps = Completer<List<Map<String, dynamic>>>();
      final category = fakeCategory(name: "Cached");
      when(channel.getApplications()).thenAnswer((_) => systemApps.future);
      when(database.listApplicationSummaries()).thenAnswer((_) => Future.value([]));
      when(database.listApplications()).thenAnswer((_) => Future.value([fakeApp(packageName: "app")]));
      when(database.listCategoriesWithVisibleApps()).thenAnswer((_) => Future.value([
            CategoryWithApps(category, [fakeApp(packageName: "app")])
          ]));
      when(database.transaction(any)).thenAnswer((realInvocation) => realInvocation.positionalArguments[0]());
      when(database.wasCreated).thenReturn(false);
      final appsService = AppsService(channel, database);
      await untilCalled(channel.getApplications());
      await Future<void>.delayed(Duration.zero);

      expect(appsService.initialized, isTrue);
      expect(appsService.categoriesWithApps.single.category.name, "Cached");
      systemApps.complete([]);
    });
  });

  test("launchApp calls channel", () async {
    final channel = MockFLauncherChannel();
    final database = MockFLauncherDatabase();
    final appsService = await _buildInitialisedAppsService(channel, database, []);
    final app = fakeApp();

    await appsService.launchApp(app);
  });

  test("openAppInfo calls channel", () async {
    final channel = MockFLauncherChannel();
    final database = MockFLauncherDatabase();
    final appsService = await _buildInitialisedAppsService(channel, database, []);
    final app = fakeApp();

    await appsService.openAppInfo(app);

    verify(channel.openAppInfo(app.packageName));
  });

  test("uninstallApp calls channel", () async {
    final channel = MockFLauncherChannel();
    final database = MockFLauncherDatabase();
    final appsService = await _buildInitialisedAppsService(channel, database, []);
    final app = fakeApp();

    await appsService.uninstallApp(app);

    verify(channel.uninstallApp(app.packageName));
  });

  test("getPairedBluetoothDevices maps the channel result", () async {
    final channel = MockFLauncherChannel();
    final database = MockFLauncherDatabase();
    final appsService = await _buildInitialisedAppsService(channel, database, []);
    when(channel.getPairedBluetoothDevices()).thenAnswer((_) async => [
          {"name": "Remote", "address": "00:11", "type": "input"}
        ]);

    final devices = await appsService.getPairedBluetoothDevices();

    expect(devices!.single.name, "Remote");
    expect(devices.single.address, "00:11");
    expect(devices.single.type, "input");
    expect(devices.single.connected, isFalse);
  });

  test("getPairedBluetoothDevices is null when the channel cannot read them", () async {
    final channel = MockFLauncherChannel();
    final database = MockFLauncherDatabase();
    final appsService = await _buildInitialisedAppsService(channel, database, []);
    when(channel.getPairedBluetoothDevices()).thenAnswer((_) async => null);

    expect(await appsService.getPairedBluetoothDevices(), equals(null));
  });

  test("connectBluetoothDevice calls channel", () async {
    final channel = MockFLauncherChannel();
    final database = MockFLauncherDatabase();
    final appsService = await _buildInitialisedAppsService(channel, database, []);
    when(channel.connectBluetoothDevice("00:11")).thenAnswer((_) async => true);

    expect(await appsService.connectBluetoothDevice("00:11"), isTrue);
  });

  test("openAccessoriesSettings calls channel", () async {
    final channel = MockFLauncherChannel();
    final database = MockFLauncherDatabase();
    final appsService = await _buildInitialisedAppsService(channel, database, []);
    when(channel.openAccessoriesSettings()).thenAnswer((_) async => true);

    expect(await appsService.openAccessoriesSettings(), isTrue);
  });

  test("openBluetoothSettings calls channel", () async {
    final channel = MockFLauncherChannel();
    final database = MockFLauncherDatabase();
    final appsService = await _buildInitialisedAppsService(channel, database, []);

    await appsService.openBluetoothSettings();

    verify(channel.openBluetoothSettings());
  });

  test("openSettings calls channel", () async {
    final channel = MockFLauncherChannel();
    final database = MockFLauncherDatabase();
    final appsService = await _buildInitialisedAppsService(channel, database, []);

    await appsService.openSettings();

    verify(channel.openSettings());
  });

  test("isDefaultLauncher calls channel", () async {
    final channel = MockFLauncherChannel();
    final database = MockFLauncherDatabase();
    when(channel.isDefaultLauncher()).thenAnswer((_) => Future.value(true));
    final appsService = await _buildInitialisedAppsService(channel, database, []);

    final isDefaultLauncher = await appsService.isDefaultLauncher();

    verify(channel.isDefaultLauncher());
    expect(isDefaultLauncher, isTrue);
  });

  test("startAmbientMode calls channel", () async {
    final channel = MockFLauncherChannel();
    final database = MockFLauncherDatabase();
    final appsService = await _buildInitialisedAppsService(channel, database, []);

    await appsService.startAmbientMode();

    verify(channel.startAmbientMode());
  });

  test("addToCategory adds app to category", () async {
    final channel = MockFLauncherChannel();
    final database = MockFLauncherDatabase();
    final appsService = await _buildInitialisedAppsService(channel, database, []);
    final category = fakeCategory(name: "Category");
    when(database.nextAppCategoryOrder(category.id)).thenAnswer((_) => Future.value(1));

    await appsService.addToCategory(fakeApp(packageName: "app.to.be.added"), category);

    verify(database.insertAppsCategories(
        [AppsCategoriesCompanion.insert(categoryId: category.id, appPackageName: "app.to.be.added", order: 1)]));
    verify(database.listCategoriesWithVisibleApps());
  });

  test("removeFromCategory removes app from category", () async {
    final channel = MockFLauncherChannel();
    final database = MockFLauncherDatabase();
    final appsService = await _buildInitialisedAppsService(channel, database, []);
    final app = fakeApp(packageName: "app.to.be.added");
    final category = fakeCategory(name: "Category");

    await appsService.removeFromCategory(app, category);

    verify(database.deleteAppCategory(category.id, app.packageName));
    verify(database.listCategoriesWithVisibleApps());
  });

  test("saveOrderInCategory persists apps order from memory to database", () async {
    final channel = MockFLauncherChannel();
    final database = MockFLauncherDatabase();
    final category = fakeCategory(name: "Category");
    final appsService = await _buildInitialisedAppsService(channel, database, [
      CategoryWithApps(category, [fakeApp(packageName: "app.1"), fakeApp(packageName: "app.2")])
    ]);

    await appsService.saveOrderInCategory(category);

    verify(database.replaceAppsCategories([
      AppsCategoriesCompanion.insert(categoryId: category.id, appPackageName: "app.1", order: 0),
      AppsCategoriesCompanion.insert(categoryId: category.id, appPackageName: "app.2", order: 1)
    ]));
    verify(database.listCategoriesWithVisibleApps());
  });

  test("reorderApplication changes application order in-memory", () async {
    final channel = MockFLauncherChannel();
    final database = MockFLauncherDatabase();
    final category = fakeCategory(name: "Category");
    final appsService = await _buildInitialisedAppsService(channel, database, [
      CategoryWithApps(category, [fakeApp(packageName: "app.1"), fakeApp(packageName: "app.2")])
    ]);

    appsService.reorderApplication(category, 1, 0);

    expect(appsService.categoriesWithApps[0].applications[0].packageName, "app.2");
    expect(appsService.categoriesWithApps[0].applications[1].packageName, "app.1");
  });

  test("addCategory adds category at index 0 and moves others", () async {
    final channel = MockFLauncherChannel();
    final database = MockFLauncherDatabase();
    final existingCategory = fakeCategory(name: "Existing Category", order: 0);
    final appsService = await _buildInitialisedAppsService(
      channel,
      database,
      [CategoryWithApps(existingCategory, [])],
    );

    await appsService.addCategory("New Category");

    verify(database.insertCategory(CategoriesCompanion.insert(name: "New Category", order: 0)));
    verify(database.updateCategories([CategoriesCompanion(id: Value(existingCategory.id), order: Value(1))]));
    verify(database.listCategoriesWithVisibleApps());
  });

  test("renameCategory renames category", () async {
    final channel = MockFLauncherChannel();
    final database = MockFLauncherDatabase();
    final category = fakeCategory(name: "Old name", order: 0);
    final appsService = await _buildInitialisedAppsService(
      channel,
      database,
      [CategoryWithApps(category, [])],
    );

    await appsService.renameCategory(category, "New name");

    verify(database.updateCategory(category.id, CategoriesCompanion(name: Value("New name"))));
    verify(database.listCategoriesWithVisibleApps());
  });

  test("deleteCategory deletes category", () async {
    final channel = MockFLauncherChannel();
    final database = MockFLauncherDatabase();
    final defaultCategory = fakeCategory(name: "Applications", order: 0);
    final categoryToDelete = fakeCategory(name: "Delete Me", order: 1);
    final appInDefaultCategory = fakeApp();
    final appInCategoryToDelete = fakeApp(packageName: "app.to.be.moved.1");
    final hiddenAppInCategoryToDelete = fakeApp(packageName: "app.to.be.moved.2", hidden: true);
    final appsService = await _buildInitialisedAppsService(
      channel,
      database,
      [
        CategoryWithApps(defaultCategory, [appInDefaultCategory]),
        CategoryWithApps(categoryToDelete, [appInCategoryToDelete, hiddenAppInCategoryToDelete])
      ],
    );

    await appsService.deleteCategory(categoryToDelete);

    verify(database.deleteCategory(categoryToDelete.id));
    verify(database.listCategoriesWithVisibleApps());
  });

  test("deleteCategory does not delete the Watch Next category", () async {
    final channel = MockFLauncherChannel();
    final database = MockFLauncherDatabase();
    final watchNextCategory = fakeCategory(name: "Watch Next", type: CategoryType.watchNext);
    final appsService = await _buildInitialisedAppsService(
      channel,
      database,
      [CategoryWithApps(watchNextCategory, [])],
    );

    await appsService.deleteCategory(watchNextCategory);

    verifyNever(database.deleteCategory(any));
  });

  test("Watch Next category is created when it does not exist", () async {
    final database = await _initAppsServiceWithoutClearing([CategoryWithApps(fakeCategory(name: "Applications"), [])]);

    verify(database.insertCategory(
      CategoriesCompanion.insert(name: "Watch Next", type: Value(CategoryType.watchNext), order: 0),
    ));
  });

  test("Watch Next category is not created twice", () async {
    final database = await _initAppsServiceWithoutClearing(
      [CategoryWithApps(fakeCategory(name: "Watch Next", type: CategoryType.watchNext), [])],
    );

    verifyNever(database.insertCategory(any));
  });

  test("moveCategory changes categories order", () async {
    final channel = MockFLauncherChannel();
    final database = MockFLauncherDatabase();
    final applicationsCategory = fakeCategory(name: "Applications", order: 0);
    final favoritesCategory = fakeCategory(name: "Favorites", order: 1);
    final appsService = await _buildInitialisedAppsService(
      channel,
      database,
      [CategoryWithApps(applicationsCategory, []), CategoryWithApps(favoritesCategory, [])],
    );
    when(database.nextAppCategoryOrder(applicationsCategory.id)).thenAnswer((_) => Future.value(1));

    await appsService.moveCategory(1, 0);

    verify(database.updateCategories(
      [
        CategoriesCompanion(id: Value(favoritesCategory.id), order: Value(0)),
        CategoriesCompanion(id: Value(applicationsCategory.id), order: Value(1))
      ],
    ));
    verify(database.listCategoriesWithVisibleApps());
  });

  test("refreshApplicationImages renders the images of every app again", () async {
    final channel = MockFLauncherChannel();
    final database = MockFLauncherDatabase();
    final application = fakeApp(packageName: "app", name: "App", version: "1.0.0", sideloaded: true);
    final appsService = await _buildInitialisedAppsService(channel, database, []);
    when(database.listApplications()).thenAnswer((_) => Future.value([application]));
    await appsService.hideApplication(application);
    when(channel.getApplicationImages(["app"])).thenAnswer((_) => Future.value({
          "app": {
            "banner": Uint8List.fromList([1]),
            "icon": null
          }
        }));
    clearInteractions(database);

    await appsService.refreshApplicationImages();

    final persisted = verify(database.persistApps(captureAny)).captured.single as List<AppsCompanion>;
    expect(persisted.length, 1);
    expect(persisted[0].packageName.value, "app");
    expect(persisted[0].name.value, "App");
    expect(persisted[0].version.value, "1.0.0");
    expect(persisted[0].sideloaded.value, true);
    expect(persisted[0].banner.value, [1]);
    expect(persisted[0].icon.value, null);
    expect(persisted[0].hidden.present, false);
    verify(database.listCategoriesWithVisibleApps());
  });

  test("hideApplication hides application", () async {
    final database = MockFLauncherDatabase();
    final application = fakeApp();
    final appsService = await _buildInitialisedAppsService(MockFLauncherChannel(), database, []);
    when(database.listApplications()).thenAnswer((_) => Future.value([application]));

    await appsService.hideApplication(application);

    verify(database.updateApp(application.packageName, AppsCompanion(hidden: Value(true))));
    verify(database.listCategoriesWithVisibleApps());
    verify(database.listApplications());
    expect(appsService.applications, [application]);
  });

  test("unHideApplication hides application", () async {
    final database = MockFLauncherDatabase();
    final application = fakeApp();
    final appsService = await _buildInitialisedAppsService(MockFLauncherChannel(), database, []);

    await appsService.unHideApplication(application);

    verify(database.updateApp(application.packageName, AppsCompanion(hidden: Value(false))));
    verify(database.listCategoriesWithVisibleApps());
    verify(database.listApplications());
  });

  test("setCategoryType persists change in database", () async {
    final database = MockFLauncherDatabase();
    final category = fakeCategory(type: CategoryType.row);
    final appsService = await _buildInitialisedAppsService(MockFLauncherChannel(), database, []);

    await appsService.setCategoryType(category, CategoryType.grid);

    verify(database.updateCategory(category.id, CategoriesCompanion(type: Value(CategoryType.grid))));
    verify(database.listCategoriesWithVisibleApps());
  });

  test("setCategorySort persists change in database", () async {
    final database = MockFLauncherDatabase();
    final category = fakeCategory(sort: CategorySort.manual);
    final appsService = await _buildInitialisedAppsService(MockFLauncherChannel(), database, []);

    await appsService.setCategorySort(category, CategorySort.alphabetical);

    verify(database.updateCategory(category.id, CategoriesCompanion(sort: Value(CategorySort.alphabetical))));
    verify(database.listCategoriesWithVisibleApps());
  });

  test("setCategoryColumnsCount persists change in database", () async {
    final database = MockFLauncherDatabase();
    final category = fakeCategory(columnsCount: 6);
    final appsService = await _buildInitialisedAppsService(MockFLauncherChannel(), database, []);

    await appsService.setCategoryColumnsCount(category, 8);

    verify(database.updateCategory(category.id, CategoriesCompanion(columnsCount: Value(8))));
    verify(database.listCategoriesWithVisibleApps());
  });

  test("setCategoryRowHeight persists change in database", () async {
    final database = MockFLauncherDatabase();
    final category = fakeCategory(rowHeight: 110);
    final appsService = await _buildInitialisedAppsService(MockFLauncherChannel(), database, []);

    await appsService.setCategoryRowHeight(category, 120);

    verify(database.updateCategory(category.id, CategoriesCompanion(rowHeight: Value(120))));
    verify(database.listCategoriesWithVisibleApps());
  });
}

Future<AppsService> _buildInitialisedAppsService(
  MockFLauncherChannel channel,
  MockFLauncherDatabase database,
  List<CategoryWithApps> categoriesWithApps,
) async {
  when(channel.getApplications()).thenAnswer((_) => Future.value([]));
  when(database.listApplicationSummaries()).thenAnswer((_) => Future.value([]));
  when(database.listApplications()).thenAnswer((_) => Future.value([]));
  when(database.listCategoriesWithVisibleApps()).thenAnswer((_) => Future.value(categoriesWithApps));
  when(database.transaction(any)).thenAnswer((realInvocation) => realInvocation.positionalArguments[0]());
  when(database.wasCreated).thenReturn(false);
  final appsService = AppsService(channel, database);
  await untilCalled(channel.addAppsChangedListener(any));
  clearInteractions(channel);
  clearInteractions(database);
  return appsService;
}

Future<MockFLauncherDatabase> _initAppsServiceWithoutClearing(List<CategoryWithApps> categoriesWithApps) async {
  final channel = MockFLauncherChannel();
  final database = MockFLauncherDatabase();
  when(channel.getApplications()).thenAnswer((_) => Future.value([]));
  when(database.listApplicationSummaries()).thenAnswer((_) => Future.value([]));
  when(database.listApplications()).thenAnswer((_) => Future.value([]));
  when(database.listCategoriesWithVisibleApps()).thenAnswer((_) => Future.value(categoriesWithApps));
  when(database.transaction(any)).thenAnswer((realInvocation) => realInvocation.positionalArguments[0]());
  when(database.wasCreated).thenReturn(false);
  AppsService(channel, database);
  await untilCalled(channel.addAppsChangedListener(any));
  return database;
}
