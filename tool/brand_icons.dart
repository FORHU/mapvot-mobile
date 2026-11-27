// Renders the app icons and splash images from the logo SVGs in assets/brand/.
// Run it again after changing the logo:
//
//   flutter test tool/brand_icons.dart
//   python tool/strip_alpha.py      # iOS icons must have no alpha channel
//
// It's a widget test only so that it can use Flutter's own SVG renderer (flutter_svg);
// it lives in tool/ so `flutter test` doesn't run it with the real tests.

import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:flutter_test/flutter_test.dart';

const _android = 'android/app/src/main/res';
const _ios = 'ios/Runner/Assets.xcassets';

/// Android density folders and their scale against mdpi.
const _densities = {'mdpi': 1.0, 'hdpi': 1.5, 'xhdpi': 2.0, 'xxhdpi': 3.0, 'xxxhdpi': 4.0};

/// iOS app icon files: name → pixel size.
const _iosIcons = {
  'Icon-App-20x20@1x.png': 20,
  'Icon-App-20x20@2x.png': 40,
  'Icon-App-20x20@3x.png': 60,
  'Icon-App-29x29@1x.png': 29,
  'Icon-App-29x29@2x.png': 58,
  'Icon-App-29x29@3x.png': 87,
  'Icon-App-40x40@1x.png': 40,
  'Icon-App-40x40@2x.png': 80,
  'Icon-App-40x40@3x.png': 120,
  'Icon-App-60x60@2x.png': 120,
  'Icon-App-60x60@3x.png': 180,
  'Icon-App-76x76@1x.png': 76,
  'Icon-App-76x76@2x.png': 152,
  'Icon-App-83.5x83.5@2x.png': 167,
  'Icon-App-1024x1024@1x.png': 1024,
};

void main() {
  testWidgets('render brand icons', (tester) async {
    final key = GlobalKey();
    final sources = {
      for (final n in ['mapvot-mark', 'mapvot-mark-white', 'mapvot-app-icon', 'mapvot-app-icon-square', 'mapvot-adaptive-foreground'])
        n: File('assets/brand/$n.svg').readAsStringSync(),
    };

    Future<void> render(String svg, double w, double h, String out) async {
      await tester.pumpWidget(
        Center(
          child: RepaintBoundary(
            key: key,
            child: SizedBox(
              width: w,
              height: h,
              child: SvgPicture.string(svg, width: w, height: h, fit: BoxFit.contain),
            ),
          ),
        ),
      );
      // The SVG is parsed asynchronously; give it real time, then a frame.
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 150)));
      await tester.pump();
      final bytes = await tester.runAsync(() async {
        final img = await (key.currentContext!.findRenderObject()! as RenderRepaintBoundary).toImage();
        return (await img.toByteData(format: ui.ImageByteFormat.png))!.buffer.asUint8List();
      });
      File(out)
        ..parent.createSync(recursive: true)
        ..writeAsBytesSync(bytes!);
    }

    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(1200, 1200);
    addTearDown(tester.view.reset);

    for (final MapEntry(key: d, value: k) in _densities.entries) {
      // legacy launcher icon (48 dp), adaptive foreground (108 dp), splash mark (96 dp, white on teal)
      await render(sources['mapvot-app-icon']!, 48 * k, 48 * k, '$_android/mipmap-$d/ic_launcher.png');
      await render(sources['mapvot-adaptive-foreground']!, 108 * k, 108 * k, '$_android/mipmap-$d/ic_launcher_foreground.png');
      await render(sources['mapvot-mark-white']!, 96 * k, 96 * k, '$_android/mipmap-$d/launch_image.png');
    }
    for (final MapEntry(key: f, value: px) in _iosIcons.entries) {
      await render(sources['mapvot-app-icon-square']!, px.toDouble(), px.toDouble(), '$_ios/AppIcon.appiconset/$f');
    }
    for (final (f, k) in [('LaunchImage.png', 1.0), ('LaunchImage@2x.png', 2.0), ('LaunchImage@3x.png', 3.0)]) {
      await render(sources['mapvot-mark-white']!, 96 * k, 96 * k, '$_ios/LaunchImage.imageset/$f');
    }
  });
}
