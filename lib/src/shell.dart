// The globe fills the screen; the current screen, sheet and toast sit on top of it.

import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'app_state.dart';
import 'screens/home.dart';
import 'screens/screens.dart';
import 'theme.dart';
import 'widgets/globe.dart';
import 'widgets/parts.dart';

class Shell extends StatelessWidget {
  const Shell({super.key});

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final p = context.p;
    final mode = app.globeMode;
    final story = app.story;

    // Screens behind the globe get it blurred; the voice flow keeps it faintly visible.
    final blur = switch (mode) {
      GlobeMode.story => 6.0,
      GlobeMode.voice => 18.0,
      GlobeMode.solid => 14.0,
      _ => 0.0,
    };

    final Widget screen = switch (app.screen) {
      Screen.boot => const SizedBox.shrink(),
      Screen.welcome => const Welcome(),
      Screen.globe => const Home(),
      Screen.search => const SearchScreen(),
      Screen.voices => const VoicesScreen(),
      Screen.voice => const VoiceFlow(),
      Screen.pulse => const PulseScreen(),
      Screen.replay => const ReplayScreen(),
      Screen.evidence => story == null ? const SizedBox.shrink() : EvidenceScreen(s: story),
    };

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: (p.dark ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark).copyWith(
        statusBarColor: Colors.transparent,
        systemNavigationBarColor: Colors.transparent,
      ),
      child: PopScope(
        // Android back: close the sheet, then return to the globe, then leave the app.
        canPop: app.sheet == null && (app.screen == Screen.globe || app.screen == Screen.welcome),
        onPopInvokedWithResult: (didPop, _) {
          if (didPop) return;
          if (app.sheet != null) {
            app.setSheet(null);
          } else {
            app.go(Screen.globe);
          }
        },
        child: Scaffold(
          resizeToAvoidBottomInset: false,
          body: DecoratedBox(
            decoration: BoxDecoration(gradient: p.bg),
            child: Stack(
              children: [
                const Positioned.fill(child: GlobeView()),
                if (blur > 0)
                  Positioned.fill(
                    child: IgnorePointer(
                      child: ClipRect(
                        child: BackdropFilter(
                          filter: ui.ImageFilter.blur(sigmaX: blur, sigmaY: blur),
                          child: ColoredBox(color: mode == GlobeMode.solid ? Colors.black.withValues(alpha: 0.1) : Colors.transparent),
                        ),
                      ),
                    ),
                  ),
                if (app.sheet != null)
                  Positioned.fill(
                    child: GestureDetector(
                      onTap: () => app.setSheet(null),
                      child: ColoredBox(color: p.veil),
                    ),
                  ),
                Positioned.fill(
                  child: Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 440),
                      child: Padding(
                        // The keyboard pushes full screens up instead of covering their inputs.
                        padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
                        child: Stack(
                          children: [
                            Positioned.fill(child: screen),
                            if (app.screen == Screen.globe && app.sheet == Sheet.story && story != null) StorySheet(s: story),
                            if (app.screen == Screen.globe && app.sheet == Sheet.settings) const SettingsSheet(),
                            if (app.toastMsg != null)
                              Positioned(
                                top: MediaQuery.paddingOf(context).top + 16,
                                left: 16,
                                right: 16,
                                child: Center(child: ToastView(app.toastMsg!)),
                              ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
