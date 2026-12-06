/// One Movie Brain session shared by every screen.
///
/// The Movie Editor owns the project, so it is the [MovieBrainHost] that turns
/// sentences into plans and runs them. The hub holds the visible state (plan,
/// status, AI choice) so the editor's own panel and the global panel (side
/// panel on PC, bottom sheet on phone) always show the same thing. If the user
/// asks something from another screen, the hub opens the editor first.
library;

import 'dart:async';

// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../movie_brain_core.dart';
import 'brain_ai_client.dart';

abstract class MovieBrainHost {
  /// Interpret [text] and either show a plan or run it (add_clip only).
  Future<void> run(String text);
  void confirm();
  void cancel();
  Future<void> refreshStatus();
}

class MovieBrainHub extends ChangeNotifier {
  MovieBrainHub._();

  static final MovieBrainHub instance = MovieBrainHub._();

  final GlobalKey<NavigatorState> navigatorKey = GlobalKey<NavigatorState>();

  /// Builds the editor when a request arrives from another screen. Set by
  /// main.dart (and by tests, to inject a fake backend).
  Widget Function()? editorBuilder;

  final List<MovieBrainHost> _hosts = [];
  Completer<MovieBrainHost>? _hostWaiter;

  // Shared, visible state.
  MovieBrainPlan? pendingPlan;
  String status = '';
  bool statusIsError = false;
  bool isThinking = false;
  bool isExecuting = false;
  String? notice;
  BrainProvider provider = BrainProvider.ollama;
  BrainAiStatus? aiStatus;
  String activeWorkspace = 'editor';
  final List<String> recentInstructions = [];

  /// Whether the global panel is showing (so it is never opened twice).
  bool panelOpen = false;

  /// Registered by StudioShell so the Make Film adapter can open that screen.
  VoidCallback? openMakeFilmScreen;

  /// Registered by the editor so the File menu can trigger Open Project dialog.
  VoidCallback? openProjectDialog;

  /// Registered by the editor so the File menu can trigger Save / Save-As.
  void Function({required bool saveAs})? saveProjectCallback;

  /// Registered by the editor so the File menu can start a new project.
  VoidCallback? newProjectCallback;

  /// Registered by the editor to persist Kaggle kernel state in the project.
  /// Called by MakeFilmScreen when auto-render starts or its status changes.
  /// Arguments: (kernelRef, status) where status is queued/running/complete/error.
  void Function(String kernelRef, String status)? kaggleStateCallback;

  // ── Global Kaggle render status (shown as a banner on every screen) ────────
  /// Kernel ref currently being rendered (null = no active render).
  String? kaggleKernelRef;
  /// Last known status: queued / running / complete / error / imported.
  String? kaggleRenderStatus;

  /// Call this from MakeFilmScreen instead of hub.kaggleStateCallback directly.
  void setKaggleStatus(String kernelRef, String status) {
    kaggleKernelRef = kernelRef;
    kaggleRenderStatus = status;
    kaggleStateCallback?.call(kernelRef, status);
    notifyListeners();
  }

  /// Clear the banner (called after import or dismiss).
  void clearKaggleStatus() {
    kaggleKernelRef = null;
    kaggleRenderStatus = null;
    notifyListeners();
  }

  // ── Media / Audio import triggers (registered by MediaLibraryScreen) ───────
  /// Trigger the media file picker (video/image import).
  VoidCallback? importMediaCallback;
  /// Trigger the audio file picker (music import).
  VoidCallback? importAudioCallback;

  /// Live Make Film step status, updated by the editor whenever its state
  /// changes (story, characters, timeline, render package).
  final ValueNotifier<Object?> makeFilmStatusNotifier = ValueNotifier(null);

  MovieBrainHost? get host => _hosts.isEmpty ? null : _hosts.last;
  bool get busy => isThinking || isExecuting;

  void update(VoidCallback change) {
    change();
    notifyListeners();
  }

  void setWorkspace(String workspace) {
    if (activeWorkspace == workspace) return;
    update(() => activeWorkspace = workspace);
  }

  void attach(MovieBrainHost newHost) {
    if (_hosts.isEmpty && !busy) {
      // A fresh editor starts with a clean conversation (the AI choice stays).
      pendingPlan = null;
      status = '';
      statusIsError = false;
      notice = null;
    }
    _hosts.add(newHost);
    final waiter = _hostWaiter;
    _hostWaiter = null;
    if (waiter != null && !waiter.isCompleted) waiter.complete(newHost);
    _notifyLater();
  }

  void detach(MovieBrainHost oldHost) {
    _hosts.remove(oldHost);
    if (_hosts.isEmpty) {
      // A plan made against a closed editor must not run later.
      pendingPlan = null;
      isThinking = false;
      isExecuting = false;
    }
    _notifyLater();
  }

  /// attach/detach run while widgets are being built or disposed, when
  /// listeners must not rebuild; tell them right after instead.
  void _notifyLater() => scheduleMicrotask(notifyListeners);

  /// The editor, opening it on top of the current screen if needed.
  Future<MovieBrainHost?> ensureEditor() async {
    final existing = host;
    if (existing != null) return existing;
    final navigator = navigatorKey.currentState;
    final builder = editorBuilder;
    if (navigator == null || builder == null) return null;
    final waiter = _hostWaiter ??= Completer<MovieBrainHost>();
    unawaited(
      navigator.push(MaterialPageRoute<void>(builder: (_) => builder())),
    );
    try {
      return await waiter.future.timeout(const Duration(seconds: 10));
    } on TimeoutException {
      _hostWaiter = null;
      return null;
    }
  }

  /// Send a sentence from any screen.
  Future<String?> send(String text) async {
    if (text.trim().isEmpty) return 'Please type an instruction.';
    if (busy) return 'Movie Brain is still working on the last request.';
    final target = await ensureEditor();
    if (target == null) return 'The Movie Editor could not be opened.';
    await target.run(text.trim());
    recentInstructions.add(text.trim());
    if (recentInstructions.length > 6) recentInstructions.removeAt(0);
    notifyListeners();
    return null;
  }

  @visibleForTesting
  void resetForTest() {
    _hosts.clear();
    _hostWaiter = null;
    pendingPlan = null;
    status = '';
    statusIsError = false;
    isThinking = false;
    isExecuting = false;
    notice = null;
    provider = BrainProvider.ollama;
    aiStatus = null;
    panelOpen = false;
    activeWorkspace = 'editor';
    recentInstructions.clear();
    editorBuilder = null;
  }
}
