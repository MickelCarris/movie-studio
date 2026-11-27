// ignore: deprecated_member_use
import 'package:flutter/material.dart' as sdk_material;
import 'package:material_ui/material_ui.dart';

import 'story_writer.dart';
import 'character_studio.dart';
import 'media_library.dart';
import 'movie_brain/brain_everywhere.dart';
import 'movie_brain/brain_hub.dart';

void main() {
  runApp(const MovieStudioApp());
}

const Color backgroundColor = Color(0xFF101014);
const Color panelColor = Color(0xFF1B1B22);
const Color goldColor = Color(0xFFD6AD62);
const Color mutedColor = Color(0xFF96949E);

class MovieStudioApp extends StatelessWidget {
  const MovieStudioApp({super.key});

  @override
  Widget build(BuildContext context) {
    MovieBrainHub.instance.editorBuilder ??= () => const MediaLibraryScreen();
    return MaterialApp(
      navigatorKey: MovieBrainHub.instance.navigatorKey,
      // Movie Brain on every screen (a tab on the right edge); the
      // dashboard layout itself is unchanged.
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
        ),
        fontFamily: 'Arial',
      ),
      home: const StudioHome(),
    );
  }
}

class StudioHome extends StatefulWidget {
  const StudioHome({super.key});

  @override
  State<StudioHome> createState() => _StudioHomeState();
}

class _StudioHomeState extends State<StudioHome> {
  int selectedIndex = 0;

  final List<String> projects = [
    'The Last Kingdom',
    'Beyond the Stars',
    'Mystery of the Forest',
  ];

  final List<IconData> navIcons = [
    Icons.dashboard_rounded,
    Icons.auto_awesome,
    Icons.people_alt_rounded,
    Icons.movie_creation_rounded,
    Icons.graphic_eq_rounded,
    Icons.video_library_rounded,
  ];

  final List<String> navLabels = [
    'Dashboard',
    'AI Story Writer',
    'Character Studio',
    'Scene Director',
    'Audio Studio',
    'Movie Editor',
  ];

  void createProject() {
    final controller = TextEditingController();

    showDialog(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          backgroundColor: panelColor,
          title: const Text('Create a New Movie'),
          content: TextField(
            controller: controller,
            autofocus: true,
            style: const TextStyle(color: Colors.white),
            decoration: InputDecoration(
              hintText: 'Enter your movie title',
              hintStyle: const TextStyle(color: mutedColor),
              filled: true,
              fillColor: backgroundColor,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () {
                final title = controller.text.trim();
                if (title.isNotEmpty) {
                  setState(() {
                    projects.insert(0, title);
                  });
                  Navigator.pop(dialogContext);
                }
              },
              child: const Text('Create'),
            ),
          ],
        );
      },
    ).then((_) => controller.dispose());
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final isWide = constraints.maxWidth >= 760;

        return Scaffold(
          appBar: AppBar(
            backgroundColor: backgroundColor,
            elevation: 0,
            titleSpacing: 20,
            title: Row(
              children: [
                const Icon(
                  Icons.movie_filter_rounded,
                  color: goldColor,
                  size: 29,
                ),
                const SizedBox(width: 10),
                const Text(
                  'MOVIE STUDIO',
                  style: TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.bold,
                    letterSpacing: 2,
                  ),
                ),
                const Spacer(),
                if (isWide)
                  const Text(
                    'YOUR CREATIVE FILM WORKSPACE',
                    style: TextStyle(
                      color: mutedColor,
                      fontSize: 10,
                      letterSpacing: 1.5,
                    ),
                  ),
              ],
            ),
            actions: [
              IconButton(
                tooltip: 'Notifications',
                onPressed: () {},
                icon: const Icon(Icons.notifications_none),
              ),
              const Padding(
                padding: EdgeInsets.only(right: 16),
                child: CircleAvatar(
                  radius: 16,
                  backgroundColor: goldColor,
                  child: Icon(Icons.person, color: backgroundColor, size: 19),
                ),
              ),
            ],
          ),
          body: Row(
            children: [
              if (isWide) _buildSidebar(),
              Expanded(
                child: selectedIndex == 0
                    ? _buildDashboard(isWide)
                    : selectedIndex == 1
                    ? const StoryWriterScreen()
                    : selectedIndex == 2
                    ? const CharacterStudioScreen()
                    : selectedIndex == 5
                    ? const MediaLibraryScreen()
                    : _buildComingSoon(isWide),
              ),
            ],
          ),
          bottomNavigationBar: isWide ? null : _buildMobileNavigation(),
        );
      },
    );
  }

  Widget _buildSidebar() {
    return Container(
      width: 225,
      color: panelColor,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 20),
        child: LayoutBuilder(
          builder: (context, constraints) {
            return SingleChildScrollView(
              child: ConstrainedBox(
                constraints: BoxConstraints(minHeight: constraints.maxHeight),
                child: IntrinsicHeight(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Padding(
                        padding: EdgeInsets.symmetric(horizontal: 12),
                        child: Text(
                          'WORKSPACE',
                          style: TextStyle(
                            color: mutedColor,
                            fontSize: 11,
                            letterSpacing: 1.5,
                          ),
                        ),
                      ),
                      const SizedBox(height: 18),
                      ...List.generate(navLabels.length, (index) {
                        return _navItem(index);
                      }),
                      const Spacer(),
                      const Divider(color: Colors.white12),
                      _navItem(
                        6,
                        customLabel: 'Settings',
                        customIcon: Icons.settings_outlined,
                      ),
                    ],
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }

  Widget _navItem(int index, {String? customLabel, IconData? customIcon}) {
    final selected = selectedIndex == index;

    final label =
        customLabel ??
        (index < navLabels.length ? navLabels[index] : 'Settings');

    final icon =
        customIcon ??
        (index < navIcons.length ? navIcons[index] : Icons.settings_outlined);

    return Padding(
      padding: const EdgeInsets.only(bottom: 7),
      child: InkWell(
        borderRadius: BorderRadius.circular(10),
        onTap: () {
          setState(() {
            selectedIndex = index;
          });
        },
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 13),
          decoration: BoxDecoration(
            color: selected
                ? goldColor.withValues(alpha: 0.13)
                : Colors.transparent,
            borderRadius: BorderRadius.circular(10),
            border: selected
                ? Border.all(color: goldColor.withValues(alpha: 0.3))
                : null,
          ),
          child: Row(
            children: [
              Icon(icon, size: 20, color: selected ? goldColor : mutedColor),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  label,
                  style: TextStyle(
                    color: selected ? goldColor : Colors.white70,
                    fontSize: 13,
                    fontWeight: selected ? FontWeight.w600 : FontWeight.normal,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildMobileNavigation() {
    return NavigationBar(
      backgroundColor: panelColor,
      indicatorColor: goldColor.withValues(alpha: 0.18),
      selectedIndex: selectedIndex < 6 ? selectedIndex : 0,
      onDestinationSelected: (index) {
        setState(() {
          selectedIndex = index;
        });
      },
      destinations: const [
        NavigationDestination(
          icon: Icon(Icons.dashboard_outlined),
          selectedIcon: Icon(Icons.dashboard, color: goldColor),
          label: 'Home',
        ),
        NavigationDestination(
          icon: Icon(Icons.auto_awesome_outlined),
          selectedIcon: Icon(Icons.auto_awesome, color: goldColor),
          label: 'Story',
        ),
        NavigationDestination(
          icon: Icon(Icons.people_outline),
          selectedIcon: Icon(Icons.people, color: goldColor),
          label: 'Cast',
        ),
        NavigationDestination(
          icon: Icon(Icons.movie_outlined),
          selectedIcon: Icon(Icons.movie, color: goldColor),
          label: 'Scenes',
        ),
        NavigationDestination(
          icon: Icon(Icons.graphic_eq),
          selectedIcon: Icon(Icons.graphic_eq, color: goldColor),
          label: 'Audio',
        ),
        NavigationDestination(
          icon: Icon(Icons.video_library_outlined),
          selectedIcon: Icon(Icons.video_library, color: goldColor),
          label: 'Editor',
        ),
      ],
    );
  }

  Widget _buildDashboard(bool isWide) {
    return SingleChildScrollView(
      padding: EdgeInsets.all(isWide ? 28 : 16),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1250),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _buildWelcome(isWide),
              const SizedBox(height: 28),
              _buildHero(isWide),
              const SizedBox(height: 30),
              _buildSectionTitle(
                'CREATE YOUR MOVIE',
                'Choose a starting point',
              ),
              const SizedBox(height: 16),
              _buildCreationGrid(isWide),
              const SizedBox(height: 32),
              _buildSectionTitle(
                'YOUR PROJECTS',
                '${projects.length} projects',
              ),
              const SizedBox(height: 16),
              _buildProjectsGrid(isWide),
              const SizedBox(height: 30),
              const Center(
                child: Text(
                  'AI MOVIE STUDIO • YOUR IMAGINATION, YOUR FILM',
                  style: TextStyle(
                    color: mutedColor,
                    fontSize: 10,
                    letterSpacing: 1.2,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildWelcome(bool isWide) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'WELCOME TO YOUR STUDIO',
          style: TextStyle(
            color: goldColor,
            fontSize: isWide ? 12 : 10,
            letterSpacing: 2,
            fontWeight: FontWeight.bold,
          ),
        ),
        const SizedBox(height: 8),
        Text(
          'Bring your stories to life.',
          style: TextStyle(
            fontSize: isWide ? 31 : 25,
            fontWeight: FontWeight.bold,
          ),
        ),
        const SizedBox(height: 6),
        const Text(
          'Create characters, direct scenes and build your own movies.',
          style: TextStyle(color: mutedColor, fontSize: 13),
        ),
      ],
    );
  }

  Widget _buildHero(bool isWide) {
    return Container(
      width: double.infinity,
      padding: EdgeInsets.all(isWide ? 30 : 20),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(18),
        gradient: const LinearGradient(
          colors: [Color(0xFF3B2B20), Color(0xFF211C1B), Color(0xFF17171D)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        border: Border.all(color: goldColor.withValues(alpha: 0.25)),
      ),
      child: isWide
          ? Row(
              children: [
                Expanded(child: _heroText()),
                const SizedBox(width: 20),
                const Icon(
                  Icons.local_movies_rounded,
                  color: goldColor,
                  size: 100,
                ),
              ],
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Icon(
                  Icons.local_movies_rounded,
                  color: goldColor,
                  size: 48,
                ),
                const SizedBox(height: 14),
                _heroText(),
              ],
            ),
    );
  }

  Widget _heroText() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'YOUR NEXT FILM STARTS HERE',
          style: TextStyle(
            color: goldColor,
            fontSize: 11,
            letterSpacing: 1.5,
            fontWeight: FontWeight.bold,
          ),
        ),
        const SizedBox(height: 12),
        const Text(
          'From a simple idea to a cinematic experience.',
          style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold),
        ),
        const SizedBox(height: 10),
        const Text(
          'Start a new project and turn your imagination into a movie.',
          style: TextStyle(color: Colors.white70, fontSize: 13),
        ),
        const SizedBox(height: 20),
        FilledButton.icon(
          onPressed: createProject,
          icon: const Icon(Icons.add),
          label: const Text('Create New Movie'),
          style: FilledButton.styleFrom(
            backgroundColor: goldColor,
            foregroundColor: backgroundColor,
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
          ),
        ),
      ],
    );
  }

  Widget _buildSectionTitle(String title, String subtitle) {
    return Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: const TextStyle(
                  color: goldColor,
                  fontSize: 11,
                  letterSpacing: 1.5,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 5),
              Text(
                subtitle,
                style: const TextStyle(fontSize: 13, color: mutedColor),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildCreationGrid(bool isWide) {
    final items = [
      _CreationItem(
        'AI Story Writer',
        'Turn your idea into a script',
        Icons.auto_awesome,
        1,
      ),
      _CreationItem(
        'Character Studio',
        'Create your movie characters',
        Icons.people_alt_rounded,
        2,
      ),
      _CreationItem(
        'Scene Director',
        'Plan cinematic scenes and shots',
        Icons.movie_creation_rounded,
        3,
      ),
      _CreationItem(
        'Audio Studio',
        'Voices, music and sound effects',
        Icons.graphic_eq_rounded,
        4,
      ),
    ];

    return LayoutBuilder(
      builder: (context, constraints) {
        final count = constraints.maxWidth >= 850
            ? 4
            : constraints.maxWidth >= 520
            ? 2
            : 1;

        return GridView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          itemCount: items.length,
          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: count,
            crossAxisSpacing: 12,
            mainAxisSpacing: 12,
            mainAxisExtent: 116,
          ),
          itemBuilder: (context, index) {
            final item = items[index];
            return _creationCard(item);
          },
        );
      },
    );
  }

  Widget _creationCard(_CreationItem item) {
    return InkWell(
      borderRadius: BorderRadius.circular(14),
      onTap: () {
        setState(() {
          selectedIndex = item.page;
        });
      },
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: panelColor,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: Colors.white10),
        ),
        child: Row(
          children: [
            Container(
              height: 46,
              width: 46,
              decoration: BoxDecoration(
                color: goldColor.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Icon(item.icon, color: goldColor),
            ),
            const SizedBox(width: 13),
            Expanded(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    item.title,
                    style: const TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 13,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    item.description,
                    style: const TextStyle(color: mutedColor, fontSize: 11),
                  ),
                ],
              ),
            ),
            const Icon(Icons.arrow_forward_ios, size: 13, color: mutedColor),
          ],
        ),
      ),
    );
  }

  Widget _buildProjectsGrid(bool isWide) {
    if (projects.isEmpty) {
      return const Text(
        'No projects yet. Create your first movie!',
        style: TextStyle(color: mutedColor),
      );
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        final count = constraints.maxWidth >= 850
            ? 3
            : constraints.maxWidth >= 540
            ? 2
            : 1;

        return GridView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          itemCount: projects.length,
          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: count,
            crossAxisSpacing: 14,
            mainAxisSpacing: 14,
            mainAxisExtent: 170,
          ),
          itemBuilder: (context, index) {
            return _projectCard(projects[index], index);
          },
        );
      },
    );
  }

  Widget _projectCard(String title, int index) {
    final gradients = [
      const [Color(0xFF513A2A), Color(0xFF25202A)],
      const [Color(0xFF263C55), Color(0xFF171B2A)],
      const [Color(0xFF34402E), Color(0xFF1D211B)],
    ];

    final colors = gradients[index % gradients.length];

    return InkWell(
      borderRadius: BorderRadius.circular(15),
      onTap: () {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('$title selected')));
      },
      child: Container(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(15),
          gradient: LinearGradient(
            colors: colors,
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
          border: Border.all(color: Colors.white12),
        ),
        padding: const EdgeInsets.all(17),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Icon(Icons.movie_filter_rounded, color: goldColor, size: 30),
            const Spacer(),
            Text(
              title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 6),
            const Row(
              children: [
                Icon(Icons.edit_note, size: 14, color: mutedColor),
                SizedBox(width: 5),
                Text(
                  'Draft project',
                  style: TextStyle(color: mutedColor, fontSize: 11),
                ),
                Spacer(),
                Icon(Icons.arrow_forward, size: 16, color: goldColor),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildComingSoon(bool isWide) {
    final title = selectedIndex < navLabels.length
        ? navLabels[selectedIndex]
        : 'Settings';

    final icon = selectedIndex < navIcons.length
        ? navIcons[selectedIndex]
        : Icons.settings;

    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, size: 65, color: goldColor),
            const SizedBox(height: 20),
            Text(
              title,
              style: const TextStyle(fontSize: 25, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 10),
            const Text(
              'This studio module is coming in the next development stage.',
              textAlign: TextAlign.center,
              style: TextStyle(color: mutedColor),
            ),
            const SizedBox(height: 22),
            OutlinedButton.icon(
              onPressed: () {
                setState(() {
                  selectedIndex = 0;
                });
              },
              icon: const Icon(Icons.arrow_back),
              label: const Text('Back to Dashboard'),
              style: OutlinedButton.styleFrom(
                foregroundColor: goldColor,
                side: const BorderSide(color: goldColor),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _CreationItem {
  final String title;
  final String description;
  final IconData icon;
  final int page;

  const _CreationItem(this.title, this.description, this.icon, this.page);
}
