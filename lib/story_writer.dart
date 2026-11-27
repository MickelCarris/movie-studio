import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;

import 'api_config.dart';

class StoryWriterScreen extends StatefulWidget {
  const StoryWriterScreen({super.key, this.httpClient, this.requestTimeout});

  /// Optional HTTP client and timeout make network behavior testable.
  /// The screen owns and closes the supplied client.
  final http.Client? httpClient;
  final Duration? requestTimeout;

  @override
  State<StoryWriterScreen> createState() => _StoryWriterScreenState();
}

class _StoryWriterScreenState extends State<StoryWriterScreen> {
  late final http.Client _httpClient = widget.httpClient ?? http.Client();
  Completer<void>? _activeRequestAbort;

  Duration get _requestTimeout =>
      widget.requestTimeout ?? ApiConfig.storyWriterTimeout;

  bool isGenerating = false;

  final TextEditingController titleController = TextEditingController();
  final TextEditingController ideaController = TextEditingController();

  String genre = 'Action';
  String duration = '5 minutes';
  String? generatedStory;

  final List<String> genres = [
    'Action',
    'Adventure',
    'Science Fiction',
    'Fantasy',
    'Horror',
    'Thriller',
    'Romance',
    'Comedy',
    'Drama',
    'Mystery',
    'Animation',
  ];

  final List<String> durations = [
    '1 minute',
    '3 minutes',
    '5 minutes',
    '10 minutes',
    '15 minutes',
    '30 minutes',
    '60 minutes',
  ];

  // Connect to the Python backend and generate a story.
  Future<void> generateStory() async {
    if (isGenerating) return;

    if (ideaController.text.trim().isEmpty) {
      setState(() {
        generatedStory = 'Please enter a story idea first.';
      });
      return;
    }

    setState(() {
      isGenerating = true;
      generatedStory = 'AI is writing your movie story...';
    });

    final abortSignal = Completer<void>();
    _activeRequestAbort = abortSignal;
    try {
      final request =
          http.AbortableRequest(
              'POST',
              ApiConfig.generateStoryUri,
              abortTrigger: abortSignal.future,
            )
            ..headers['Content-Type'] = 'application/json'
            ..body = jsonEncode({
              'title': titleController.text.trim().isEmpty
                  ? 'Untitled Movie'
                  : titleController.text.trim(),
              'genre': genre,
              'duration': duration,
              'idea': ideaController.text.trim(),
            });

      final response =
          await (() async {
            final streamedResponse = await _httpClient.send(request);
            return http.Response.fromStream(streamedResponse);
          })().timeout(
            _requestTimeout,
            onTimeout: () {
              if (!abortSignal.isCompleted) abortSignal.complete();
              throw TimeoutException('Story generation request timed out.');
            },
          );

      if (!mounted) return;
      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        final story = data is Map<String, dynamic> ? data['story'] : null;

        setState(() {
          generatedStory = story is String ? story : 'No story received.';
        });
      } else {
        setState(() {
          generatedStory = _serverErrorMessage(response);
        });
      }
    } on TimeoutException {
      _showError(
        'Story generation timed out. Please try again with the same idea.',
      );
    } on http.ClientException {
      _showError(
        'Could not reach the Movie Studio server. Check that it is running '
        'and that API_BASE_URL points to the correct address.',
      );
    } on FormatException {
      _showError(
        'The server returned an unreadable response. Please try again.',
      );
    } on StateError catch (error) {
      _showError(error.message);
    } catch (_) {
      _showError('Story generation failed. Please try again.');
    } finally {
      if (identical(_activeRequestAbort, abortSignal)) {
        _activeRequestAbort = null;
      }
      if (mounted) {
        setState(() {
          isGenerating = false;
        });
      } else {
        _httpClient.close();
      }
    }
  }

  String _serverErrorMessage(http.Response response) {
    if (response.statusCode == 503) {
      return 'The story generation service is temporarily unavailable. '
          'Please try again shortly.';
    }
    String? detail;
    try {
      final body = jsonDecode(response.body);
      if (body is Map<String, dynamic> && body['detail'] is String) {
        detail = body['detail'] as String;
      }
    } on FormatException {
      // Fall back to the status code if the response is not JSON.
    }
    final safeDetail = detail?.trim();
    if (safeDetail != null && safeDetail.isNotEmpty) {
      return 'Generation failed (${response.statusCode}): $safeDetail';
    }
    return 'Generation failed (HTTP ${response.statusCode}). Please try again.';
  }

  void _showError(String message) {
    if (!mounted) return;
    setState(() {
      generatedStory = message;
    });
  }

  @override
  void dispose() {
    final activeAbort = _activeRequestAbort;
    if (activeAbort != null && !activeAbort.isCompleted) {
      activeAbort.complete();
    } else {
      _httpClient.close();
    }
    titleController.dispose();
    ideaController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF101010),
      appBar: AppBar(
        backgroundColor: const Color(0xFF181818),
        foregroundColor: Colors.white,
        title: const Text('AI Story Writer'),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 850),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Text(
                  'CREATE YOUR MOVIE STORY',
                  style: TextStyle(
                    color: Color(0xFFD6AD60),
                    fontSize: 22,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 8),
                const Text(
                  'Turn your imagination into a movie plan.',
                  style: TextStyle(color: Colors.white70),
                ),
                const SizedBox(height: 25),

                _label('MOVIE TITLE'),
                _textField(
                  controller: titleController,
                  hint: 'Enter your movie title',
                ),
                const SizedBox(height: 20),

                _label('STORY IDEA'),
                _textField(
                  controller: ideaController,
                  hint: 'Describe your movie idea, characters, events, and ending...',
                  maxLines: 6,
                ),
                const SizedBox(height: 20),

                _label('MOVIE GENRE'),
                _dropdown(
                  value: genre,
                  items: genres,
                  onChanged: (value) {
                    if (value != null) {
                      setState(() => genre = value);
                    }
                  },
                ),
                const SizedBox(height: 20),

                _label('TARGET MOVIE DURATION'),
                _dropdown(
                  value: duration,
                  items: durations,
                  onChanged: (value) {
                    if (value != null) {
                      setState(() => duration = value);
                    }
                  },
                ),
                const SizedBox(height: 25),

                ElevatedButton.icon(
                  onPressed: isGenerating ? null : generateStory,
                  icon: isGenerating
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.auto_awesome),
                  label: Text(
                    isGenerating
                        ? 'GENERATING STORY...'
                        : 'CREATE STORY OUTLINE',
                  ),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFFD6AD60),
                    foregroundColor: Colors.black,
                    padding: const EdgeInsets.symmetric(vertical: 18),
                  ),
                ),

                if (generatedStory != null) ...[
                  const SizedBox(height: 30),
                  const Divider(color: Colors.white24),
                  const SizedBox(height: 15),
                  const Text(
                    'YOUR STORY OUTLINE',
                    style: TextStyle(
                      color: Color(0xFFD6AD60),
                      fontSize: 20,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 15),
                  Container(
                    padding: const EdgeInsets.all(18),
                    decoration: BoxDecoration(
                      color: const Color(0xFF202020),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: Colors.white12),
                    ),
                    child: SelectableText(
                      generatedStory!,
                      style: const TextStyle(color: Colors.white, height: 1.6),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _label(String text) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Text(
        text,
        style: const TextStyle(
          color: Color(0xFFD6AD60),
          fontWeight: FontWeight.bold,
          fontSize: 12,
        ),
      ),
    );
  }

  Widget _textField({
    required TextEditingController controller,
    required String hint,
    int maxLines = 1,
  }) {
    return TextField(
      controller: controller,
      maxLines: maxLines,
      style: const TextStyle(color: Colors.white),
      decoration: InputDecoration(
        hintText: hint,
        hintStyle: const TextStyle(color: Colors.white38),
        filled: true,
        fillColor: const Color(0xFF202020),
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
      ),
    );
  }

  Widget _dropdown({
    required String value,
    required List<String> items,
    required ValueChanged<String?> onChanged,
  }) {
    return DropdownButtonFormField<String>(
      initialValue: value,
      dropdownColor: const Color(0xFF252525),
      style: const TextStyle(color: Colors.white),
      decoration: InputDecoration(
        filled: true,
        fillColor: const Color(0xFF202020),
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
      ),
      items: items.map((item) {
        return DropdownMenuItem(value: item, child: Text(item));
      }).toList(),
      onChanged: onChanged,
    );
  }
}
