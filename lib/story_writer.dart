import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;

import 'api_config.dart';

class StoryWriterScreen extends StatefulWidget {
  const StoryWriterScreen({
    super.key,
    this.httpClient,
    this.requestTimeout,
    this.onStoryGenerated,
  });

  /// Optional HTTP client and timeout make network behavior testable.
  /// The screen owns and closes the supplied client.
  final http.Client? httpClient;
  final Duration? requestTimeout;
  final void Function(String story, String? storyId)? onStoryGenerated;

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
        if (story is String &&
            story.trim().isNotEmpty &&
            story != 'No story received.') {
          widget.onStoryGenerated?.call(story, null);
        }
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
      backgroundColor: const Color(0xFF101014),
      appBar: AppBar(
        backgroundColor: const Color(0xFF1B1B22),
        toolbarHeight: 44,
        foregroundColor: Colors.white,
        title: const Text('Story Writer'),
      ),
      body: LayoutBuilder(
        builder: (context, constraints) {
          final compact = constraints.maxWidth < 760;
          final controls = SizedBox(
            width: compact ? double.infinity : 300,
            child: ColoredBox(
              color: const Color(0xFF18181F),
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const Text(
                      'STORY SETUP',
                      style: TextStyle(
                        color: Color(0xFFD6AD60),
                        fontSize: 10,
                        fontWeight: FontWeight.bold,
                        letterSpacing: 1.2,
                      ),
                    ),
                    const SizedBox(height: 10),
                    _label('TITLE'),
                    _textField(
                      controller: titleController,
                      hint: 'Untitled movie',
                    ),
                    const SizedBox(height: 12),
                    _label('GENRE'),
                    _dropdown(
                      value: genre,
                      items: genres,
                      onChanged: (value) {
                        if (value != null) setState(() => genre = value);
                      },
                    ),
                    const SizedBox(height: 12),
                    _label('DURATION'),
                    _dropdown(
                      value: duration,
                      items: durations,
                      onChanged: (value) {
                        if (value != null) setState(() => duration = value);
                      },
                    ),
                    const SizedBox(height: 12),
                    _label('CONCEPT'),
                    _textField(
                      controller: ideaController,
                      hint: 'Premise, protagonist, conflict and resolution...',
                      maxLines: 8,
                    ),
                    const SizedBox(height: 12),
                    ElevatedButton(
                      onPressed: isGenerating ? null : generateStory,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFFD6AD60),
                        foregroundColor: Colors.black,
                        minimumSize: const Size.fromHeight(36),
                      ),
                      child: isGenerating
                          ? const SizedBox(
                              height: 20,
                              width: 20,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Text('CREATE STORY OUTLINE'),
                    ),
                  ],
                ),
              ),
            ),
          );
          final screenplay = ColoredBox(
            color: const Color(0xFF101014),
            child: generatedStory == null
                ? const Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.description_outlined,
                          size: 42,
                          color: Colors.white38,
                        ),
                        SizedBox(height: 8),
                        Text('Screenplay workspace'),
                        SizedBox(height: 4),
                        Text(
                          'Enter a concept and generate a story outline.',
                          style: TextStyle(fontSize: 11, color: Colors.white54),
                        ),
                      ],
                    ),
                  )
                : ListView(
                    padding: const EdgeInsets.all(20),
                    children: [
                      Container(
                        constraints: const BoxConstraints(maxWidth: 760),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 24,
                          vertical: 20,
                        ),
                        decoration: BoxDecoration(
                          color: const Color(0xFF1A1A20),
                          borderRadius: BorderRadius.circular(6),
                          border: Border.all(color: const Color(0xFF2A2A34)),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                const Expanded(
                                  child: Text(
                                    'GENERATED STORY OUTLINE',
                                    style: TextStyle(
                                      color: Color(0xFFD6AD60),
                                      fontSize: 10,
                                      fontWeight: FontWeight.bold,
                                      letterSpacing: 1.2,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 14),
                            SelectableText(
                              generatedStory!,
                              style: const TextStyle(
                                color: Colors.white,
                                height: 1.65,
                                fontSize: 13,
                                fontFamily: 'Arial',
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
          );
          return compact
              ? Column(
                  children: [
                    SizedBox(height: 280, child: controls),
                    const Divider(height: 1),
                    Expanded(child: screenplay),
                  ],
                )
              : Row(
                  children: [
                    controls,
                    const VerticalDivider(width: 1),
                    Expanded(child: screenplay),
                  ],
                );
        },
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
