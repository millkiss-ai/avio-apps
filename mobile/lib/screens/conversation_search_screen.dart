import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../api/pulse_api.dart';
import '../widgets/chat_widgets.dart';

/// Page 22 (search messages): searches within one conversation by message
/// text, captions, file names and cached translations. Pops with the selected
/// message id so the chat can highlight it.
class ConversationSearchScreen extends StatefulWidget {
  const ConversationSearchScreen({
    super.key,
    required this.conversationId,
    required this.otherName,
  });

  final String conversationId;
  final String otherName;

  @override
  State<ConversationSearchScreen> createState() => _ConversationSearchScreenState();
}

class _ConversationSearchScreenState extends State<ConversationSearchScreen> {
  final _controller = TextEditingController();
  final _focus = FocusNode();
  Timer? _debounce;
  List<Map<String, dynamic>> _results = [];
  bool _searching = false;
  bool _searched = false;
  Object? _error;
  String _query = '';
  int _requestSeq = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _focus.requestFocus();
    });
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _controller.dispose();
    _focus.dispose();
    super.dispose();
  }

  void _onChanged(String value) {
    _debounce?.cancel();
    final query = value.trim();
    if (query.isEmpty) {
      setState(() {
        _query = '';
        _results = [];
        _searching = false;
        _searched = false;
        _error = null;
      });
      return;
    }
    _debounce = Timer(const Duration(milliseconds: 320), () => _search(query));
  }

  Future<void> _search(String query) async {
    final seq = ++_requestSeq;
    setState(() {
      _query = query;
      _searching = true;
      _error = null;
    });
    try {
      final data = await context.read<PulseApi>().searchConversationMessages(widget.conversationId, query);
      if (!mounted || seq != _requestSeq) return;
      final results = (data['results'] as List<dynamic>? ?? const [])
          .whereType<Map>()
          .map((item) => Map<String, dynamic>.from(item))
          .toList();
      setState(() {
        _results = results;
        _searching = false;
        _searched = true;
      });
    } catch (error) {
      if (!mounted || seq != _requestSeq) return;
      setState(() {
        _error = error;
        _searching = false;
        _searched = true;
      });
    }
  }

  List<TextSpan> _highlight(String text, TextStyle base, TextStyle emph) {
    final query = _query.trim().toLowerCase();
    if (query.isEmpty) return [TextSpan(text: text, style: base)];
    final lower = text.toLowerCase();
    final spans = <TextSpan>[];
    var start = 0;
    while (true) {
      final index = lower.indexOf(query, start);
      if (index < 0) {
        spans.add(TextSpan(text: text.substring(start), style: base));
        break;
      }
      if (index > start) {
        spans.add(TextSpan(text: text.substring(start, index), style: base));
      }
      spans.add(TextSpan(text: text.substring(index, index + query.length), style: emph));
      start = index + query.length;
    }
    return spans;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        titleSpacing: 0,
        title: TextField(
          controller: _controller,
          focusNode: _focus,
          textInputAction: TextInputAction.search,
          onChanged: _onChanged,
          onSubmitted: (value) {
            _debounce?.cancel();
            final query = value.trim();
            if (query.isNotEmpty) _search(query);
          },
          decoration: const InputDecoration(
            hintText: 'Search in this chat',
            border: InputBorder.none,
          ),
        ),
        actions: [
          if (_controller.text.isNotEmpty)
            IconButton(
              tooltip: 'Clear search',
              onPressed: () {
                _controller.clear();
                _onChanged('');
              },
              icon: const Icon(Icons.close_rounded),
            ),
        ],
      ),
      body: _buildBody(),
    );
  }

  Widget _buildBody() {
    if (_query.isEmpty) {
      return ChatEmptyState(
        icon: Icons.manage_search_rounded,
        title: 'Search messages',
        subtitle: 'Find messages from you or ${widget.otherName} by text, caption, file name or a cached translation.',
      );
    }
    if (_searching && _results.isEmpty) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_error != null) {
      return Center(
        child: ChatErrorState(
          message: pulseErrorMessage(_error!, fallback: 'Could not search messages.'),
          onRetry: () => _search(_query),
        ),
      );
    }
    if (_searched && _results.isEmpty) {
      return ChatEmptyState(
        icon: Icons.search_off_rounded,
        title: 'No messages found',
        subtitle: 'Nothing in this chat matches "$_query".',
      );
    }
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 4),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  '${_results.length} result${_results.length == 1 ? '' : 's'} for "$_query"',
                  style: const TextStyle(color: Color(0xFF6B7180), fontSize: 12.5, fontWeight: FontWeight.w700),
                ),
              ),
              if (_searching)
                const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2)),
            ],
          ),
        ),
        Expanded(
          child: ListView.separated(
            padding: const EdgeInsets.fromLTRB(16, 6, 16, 28),
            itemCount: _results.length,
            separatorBuilder: (_, __) => const SizedBox(height: 8),
            itemBuilder: (context, index) {
              final item = _results[index];
              final id = item['id'] as String?;
              final mine = item['mine'] == true;
              final text = item['text'] as String? ?? '';
              final translated = item['translatedText'] as String?;
              final translationLanguage = item['translationLanguage'] as String?;
              final base = const TextStyle(fontSize: 14, height: 1.35, color: Color(0xFF1F2430));
              final emph = base.copyWith(
                fontWeight: FontWeight.w900,
                backgroundColor: const Color(0xFFFFE9A8),
              );
              return Material(
                color: Theme.of(context).colorScheme.surface,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                  side: const BorderSide(color: Color(0xFFE4E6EE)),
                ),
                child: InkWell(
                  borderRadius: BorderRadius.circular(14),
                  onTap: id == null ? null : () => Navigator.of(context).pop(id),
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                              decoration: BoxDecoration(
                                color: mine ? const Color(0xFFEDEAFD) : const Color(0xFFEAF6EF),
                                borderRadius: BorderRadius.circular(999),
                              ),
                              child: Text(
                                mine ? 'You' : widget.otherName,
                                style: TextStyle(
                                  fontSize: 10.5,
                                  fontWeight: FontWeight.w800,
                                  color: mine ? const Color(0xFF5A50C9) : const Color(0xFF1F7A4D),
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                chatFormatFullTime(item['createdAt']),
                                style: const TextStyle(color: Color(0xFF8A9099), fontSize: 11.5),
                              ),
                            ),
                            const Icon(Icons.chevron_right_rounded, size: 18, color: Color(0xFF9AA0AC)),
                          ],
                        ),
                        const SizedBox(height: 6),
                        Text.rich(TextSpan(children: _highlight(text, base, emph))),
                        if (translated != null && translated.isNotEmpty && translated != text) ...[
                          const SizedBox(height: 5),
                          Text.rich(
                            TextSpan(
                              children: [
                                TextSpan(
                                  text: 'Translation (${chatLanguageLabel(translationLanguage)}): ',
                                  style: const TextStyle(
                                    fontSize: 12,
                                    color: Color(0xFF5A50C9),
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                                ..._highlight(
                                  translated,
                                  const TextStyle(fontSize: 12.5, height: 1.35, color: Color(0xFF4A4F5A)),
                                  const TextStyle(
                                    fontSize: 12.5,
                                    height: 1.35,
                                    fontWeight: FontWeight.w900,
                                    backgroundColor: Color(0xFFFFE9A8),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }
}
