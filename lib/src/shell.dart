// One screen: the globe fills it, the top card, dock and toast sit on top.

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'app_state.dart';
import 'screens/main_screen.dart';
import 'theme.dart';
import 'widgets/globe.dart';
import 'widgets/parts.dart';

class Shell extends StatelessWidget {
  const Shell({super.key});

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final p = context.p;
    // Android back steps out one level at a time: a form or picker, trending or history, a card,
    // a claim, the headline, then the app.
    final atTop = app.welcome || (!app.open && !app.picker);
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: (p.dark ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark).copyWith(
        statusBarColor: Colors.transparent,
        systemNavigationBarColor: Colors.transparent,
      ),
      child: PopScope(
        canPop: atTop,
        onPopInvokedWithResult: (didPop, _) {
          if (didPop) return;
          if (app.picker) {
            app.togglePicker();
          } else if (app.rec.recording) {
            app.stopMedia();
          } else if (app.trend != null) {
            app.closeTrend();
          } else if (app.lens == Lens.history) {
            app.setLens(Lens.map);
          } else if (app.mapOnly) {
            app.toggleMapOnly();
          } else if (app.recPick || app.attaching || app.lsel != null || app.hopen || app.nsel != null) {
            app.up();
          } else if (app.open) {
            app.toList();
          }
        },
        child: Scaffold(
          resizeToAvoidBottomInset: false,
          body: DecoratedBox(
            decoration: BoxDecoration(gradient: p.bg),
            child: Stack(
              children: [
                const Positioned.fill(child: GlobeView()),
                Positioned.fill(
                  child: Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 440),
                      // All glass panels share one backdrop blur instead of one each.
                      child: BackdropGroup(
                        child: Stack(
                          children: [
                            const Positioned.fill(child: MainScreen()),
                            if (app.toastMsg != null)
                              Positioned(
                                top: MediaQuery.paddingOf(context).top + 64,
                                left: 16,
                                right: 16,
                                child: IgnorePointer(child: Center(child: ToastView(app.toastMsg!))),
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
