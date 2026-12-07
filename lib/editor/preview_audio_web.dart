/// Web-only audio helper for preview music playback.
/// Only compiled on the web target; stub lives in preview_audio_stub.dart.
library;

import 'dart:js_interop';

import 'package:web/web.dart' as web;

/// Wraps an HTMLAudioElement for music preview sync.
class PreviewAudio {
  final web.HTMLAudioElement _el;

  PreviewAudio(String src)
      : _el = web.document.createElement('audio') as web.HTMLAudioElement {
    _el.src = src;
    _el.loop = false;
    _el.preload = 'auto';
    // Keep element alive but off-screen.
    _el.style.display = 'none';
    web.document.body?.append(_el);
  }

  void play() => _el.play().toDart.ignore();
  void pause() => _el.pause();

  void seek(double seconds) {
    _el.currentTime = seconds;
  }

  void setVolume(double v) {
    _el.volume = v.clamp(0.0, 1.0);
  }

  void setSrc(String src) {
    _el.src = src;
    _el.load();
  }

  void dispose() {
    _el.pause();
    _el.remove();
  }
}
