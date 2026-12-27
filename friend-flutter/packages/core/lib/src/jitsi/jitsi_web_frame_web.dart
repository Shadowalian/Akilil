import 'dart:ui_web' as ui_web;

import 'package:flutter/widgets.dart';
import 'package:web/web.dart' as web;

final _registered = <String>{};

/// Embeds the room in the page with camera and microphone allowed, so a
/// session on the web app is one tap like it is on the phone.
Widget buildJitsiWebFrame(String url) {
  final viewType = 'akilil-meet-${url.hashCode}';
  if (_registered.add(viewType)) {
    ui_web.platformViewRegistry.registerViewFactory(viewType, (int _) {
      final frame = web.HTMLIFrameElement()
        ..src = url
        ..allow = 'camera; microphone; display-capture; autoplay; fullscreen; clipboard-write; screen-wake-lock'
        ..allowFullscreen = true;
      frame.style
        ..border = '0'
        ..width = '100%'
        ..height = '100%'
        ..backgroundColor = '#000';
      return frame;
    });
  }
  return HtmlElementView(viewType: viewType);
}
