/// Stub for non-web targets — no-ops so code compiles everywhere.
library;

class PreviewAudio {
  PreviewAudio(String src);
  void play() {}
  void pause() {}
  void seek(double seconds) {}
  void setVolume(double v) {}
  void setSrc(String src) {}
  void dispose() {}
}
