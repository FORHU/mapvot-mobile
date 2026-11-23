import 'package:flutter/material.dart';
import 'package:mapbox_maps_flutter/mapbox_maps_flutter.dart';

import 'src/api.dart';
import 'src/app_state.dart';
import 'src/shell.dart';
import 'src/theme.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  if (mapboxToken.isNotEmpty) MapboxOptions.setAccessToken(mapboxToken);
  runApp(const MapvotApp());
}

class MapvotApp extends StatefulWidget {
  const MapvotApp({super.key});

  @override
  State<MapvotApp> createState() => _MapvotAppState();
}

class _MapvotAppState extends State<MapvotApp> {
  final _app = AppState();
  late Appearance _mode = _app.themeMode;

  @override
  void initState() {
    super.initState();
    // Only the appearance setting rebuilds the whole app; screens listen through AppScope.
    _app.addListener(() {
      if (_app.themeMode != _mode) setState(() => _mode = _app.themeMode);
    });
  }

  @override
  void dispose() {
    _app.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AppScope(
    state: _app,
    child: MaterialApp(
      title: 'Mapvot',
      debugShowCheckedModeBanner: false,
      theme: buildTheme(Pal.light),
      darkTheme: buildTheme(Pal.darkPal),
      themeMode: switch (_mode) {
        Appearance.light => ThemeMode.light,
        Appearance.dark => ThemeMode.dark,
        Appearance.auto => ThemeMode.system,
      },
      home: const Shell(),
    ),
  );
}
