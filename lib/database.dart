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

import 'dart:io';

import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as path;
import 'package:path_provider/path_provider.dart';

part 'database.drift.dart';

class Apps extends Table {
  TextColumn get packageName => text()();

  TextColumn get name => text()();

  TextColumn get version => text()();

  BlobColumn get banner => blob().nullable()();

  BlobColumn get icon => blob().nullable()();

  BoolColumn get hidden => boolean().withDefault(Constant(false))();

  BoolColumn get sideloaded => boolean().withDefault(Constant(false))();

  @override
  Set<Column> get primaryKey => {packageName};
}

@DataClassName("Category")
class Categories extends Table {
  IntColumn get id => integer().autoIncrement()();

  TextColumn get name => text()();

  IntColumn get sort => intEnum<CategorySort>().withDefault(Constant(0))();

  IntColumn get type => intEnum<CategoryType>().withDefault(Constant(0))();

  IntColumn get rowHeight => integer().withDefault(Constant(110))();

  IntColumn get columnsCount => integer().withDefault(Constant(6))();

  IntColumn get order => integer()();
}

@DataClassName("AppCategory")
class AppsCategories extends Table {
  IntColumn get categoryId => integer().customConstraint("REFERENCES categories(id) ON DELETE CASCADE")();

  TextColumn get appPackageName => text().customConstraint("REFERENCES apps(package_name) ON DELETE CASCADE")();

  IntColumn get order => integer()();

  @override
  Set<Column> get primaryKey => {categoryId, appPackageName};
}

/// What identifies an app without its (large) images, used to detect what changed since the last run.
class AppSummary {
  final String packageName;
  final String name;
  final String version;
  final bool sideloaded;

  const AppSummary(this.packageName, this.name, this.version, this.sideloaded);
}

class CategoryWithApps {
  final Category category;
  final List<App> applications;

  CategoryWithApps(this.category, this.applications);
}

enum CategorySort {
  manual,
  alphabetical,
}

enum CategoryType {
  row,
  grid,
  watchNext,
}

@DriftDatabase(tables: [Apps, Categories, AppsCategories])
class FLauncherDatabase extends _$FLauncherDatabase {
  late final bool wasCreated;

  FLauncherDatabase(DatabaseConnection databaseConnection) : super(databaseConnection);

  FLauncherDatabase.inMemory() : super(LazyDatabase(() => NativeDatabase.memory()));

  @override
  int get schemaVersion => 5;

  @override
  MigrationStrategy get migration => MigrationStrategy(
        onCreate: (migrator) async {
          await migrator.createAll();
        },
        onUpgrade: (migrator, from, to) async {
          if (from <= 1) {
            await migrator.alterTable(TableMigration(apps, newColumns: [apps.hidden, apps.sideloaded]));
          }
          if (from <= 2 && from != 1) {
            await migrator.addColumn(apps, apps.hidden);
          }
          if (from <= 3) {
            await migrator.addColumn(categories, categories.sort);
            await migrator.addColumn(categories, categories.type);
            await migrator.addColumn(categories, categories.rowHeight);
            await migrator.addColumn(categories, categories.columnsCount);
            await (update(categories)..where((tbl) => tbl.name.equals("Applications")))
                .write(CategoriesCompanion(type: Value(CategoryType.grid)));
          }
          if (from <= 4 && from != 1) {
            await migrator.addColumn(apps, apps.sideloaded);
          }
        },
        beforeOpen: (openingDetails) async {
          await customStatement('PRAGMA foreign_keys = ON;');
          await customStatement('PRAGMA journal_mode = WAL;');
          wasCreated = openingDetails.wasCreated;
        },
      );

  Future<List<App>> listApplications() =>
      (select(apps)..orderBy([(expr) => OrderingTerm.asc(expr.name.lower())])).get();

  /// Lists the apps without reading their banner and icon.
  Future<List<AppSummary>> listApplicationSummaries() async {
    final query = selectOnly(apps)..addColumns([apps.packageName, apps.name, apps.version, apps.sideloaded]);
    return (await query.get())
        .map((row) => AppSummary(
              row.read(apps.packageName)!,
              row.read(apps.name)!,
              row.read(apps.version)!,
              row.read(apps.sideloaded)!,
            ))
        .toList();
  }

  Future<void> persistApps(List<AppsCompanion> applications) =>
      batch((batch) => batch.insertAllOnConflictUpdate(apps, applications));

  Future<void> updateApp(String packageName, AppsCompanion value) =>
      (update(apps)..where((tbl) => tbl.packageName.equals(packageName))).write(value);

  Future<void> deleteApps(List<String> packageNames) =>
      (delete(apps)..where((tbl) => tbl.packageName.isIn(packageNames))).go();

  Future<void> insertCategory(CategoriesCompanion category) => into(categories).insert(category);

  Future<void> deleteCategory(int id) => (delete(categories)..where((tbl) => tbl.id.equals(id))).go();

  Future<void> updateCategories(List<CategoriesCompanion> values) => batch(
        (batch) {
          for (final value in values) {
            batch.update<$CategoriesTable, Category>(
              categories,
              value,
              where: (table) => (table.id.equals(value.id.value)),
            );
          }
        },
      );

  Future<void> updateCategory(int id, CategoriesCompanion value) =>
      (update(categories)..where((tbl) => tbl.id.equals(id))).write(value);

  Future<void> deleteAppCategory(int categoryId, String packageName) => (delete(appsCategories)
        ..where((tbl) => tbl.categoryId.equals(categoryId) & tbl.appPackageName.equals(packageName)))
      .go();

  Future<void> insertAppsCategories(List<AppsCategoriesCompanion> value) =>
      batch((batch) => batch.insertAll(appsCategories, value, mode: InsertMode.insertOrIgnore));

  Future<void> replaceAppsCategories(List<AppsCategoriesCompanion> value) =>
      batch((batch) => batch.replaceAll(appsCategories, value));

  Future<List<CategoryWithApps>> listCategoriesWithVisibleApps() async {
    final query = select(categories).join([
      leftOuterJoin(appsCategories, appsCategories.categoryId.equalsExp(categories.id)),
      leftOuterJoin(apps, apps.packageName.equalsExp(appsCategories.appPackageName) & apps.hidden.equals(false)),
    ]);
    query.orderBy([
      OrderingTerm.asc(categories.order),
      OrderingTerm.asc(
        categories.sort.caseMatch(
          when: {Constant(0): appsCategories.order, Constant(1): apps.name.lower()},
        ),
      ),
    ]);

    final result = await query.get();
    final categoriesToApps = <Category, List<App>>{};
    for (final row in result) {
      final category = row.readTable(categories);
      final app = row.readTableOrNull(apps);
      final categoryToApps = categoriesToApps.putIfAbsent(category, () => []);
      if (app != null) {
        categoryToApps.add(app);
      }
    }
    return categoriesToApps.entries.map((entry) => CategoryWithApps(entry.key, entry.value)).toList();
  }

  Future<int?> nextAppCategoryOrder(int categoryId) async {
    final query = selectOnly(appsCategories);
    final maxExpression = coalesce([appsCategories.order.max(), Constant(-1)]) + Constant(1);
    query.addColumns([maxExpression]);
    query.where(appsCategories.categoryId.equals(categoryId));
    final result = await query.getSingle();
    return result.read(maxExpression);
  }
}

DatabaseConnection connect() => DatabaseConnection.delayed(() async {
      final dbFolder = await getApplicationDocumentsDirectory();
      final file = File(path.join(dbFolder.path, 'db.sqlite'));
      // In a background isolate: the queries and the large image writes must not compete with the UI thread
      return DatabaseConnection(NativeDatabase.createInBackground(file, logStatements: kDebugMode));
    }());
