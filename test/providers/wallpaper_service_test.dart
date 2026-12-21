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
import 'package:flauncher/gradients.dart';
import 'package:flauncher/providers/wallpaper_service.dart';
import 'package:flauncher/unsplash_service.dart';
import 'package:flauncher/wallhaven_service.dart';
import 'dart:ui' show Size;

import 'package:flutter_test/flutter_test.dart';
import 'package:image_picker/image_picker.dart';
import 'package:mockito/mockito.dart';
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:plugin_platform_interface/plugin_platform_interface.dart';

import '../mocks.mocks.dart';

void main() {
  late final _MockPathProviderPlatform pathProviderPlatform;
  setUpAll(() {
    pathProviderPlatform = _MockPathProviderPlatform();
    when(pathProviderPlatform.getApplicationDocumentsPath()).thenAnswer((_) => Future.value("."));
    PathProviderPlatform.instance = pathProviderPlatform;
  });

  group("pickWallpaper", () {
    test("picks image", () async {
      final pickedFile = _MockXFile();
      when(pickedFile.readAsBytes()).thenAnswer((_) => Future.value(Uint8List.fromList([0x01])));
      final imagePicker = _MockImagePicker();
      final fLauncherChannel = MockFLauncherChannel();
      final settingsService = MockSettingsService();
      when(imagePicker.pickImage(source: ImageSource.gallery)).thenAnswer((_) => Future.value(pickedFile));
      when(fLauncherChannel.checkForGetContentAvailability()).thenAnswer((_) => Future.value(true));
      final wallpaperService =
          WallpaperService(imagePicker, fLauncherChannel, MockUnsplashService(), MockWallhavenService())
            ..settingsService = settingsService;
      await untilCalled(pathProviderPlatform.getApplicationDocumentsPath());

      await wallpaperService.pickWallpaper();

      verify(imagePicker.pickImage(source: ImageSource.gallery));
      verify(settingsService.setUnsplashAuthor(null));
      verify(settingsService.setWallpaperOrigin(null, null));
      expect(wallpaperService.wallpaperBytes, [0x01]);
    });

    test("throws error when no file explorer installed", () async {
      final fLauncherChannel = MockFLauncherChannel();
      when(fLauncherChannel.checkForGetContentAvailability()).thenAnswer((_) => Future.value(false));
      final wallpaperService =
          WallpaperService(_MockImagePicker(), fLauncherChannel, MockUnsplashService(), MockWallhavenService());
      await untilCalled(pathProviderPlatform.getApplicationDocumentsPath());

      expect(() async => await wallpaperService.pickWallpaper(), throwsA(isInstanceOf<NoFileExplorerException>()));
    });
  });

  test("randomFromUnsplash", () async {
    final imagePicker = _MockImagePicker();
    final fLauncherChannel = MockFLauncherChannel();
    final unsplashService = MockUnsplashService();
    final settingsService = MockSettingsService();
    final photo = Photo(
      "e07ebff3-0b4d-4e0a-ae94-97ef32bd59e6",
      "John Doe",
      Uri.parse("http://localhost/small.jpg"),
      Uri.parse("http://localhost/raw.jpg"),
      Uri.parse("http://localhost/@author"),
    );
    when(unsplashService.randomPhoto("test")).thenAnswer((_) => Future.value(photo));
    when(unsplashService.downloadPhoto(photo)).thenAnswer((_) => Future.value(Uint8List.fromList([0x01])));
    final wallpaperService = WallpaperService(imagePicker, fLauncherChannel, unsplashService, MockWallhavenService())
      ..settingsService = settingsService;
    await untilCalled(pathProviderPlatform.getApplicationDocumentsPath());

    await wallpaperService.randomFromUnsplash("test");

    verify(unsplashService.randomPhoto("test"));
    verify(settingsService.setUnsplashAuthor('{"username":"John Doe","link":"http://localhost/@author"}'));
    expect(wallpaperService.wallpaperBytes, [0x01]);
  });

  test("searchFromUnsplash", () async {
    final imagePicker = _MockImagePicker();
    final fLauncherChannel = MockFLauncherChannel();
    final unsplashService = MockUnsplashService();
    final photo = Photo(
      "e07ebff3-0b4d-4e0a-ae94-97ef32bd59e6",
      "Username",
      Uri.parse("http://localhost/small.jpg"),
      Uri.parse("http://localhost/raw.jpg"),
      Uri.parse("http://localhost/@author"),
    );
    when(unsplashService.searchPhotos("test")).thenAnswer((_) => Future.value([photo]));
    final wallpaperService = WallpaperService(imagePicker, fLauncherChannel, unsplashService, MockWallhavenService());
    await untilCalled(pathProviderPlatform.getApplicationDocumentsPath());

    final photos = await wallpaperService.searchFromUnsplash("test");

    expect(photos, [photo]);
  });

  test("setFromUnsplash", () async {
    final imagePicker = _MockImagePicker();
    final fLauncherChannel = MockFLauncherChannel();
    final unsplashService = MockUnsplashService();
    final settingsService = MockSettingsService();
    final photo = Photo(
      "e07ebff3-0b4d-4e0a-ae94-97ef32bd59e6",
      "John Doe",
      Uri.parse("http://localhost/small.jpg"),
      Uri.parse("http://localhost/raw.jpg"),
      Uri.parse("http://localhost/@author"),
    );
    when(unsplashService.downloadPhoto(photo)).thenAnswer((_) => Future.value(Uint8List.fromList([0x01])));
    final wallpaperService = WallpaperService(imagePicker, fLauncherChannel, unsplashService, MockWallhavenService())
      ..settingsService = settingsService;
    await untilCalled(pathProviderPlatform.getApplicationDocumentsPath());

    await wallpaperService.setFromUnsplash(photo, query: "test");

    verify(unsplashService.downloadPhoto(photo));
    verify(settingsService.setUnsplashAuthor('{"username":"John Doe","link":"http://localhost/@author"}'));
    expect(wallpaperService.wallpaperBytes, [0x01]);
  });

  group("static or daily", () {
    final photo = Photo("id", "John Doe", Uri.parse("http://localhost/s.jpg"), Uri.parse("http://localhost/r.jpg"),
        Uri.parse("http://localhost/@author"));

    Future<List<dynamic>> build() async {
      final settingsService = MockSettingsService();
      final unsplashService = MockUnsplashService();
      when(unsplashService.randomPhoto(any)).thenAnswer((_) async => photo);
      when(unsplashService.downloadPhoto(photo)).thenAnswer((_) async => Uint8List.fromList([1]));
      final service =
          WallpaperService(_MockImagePicker(), MockFLauncherChannel(), unsplashService, MockWallhavenService())
            ..settingsService = settingsService;
      await untilCalled(pathProviderPlatform.getApplicationDocumentsPath());
      return [service, settingsService];
    }

    test("a random wallpaper stays, it turns the daily change off", () async {
      final built = await build();

      await (built[0] as WallpaperService).randomFromUnsplash("space wallpaper");

      verify((built[1] as MockSettingsService).setDailyWallpaperEnabled(false));
      verifyNever((built[1] as MockSettingsService).setDailyWallpaperEnabled(true));
    });

    test("a random wallpaper every day turns the daily change on", () async {
      final built = await build();

      await (built[0] as WallpaperService).randomFromUnsplash("space wallpaper", daily: true);

      verifyInOrder([
        (built[1] as MockSettingsService).setDailyWallpaperEnabled(false),
        (built[1] as MockSettingsService).setDailyWallpaperEnabled(true),
      ]);
    });

    test("a gradient turns the daily change off", () async {
      final built = await build();

      await (built[0] as WallpaperService).setGradient(FLauncherGradients.greatWhale);

      verify((built[1] as MockSettingsService).setDailyWallpaperEnabled(false));
    });
  });

  group("daily wallpaper", () {
    late MockSettingsService settingsService;
    late MockUnsplashService unsplashService;
    late MockWallhavenService wallhavenService;
    final photo = Photo("id", "John Doe", Uri.parse("http://localhost/s.jpg"), Uri.parse("http://localhost/r.jpg"),
        Uri.parse("http://localhost/@author"));
    final now = DateTime(2024, 5, 10, 12);

    Future<WallpaperService> build() async {
      settingsService = MockSettingsService();
      unsplashService = MockUnsplashService();
      wallhavenService = MockWallhavenService();
      when(settingsService.dailyWallpaperEnabled).thenReturn(true);
      when(settingsService.wallpaperSource).thenReturn("unsplash");
      when(settingsService.wallpaperQuery).thenReturn("landscape wallpaper");
      when(settingsService.dailyWallpaperLastChange).thenReturn(now.subtract(Duration(hours: 25)));
      when(unsplashService.randomPhoto(any)).thenAnswer((_) async => photo);
      when(unsplashService.downloadPhoto(photo)).thenAnswer((_) async => Uint8List.fromList([0x07]));
      final service = WallpaperService(_MockImagePicker(), MockFLauncherChannel(), unsplashService, wallhavenService,
          clock: () => now)
        ..settingsService = settingsService;
      await untilCalled(pathProviderPlatform.getApplicationDocumentsPath());
      return service;
    }

    test("loads a new random wallpaper once a day has passed", () async {
      final service = await build();

      await service.refreshDailyWallpaperIfDue();

      verify(unsplashService.randomPhoto("landscape wallpaper"));
      expect(service.wallpaperBytes, [0x07]);
      verify(settingsService.setWallpaperOrigin("unsplash", "landscape wallpaper"));
      verify(settingsService.setDailyWallpaperLastChange(now));
      verify(settingsService.setDailyWallpaperEnabled(true)); // and it stays on
    });

    test("uses the Wallhaven tags when the wallpaper comes from Wallhaven", () async {
      final service = await build();
      when(settingsService.wallpaperSource).thenReturn("wallhaven");
      when(settingsService.wallpaperQuery).thenReturn("nature, mountains");
      final wallpaper = Wallpaper("id", "3840x2160", Uri.parse("http://localhost/t.jpg"),
          Uri.parse("http://localhost/p"), Uri.parse("http://localhost/f.jpg"));
      when(wallhavenService.randomWallpaper(any)).thenAnswer((_) async => wallpaper);
      when(wallhavenService.downloadWallpaper(wallpaper)).thenAnswer((_) async => Uint8List.fromList([0x09]));

      await service.refreshDailyWallpaperIfDue();

      verify(wallhavenService.randomWallpaper(["nature", "mountains"]));
      expect(service.wallpaperBytes, [0x09]);
    });

    test("does nothing before a day has passed", () async {
      final service = await build();
      when(settingsService.dailyWallpaperLastChange).thenReturn(now.subtract(Duration(hours: 23)));

      await service.refreshDailyWallpaperIfDue();

      verifyNever(unsplashService.randomPhoto(any));
    });

    test("does nothing when it is turned off", () async {
      final service = await build();
      when(settingsService.dailyWallpaperEnabled).thenReturn(false);

      await service.refreshDailyWallpaperIfDue();

      verifyNever(unsplashService.randomPhoto(any));
    });

    test("does nothing when the wallpaper is not from an online source", () async {
      final service = await build();
      when(settingsService.wallpaperSource).thenReturn(null);

      await service.refreshDailyWallpaperIfDue();

      verifyNever(unsplashService.randomPhoto(any));
    });

    test("a failure is ignored and tried again later", () async {
      final service = await build();
      when(unsplashService.randomPhoto(any)).thenThrow(Exception("offline"));

      await service.refreshDailyWallpaperIfDue();
      when(unsplashService.randomPhoto(any)).thenAnswer((_) async => photo);
      await service.refreshDailyWallpaperIfDue();

      expect(service.wallpaperBytes, [0x07]);
    });
  });

  group("scaling to the screen", () {
    late TestWidgetsFlutterBinding binding;
    setUp(() {
      binding = TestWidgetsFlutterBinding.ensureInitialized();
      binding.window.physicalSizeTestValue = Size(1920, 1080);
      binding.window.devicePixelRatioTestValue = 1.0;
    });
    tearDown(() {
      binding.window.clearPhysicalSizeTestValue();
      binding.window.clearDevicePixelRatioTestValue();
      final file = File("./wallpaper");
      if (file.existsSync()) {
        file.deleteSync();
      }
    });

    test("a picked wallpaper is scaled to the screen size before being stored", () async {
      final pickedFile = _MockXFile();
      when(pickedFile.readAsBytes()).thenAnswer((_) => Future.value(Uint8List.fromList([1, 1, 1])));
      final imagePicker = _MockImagePicker();
      final channel = MockFLauncherChannel();
      when(imagePicker.pickImage(source: ImageSource.gallery)).thenAnswer((_) => Future.value(pickedFile));
      when(channel.checkForGetContentAvailability()).thenAnswer((_) => Future.value(true));
      when(channel.scaleImage(any, any, any)).thenAnswer((_) => Future.value(Uint8List.fromList([2])));
      final wallpaperService = WallpaperService(imagePicker, channel, MockUnsplashService(), MockWallhavenService())
        ..settingsService = MockSettingsService();
      await untilCalled(pathProviderPlatform.getApplicationDocumentsPath());

      await wallpaperService.pickWallpaper();

      verify(channel.scaleImage(Uint8List.fromList([1, 1, 1]), 1920, 1080));
      expect(wallpaperService.wallpaperBytes, [2]);
      expect(File("./wallpaper").readAsBytesSync(), [2]);
    });

    test("the original is kept when it is not larger than the screen", () async {
      final unsplashService = MockUnsplashService();
      final channel = MockFLauncherChannel();
      final photo = Photo("id", "John Doe", Uri.parse("http://localhost/s.jpg"), Uri.parse("http://localhost/r.jpg"),
          Uri.parse("http://localhost/@author"));
      when(unsplashService.downloadPhoto(photo)).thenAnswer((_) => Future.value(Uint8List.fromList([1])));
      when(channel.scaleImage(any, any, any)).thenAnswer((_) => Future.value(null));
      final wallpaperService = WallpaperService(_MockImagePicker(), channel, unsplashService, MockWallhavenService())
        ..settingsService = MockSettingsService();
      await untilCalled(pathProviderPlatform.getApplicationDocumentsPath());

      await wallpaperService.setFromUnsplash(photo, query: "test");

      expect(wallpaperService.wallpaperBytes, [1]);
      expect(File("./wallpaper").readAsBytesSync(), [1]);
    });

    test("the original is kept when scaling fails", () async {
      final wallhavenService = MockWallhavenService();
      final channel = MockFLauncherChannel();
      final wallpaper = Wallpaper("id", "3840x2160", Uri.parse("http://localhost/t.jpg"),
          Uri.parse("http://localhost/f.jpg"), Uri.parse("http://localhost/w/id"));
      when(wallhavenService.downloadWallpaper(wallpaper)).thenAnswer((_) => Future.value(Uint8List.fromList([1])));
      when(channel.scaleImage(any, any, any)).thenThrow(Exception("out of memory"));
      final wallpaperService = WallpaperService(_MockImagePicker(), channel, MockUnsplashService(), wallhavenService)
        ..settingsService = MockSettingsService();
      await untilCalled(pathProviderPlatform.getApplicationDocumentsPath());

      await wallpaperService.setFromWallhaven(wallpaper, tags: ["test"]);

      expect(wallpaperService.wallpaperBytes, [1]);
    });

    test("a stored wallpaper larger than the screen is scaled once at startup", () async {
      File("./wallpaper").writeAsBytesSync([1, 1, 1]);
      final channel = MockFLauncherChannel();
      when(channel.scaleImage(Uint8List.fromList([1, 1, 1]), 1920, 1080))
          .thenAnswer((_) => Future.value(Uint8List.fromList([2])));
      final wallpaperService =
          WallpaperService(_MockImagePicker(), channel, MockUnsplashService(), MockWallhavenService());

      await untilCalled(channel.scaleImage(any, any, any));
      for (var i = 0; i < 50 && wallpaperService.wallpaperBytes?.length != 1; i++) {
        await Future<void>.delayed(Duration(milliseconds: 20));
      }

      expect(wallpaperService.wallpaperBytes, [2]);
      expect(File("./wallpaper").readAsBytesSync(), [2]);
    });

    test("a stored wallpaper that is already small enough is left alone", () async {
      File("./wallpaper").writeAsBytesSync([1, 1, 1]);
      final channel = MockFLauncherChannel();
      when(channel.scaleImage(any, any, any)).thenAnswer((_) => Future.value(null));
      final wallpaperService =
          WallpaperService(_MockImagePicker(), channel, MockUnsplashService(), MockWallhavenService());

      await untilCalled(channel.scaleImage(any, any, any));
      await Future<void>.delayed(Duration(milliseconds: 100));

      expect(wallpaperService.wallpaperBytes, [1, 1, 1]);
      expect(File("./wallpaper").readAsBytesSync(), [1, 1, 1]);
    });
  });

  group("Wallhaven", () {
    final wallpaper = Wallpaper(
      "94x38z",
      "3840x2160",
      Uri.parse("http://localhost/thumb.jpg"),
      Uri.parse("http://localhost/full.jpg"),
      Uri.parse("http://localhost/w/94x38z"),
    );

    test("randomFromWallhaven", () async {
      final wallhavenService = MockWallhavenService();
      final settingsService = MockSettingsService();
      when(wallhavenService.randomWallpaper(["cat"])).thenAnswer((_) => Future.value(wallpaper));
      when(wallhavenService.downloadWallpaper(wallpaper)).thenAnswer((_) => Future.value(Uint8List.fromList([0x02])));
      final wallpaperService =
          WallpaperService(_MockImagePicker(), MockFLauncherChannel(), MockUnsplashService(), wallhavenService)
            ..settingsService = settingsService;
      await untilCalled(pathProviderPlatform.getApplicationDocumentsPath());

      await wallpaperService.randomFromWallhaven(["cat"]);

      verify(wallhavenService.randomWallpaper(["cat"]));
      verify(settingsService.setWallhavenLink("http://localhost/w/94x38z"));
      verify(settingsService.setUnsplashAuthor(null));
      expect(wallpaperService.wallpaperBytes, [0x02]);
    });

    test("searchFromWallhaven", () async {
      final wallhavenService = MockWallhavenService();
      when(wallhavenService.searchWallpapers(["cat"])).thenAnswer((_) => Future.value([wallpaper]));
      final wallpaperService =
          WallpaperService(_MockImagePicker(), MockFLauncherChannel(), MockUnsplashService(), wallhavenService);
      await untilCalled(pathProviderPlatform.getApplicationDocumentsPath());

      expect(await wallpaperService.searchFromWallhaven(["cat"]), [wallpaper]);
    });

    test("setFromWallhaven", () async {
      final wallhavenService = MockWallhavenService();
      final settingsService = MockSettingsService();
      when(wallhavenService.downloadWallpaper(wallpaper)).thenAnswer((_) => Future.value(Uint8List.fromList([0x03])));
      final wallpaperService =
          WallpaperService(_MockImagePicker(), MockFLauncherChannel(), MockUnsplashService(), wallhavenService)
            ..settingsService = settingsService;
      await untilCalled(pathProviderPlatform.getApplicationDocumentsPath());

      await wallpaperService.setFromWallhaven(wallpaper, tags: ["test"]);

      verify(settingsService.setWallhavenLink("http://localhost/w/94x38z"));
      expect(wallpaperService.wallpaperBytes, [0x03]);
    });

    test("Unsplash wallpaper clears the Wallhaven link", () async {
      final unsplashService = MockUnsplashService();
      final settingsService = MockSettingsService();
      final photo = Photo("id", "John Doe", Uri.parse("http://localhost/s.jpg"), Uri.parse("http://localhost/r.jpg"),
          Uri.parse("http://localhost/@author"));
      when(unsplashService.downloadPhoto(photo)).thenAnswer((_) => Future.value(Uint8List.fromList([0x01])));
      final wallpaperService =
          WallpaperService(_MockImagePicker(), MockFLauncherChannel(), unsplashService, MockWallhavenService())
            ..settingsService = settingsService;
      await untilCalled(pathProviderPlatform.getApplicationDocumentsPath());

      await wallpaperService.setFromUnsplash(photo, query: "test");

      verify(settingsService.setWallhavenLink(null));
    });
  });

  test("setGradient", () async {
    final imagePicker = _MockImagePicker();
    final fLauncherChannel = MockFLauncherChannel();
    final unsplashService = MockUnsplashService();
    final settingsService = MockSettingsService();
    final wallpaperService = WallpaperService(imagePicker, fLauncherChannel, unsplashService, MockWallhavenService())
      ..settingsService = settingsService;
    await untilCalled(pathProviderPlatform.getApplicationDocumentsPath());

    await wallpaperService.setGradient(FLauncherGradients.greatWhale);

    verify(settingsService.setGradientUuid(FLauncherGradients.greatWhale.uuid));
    verify(settingsService.setUnsplashAuthor(null));
    verify(settingsService.setWallhavenLink(null));
    verify(settingsService.setWallpaperOrigin(null, null));
    expect(wallpaperService.wallpaperBytes, null);
  });

  group("getGradient", () {
    test("without uuid from settings", () async {
      final imagePicker = _MockImagePicker();
      final fLauncherChannel = MockFLauncherChannel();
      final unsplashService = MockUnsplashService();
      final settingsService = MockSettingsService();
      when(settingsService.gradientUuid).thenReturn(null);
      final wallpaperService = WallpaperService(imagePicker, fLauncherChannel, unsplashService, MockWallhavenService())
        ..settingsService = settingsService;
      await untilCalled(pathProviderPlatform.getApplicationDocumentsPath());

      final gradient = wallpaperService.gradient;

      expect(gradient, FLauncherGradients.greatWhale);
    });

    test("with uuid from settings", () async {
      final imagePicker = _MockImagePicker();
      final fLauncherChannel = MockFLauncherChannel();
      final unsplashService = MockUnsplashService();
      final settingsService = MockSettingsService();
      when(settingsService.gradientUuid).thenReturn(FLauncherGradients.grassShampoo.uuid);
      final wallpaperService = WallpaperService(imagePicker, fLauncherChannel, unsplashService, MockWallhavenService())
        ..settingsService = settingsService;
      await untilCalled(pathProviderPlatform.getApplicationDocumentsPath());

      final gradient = wallpaperService.gradient;

      expect(gradient, FLauncherGradients.grassShampoo);
    });
  });
}

class _MockImagePicker extends Mock implements ImagePicker {
  @override
  Future<XFile?> pickImage({
    required ImageSource source,
    double? maxWidth,
    double? maxHeight,
    int? imageQuality,
    CameraDevice preferredCameraDevice = CameraDevice.rear,
    bool requestFullMetadata = true,
  }) =>
      super.noSuchMethod(
          Invocation.method(#pickImage, [], {
            #source: source,
            #maxWidth: maxWidth,
            #maxHeight: maxHeight,
            #imageQuality: imageQuality,
            #preferredCameraDevice: preferredCameraDevice,
            #requestFullMetadata: requestFullMetadata,
          }),
          returnValue: Future<XFile?>.value());
}

// ignore: must_be_immutable
class _MockXFile extends Mock implements XFile {
  @override
  Future<Uint8List> readAsBytes() => super
      .noSuchMethod(Invocation.method(#readAsBytes, []), returnValue: Future<Uint8List>.value(Uint8List.fromList([])));
}

class _MockPathProviderPlatform extends Mock with MockPlatformInterfaceMixin implements PathProviderPlatform {
  @override
  Future<String?> getApplicationDocumentsPath() =>
      super.noSuchMethod(Invocation.method(#getApplicationDocumentsPath, []), returnValue: Future<String?>.value());
}
