// ignore: deprecated_member_use
import 'package:flutter/material.dart' as sdk_material;
import 'package:material_ui/material_ui.dart';

import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:url_launcher/url_launcher.dart';

import 'api_config.dart';
import 'character_profile.dart';
import 'make_film_screen.dart';
import 'media_library.dart';
import 'story_writer.dart';
import 'character_studio.dart';
import 'movie_brain/brain_everywhere.dart';
import 'movie_brain/brain_hub.dart';
import 'movie_brain_core.dart';
import 'movie_brain_session.dart';

void main() {
  runApp(const MovieStudioApp());
}

const Color backgroundColor = Color(0xFF101014);
const Color panelColor = Color(0xFF1B1B22);
const Color panelBorderColor = Color(0xFF2A2A34);
const Color goldColor = Color(0xFFD6AD62);
const Color mutedColor = Color(0xFF96949E);
const Color accentColor = Color(0xFFE8C58A);
const Color errorColor = Color(0xFFE86C5A);
const Color successColor = Color(0xFF6FCF97);

class MovieStudioApp extends StatelessWidget {
  const MovieStudioApp({super.key});

  @override
  Widget build(BuildContext context) {
    MovieBrainHub.instance.editorBuilder ??= () => const MediaLibraryScreen();
    return MaterialApp(
      navigatorKey: MovieBrainHub.instance.navigatorKey,
      builder: (context, child) =>
          MovieBrainEverywhere(child: child ?? const SizedBox.shrink()),
      title: 'AI Movie Studio',
      debugShowCheckedModeBanner: false,
      localizationsDelegates: const [
        sdk_material.DefaultMaterialLocalizations.delegate,
      ],
      supportedLocales: const [Locale('en', 'US')],
      theme: ThemeData(
        useMaterial3: true,
        brightness: Brightness.dark,
        scaffoldBackgroundColor: backgroundColor,
        colorScheme: const ColorScheme.dark(
          primary: goldColor,
          secondary: goldColor,
          surface: panelColor,
          surfaceContainerHighest: panelBorderColor,
          error: errorColor,
        ),
        fontFamily: 'Arial',
        textTheme: const TextTheme(
          bodyMedium: TextStyle(fontSize: 12, color: Colors.white),
          bodySmall: TextStyle(fontSize: 11, color: mutedColor),
          labelLarge: TextStyle(fontSize: 11, fontWeight: FontWeight.w600),
          labelMedium: TextStyle(fontSize: 10, fontWeight: FontWeight.w500),
        ),
        dividerTheme: const DividerThemeData(
          color: panelBorderColor,
          thickness: 1,
          space: 1,
        ),
        cardTheme: CardThemeData(
          color: panelColor,
          surfaceTintColor: Colors.transparent,
          elevation: 0,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(6),
            side: const BorderSide(color: panelBorderColor),
          ),
          margin: EdgeInsets.zero,
        ),
        menuTheme: MenuThemeData(
          style: MenuStyle(
            backgroundColor: WidgetStatePropertyAll(panelColor),
            surfaceTintColor: WidgetStatePropertyAll(Colors.transparent),
            elevation: WidgetStatePropertyAll(8),
            shadowColor: WidgetStatePropertyAll(Colors.black87),
            shape: WidgetStatePropertyAll(
              RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(6),
                side: const BorderSide(color: panelBorderColor),
              ),
            ),
          ),
        ),
        dropdownMenuTheme: DropdownMenuThemeData(
          menuStyle: MenuStyle(
            backgroundColor: WidgetStatePropertyAll(panelColor),
            surfaceTintColor: WidgetStatePropertyAll(Colors.transparent),
            elevation: WidgetStatePropertyAll(8),
            shadowColor: WidgetStatePropertyAll(Colors.black87),
            shape: WidgetStatePropertyAll(
              RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(6),
                side: const BorderSide(color: panelBorderColor),
              ),
            ),
          ),
          inputDecorationTheme: InputDecorationTheme(
            filled: true,
            fillColor: backgroundColor,
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 12,
              vertical: 8,
            ),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(6),
              borderSide: const BorderSide(color: panelBorderColor),
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(6),
              borderSide: const BorderSide(color: panelBorderColor),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(6),
              borderSide: const BorderSide(color: goldColor, width: 1.5),
            ),
          ),
        ),
        inputDecorationTheme: InputDecorationTheme(
          filled: true,
          fillColor: backgroundColor,
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 12,
            vertical: 10,
          ),
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(6),
            borderSide: const BorderSide(color: panelBorderColor),
          ),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(6),
            borderSide: const BorderSide(color: panelBorderColor),
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(6),
            borderSide: const BorderSide(color: goldColor, width: 1.5),
          ),
          labelStyle: const TextStyle(color: mutedColor, fontSize: 11),
          hintStyle: const TextStyle(color: mutedColor, fontSize: 11),
        ),
        buttonTheme: const ButtonThemeData(
          buttonColor: goldColor,
          textTheme: ButtonTextTheme.primary,
        ),
        filledButtonTheme: FilledButtonThemeData(
          style: FilledButton.styleFrom(
            backgroundColor: goldColor,
            foregroundColor: backgroundColor,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            minimumSize: const Size(0, 32),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(6),
            ),
            textStyle: const TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
        outlinedButtonTheme: OutlinedButtonThemeData(
          style: OutlinedButton.styleFrom(
            foregroundColor: goldColor,
            side: const BorderSide(color: goldColor, width: 1),
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            minimumSize: const Size(0, 32),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(6),
            ),
            textStyle: const TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w500,
            ),
          ),
        ),
        textButtonTheme: TextButtonThemeData(
          style: TextButton.styleFrom(
            foregroundColor: Colors.white,
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            minimumSize: const Size(0, 28),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(6),
            ),
            textStyle: const TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w500,
            ),
          ),
        ),
        iconButtonTheme: IconButtonThemeData(
          style: IconButton.styleFrom(
            foregroundColor: Colors.white70,
            backgroundColor: Colors.transparent,
            padding: const EdgeInsets.all(8),
            minimumSize: const Size(32, 32),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(6),
            ),
          ),
        ),
        tooltipTheme: TooltipThemeData(
          decoration: BoxDecoration(
            color: Colors.black.withValues(alpha: 0.9),
            borderRadius: BorderRadius.circular(4),
            border: Border.all(color: panelBorderColor),
          ),
          textStyle: const TextStyle(fontSize: 10, color: Colors.white),
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
          waitDuration: const Duration(milliseconds: 500),
        ),
        tabBarTheme: TabBarThemeData(
          labelColor: goldColor,
          unselectedLabelColor: mutedColor,
          indicatorColor: goldColor,
          indicatorSize: TabBarIndicatorSize.label,
          labelStyle: const TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w600,
          ),
          unselectedLabelStyle: const TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.normal,
          ),
          dividerColor: Colors.transparent,
        ),
      ),
      home: const StudioShell(),
    );
  }
}

/// Application shell with top menu bar and workspace layout
class StudioShell extends StatefulWidget {
  const StudioShell({super.key});

  @override
  State<StudioShell> createState() => _StudioShellState();
}

class _StudioShellState extends State<StudioShell> {
  // Active workspace/module (kept for Brain hub compatibility)
  WorkspaceModule _activeModule = WorkspaceModule.editor;

  // Project state
  final String _projectName = 'Untitled Project';
  final bool _projectDirty = false;

  // Unified workspace: which side panel is open (null = collapsed)
  // Left panels: media, story, characters, audio, vfx, blender
  // Right panels: movieBrain, scenes, makeFilm
  WorkspaceModule? _leftPanel = WorkspaceModule.media;
  WorkspaceModule? _rightPanel;



  @override
  void initState() {
    super.initState();
    MovieBrainHub.instance.openMakeFilmScreen =
        () => setState(() { _rightPanel = WorkspaceModule.makeFilm; _activeModule = WorkspaceModule.makeFilm; });
  }

  @override
  Widget build(BuildContext context) {
    // Dashboard is separate (rule: don't redesign dashboard)
    if (_activeModule == WorkspaceModule.dashboard) {
      return Scaffold(
        backgroundColor: backgroundColor,
        body: Column(
          children: [
            _buildTopMenuBar(),
            _buildKaggleBanner(),
            const Expanded(child: DashboardWorkspace()),
            _buildStatusBar(),
          ],
        ),
      );
    }
    return Scaffold(
      backgroundColor: backgroundColor,
      body: Column(
        children: [
          _buildTopMenuBar(),
          _buildKaggleBanner(),
          Expanded(child: _buildUnifiedWorkspace()),
          _buildStatusBar(),
        ],
      ),
    );
  }

  // ── Unified single-screen workspace ───────────────────────────────────────
  Widget _buildUnifiedWorkspace() {
    return Row(
      children: [
        // Left icon rail
        _buildLeftIconRail(),
        // Left panel (collapsible)
        if (_leftPanel != null) _buildLeftPanelContent(_leftPanel!),
        // Center: editor always visible
        Expanded(child: _buildEditorCenter()),
        // Right panel (collapsible)
        if (_rightPanel != null) _buildRightPanelContent(_rightPanel!),
        // Right icon rail
        _buildRightIconRail(),
      ],
    );
  }

  // ── Left icon rail ────────────────────────────────────────────────────────
  static const _leftPanels = [
    (WorkspaceModule.media,      'Media',      Icons.perm_media_outlined),
    (WorkspaceModule.story,      'Story',      Icons.description_outlined),
    (WorkspaceModule.characters, 'Characters', Icons.people_alt_outlined),
    (WorkspaceModule.audio,      'Audio',      Icons.graphic_eq),
    (WorkspaceModule.vfx,        'VFX',        Icons.auto_fix_high),
    (WorkspaceModule.blender,    'Blender',    Icons.view_in_ar_outlined),
  ];

  static const _rightPanels = [
    (WorkspaceModule.movieBrain, 'Brain',     Icons.psychology_outlined),
    (WorkspaceModule.scenes,     'Scenes',    Icons.view_module_outlined),
    (WorkspaceModule.makeFilm,   'Make Film', Icons.movie_creation_outlined),
  ];

  Widget _buildLeftIconRail() {
    return Container(
      width: 42,
      decoration: const BoxDecoration(
        color: panelColor,
        border: Border(right: BorderSide(color: panelBorderColor)),
      ),
      child: Column(
        children: [
          const SizedBox(height: 4),
          for (final (mod, label, icon) in _leftPanels)
            _buildRailIcon(mod, label, icon, isLeft: true),
          const Spacer(),
        ],
      ),
    );
  }

  Widget _buildRightIconRail() {
    return Container(
      width: 42,
      decoration: const BoxDecoration(
        color: panelColor,
        border: Border(left: BorderSide(color: panelBorderColor)),
      ),
      child: Column(
        children: [
          const SizedBox(height: 4),
          for (final (mod, label, icon) in _rightPanels)
            _buildRailIcon(mod, label, icon, isLeft: false),
          const Spacer(),
        ],
      ),
    );
  }

  Widget _buildRailIcon(
      WorkspaceModule mod, String label, IconData icon, {required bool isLeft}) {
    final active = isLeft ? (_leftPanel == mod) : (_rightPanel == mod);
    return Tooltip(
      message: label,
      preferBelow: false,
      child: InkWell(
        onTap: () => setState(() {
          if (isLeft) {
            _leftPanel = active ? null : mod;
          } else {
            _rightPanel = active ? null : mod;
          }
          _activeModule = mod;
          MovieBrainHub.instance.setWorkspace(mod.name);
        }),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          width: 42,
          height: 42,
          decoration: BoxDecoration(
            color: active ? goldColor.withValues(alpha: 0.15) : Colors.transparent,
            border: active
                ? Border(
                    left: isLeft
                        ? const BorderSide(color: goldColor, width: 2)
                        : BorderSide.none,
                    right: isLeft
                        ? BorderSide.none
                        : const BorderSide(color: goldColor, width: 2),
                  )
                : null,
          ),
          child: Icon(
            icon,
            size: 18,
            color: active ? goldColor : Colors.white38,
          ),
        ),
      ),
    );
  }

  // ── Left panel content (280 px wide) ─────────────────────────────────────
  Widget _buildLeftPanelContent(WorkspaceModule mod) {
    return Container(
      width: 280,
      decoration: const BoxDecoration(
        color: panelColor,
        border: Border(right: BorderSide(color: panelBorderColor)),
      ),
      child: Column(
        children: [
          _buildPanelHeader(mod, isLeft: true),
          Expanded(child: _buildPanelBody(mod)),
        ],
      ),
    );
  }

  // ── Right panel content (320 px wide) ────────────────────────────────────
  Widget _buildRightPanelContent(WorkspaceModule mod) {
    return Container(
      width: 320,
      decoration: const BoxDecoration(
        color: panelColor,
        border: Border(left: BorderSide(color: panelBorderColor)),
      ),
      child: Column(
        children: [
          _buildPanelHeader(mod, isLeft: false),
          Expanded(child: _buildPanelBody(mod)),
        ],
      ),
    );
  }

  Widget _buildPanelHeader(WorkspaceModule mod, {required bool isLeft}) {
    final allPanels = isLeft ? _leftPanels : _rightPanels;
    final label = allPanels
        .firstWhere((e) => e.$1 == mod, orElse: () => (mod, mod.name, Icons.circle))
        .$2;
    return Container(
      height: 32,
      padding: const EdgeInsets.symmetric(horizontal: 8),
      decoration: const BoxDecoration(
        color: backgroundColor,
        border: Border(bottom: BorderSide(color: panelBorderColor)),
      ),
      child: Row(
        children: [
          Text(
            label.toUpperCase(),
            style: const TextStyle(
              fontSize: 10,
              fontWeight: FontWeight.bold,
              letterSpacing: 1.2,
              color: goldColor,
            ),
          ),
          const Spacer(),
          InkWell(
            onTap: () => setState(() {
              if (isLeft) _leftPanel = null; else _rightPanel = null;
            }),
            child: const Icon(Icons.close, size: 14, color: Colors.white38),
          ),
        ],
      ),
    );
  }

  Widget _buildPanelBody(WorkspaceModule mod) {
    switch (mod) {
      case WorkspaceModule.media:
        return const MediaLibraryPanel();
      case WorkspaceModule.story:
        return StoryWriterPanel(onStoryGenerated: _onStoryGenerated);
      case WorkspaceModule.characters:
        return CharacterStudioPanel(onCharacterSaved: _onCharacterSaved);
      case WorkspaceModule.audio:
        return const AudioStudioPanel();
      case WorkspaceModule.vfx:
        return const VfxWorkspace();
      case WorkspaceModule.blender:
        return const BlenderWorkspace();
      case WorkspaceModule.movieBrain:
        return MovieBrainPanelBody(hub: MovieBrainHub.instance);
      case WorkspaceModule.scenes:
        return const SceneDirectorPanel();
      case WorkspaceModule.makeFilm:
        final nav = MakeFilmNav(
          goToStory: () => setState(() => _leftPanel = WorkspaceModule.story),
          goToCharacters: () => setState(() => _leftPanel = WorkspaceModule.characters),
          goToScenes: () => setState(() => _rightPanel = WorkspaceModule.scenes),
          goToMovieBrain: () => setState(() => _rightPanel = WorkspaceModule.movieBrain),
          goToEditor: () {},
          goToMedia: () => setState(() => _leftPanel = WorkspaceModule.media),
          onKaggleStateChange: MovieBrainHub.instance.kaggleStateCallback,
        );
        return ValueListenableBuilder<Object?>(
          valueListenable: MovieBrainHub.instance.makeFilmStatusNotifier,
          builder: (ctx, v, _) => MakeFilmScreen(
            nav: nav,
            status: v is MakeFilmStatus ? v : MakeFilmStatus.empty,
          ),
        );
      default:
        return const SizedBox.shrink();
    }
  }

  // ── Center: always the editor ─────────────────────────────────────────────
  Widget _buildEditorCenter() {
    return MediaLibraryScreen(
      workspaceMode: MediaLibraryWorkspaceMode.editor,
      onBackToDashboard: () => setState(() => _activeModule = WorkspaceModule.dashboard),
    );
  }

  // ── Global Kaggle render status banner ────────────────────────────────────
  Widget _buildKaggleBanner() {
    return ListenableBuilder(
      listenable: MovieBrainHub.instance,
      builder: (context, _) {
        final ref = MovieBrainHub.instance.kaggleKernelRef;
        final status = MovieBrainHub.instance.kaggleRenderStatus;
        if (ref == null || status == null) return const SizedBox.shrink();
        if (status == 'imported') return const SizedBox.shrink();

        final (Color bg, Color fg, IconData icon, String label) = switch (status) {
          'queued'   => (const Color(0xFF1A1A2E), const Color(0xFFB0B0CC), Icons.hourglass_top_rounded,       'Kaggle: queued — waiting for GPU…'),
          'running'  => (const Color(0xFF0A1A0A), const Color(0xFF66BB6A), Icons.sync_rounded,                'Kaggle: rendering…'),
          'complete' => (const Color(0xFF0A1A0A), const Color(0xFF66BB6A), Icons.check_circle_outline_rounded,'Kaggle: render done — importing clips…'),
          'fetching' => (const Color(0xFF0A1A0A), const Color(0xFF66BB6A), Icons.download_rounded,            'Kaggle: downloading clips…'),
          'error'    => (const Color(0xFF1A0A0A), const Color(0xFFEF5350), Icons.error_outline_rounded,       'Kaggle: render error'),
          _          => (const Color(0xFF1A1A2E), const Color(0xFFB0B0CC), Icons.cloud_outlined,              'Kaggle: $status'),
        };

        return Material(
          color: bg,
          child: InkWell(
            onTap: () => _switchModule(WorkspaceModule.makeFilm),
            child: Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
              decoration: BoxDecoration(
                border: Border(bottom: BorderSide(color: fg.withValues(alpha: 0.3))),
              ),
              child: Row(
                children: [
                  if (status == 'running' || status == 'fetching')
                    SizedBox(
                      width: 12, height: 12,
                      child: CircularProgressIndicator(
                        strokeWidth: 1.5, color: fg,
                      ),
                    )
                  else
                    Icon(icon, size: 13, color: fg),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(label,
                      style: TextStyle(fontSize: 11, color: fg),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  Text(
                    ref.split('/').last,
                    style: TextStyle(fontSize: 10, color: fg.withValues(alpha: 0.6)),
                  ),
                  const SizedBox(width: 6),
                  Text(
                    'Tap to open Make Film →',
                    style: TextStyle(fontSize: 10, color: fg.withValues(alpha: 0.5)),
                  ),
                  const SizedBox(width: 6),
                  InkWell(
                    onTap: MovieBrainHub.instance.clearKaggleStatus,
                    child: Icon(Icons.close, size: 13, color: fg.withValues(alpha: 0.6)),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildTopMenuBar() {
    return Container(
      height: 30,
      color: panelColor,
      child: Row(
        children: [
          // App Icon
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8),
            child: Row(
              children: [
                const Icon(
                  Icons.movie_filter_rounded,
                  color: goldColor,
                  size: 18,
                ),
                const SizedBox(width: 6),
                const Text(
                  'MOVIE STUDIO',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.bold,
                    letterSpacing: 1.2,
                    color: Colors.white,
                  ),
                ),
              ],
            ),
          ),
          // Menu Bar
          Expanded(
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  _buildMenuButton('Dashboard', [
                    _buildMenuItem(
                      'Project Overview',
                      Icons.dashboard,
                      onTap: () => _switchModule(WorkspaceModule.dashboard),
                    ),
                  ]),
                  _buildMenuButton('File', [
                    _buildMenuItem(
                      'New Project',
                      Icons.add,
                      shortcut: 'Ctrl+N',
                      onTap: _newProject,
                    ),
                    _buildMenuItem(
                      'Open Project...',
                      Icons.folder_open,
                      shortcut: 'Ctrl+O',
                      onTap: _openProject,
                    ),
                    const _MenuDivider(),
                    _buildMenuItem(
                      'Save Project',
                      Icons.save,
                      shortcut: 'Ctrl+S',
                      onTap: _saveProject,
                    ),
                    _buildMenuItem(
                      'Save Project As...',
                      Icons.save_as,
                      shortcut: 'Ctrl+Shift+S',
                      onTap: _saveProjectAs,
                    ),
                    const _MenuDivider(),
                    _buildMenuItem(
                      'Import Media...',
                      Icons.upload_file,
                      shortcut: 'Ctrl+I',
                      onTap: _importMedia,
                    ),
                    const _MenuDivider(),
                    _buildMenuItem('Exit', Icons.exit_to_app, onTap: () {}),
                  ]),
                  _buildMenuButton('Edit', [
                    _buildMenuItem(
                      'Undo',
                      Icons.undo,
                      shortcut: 'Ctrl+Z',
                      onTap: _undo,
                    ),
                    _buildMenuItem(
                      'Redo',
                      Icons.redo,
                      shortcut: 'Ctrl+Y',
                      onTap: _redo,
                    ),
                    const _MenuDivider(),
                    _buildMenuItem(
                      'Cut',
                      Icons.content_cut,
                      shortcut: 'Ctrl+X',
                      onTap: _cut,
                    ),
                    _buildMenuItem(
                      'Copy',
                      Icons.content_copy,
                      shortcut: 'Ctrl+C',
                      onTap: _copy,
                    ),
                    _buildMenuItem(
                      'Paste',
                      Icons.content_paste,
                      shortcut: 'Ctrl+V',
                      onTap: _paste,
                    ),
                    const _MenuDivider(),
                    _buildMenuItem(
                      'Select All',
                      Icons.select_all,
                      shortcut: 'Ctrl+A',
                      onTap: _selectAll,
                    ),
                    _buildMenuItem(
                      'Delete',
                      Icons.delete,
                      shortcut: 'Del',
                      onTap: _delete,
                    ),
                  ]),
                  _buildMenuButton('Project', [
                    _buildMenuItem(
                      'Project Settings',
                      Icons.settings,
                      onTap: _projectSettings,
                    ),
                    _buildMenuItem(
                      'Render Settings',
                      Icons.high_quality,
                      onTap: _renderSettings,
                    ),
                    const _MenuDivider(),
                    _buildMenuItem(
                      'Export Movie',
                      Icons.arrow_downward,
                      shortcut: 'Ctrl+E',
                      onTap: _exportMovie,
                    ),
                    _buildMenuItem(
                      'Export Audio Only',
                      Icons.audiotrack,
                      onTap: _exportAudio,
                    ),
                  ]),
                  _buildMenuButton('Media', [
                    _buildMenuItem(
                      'Import Video',
                      Icons.video_library,
                      shortcut: 'Ctrl+I',
                      onTap: _importMedia,
                    ),
                    _buildMenuItem(
                      'Import Audio',
                      Icons.audio_file,
                      onTap: _importAudio,
                    ),
                    _buildMenuItem(
                      'Import Images',
                      Icons.image,
                      onTap: _importImages,
                    ),
                    const _MenuDivider(),
                    _buildMenuItem(
                      'Media Pool',
                      Icons.grid_view,
                      onTap: () => _switchModule(WorkspaceModule.media),
                    ),
                    _buildMenuItem(
                      'Proxies',
                      Icons.low_priority,
                      onTap: _manageProxies,
                    ),
                  ]),
                  _buildMenuButton('Story', [
                    _buildMenuItem(
                      'Story Writer',
                      Icons.auto_awesome,
                      onTap: () => _switchModule(WorkspaceModule.story),
                    ),
                    _buildMenuItem(
                      'Script Editor',
                      Icons.description,
                      onTap: _openScriptEditor,
                    ),
                    _buildMenuItem(
                      'Shot List',
                      Icons.list_alt,
                      onTap: _openShotList,
                    ),
                  ]),
                  _buildMenuButton('Characters', [
                    _buildMenuItem(
                      'Character Studio',
                      Icons.people_alt,
                      onTap: () => _switchModule(WorkspaceModule.characters),
                    ),
                    _buildMenuItem(
                      'Cast List',
                      Icons.group,
                      onTap: _openCastList,
                    ),
                  ]),
                  _buildMenuButton('Scenes', [
                    _buildMenuItem(
                      'Scene Director',
                      Icons.movie_creation,
                      onTap: () => _switchModule(WorkspaceModule.scenes),
                    ),
                    _buildMenuItem(
                      'Storyboard',
                      Icons.view_column,
                      onTap: _openStoryboard,
                    ),
                  ]),
                  _buildMenuButton('Editor', [
                    _buildMenuItem(
                      'Movie Editor',
                      Icons.video_library,
                      onTap: () => _switchModule(WorkspaceModule.editor),
                    ),
                    _buildMenuItem(
                      'Timeline',
                      Icons.timeline,
                      onTap: _focusTimeline,
                    ),
                    _buildMenuItem(
                      'Preview Monitor',
                      Icons.preview,
                      onTap: _focusPreview,
                    ),
                    const _MenuDivider(),
                    _buildMenuItem(
                      'Trim Mode',
                      Icons.crop,
                      shortcut: 'T',
                      onTap: _trimMode,
                    ),
                    _buildMenuItem(
                      'Blade Tool',
                      Icons.cut,
                      shortcut: 'B',
                      onTap: _bladeTool,
                    ),
                    _buildMenuItem(
                      'Selection Tool',
                      Icons.mouse,
                      shortcut: 'V',
                      onTap: _selectionTool,
                    ),
                  ]),
                  _buildMenuButton('Audio', [
                    _buildMenuItem(
                      'Audio Studio',
                      Icons.graphic_eq,
                      onTap: () => _switchModule(WorkspaceModule.audio),
                    ),
                    _buildMenuItem('Mixer', Icons.tune, onTap: _openMixer),
                    _buildMenuItem(
                      'Voiceover',
                      Icons.mic,
                      onTap: _openVoiceover,
                    ),
                  ]),
                  _buildMenuButton('Effects', [
                    _buildMenuItem(
                      'Transitions',
                      Icons.swap_horiz,
                      onTap: _openTransitions,
                    ),
                    _buildMenuItem(
                      'Color Grading',
                      Icons.color_lens,
                      onTap: _openColorGrading,
                    ),
                    _buildMenuItem(
                      'Titles & Graphics',
                      Icons.title,
                      onTap: _openTitles,
                    ),
                  ]),
                  _buildMenuButton('Movie Brain', [
                    _buildMenuItem(
                      'Show Movie Brain',
                      Icons.psychology,
                      shortcut: 'Ctrl+M',
                      onTap: _toggleMovieBrain,
                    ),
                    _buildMenuItem(
                      'Auto Edit',
                      Icons.auto_awesome,
                      onTap: _autoEdit,
                    ),
                    _buildMenuItem(
                      'Analyze Media',
                      Icons.analytics,
                      onTap: _analyzeMedia,
                    ),
                  ]),
                  _buildMenuButton('View', [
                    _buildMenuItem(
                      'Toggle Left Panel',
                      Icons.menu,
                      shortcut: 'Ctrl+1',
                      onTap: _toggleLeftPanel,
                    ),
                    _buildMenuItem(
                      'Toggle Right Panel',
                      Icons.menu_open,
                      shortcut: 'Ctrl+2',
                      onTap: _toggleRightPanel,
                    ),
                    _buildMenuItem(
                      'Toggle Timeline',
                      Icons.timeline,
                      shortcut: 'Ctrl+3',
                      onTap: _toggleTimeline,
                    ),
                    const _MenuDivider(),
                    _buildMenuItem(
                      'Zoom In',
                      Icons.zoom_in,
                      shortcut: '=',
                      onTap: _zoomIn,
                    ),
                    _buildMenuItem(
                      'Zoom Out',
                      Icons.zoom_out,
                      shortcut: '-',
                      onTap: _zoomOut,
                    ),
                    _buildMenuItem(
                      'Fit to Window',
                      Icons.fit_screen,
                      shortcut: '0',
                      onTap: _fitToWindow,
                    ),
                    const _MenuDivider(),
                    _buildMenuItem(
                      'Full Screen',
                      Icons.fullscreen,
                      shortcut: 'F11',
                      onTap: _toggleFullscreen,
                    ),
                  ]),
                  _buildMenuButton('Help', [
                    _buildMenuItem(
                      'Documentation',
                      Icons.help_outline,
                      onTap: _openDocs,
                    ),
                    _buildMenuItem(
                      'Keyboard Shortcuts',
                      Icons.keyboard,
                      shortcut: 'Ctrl+/',
                      onTap: _openShortcuts,
                    ),
                    _buildMenuItem(
                      'About',
                      Icons.info_outline,
                      onTap: _showAbout,
                    ),
                  ]),
                ],
              ),
            ),
          ),
          // Project name and dirty indicator
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Row(
              children: [
                Icon(Icons.movie, size: 16, color: mutedColor),
                const SizedBox(width: 6),
                Text(
                  _projectName,
                  style: const TextStyle(
                    fontSize: 11,
                    color: Colors.white,
                    fontWeight: FontWeight.w500,
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
                if (_projectDirty)
                  Padding(
                    padding: const EdgeInsets.only(left: 6),
                    child: Container(
                      width: 8,
                      height: 8,
                      decoration: const BoxDecoration(
                        color: goldColor,
                        shape: BoxShape.circle,
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildMenuButton(String label, List<Widget> items) {
    return PopupMenuButton<String>(
      padding: EdgeInsets.zero,
      offset: const Offset(0, 30),
      tooltip: label,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12),
        height: 30,
        alignment: Alignment.center,
        child: Text(
          label,
          style: const TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w500,
            color: Colors.white,
          ),
        ),
      ),
      itemBuilder: (context) =>
          items.whereType<PopupMenuEntry<String>>().map((e) => e).toList(),
      onSelected: (value) {},
    );
  }

  Widget _buildMenuItem(
    String label,
    IconData icon, {
    String? shortcut,
    VoidCallback? onTap,
  }) {
    return PopupMenuItem<String>(
      value: label,
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(4),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
          child: Row(
            children: [
              Icon(icon, size: 16, color: Colors.white70),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  label,
                  style: const TextStyle(fontSize: 11, color: Colors.white),
                ),
              ),
              if (shortcut != null)
                Text(
                  shortcut,
                  style: const TextStyle(fontSize: 10, color: mutedColor),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildStatusBar() {
    return Container(
      height: 26,
      decoration: const BoxDecoration(
        color: panelColor,
        border: Border(top: BorderSide(color: panelBorderColor)),
      ),
      child: Row(
        children: [
          // Left status items
          Expanded(
            child: Row(
              children: [
                _buildStatusItem('Ready'),
                _buildStatusItem('|'),
                _buildStatusItem(_moduleStatusLabel(_activeModule)),
              ],
            ),
          ),
          _buildStatusItem(_projectName),
        ],
      ),
    );
  }

  String _moduleStatusLabel(WorkspaceModule module) => switch (module) {
    WorkspaceModule.dashboard => 'Project overview',
    WorkspaceModule.editor => 'Movie Editor',
    WorkspaceModule.media => 'Media Library',
    WorkspaceModule.story => 'Story Writer',
    WorkspaceModule.characters => 'Character Studio',
    WorkspaceModule.scenes => 'Scene Director',
    WorkspaceModule.audio => 'Audio Studio',
    WorkspaceModule.movieBrain => 'Movie Brain',
    WorkspaceModule.blender => 'Blender 3D',
    WorkspaceModule.vfx => 'VFX and CGI',
    WorkspaceModule.makeFilm => 'Make Film',
  };

  Widget _buildStatusItem(String text) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 10),
      child: Text(
        text,
        style: const TextStyle(fontSize: 10, color: mutedColor),
      ),
    );
  }

  // Module switching
  void _switchModule(WorkspaceModule module) {
    setState(() {
      _activeModule = module;
      // Dashboard: special case
      if (module == WorkspaceModule.dashboard) return;
      // Editor: just close any special panels
      if (module == WorkspaceModule.editor) return;
      // Left panels
      const leftMods = [
        WorkspaceModule.media, WorkspaceModule.story,
        WorkspaceModule.characters, WorkspaceModule.audio,
        WorkspaceModule.vfx, WorkspaceModule.blender,
      ];
      if (leftMods.contains(module)) {
        _leftPanel = module;
        return;
      }
      // Right panels
      _rightPanel = module;
    });
    MovieBrainHub.instance.setWorkspace(module.name);
  }

  Future<void> _onStoryGenerated(String story, String? storyId) async {
    final store = movieBrainProjectStore();
    try {
      final context = await store.load();
      await store.save(context.copyWith(currentStory: story, storyId: storyId));
    } on Object {
      // Shared production context is best-effort; Story Writer remains usable.
    }
  }

  Future<void> _onCharacterSaved(CharacterProfile profile) async {
    final store = movieBrainProjectStore();
    try {
      final context = await store.load();
      await store.save(
        context.copyWith(
          characters: [
            ...context.characters.where((item) => item.id != profile.id),
            CharacterProfileSnapshot(
              id: profile.id,
              name: profile.name,
              storyRole: profile.storyRole,
              visualDescription: profile.visualDescription,
            ),
          ],
        ),
      );
    } on Object {
      // Character persistence remains authoritative in CharacterRepository.
    }
  }

  // Menu actions
  void _newProject() {
    MovieBrainHub.instance.newProjectCallback?.call();
  }

  void _openProject() {
    // Switch to editor first, then trigger the open dialog there.
    _switchModule(WorkspaceModule.editor);
    // Give the editor a frame to mount, then open the dialog.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      MovieBrainHub.instance.openProjectDialog?.call();
    });
  }

  void _saveProject() {
    MovieBrainHub.instance.saveProjectCallback?.call(saveAs: false);
  }

  void _saveProjectAs() {
    MovieBrainHub.instance.saveProjectCallback?.call(saveAs: true);
  }
  void _importMedia() {
    _switchModule(WorkspaceModule.media);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      MovieBrainHub.instance.importMediaCallback?.call();
    });
  }

  void _importAudio() {
    _switchModule(WorkspaceModule.audio);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      MovieBrainHub.instance.importAudioCallback?.call();
    });
  }

  void _importImages() {
    _switchModule(WorkspaceModule.media);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      MovieBrainHub.instance.importMediaCallback?.call();
    });
  }
  void _manageProxies() {}
  void _projectSettings() {}
  void _renderSettings() {}
  void _exportMovie() {
    _switchModule(WorkspaceModule.editor);
  }

  void _exportAudio() {
    _switchModule(WorkspaceModule.audio);
  }
  void _openScriptEditor() { _switchModule(WorkspaceModule.story); }
  void _openShotList() { _switchModule(WorkspaceModule.makeFilm); }
  void _openCastList() { _switchModule(WorkspaceModule.characters); }
  void _openStoryboard() { _switchModule(WorkspaceModule.makeFilm); }
  void _focusTimeline() {}
  void _focusPreview() {}
  void _trimMode() {}
  void _bladeTool() {}
  void _selectionTool() {}
  void _openMixer() { _switchModule(WorkspaceModule.audio); }
  void _openVoiceover() { _switchModule(WorkspaceModule.audio); }
  void _openTransitions() { _switchModule(WorkspaceModule.editor); }
  void _openColorGrading() { _switchModule(WorkspaceModule.editor); }
  void _openTitles() { _switchModule(WorkspaceModule.editor); }
  void _toggleMovieBrain() => _switchModule(WorkspaceModule.movieBrain);
  void _autoEdit() {}
  void _analyzeMedia() {}
  void _toggleLeftPanel() => setState(() {
    if (_leftPanel != null) {
      _leftPanel = null;
    } else {
      _leftPanel = WorkspaceModule.media;
    }
  });
  void _toggleRightPanel() => setState(() {
    if (_rightPanel != null) {
      _rightPanel = null;
    } else {
      _rightPanel = WorkspaceModule.movieBrain;
    }
  });
  void _toggleTimeline() {}
  void _zoomIn() {}
  void _zoomOut() {}
  void _fitToWindow() {}
  void _toggleFullscreen() {}
  void _openDocs() {
    ScaffoldMessenger.maybeOf(context)?.showSnackBar(
      const SnackBar(content: Text('Docs coming soon — check the GitHub README.'), duration: Duration(seconds: 3)),
    );
  }
  void _openShortcuts() {
    showDialog<void>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('Keyboard shortcuts'),
        content: const SingleChildScrollView(
          child: SelectableText(
            'Ctrl+Z  — Undo\n'
            'Ctrl+Y  — Redo\n'
            'Ctrl+S  — Save project\n'
            'Space   — Play/pause preview\n'
            'Delete  — Remove selected clip\n'
            'Ctrl+N  — New project\n'
            'Ctrl+O  — Open project',
          ),
        ),
        actions: [TextButton(onPressed: () => Navigator.pop(context), child: const Text('Close'))],
      ),
    );
  }
  void _showAbout() {
    showAboutDialog(
      context: context,
      applicationName: 'AI Movie Studio',
      applicationVersion: '1.0.0-beta',
      applicationLegalese: '© 2026 Karthik\nPowered by Flutter, FFmpeg, Ollama, whisper.cpp\nEdge TTS — TEST only, unofficial API',
      children: const [
        SizedBox(height: 8),
        Text('Free AI-powered movie making. No paid services required (except optional Kaggle GPU for video generation).',
          style: TextStyle(fontSize: 12)),
      ],
    );
  }
  void _undo() {}
  void _redo() {}
  void _cut() {}
  void _copy() {}
  void _paste() {}
  void _selectAll() {}
  void _delete() {}
}

enum WorkspaceModule {
  dashboard,
  editor,
  media,
  story,
  characters,
  scenes,
  audio,
  movieBrain,
  blender,
  vfx,
  makeFilm,
}

class DashboardWorkspace extends StatefulWidget {
  const DashboardWorkspace({super.key});

  @override
  State<DashboardWorkspace> createState() => _DashboardWorkspaceState();
}

class _DashboardWorkspaceState extends State<DashboardWorkspace> {
  bool _loadingProjects = true;
  List<Map<String, dynamic>> _projects = const [];
  MovieBrainProjectContext _context = const MovieBrainProjectContext();

  @override
  void initState() {
    super.initState();
    _loadDashboard();
  }

  Future<void> _loadDashboard() async {
    try {
      final context = await movieBrainProjectStore().load();
      final response = await http
          .get(ApiConfig.projectCollectionUri)
          .timeout(const Duration(seconds: 8));
      if (!mounted) return;
      var projects = <Map<String, dynamic>>[];
      if (response.statusCode == 200) {
        final decoded = jsonDecode(response.body);
        if (decoded is List) {
          projects = decoded
              .whereType<Map>()
              .map((item) => Map<String, dynamic>.from(item))
              .take(6)
              .toList();
        }
      }
      setState(() {
        _context = context;
        _projects = projects;
        _loadingProjects = false;
      });
    } on Object {
      if (mounted) setState(() => _loadingProjects = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: backgroundColor,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final compact = constraints.maxWidth < 700;
          return Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (!compact)
                SizedBox(
                  width: 252,
                  child: ColoredBox(
                    color: panelColor,
                    child: ListView(
                      padding: const EdgeInsets.all(12),
                      children: [
                        const Text(
                          'WORKFLOW',
                          style: TextStyle(
                            color: goldColor,
                            fontSize: 10,
                            fontWeight: FontWeight.bold,
                            letterSpacing: 1.2,
                          ),
                        ),
                        const SizedBox(height: 10),
                        _DashboardAction(
                          icon: Icons.description_outlined,
                          title: 'Write story',
                          subtitle: 'Develop the screenplay',
                          onTap: () => _StudioScope.switchTo(
                            context,
                            WorkspaceModule.story,
                          ),
                        ),
                        _DashboardAction(
                          icon: Icons.people_alt_outlined,
                          title: 'Build characters',
                          subtitle: 'Create cast profiles',
                          onTap: () => _StudioScope.switchTo(
                            context,
                            WorkspaceModule.characters,
                          ),
                        ),
                        _DashboardAction(
                          icon: Icons.video_library_outlined,
                          title: 'Edit movie',
                          subtitle: 'Preview, timeline and export',
                          onTap: () => _StudioScope.switchTo(
                            context,
                            WorkspaceModule.editor,
                          ),
                        ),
                        _DashboardAction(
                          icon: Icons.psychology_outlined,
                          title: 'Movie Brain',
                          subtitle: 'Interpret filmmaking commands',
                          onTap: () => _StudioScope.switchTo(
                            context,
                            WorkspaceModule.movieBrain,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              if (!compact) const VerticalDivider(width: 1),
              Expanded(
                child: ListView(
                  padding: const EdgeInsets.all(20),
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                _context.projectName ?? 'Untitled Project',
                                style: const TextStyle(
                                  fontSize: 18,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                '${_context.characters.length} cast · ${_context.scenes.length} scenes · ${_context.shotList.length} shots',
                                style: const TextStyle(
                                  fontSize: 11,
                                  color: mutedColor,
                                ),
                              ),
                            ],
                          ),
                        ),
                        FilledButton.icon(
                          onPressed: () => _StudioScope.switchTo(
                            context,
                            WorkspaceModule.editor,
                          ),
                          icon: const Icon(Icons.play_arrow, size: 16),
                          label: const Text('Continue'),
                        ),
                      ],
                    ),
                    const SizedBox(height: 18),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        _DashboardTile(
                          icon: Icons.movie_outlined,
                          title: 'Movie Editor',
                          detail: 'Sequence, preview and export',
                          onTap: () => _StudioScope.switchTo(
                            context,
                            WorkspaceModule.editor,
                          ),
                        ),
                        _DashboardTile(
                          icon: Icons.perm_media_outlined,
                          title: 'Media Library',
                          detail: 'Import and organize assets',
                          onTap: () => _StudioScope.switchTo(
                            context,
                            WorkspaceModule.media,
                          ),
                        ),
                        _DashboardTile(
                          icon: Icons.description_outlined,
                          title: 'Story',
                          detail: 'Write and develop the story',
                          onTap: () => _StudioScope.switchTo(
                            context,
                            WorkspaceModule.story,
                          ),
                        ),
                        _DashboardTile(
                          icon: Icons.graphic_eq,
                          title: 'Audio',
                          detail: 'Music and sound workspace',
                          onTap: () => _StudioScope.switchTo(
                            context,
                            WorkspaceModule.audio,
                          ),
                        ),
                        _DashboardTile(
                          icon: Icons.view_module_outlined,
                          title: 'Scene Director',
                          detail: 'Breakdowns, locations and continuity',
                          onTap: () => _StudioScope.switchTo(
                            context,
                            WorkspaceModule.scenes,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 18),
                    const Text(
                      'RECENT SAVED PROJECTS',
                      style: TextStyle(
                        color: goldColor,
                        fontSize: 10,
                        fontWeight: FontWeight.bold,
                        letterSpacing: 1.1,
                      ),
                    ),
                    const SizedBox(height: 8),
                    if (_loadingProjects)
                      const LinearProgressIndicator()
                    else if (_projects.isEmpty)
                      const Text(
                        'No saved projects yet.',
                        style: TextStyle(fontSize: 11, color: mutedColor),
                      )
                    else
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          for (final project in _projects)
                            SizedBox(
                              width: 240,
                              child: OutlinedButton(
                                onPressed: () => _StudioScope.switchTo(
                                  context,
                                  WorkspaceModule.editor,
                                ),
                                child: Align(
                                  alignment: Alignment.centerLeft,
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Text(
                                        project['name'] as String? ??
                                            'Untitled Project',
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                      Text(
                                        '${project['clip_count'] ?? 0} clips',
                                        style: const TextStyle(
                                          fontSize: 9,
                                          color: mutedColor,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                        ],
                      ),
                  ],
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _StudioScope extends InheritedWidget {
  const _StudioScope({required this.onSwitch, required super.child});

  final ValueChanged<WorkspaceModule> onSwitch;

  static void switchTo(BuildContext context, WorkspaceModule module) {
    final scope = context.findAncestorStateOfType<_StudioShellState>();
    scope?._switchModule(module);
  }

  @override
  bool updateShouldNotify(covariant _StudioScope oldWidget) =>
      onSwitch != oldWidget.onSwitch;
}

class _DashboardAction extends StatelessWidget {
  const _DashboardAction({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(4),
        child: Container(
          height: 54,
          padding: const EdgeInsets.symmetric(horizontal: 8),
          decoration: BoxDecoration(
            border: Border.all(color: panelBorderColor),
            borderRadius: BorderRadius.circular(4),
          ),
          child: Row(
            children: [
              Icon(icon, size: 18, color: goldColor),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: const TextStyle(fontSize: 12),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    Text(
                      subtitle,
                      style: const TextStyle(fontSize: 10, color: mutedColor),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
              const Icon(Icons.chevron_right, size: 16, color: mutedColor),
            ],
          ),
        ),
      ),
    );
  }
}

class _DashboardTile extends StatelessWidget {
  const _DashboardTile({
    required this.icon,
    required this.title,
    required this.detail,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String detail;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 240,
      height: 76,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(6),
        child: Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: panelColor,
            borderRadius: BorderRadius.circular(6),
            border: Border.all(color: panelBorderColor),
          ),
          child: Row(
            children: [
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  color: goldColor.withValues(alpha: 0.10),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Icon(icon, size: 18, color: goldColor),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 3),
                    Text(
                      detail,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 10, color: mutedColor),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class BlenderWorkspace extends StatefulWidget {
  const BlenderWorkspace({super.key});

  @override
  State<BlenderWorkspace> createState() => _BlenderWorkspaceState();
}

class _BlenderWorkspaceState extends State<BlenderWorkspace> {
  final TextEditingController _projectPath = TextEditingController();
  final TextEditingController _outputPath = TextEditingController();
  final TextEditingController _startFrame = TextEditingController(text: '1');
  final TextEditingController _endFrame = TextEditingController(text: '1');
  bool _loading = true;
  bool _working = false;
  bool _available = false;
  bool _renderBusy = false;
  String _renderStatus = '';
  Timer? _renderTimer;
  String _message = 'Checking Blender...';
  String? _version;
  String? _detectedPath;

  @override
  void initState() {
    super.initState();
    _refresh();
  }

  @override
  void dispose() {
    _renderTimer?.cancel();
    _projectPath.dispose();
    _outputPath.dispose();
    _startFrame.dispose();
    _endFrame.dispose();
    super.dispose();
  }

  Future<void> _refresh() async {
    setState(() {
      _loading = true;
      _message = 'Checking Blender...';
    });
    try {
      final response = await http
          .get(ApiConfig.blenderStatusUri)
          .timeout(const Duration(seconds: 12));
      if (!mounted) return;
      final body = jsonDecode(response.body);
      if (response.statusCode == 200 && body is Map<String, dynamic>) {
        setState(() {
          _available = body['available'] == true;
          _message = body['message'] as String? ?? '';
          _version = body['version'] as String?;
          _detectedPath = body['path'] as String?;
        });
      } else {
        setState(() => _message = 'Could not read Blender status.');
      }
    } catch (_) {
      if (mounted) setState(() => _message = 'Backend is unreachable.');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _postLaunch(Uri uri, {Map<String, dynamic>? body}) async {
    setState(() => _working = true);
    try {
      final response = body == null
          ? await http.post(uri).timeout(const Duration(seconds: 15))
          : await http
                .post(
                  uri,
                  headers: const {'Content-Type': 'application/json'},
                  body: jsonEncode(body),
                )
                .timeout(const Duration(seconds: 15));
      if (!mounted) return;
      if (response.statusCode == 200) {
        setState(() => _message = 'Blender launch confirmed by the backend.');
      } else {
        final decoded = jsonDecode(response.body);
        setState(
          () => _message = decoded is Map
              ? (decoded['detail'] as String? ?? 'Blender could not start.')
              : 'Blender could not start.',
        );
      }
    } catch (_) {
      if (mounted) setState(() => _message = 'The launch request failed.');
    } finally {
      if (mounted) setState(() => _working = false);
    }
  }

  Future<void> _startRender() async {
    final project = _projectPath.text.trim();
    final output = _outputPath.text.trim();
    final start = int.tryParse(_startFrame.text.trim());
    final end = int.tryParse(_endFrame.text.trim());
    if (project.isEmpty || output.isEmpty || start == null || end == null) {
      setState(() => _renderStatus = 'Enter project, output and frame values.');
      return;
    }
    if (end < start) {
      setState(
        () => _renderStatus = 'End frame must be at least the start frame.',
      );
      return;
    }
    setState(() {
      _renderBusy = true;
      _renderStatus = 'Starting Blender render...';
    });
    try {
      final response = await http
          .post(
            ApiConfig.blenderRenderUri,
            headers: const {'Content-Type': 'application/json'},
            body: jsonEncode({
              'project_path': project,
              'output_directory': output,
              'start_frame': start,
              'end_frame': end,
            }),
          )
          .timeout(const Duration(seconds: 20));
      final body = jsonDecode(response.body);
      if (!mounted) return;
      if ((response.statusCode == 202) && body is Map<String, dynamic>) {
        final jobId = body['job_id'] as String?;
        setState(() {
          _renderStatus = 'Blender render queued.';
        });
        _renderTimer?.cancel();
        _renderTimer = Timer.periodic(
          const Duration(seconds: 2),
          (_) => _pollRender(jobId),
        );
      } else {
        setState(() {
          _renderBusy = false;
          _renderStatus = body is Map
              ? (body['detail'] as String? ?? 'Blender render failed.')
              : 'Blender render failed.';
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _renderBusy = false;
          _renderStatus = 'Could not start the Blender render.';
        });
      }
    }
  }

  Future<void> _pollRender(String? jobId) async {
    if (jobId == null || !mounted) return;
    try {
      final response = await http
          .get(ApiConfig.blenderRenderStatusUri(jobId))
          .timeout(const Duration(seconds: 8));
      if (!mounted) return;
      final body = jsonDecode(response.body);
      if (response.statusCode != 200 || body is! Map<String, dynamic>) return;
      final status = body['status'] as String? ?? 'queued';
      if (status == 'completed' || status == 'failed') {
        _renderTimer?.cancel();
        final rendered =
            (body['rendered_files'] as List?)?.whereType<String>().length ?? 0;
        setState(() {
          _renderBusy = false;
          _renderStatus = status == 'completed'
              ? 'Blender completed: $rendered PNG file(s).'
              : (body['error'] as String? ?? 'Blender render failed.');
        });
      } else {
        setState(() => _renderStatus = 'Blender render is running...');
      }
    } catch (_) {
      // Keep polling; transient status requests do not cancel a real render.
    }
  }

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        SizedBox(
          width: 250,
          child: ColoredBox(
            color: panelColor,
            child: ListView(
              padding: const EdgeInsets.all(12),
              children: [
                const Text(
                  'BLENDER 3D',
                  style: TextStyle(
                    color: goldColor,
                    fontSize: 10,
                    fontWeight: FontWeight.bold,
                    letterSpacing: 1.2,
                  ),
                ),
                const SizedBox(height: 12),
                FilledButton.icon(
                  onPressed: _loading || _working || !_available
                      ? null
                      : () => _postLaunch(ApiConfig.blenderLaunchUri),
                  icon: const Icon(Icons.play_arrow, size: 16),
                  label: const Text('Launch Blender'),
                ),
                const SizedBox(height: 8),
                OutlinedButton.icon(
                  onPressed: _loading ? null : _refresh,
                  icon: const Icon(Icons.refresh, size: 16),
                  label: const Text('Check installation'),
                ),
              ],
            ),
          ),
        ),
        const VerticalDivider(width: 1),
        Expanded(
          child: ListView(
            padding: const EdgeInsets.all(20),
            children: [
              Row(
                children: [
                  Icon(
                    _available ? Icons.check_circle_outline : Icons.block,
                    color: _available ? successColor : mutedColor,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      _available ? 'Blender available' : 'Blender unavailable',
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                _message,
                style: const TextStyle(color: mutedColor, fontSize: 11),
              ),
              if (_version != null) ...[
                const SizedBox(height: 8),
                Text(_version!, style: const TextStyle(fontSize: 11)),
              ],
              if (_detectedPath != null) ...[
                const SizedBox(height: 4),
                SelectableText(
                  _detectedPath!,
                  style: const TextStyle(fontSize: 10, color: mutedColor),
                ),
              ],
              const SizedBox(height: 18),
              TextField(
                controller: _projectPath,
                enabled: _available && !_working,
                decoration: const InputDecoration(
                  labelText: 'Absolute .blend project path',
                  hintText: r'D:\MovieStudio\Blender\scene.blend',
                ),
              ),
              const SizedBox(height: 8),
              OutlinedButton.icon(
                onPressed: _available && !_working
                    ? () => _postLaunch(
                        ApiConfig.blenderOpenUri,
                        body: {'path': _projectPath.text.trim()},
                      )
                    : null,
                icon: const Icon(Icons.folder_open, size: 16),
                label: const Text('Open Blender project'),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _outputPath,
                enabled: _available && !_renderBusy,
                decoration: const InputDecoration(
                  labelText: 'Absolute PNG output directory',
                  hintText: r'D:\MovieStudio\Renders\scene',
                ),
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _startFrame,
                      enabled: _available && !_renderBusy,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(
                        labelText: 'Start frame',
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: TextField(
                      controller: _endFrame,
                      enabled: _available && !_renderBusy,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(labelText: 'End frame'),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              FilledButton.icon(
                onPressed: _available && !_renderBusy ? _startRender : null,
                icon: _renderBusy
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.image_outlined, size: 16),
                label: Text(_renderBusy ? 'Rendering...' : 'Render PNG frames'),
              ),
              if (_renderStatus.isNotEmpty) ...[
                const SizedBox(height: 8),
                Text(
                  _renderStatus,
                  style: const TextStyle(fontSize: 10, color: mutedColor),
                ),
              ],
              const SizedBox(height: 18),
              const Text(
                'SUPPORTED FOUNDATION',
                style: TextStyle(
                  color: goldColor,
                  fontSize: 10,
                  fontWeight: FontWeight.bold,
                  letterSpacing: 1.1,
                ),
              ),
              const SizedBox(height: 8),
              const Text(
                'Detection, version check, Blender launch, project opening and background PNG frame rendering are implemented. '
                'Character-to-model generation and rigging automation remain blocked until a Blender asset workflow is configured.',
                style: TextStyle(fontSize: 11, color: mutedColor, height: 1.5),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

// ── VFX effect descriptor ───────────────────────────────────────────────────
class _VfxEffect {
  const _VfxEffect({
    required this.id,
    required this.label,
    required this.icon,
    required this.description,
    this.hasPresets = false,
    this.presets = const [],
    this.amountLabel = 'Strength',
    this.amountMin = 0.0,
    this.amountMax = 1.0,
    this.amountDefault = 0.5,
  });
  final String id;
  final String label;
  final IconData icon;
  final String description;
  final bool hasPresets;
  final List<String> presets;
  final String amountLabel;
  final double amountMin;
  final double amountMax;
  final double amountDefault;
}

const _kVfxEffects = [
  _VfxEffect(
    id: 'color_grade', label: 'Color Grade', icon: Icons.palette_outlined,
    description: 'Cinematic color look.',
    hasPresets: true, presets: ['neutral_film', 'warm', 'cold', 'vintage', 'fade', 'bw'],
    amountLabel: 'Intensity', amountDefault: 1.0,
  ),
  _VfxEffect(
    id: 'brightness', label: 'Brightness', icon: Icons.wb_sunny_outlined,
    description: 'Increase or decrease overall brightness.',
    amountLabel: 'Amount', amountMin: -1.0, amountMax: 1.0, amountDefault: 0.1,
  ),
  _VfxEffect(
    id: 'contrast', label: 'Contrast', icon: Icons.contrast,
    description: 'Punch up or flatten contrast.',
    amountLabel: 'Contrast', amountMin: 0.5, amountMax: 2.5, amountDefault: 1.3,
  ),
  _VfxEffect(
    id: 'saturation', label: 'Saturation', icon: Icons.color_lens_outlined,
    description: 'Boost or drain color saturation.',
    amountLabel: 'Saturation', amountMin: 0.0, amountMax: 2.5, amountDefault: 1.4,
  ),
  _VfxEffect(
    id: 'hue', label: 'Hue Shift', icon: Icons.invert_colors,
    description: 'Rotate the color wheel.',
    amountLabel: 'Degrees', amountMin: -180, amountMax: 180, amountDefault: 15,
  ),
  _VfxEffect(
    id: 'blur', label: 'Blur', icon: Icons.blur_on,
    description: 'Gaussian blur — great for backgrounds.',
    amountLabel: 'Radius', amountMin: 0.1, amountMax: 4.0, amountDefault: 1.0,
  ),
  _VfxEffect(
    id: 'sharpen', label: 'Sharpen', icon: Icons.auto_fix_high,
    description: 'Enhance edges and detail.',
    amountLabel: 'Amount', amountMin: 0.5, amountMax: 3.0, amountDefault: 1.5,
  ),
  _VfxEffect(
    id: 'vignette', label: 'Vignette', icon: Icons.vignette,
    description: 'Dark corners for a cinematic frame.',
    amountLabel: 'Strength', amountMin: 0.5, amountMax: 2.0, amountDefault: 1.0,
  ),
  _VfxEffect(
    id: 'denoise', label: 'Denoise', icon: Icons.grain,
    description: 'Reduce noise from low-light footage.',
    amountLabel: 'Strength', amountDefault: 1.0,
  ),
  _VfxEffect(
    id: 'zoom_pan', label: 'Ken Burns', icon: Icons.zoom_in_map,
    description: 'Slow animated zoom — brings stills to life.',
    amountLabel: 'Zoom amount', amountMin: 0.02, amountMax: 0.4, amountDefault: 0.1,
  ),
  _VfxEffect(
    id: 'chroma_key', label: 'Chroma Key', icon: Icons.layers_outlined,
    description: 'Remove a green/blue background.',
    amountLabel: 'Similarity', amountMin: 0.01, amountMax: 1.0, amountDefault: 0.15,
  ),
];

class VfxWorkspace extends StatefulWidget {
  const VfxWorkspace({super.key});

  @override
  State<VfxWorkspace> createState() => _VfxWorkspaceState();
}

class _VfxWorkspaceState extends State<VfxWorkspace> {
  final TextEditingController _assetId = TextEditingController();
  final TextEditingController _keyColor = TextEditingController(text: '00FF00');

  _VfxEffect _selectedEffect = _kVfxEffects.first;
  String _selectedPreset = 'neutral_film';
  double _amount = 1.0;
  double _chromaBlend = 0.08;

  bool _working = false;
  String _status = '';
  String? _downloadUrl;

  @override
  void dispose() {
    _assetId.dispose();
    _keyColor.dispose();
    super.dispose();
  }

  Future<void> _applyEffect() async {
    final id = _assetId.text.trim();
    if (!RegExp(r'^[0-9a-f]{32}$').hasMatch(id)) {
      setState(() => _status = 'Enter the 32-character media asset ID from the library.');
      return;
    }
    setState(() {
      _working = true;
      _status = 'Applying ${_selectedEffect.label} with FFmpeg…';
      _downloadUrl = null;
    });
    try {
      final uri = _selectedEffect.id == 'chroma_key'
          ? ApiConfig.chromaKeyUri
          : ApiConfig.applyEffectUri;
      final body = _selectedEffect.id == 'chroma_key'
          ? {
              'asset_id': id,
              'key_color': _keyColor.text.trim(),
              'similarity': _amount,
              'blend': _chromaBlend,
            }
          : {
              'asset_id': id,
              'effect': _selectedEffect.id,
              'amount': _amount,
              'preset': _selectedPreset,
            };
      final response = await http
          .post(uri,
              headers: const {'Content-Type': 'application/json'},
              body: jsonEncode(body))
          .timeout(const Duration(minutes: 15));
      final decoded = jsonDecode(response.body);
      if (!mounted) return;
      if (response.statusCode == 200 && decoded is Map) {
        setState(() {
          _downloadUrl = decoded['download_url'] as String?;
          _status = '✅ ${_selectedEffect.label} complete. Download the result below.';
        });
      } else {
        setState(() => _status = decoded is Map
            ? '❌ ${decoded['detail'] ?? 'Effect failed.'}'
            : '❌ Effect failed.');
      }
    } catch (e) {
      if (mounted) setState(() => _status = '❌ Request failed or timed out.');
    } finally {
      if (mounted) setState(() => _working = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // ── Effect list (left panel) ───────────────────────────────────────
        Container(
          width: 200,
          color: panelColor,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 14, 12, 8),
                child: const Text(
                  'VFX & EFFECTS',
                  style: TextStyle(
                    color: goldColor, fontSize: 10,
                    fontWeight: FontWeight.bold, letterSpacing: 1.2,
                  ),
                ),
              ),
              Expanded(
                child: ListView.builder(
                  itemCount: _kVfxEffects.length,
                  itemBuilder: (_, i) {
                    final fx = _kVfxEffects[i];
                    final selected = fx.id == _selectedEffect.id;
                    return ListTile(
                      dense: true,
                      selected: selected,
                      selectedTileColor: goldColor.withValues(alpha: 0.12),
                      leading: Icon(fx.icon, size: 18,
                          color: selected ? goldColor : mutedColor),
                      title: Text(fx.label,
                          style: TextStyle(
                            fontSize: 12,
                            color: selected ? goldColor : Colors.white70,
                            fontWeight: selected
                                ? FontWeight.w600
                                : FontWeight.normal,
                          )),
                      onTap: () => setState(() {
                        _selectedEffect = fx;
                        _amount = fx.amountDefault;
                        if (fx.presets.isNotEmpty) _selectedPreset = fx.presets.first;
                        _status = '';
                        _downloadUrl = null;
                      }),
                    );
                  },
                ),
              ),
            ],
          ),
        ),
        const VerticalDivider(width: 1),
        // ── Effect controls (center) ───────────────────────────────────────
        Expanded(
          child: ListView(
            padding: const EdgeInsets.all(20),
            children: [
              Row(
                children: [
                  Icon(_selectedEffect.icon, color: goldColor, size: 22),
                  const SizedBox(width: 8),
                  Text(_selectedEffect.label,
                      style: const TextStyle(
                          fontSize: 18, fontWeight: FontWeight.w700)),
                ],
              ),
              const SizedBox(height: 4),
              Text(_selectedEffect.description,
                  style: const TextStyle(fontSize: 12, color: mutedColor)),
              const SizedBox(height: 20),
              // Asset ID
              TextField(
                controller: _assetId,
                enabled: !_working,
                decoration: InputDecoration(
                  labelText: 'Source media asset ID',
                  hintText: 'Paste the 32-character ID from the Media Library',
                  border: const OutlineInputBorder(),
                  suffixIcon: Tooltip(
                    message: 'Find the ID in Media Library → clip details',
                    child: const Icon(Icons.info_outline, size: 16),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              // Amount slider
              Row(
                children: [
                  SizedBox(
                    width: 90,
                    child: Text(_selectedEffect.amountLabel,
                        style: const TextStyle(fontSize: 12)),
                  ),
                  Expanded(
                    child: Slider(
                      value: _amount,
                      min: _selectedEffect.amountMin,
                      max: _selectedEffect.amountMax,
                      onChanged: _working ? null : (v) => setState(() => _amount = v),
                    ),
                  ),
                  SizedBox(
                    width: 48,
                    child: Text(_amount.toStringAsFixed(2),
                        style: const TextStyle(
                            fontSize: 11, fontFeatures: [FontFeature.tabularFigures()])),
                  ),
                ],
              ),
              // Presets (color grade only)
              if (_selectedEffect.hasPresets) ...[
                const SizedBox(height: 8),
                Wrap(
                  spacing: 6,
                  children: [
                    for (final p in _selectedEffect.presets)
                      ChoiceChip(
                        label: Text(p, style: const TextStyle(fontSize: 11)),
                        selected: _selectedPreset == p,
                        onSelected: _working
                            ? null
                            : (_) => setState(() => _selectedPreset = p),
                      ),
                  ],
                ),
              ],
              // Chroma key extras
              if (_selectedEffect.id == 'chroma_key') ...[
                const SizedBox(height: 12),
                TextField(
                  controller: _keyColor,
                  enabled: !_working,
                  decoration: const InputDecoration(
                    labelText: 'Key color (hex)',
                    hintText: '00FF00',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    const SizedBox(width: 90, child: Text('Blend', style: TextStyle(fontSize: 12))),
                    Expanded(
                      child: Slider(
                        value: _chromaBlend,
                        min: 0,
                        max: 1,
                        onChanged: _working ? null : (v) => setState(() => _chromaBlend = v),
                      ),
                    ),
                    SizedBox(
                      width: 48,
                      child: Text(_chromaBlend.toStringAsFixed(2),
                          style: const TextStyle(fontSize: 11)),
                    ),
                  ],
                ),
              ],
              const SizedBox(height: 20),
              // Apply button
              SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  onPressed: _working ? null : _applyEffect,
                  icon: _working
                      ? const SizedBox(
                          width: 18, height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                      : Icon(_selectedEffect.icon, size: 18),
                  label: Text(
                    _working ? 'Processing…' : 'Apply ${_selectedEffect.label}',
                    style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
                  ),
                  style: FilledButton.styleFrom(
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    backgroundColor: goldColor,
                    foregroundColor: Colors.black,
                  ),
                ),
              ),
              // Status
              if (_status.isNotEmpty) ...[
                const SizedBox(height: 14),
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: panelColor,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: panelBorderColor),
                  ),
                  child: Text(_status, style: const TextStyle(fontSize: 12)),
                ),
              ],
              if (_downloadUrl != null) ...[
                const SizedBox(height: 10),
                OutlinedButton.icon(
                  onPressed: () async {
                    final uri = ApiConfig.resolve(_downloadUrl!);
                    await launchUrl(uri, mode: LaunchMode.externalApplication);
                  },
                  icon: const Icon(Icons.download, size: 16),
                  label: const Text('Download result'),
                ),
              ],
              const SizedBox(height: 24),
              const Divider(),
              const SizedBox(height: 8),
              const Text(
                'All effects run with your local FFmpeg — no internet needed.\n'
                'Tracking, stabilization, masking and CGI compositing are not yet implemented.',
                style: TextStyle(fontSize: 11, color: mutedColor),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class SceneDirectorWorkspace extends StatefulWidget {
  const SceneDirectorWorkspace({super.key, this.store});

  final MovieBrainProjectStore? store;

  @override
  State<SceneDirectorWorkspace> createState() => _SceneDirectorWorkspaceState();
}

class _SceneDirectorWorkspaceState extends State<SceneDirectorWorkspace> {
  MovieBrainProjectContext _context = const MovieBrainProjectContext();
  bool _loading = true;
  MovieBrainProjectStore get _store => widget.store ?? movieBrainProjectStore();

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final context = await _store.load();
      if (!mounted) return;
      setState(() {
        _context = context;
        _loading = false;
      });
    } on Object {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _save() async {
    try {
      await _store.save(_context);
    } on Object {
      if (!mounted) return;
      ScaffoldMessenger.maybeOf(context)?.showSnackBar(
        const SnackBar(content: Text('Could not save scene planning.')),
      );
    }
  }

  Future<void> _addScene({ScenePlanningSnapshot? editing}) async {
    final title = TextEditingController(text: editing?.title ?? '');
    final description = TextEditingController(text: editing?.description ?? '');
    final location = TextEditingController(text: editing?.location ?? '');
    final time = TextEditingController(text: editing?.timeOfDay ?? '');
    final mood = TextEditingController(text: editing?.mood ?? '');
    final allNames =
        _context.characters.map((character) => character.name).toList();
    final selectedNames = ValueNotifier<Set<String>>(
      editing != null
          ? Set<String>.from(editing.characterNames)
          : Set<String>.from(allNames),
    );

    final result = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: panelColor,
        title: Text(editing == null ? 'Add scene' : 'Edit scene'),
        content: SizedBox(
          width: 420,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: title,
                  decoration: const InputDecoration(
                    labelText: 'Scene title',
                    hintText: 'e.g. Harbor chase',
                  ),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: description,
                  minLines: 2,
                  maxLines: 4,
                  decoration: const InputDecoration(
                    labelText: 'Scene description',
                  ),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: location,
                  decoration: const InputDecoration(labelText: 'Location'),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: time,
                  decoration: const InputDecoration(labelText: 'Time of day'),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: mood,
                  decoration: const InputDecoration(labelText: 'Mood'),
                ),
                if (allNames.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  const Align(
                    alignment: Alignment.centerLeft,
                    child: Text(
                      'Characters in this scene',
                      style: TextStyle(fontSize: 12, color: mutedColor),
                    ),
                  ),
                  const SizedBox(height: 4),
                  ValueListenableBuilder<Set<String>>(
                    valueListenable: selectedNames,
                    builder: (_, selected, __) => Column(
                      children: allNames.map((name) {
                        return CheckboxListTile(
                          dense: true,
                          value: selected.contains(name),
                          title: Text(name, style: const TextStyle(fontSize: 13)),
                          onChanged: (checked) {
                            final next = Set<String>.from(selected);
                            if (checked == true) {
                              next.add(name);
                            } else {
                              next.remove(name);
                            }
                            selectedNames.value = next;
                          },
                        );
                      }).toList(),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: Text(editing == null ? 'Add scene' : 'Save'),
          ),
        ],
      ),
    );
    if (result != true || title.text.trim().isEmpty) return;
    final newScene = ScenePlanningSnapshot(
      id: editing?.id ??
          DateTime.now().microsecondsSinceEpoch.toRadixString(16),
      title: title.text.trim(),
      description: description.text.trim(),
      location: location.text.trim(),
      timeOfDay: time.text.trim(),
      mood: mood.text.trim(),
      characterNames: selectedNames.value.toList(),
    );
    setState(() {
      if (editing == null) {
        _context = _context.copyWith(scenes: [..._context.scenes, newScene]);
      } else {
        _context = _context.copyWith(
          scenes: _context.scenes
              .map((s) => s.id == editing.id ? newScene : s)
              .toList(),
        );
      }
    });
    await _save();
  }

  Future<void> _deleteScene(ScenePlanningSnapshot scene) async {
    setState(
      () => _context = _context.copyWith(
        scenes: _context.scenes.where((item) => item.id != scene.id).toList(),
      ),
    );
    await _save();
  }

  Widget _buildSceneCard(ScenePlanningSnapshot scene) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: panelColor,
          borderRadius: BorderRadius.circular(6),
          border: Border.all(color: panelBorderColor),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: 34,
              height: 34,
              decoration: BoxDecoration(
                color: goldColor.withValues(alpha: 0.10),
                borderRadius: BorderRadius.circular(6),
              ),
              child: const Icon(
                Icons.movie_outlined,
                size: 18,
                color: goldColor,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    scene.title,
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  if (scene.description.isNotEmpty) ...[
                    const SizedBox(height: 3),
                    Text(
                      scene.description,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 10, color: mutedColor),
                    ),
                  ],
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 6,
                    runSpacing: 4,
                    children: [
                      if (scene.location.isNotEmpty)
                        _SceneMetaChip(Icons.place_outlined, scene.location),
                      if (scene.timeOfDay.isNotEmpty)
                        _SceneMetaChip(Icons.schedule, scene.timeOfDay),
                      if (scene.mood.isNotEmpty)
                        _SceneMetaChip(Icons.palette_outlined, scene.mood),
                      if (scene.characterNames.isNotEmpty)
                        _SceneMetaChip(
                          Icons.people_outline,
                          scene.characterNames.join(', '),
                        ),
                    ],
                  ),
                ],
              ),
            ),
            IconButton(
              tooltip: 'Edit scene',
              onPressed: () => _addScene(editing: scene),
              icon: const Icon(
                Icons.edit_outlined,
                size: 18,
                color: mutedColor,
              ),
            ),
            IconButton(
              tooltip: 'Delete scene',
              onPressed: () => _deleteScene(scene),
              icon: const Icon(
                Icons.delete_outline,
                size: 18,
                color: errorColor,
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: backgroundColor,
      child: Row(
        children: [
          SizedBox(
            width: 232,
            child: ColoredBox(
              color: panelColor,
              child: ListView(
                padding: const EdgeInsets.all(10),
                children: [
                  const Text(
                    'SCENE DIRECTOR',
                    style: TextStyle(
                      color: goldColor,
                      fontSize: 10,
                      fontWeight: FontWeight.bold,
                      letterSpacing: 1.1,
                    ),
                  ),
                  const SizedBox(height: 10),
                  _SceneSourceButton(
                    icon: Icons.description_outlined,
                    label: 'Story sources',
                    onTap: () =>
                        _StudioScope.switchTo(context, WorkspaceModule.story),
                  ),
                  const SizedBox(height: 6),
                  _SceneSourceButton(
                    icon: Icons.people_alt_outlined,
                    label: 'Cast profiles',
                    onTap: () => _StudioScope.switchTo(
                      context,
                      WorkspaceModule.characters,
                    ),
                  ),
                  const SizedBox(height: 6),
                  _SceneSourceButton(
                    icon: Icons.add,
                    label: 'Add scene',
                    onTap: _addScene,
                  ),
                ],
              ),
            ),
          ),
          const VerticalDivider(width: 1),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.all(20),
              children: [
                const Text(
                  'Scene planning',
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.w600),
                ),
                const SizedBox(height: 4),
                const Text(
                  'Prepare scenes from the story and cast workspaces.',
                  style: TextStyle(fontSize: 11, color: mutedColor),
                ),
                const SizedBox(height: 16),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: const [
                    _ScenePlanningCard(
                      icon: Icons.table_rows_outlined,
                      title: 'Scene breakdown',
                      detail: 'Location, time, mood and story purpose',
                    ),
                    _ScenePlanningCard(
                      icon: Icons.photo_camera_outlined,
                      title: 'Shot planning',
                      detail: 'Framing, camera movement and lenses',
                    ),
                    _ScenePlanningCard(
                      icon: Icons.visibility_outlined,
                      title: 'Continuity',
                      detail: 'Props, costumes, cast and performance notes',
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        '${_context.scenes.length} saved scenes · ${_context.characters.length} cast profiles · ${(_context.currentStory ?? '').trim().isEmpty ? 'No story yet' : 'Story available'}',
                        style: const TextStyle(fontSize: 10, color: mutedColor),
                      ),
                    ),
                    OutlinedButton.icon(
                      onPressed: _addScene,
                      icon: const Icon(Icons.add, size: 16),
                      label: const Text('Add scene'),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                if (_loading)
                  const LinearProgressIndicator()
                else if (_context.scenes.isEmpty)
                  const _SceneEmptyState()
                else
                  ..._context.scenes.map(_buildSceneCard),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _SceneMetaChip extends StatelessWidget {
  const _SceneMetaChip(this.icon, this.label);

  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
      decoration: BoxDecoration(
        color: backgroundColor,
        borderRadius: BorderRadius.circular(4),
        border: Border.all(color: panelBorderColor),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 12, color: mutedColor),
          const SizedBox(width: 4),
          Text(label, style: const TextStyle(fontSize: 9, color: mutedColor)),
        ],
      ),
    );
  }
}

class _SceneEmptyState extends StatelessWidget {
  const _SceneEmptyState();

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 120,
      decoration: BoxDecoration(
        color: panelColor,
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: panelBorderColor),
      ),
      child: const Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.view_module_outlined, color: mutedColor, size: 30),
            SizedBox(height: 6),
            Text('No scenes planned'),
            SizedBox(height: 3),
            Text(
              'Add a scene to preserve location, time, mood and cast context.',
              style: TextStyle(fontSize: 10, color: mutedColor),
            ),
          ],
        ),
      ),
    );
  }
}

class _ScenePlanningCard extends StatelessWidget {
  const _ScenePlanningCard({
    required this.icon,
    required this.title,
    required this.detail,
  });

  final IconData icon;
  final String title;
  final String detail;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 220,
      height: 128,
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: panelColor,
          borderRadius: BorderRadius.circular(6),
          border: Border.all(color: panelBorderColor),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon, color: goldColor, size: 18),
            const SizedBox(height: 10),
            Text(
              title,
              style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 4),
            Text(
              detail,
              style: const TextStyle(fontSize: 10, color: mutedColor),
            ),
          ],
        ),
      ),
    );
  }
}

class _SceneSourceButton extends StatelessWidget {
  const _SceneSourceButton({
    required this.icon,
    required this.label,
    required this.onTap,
  });
  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 38,
      child: OutlinedButton.icon(
        onPressed: onTap,
        icon: Icon(icon, size: 16),
        label: Align(alignment: Alignment.centerLeft, child: Text(label)),
      ),
    );
  }
}

class AudioStudioWorkspace extends StatelessWidget {
  const AudioStudioWorkspace({super.key});

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: backgroundColor,
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 620),
          child: Container(
            margin: const EdgeInsets.all(16),
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: panelColor,
              border: Border.all(color: panelBorderColor),
              borderRadius: BorderRadius.circular(6),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Row(
                  children: [
                    Icon(Icons.graphic_eq, color: goldColor, size: 18),
                    SizedBox(width: 8),
                    Text(
                      'AUDIO STUDIO',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.bold,
                        letterSpacing: 1.1,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                const Text(
                  'Music, clip volume and subtitle audio tools are available in the Movie Editor.',
                  style: TextStyle(fontSize: 12, color: mutedColor),
                ),
                const SizedBox(height: 12),
                OutlinedButton.icon(
                  onPressed: () =>
                      _StudioScope.switchTo(context, WorkspaceModule.editor),
                  icon: const Icon(Icons.video_library_outlined, size: 16),
                  label: const Text('Open Movie Editor'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// Panel widgets - compact implementations
class MediaLibraryPanel extends StatelessWidget {
  const MediaLibraryPanel({super.key});

  @override
  Widget build(BuildContext context) {
    return const MediaLibraryScreen(
      workspaceMode: MediaLibraryWorkspaceMode.media,
    );
  }
}

class StoryWriterPanel extends StatelessWidget {
  final Future<void> Function(String, String?) onStoryGenerated;
  const StoryWriterPanel({super.key, required this.onStoryGenerated});

  @override
  Widget build(BuildContext context) {
    return StoryWriterScreen(onStoryGenerated: onStoryGenerated);
  }
}

class CharacterStudioPanel extends StatelessWidget {
  final Future<void> Function(CharacterProfile) onCharacterSaved;
  const CharacterStudioPanel({super.key, required this.onCharacterSaved});

  @override
  Widget build(BuildContext context) {
    return CharacterStudioScreen(onCharacterSaved: onCharacterSaved);
  }
}

class SceneDirectorPanel extends StatelessWidget {
  const SceneDirectorPanel({super.key});

  @override
  Widget build(BuildContext context) {
    return const SceneDirectorWorkspace();
  }
}

class AudioStudioPanel extends StatelessWidget {
  const AudioStudioPanel({super.key});

  @override
  Widget build(BuildContext context) {
    return const MediaLibraryScreen(
      workspaceMode: MediaLibraryWorkspaceMode.audio,
    );
  }
}

class EditorInspectorPanel extends StatelessWidget {
  const EditorInspectorPanel({super.key});

  @override
  Widget build(BuildContext context) {
    return const Center(
      child: Text(
        'Editor Inspector Panel',
        style: TextStyle(color: mutedColor),
      ),
    );
  }
}

class StoryInspectorPanel extends StatelessWidget {
  const StoryInspectorPanel({super.key});

  @override
  Widget build(BuildContext context) {
    return const Center(
      child: Text('Story Inspector Panel', style: TextStyle(color: mutedColor)),
    );
  }
}

class CharacterInspectorPanel extends StatelessWidget {
  const CharacterInspectorPanel({super.key});

  @override
  Widget build(BuildContext context) {
    return const Center(
      child: Text(
        'Character Inspector Panel',
        style: TextStyle(color: mutedColor),
      ),
    );
  }
}

class SceneInspectorPanel extends StatelessWidget {
  const SceneInspectorPanel({super.key});

  @override
  Widget build(BuildContext context) {
    return const Center(
      child: Text('Scene Inspector Panel', style: TextStyle(color: mutedColor)),
    );
  }
}

class AudioInspectorPanel extends StatelessWidget {
  const AudioInspectorPanel({super.key});

  @override
  Widget build(BuildContext context) {
    return const Center(
      child: Text('Audio Inspector Panel', style: TextStyle(color: mutedColor)),
    );
  }
}

class MediaInspectorPanel extends StatelessWidget {
  const MediaInspectorPanel({super.key});

  @override
  Widget build(BuildContext context) {
    return const Center(
      child: Text('Media Inspector Panel', style: TextStyle(color: mutedColor)),
    );
  }
}

class EditorPreviewMonitor extends StatelessWidget {
  const EditorPreviewMonitor({super.key});

  @override
  Widget build(BuildContext context) {
    return Container(
      color: Colors.black,
      child: Stack(
        fit: StackFit.expand,
        children: [
          Center(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(Icons.movie, size: 64, color: panelBorderColor),
                const SizedBox(height: 12),
                Text(
                  'Preview Monitor',
                  style: TextStyle(fontSize: 14, color: mutedColor),
                ),
                const SizedBox(height: 4),
                Text(
                  '00:00:00:00 / 00:00:00:00',
                  style: TextStyle(
                    fontSize: 12,
                    color: panelBorderColor,
                    fontFamily: 'monospace',
                  ),
                ),
              ],
            ),
          ),
          // Timecode overlay
          Positioned(
            bottom: 8,
            left: 8,
            right: 8,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              decoration: BoxDecoration(
                color: Colors.black.withValues(alpha: 0.7),
                borderRadius: BorderRadius.circular(4),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    '00:00:00:00',
                    style: const TextStyle(
                      fontSize: 11,
                      fontFamily: 'monospace',
                      color: goldColor,
                    ),
                  ),
                  Text(
                    '00:00:00:00',
                    style: const TextStyle(
                      fontSize: 11,
                      fontFamily: 'monospace',
                      color: Colors.white,
                    ),
                  ),
                  Text(
                    '00:00:00:00',
                    style: const TextStyle(
                      fontSize: 11,
                      fontFamily: 'monospace',
                      color: Colors.white70,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class EditorTimelineWorkspace extends StatelessWidget {
  const EditorTimelineWorkspace({super.key});

  @override
  Widget build(BuildContext context) {
    return Container(
      color: panelColor,
      child: Stack(
        fit: StackFit.expand,
        children: [
          // Track headers
          Positioned(
            left: 0,
            top: 0,
            bottom: 0,
            width: 180,
            child: Container(
              color: backgroundColor,
              child: Column(
                children: [
                  Container(
                    height: 32,
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    decoration: const BoxDecoration(
                      border: Border(
                        bottom: BorderSide(color: panelBorderColor),
                      ),
                    ),
                    child: const Row(
                      children: [
                        SizedBox(
                          width: 100,
                          child: Text(
                            'TRACK',
                            style: TextStyle(fontSize: 10, color: mutedColor),
                          ),
                        ),
                        SizedBox(
                          width: 50,
                          child: Text(
                            'MUTE',
                            style: TextStyle(fontSize: 10, color: mutedColor),
                          ),
                        ),
                        SizedBox(
                          width: 50,
                          child: Text(
                            'SOLO',
                            style: TextStyle(fontSize: 10, color: mutedColor),
                          ),
                        ),
                      ],
                    ),
                  ),
                  Expanded(
                    child: ListView.builder(
                      itemCount: 4,
                      itemBuilder: (context, index) {
                        final isVideo = index < 2;
                        return _TrackHeader(
                          name: isVideo
                              ? 'Video ${index + 1}'
                              : 'Audio ${index - 1}',
                          isVideo: isVideo,
                        );
                      },
                    ),
                  ),
                ],
              ),
            ),
          ),
          // Timeline ruler
          Positioned(
            left: 180,
            top: 0,
            right: 0,
            height: 40,
            child: Container(
              color: backgroundColor,
              decoration: const BoxDecoration(
                border: Border(bottom: BorderSide(color: panelBorderColor)),
              ),
              child: const Center(
                child: Text(
                  '00:00:00   00:00:05   00:00:10   00:00:15',
                  style: TextStyle(fontSize: 10, color: mutedColor),
                ),
              ),
            ),
          ),
          // Timeline tracks
          Positioned(
            left: 180,
            top: 40,
            right: 0,
            bottom: 0,
            child: Container(
              color: const Color(0xFF14141A),
              child: Stack(
                children: [
                  // Grid lines
                  ...List.generate(
                    20,
                    (i) => Positioned(
                      left: i * 100.0,
                      top: 0,
                      bottom: 0,
                      child: Container(width: 1, color: panelBorderColor),
                    ),
                  ),
                  // Track lanes
                  ...List.generate(
                    4,
                    (i) => Positioned(
                      left: 0,
                      right: 0,
                      top: i * 80.0 + 5,
                      height: 70,
                      child: Container(
                        decoration: BoxDecoration(
                          border: Border(
                            bottom: BorderSide(
                              color: panelBorderColor.withValues(alpha: 0.3),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                  // Sample clips
                  Positioned(
                    left: 100,
                    top: 10,
                    width: 300,
                    height: 60,
                    child: _TimelineClip(
                      name: 'clip_001.mp4',
                      color: const Color(0xFF3B2B20),
                    ),
                  ),
                  Positioned(
                    left: 450,
                    top: 95,
                    width: 200,
                    height: 60,
                    child: _TimelineClip(
                      name: 'clip_002.mp4',
                      color: const Color(0xFF263C55),
                    ),
                  ),
                  Positioned(
                    left: 50,
                    top: 175,
                    width: 400,
                    height: 60,
                    child: _TimelineClip(
                      name: 'audio_001.wav',
                      color: const Color(0xFF34402E),
                    ),
                  ),
                ],
              ),
            ),
          ),
          // Playhead
          Positioned(
            left: 180,
            top: 40,
            bottom: 0,
            child: Container(
              width: 2,
              color: goldColor,
              child: Container(
                width: 10,
                height: 10,
                margin: const EdgeInsets.only(left: -4),
                decoration: BoxDecoration(
                  color: goldColor,
                  shape: BoxShape.circle,
                  boxShadow: [
                    BoxShadow(
                      color: goldColor.withValues(alpha: 0.5),
                      blurRadius: 4,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _TrackHeader extends StatelessWidget {
  final String name;
  final bool isVideo;

  const _TrackHeader({required this.name, required this.isVideo});

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 80,
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
      child: Row(
        children: [
          Container(
            width: 24,
            height: 24,
            decoration: BoxDecoration(
              color: isVideo
                  ? Colors.blue.withValues(alpha: 0.3)
                  : Colors.green.withValues(alpha: 0.3),
              borderRadius: BorderRadius.circular(4),
            ),
            child: Icon(
              isVideo ? Icons.videocam : Icons.audiotrack,
              size: 14,
              color: isVideo ? Colors.blue : Colors.green,
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              name,
              style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w500),
              overflow: TextOverflow.ellipsis,
            ),
          ),
          IconButton(
            icon: const Icon(Icons.volume_off, size: 16),
            onPressed: () {},
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
          ),
          IconButton(
            icon: const Icon(Icons.person, size: 16),
            onPressed: () {},
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
          ),
        ],
      ),
    );
  }
}

class _TimelineClip extends StatelessWidget {
  final String name;
  final Color color;

  const _TimelineClip({required this.name, required this.color});

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(4),
        border: Border.all(color: goldColor.withValues(alpha: 0.3)),
      ),
      child: Stack(
        children: [
          // Clip content
          Center(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8),
              child: Text(
                name,
                style: const TextStyle(
                  fontSize: 10,
                  fontWeight: FontWeight.w500,
                  color: Colors.white,
                ),
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ),
          // Trim handles
          Positioned(
            left: 0,
            top: 0,
            bottom: 0,
            width: 4,
            child: Container(
              decoration: BoxDecoration(
                color: goldColor,
                borderRadius: const BorderRadius.only(
                  topLeft: Radius.circular(4),
                  bottomLeft: Radius.circular(4),
                ),
              ),
            ),
          ),
          Positioned(
            right: 0,
            top: 0,
            bottom: 0,
            width: 4,
            child: Container(
              decoration: BoxDecoration(
                color: goldColor,
                borderRadius: const BorderRadius.only(
                  topRight: Radius.circular(4),
                  bottomRight: Radius.circular(4),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _MenuDivider extends PopupMenuItem<String> {
  const _MenuDivider()
    : super(
        value: '',
        enabled: false,
        padding: EdgeInsets.zero,
        child: const Divider(height: 1, thickness: 1, color: panelBorderColor),
      );
}
