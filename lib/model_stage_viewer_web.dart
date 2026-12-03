// Web-only: dart:ui_web + package:web. Only compiled when targeting the web.
import 'dart:ui_web' as ui_web;
import 'package:web/web.dart' as web;
import 'package:material_ui/material_ui.dart';

final _registered = <String>{};

/// Returns a rotatable model-viewer widget for the given Flutter asset path.
Widget? buildModelViewer(String assetPath, String viewId) {
  if (!_registered.contains(viewId)) {
    _registered.add(viewId);
    ui_web.platformViewRegistry.registerViewFactory(viewId, (int _) {
      final el = web.document.createElement('model-viewer') as web.HTMLElement;
      el.setAttribute('src', assetPath);
      el.setAttribute('camera-controls', '');
      el.setAttribute('auto-rotate', '');
      el.setAttribute('shadow-intensity', '1');
      el.style.width = '100%';
      el.style.height = '100%';
      el.style.background = 'transparent';
      return el;
    });
  }
  return HtmlElementView(viewType: viewId);
}
