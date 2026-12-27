import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../hid/hid.dart';
import '../settings.dart';
import '../text/sender.dart';
import '../text/snippets.dart';
import '../text/typing.dart';

/// Saved text and URLs that type out on the connected device in one tap, plus a
/// box for sending something once (pasted or written on the phone).
class SnippetsPage extends StatefulWidget {
  const SnippetsPage({super.key});

  @override
  State<SnippetsPage> createState() => _SnippetsPageState();
}

class _SnippetsPageState extends State<SnippetsPage> {
  final _store = SnippetStore.instance;
  final _once = TextEditingController();
  bool _onceEnter = false;

  @override
  void initState() {
    super.initState();
    _store.load();
    _once.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _once.dispose();
    super.dispose();
  }

  void _haptic() {
    if (AppSettings.instance.haptics) HapticFeedback.selectionClick();
  }

  Future<void> _paste() async {
    final data = await Clipboard.getData(Clipboard.kTextPlain);
    final t = data?.text;
    if (t == null || t.isEmpty) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('The clipboard has no text.')));
      }
      return;
    }
    _once.value = TextEditingValue(text: t, selection: TextSelection.collapsed(offset: t.length));
  }

  Future<void> _sendOnce() async {
    _haptic();
    final t = _once.text;
    if (t.isEmpty) return;
    await sendText(context, _onceEnter ? '$t\n' : t);
  }

  Future<void> _send(Snippet s) async {
    _haptic();
    await sendText(context, s.typed, what: '"${s.label}"');
  }

  Future<void> _edit([Snippet? s, String? prefill]) async {
    final result = await Navigator.of(context).push<Snippet>(MaterialPageRoute(
      fullscreenDialog: true,
      builder: (_) => SnippetEditor(
        snippet: s ?? Snippet(id: _store.newId(), title: '', text: prefill ?? '', enterAfter: _onceEnter && prefill != null),
        isNew: s == null,
      ),
    ));
    if (result != null) await _store.upsert(result);
  }

  Future<void> _delete(Snippet s) async {
    final index = _store.items.indexOf(s);
    await _store.remove(s.id);
    if (!mounted) return;
    ScaffoldMessenger.of(context).hideCurrentSnackBar();
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text('Deleted "${s.label}"'),
      action: SnackBarAction(label: 'Undo', onPressed: () => _store.insertAt(index, s)),
    ));
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(title: const Text('Snippets')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _edit(),
        icon: const Icon(Icons.add),
        label: const Text('New snippet'),
      ),
      body: ListenableBuilder(
        listenable: Listenable.merge([_store, Hid.instance]),
        builder: (context, _) {
          final items = _store.items;
          final connected = Hid.instance.state.isConnected;
          return ReorderableListView.builder(
            padding: const EdgeInsets.fromLTRB(12, 4, 12, 96),
            header: _header(context, scheme, connected, items.isEmpty),
            itemCount: items.length,
            onReorderItem: (from, to) => _store.move(from, to),
            itemBuilder: (context, i) {
              final s = items[i];
              final warn = untypable(normalizeForTyping(s.text)).isNotEmpty;
              return Card.filled(
                key: ValueKey(s.id),
                margin: const EdgeInsets.symmetric(vertical: 4),
                child: ListTile(
                  contentPadding: const EdgeInsets.only(left: 16, right: 4),
                  leading: Icon(s.looksLikeUrl ? Icons.link : Icons.notes),
                  title: Text(s.label, maxLines: 1, overflow: TextOverflow.ellipsis),
                  subtitle: Text(
                    [
                      if (s.title.trim().isNotEmpty) s.text.replaceAll('\n', ' ⏎ '),
                      if (s.enterAfter) 'then Enter',
                      if (warn) 'some characters will be skipped',
                    ].join(' · '),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                  onTap: connected ? () => _send(s) : null,
                  enabled: true,
                  trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                    IconButton(
                      tooltip: 'Type it',
                      icon: const Icon(Icons.send),
                      onPressed: connected ? () => _send(s) : null,
                    ),
                    PopupMenuButton<String>(
                      tooltip: 'More',
                      onSelected: (v) => switch (v) {
                        'edit' => _edit(s),
                        'copy' => Clipboard.setData(ClipboardData(text: s.text)),
                        _ => _delete(s),
                      },
                      itemBuilder: (_) => const [
                        PopupMenuItem(value: 'edit', child: Text('Edit')),
                        PopupMenuItem(value: 'copy', child: Text('Copy to phone clipboard')),
                        PopupMenuItem(value: 'delete', child: Text('Delete')),
                      ],
                    ),
                  ]),
                ),
              );
            },
          );
        },
      ),
    );
  }

  Widget _header(BuildContext context, ColorScheme scheme, bool connected, bool empty) {
    final note = untypableNote(normalizeForTyping(_once.text));
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      if (!connected)
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Text(
            'No device connected. You can still add and edit snippets.',
            style: TextStyle(color: scheme.onSurfaceVariant),
          ),
        ),
      Card.outlined(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 12, 12, 8),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text('Send once', style: Theme.of(context).textTheme.titleSmall),
            const SizedBox(height: 8),
            TextField(
              controller: _once,
              minLines: 1,
              maxLines: 6,
              keyboardType: TextInputType.multiline,
              decoration: InputDecoration(
                hintText: 'Paste or write text or a URL',
                filled: true,
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: BorderSide.none),
                suffixIcon: _once.text.isEmpty
                    ? IconButton(tooltip: 'Paste', icon: const Icon(Icons.content_paste), onPressed: _paste)
                    : IconButton(tooltip: 'Clear', icon: const Icon(Icons.clear), onPressed: _once.clear),
              ),
            ),
            if (note != null) ...[
              const SizedBox(height: 6),
              Text(note, style: TextStyle(color: scheme.error, fontSize: 12)),
            ],
            Row(children: [
              Expanded(
                child: CheckboxListTile(
                  contentPadding: EdgeInsets.zero,
                  dense: true,
                  controlAffinity: ListTileControlAffinity.leading,
                  title: const Text('Press Enter after'),
                  value: _onceEnter,
                  onChanged: (v) => setState(() => _onceEnter = v ?? false),
                ),
              ),
              TextButton(
                onPressed: _once.text.isEmpty ? null : () => _edit(null, _once.text),
                child: const Text('Save'),
              ),
              const SizedBox(width: 4),
              FilledButton.icon(
                onPressed: connected && _once.text.isNotEmpty ? _sendOnce : null,
                icon: const Icon(Icons.send, size: 18),
                label: const Text('Type it'),
              ),
            ]),
          ]),
        ),
      ),
      const SizedBox(height: 12),
      if (empty)
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 24, horizontal: 8),
          child: Text(
            'Save URLs, addresses, commands or anything you type often. Tap one and it types out on the connected device.',
            textAlign: TextAlign.center,
            style: TextStyle(color: scheme.onSurfaceVariant),
          ),
        )
      else
        Padding(
          padding: const EdgeInsets.fromLTRB(4, 0, 4, 4),
          child: Text(
            'Tap to type. Long-press and drag to reorder.',
            style: Theme.of(context).textTheme.labelMedium?.copyWith(color: scheme.onSurfaceVariant),
          ),
        ),
    ]);
  }
}

/// Add or change one snippet.
class SnippetEditor extends StatefulWidget {
  const SnippetEditor({super.key, required this.snippet, required this.isNew});

  final Snippet snippet;
  final bool isNew;

  @override
  State<SnippetEditor> createState() => _SnippetEditorState();
}

class _SnippetEditorState extends State<SnippetEditor> {
  late final _title = TextEditingController(text: widget.snippet.title);
  late final _text = TextEditingController(text: widget.snippet.text);
  late bool _enter = widget.snippet.enterAfter;

  @override
  void initState() {
    super.initState();
    _text.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _title.dispose();
    _text.dispose();
    super.dispose();
  }

  void _save() {
    if (_text.text.isEmpty) return;
    Navigator.of(context).pop(widget.snippet.copyWith(title: _title.text.trim(), text: _text.text, enterAfter: _enter));
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final note = untypableNote(normalizeForTyping(_text.text));
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.isNew ? 'New snippet' : 'Edit snippet'),
        actions: [
          TextButton(onPressed: _text.text.isEmpty ? null : _save, child: const Text('Save')),
          const SizedBox(width: 8),
        ],
      ),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        TextField(
          controller: _title,
          textCapitalization: TextCapitalization.sentences,
          decoration: const InputDecoration(labelText: 'Name (optional)', border: OutlineInputBorder()),
        ),
        const SizedBox(height: 16),
        TextField(
          controller: _text,
          autofocus: widget.isNew && _text.text.isEmpty,
          minLines: 3,
          maxLines: 12,
          keyboardType: TextInputType.multiline,
          decoration: const InputDecoration(
            labelText: 'Text to type',
            alignLabelWithHint: true,
            border: OutlineInputBorder(),
            helperText: 'New lines are typed as Enter.',
          ),
        ),
        if (note != null) ...[
          const SizedBox(height: 8),
          Text(note, style: TextStyle(color: scheme.error)),
        ],
        const SizedBox(height: 8),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('Press Enter after typing'),
          subtitle: const Text('Opens a URL in an address bar or runs a command'),
          value: _enter,
          onChanged: (v) => setState(() => _enter = v),
        ),
        const SizedBox(height: 8),
        Text(
          'The device types what a US English keyboard would, so set its keyboard layout to English (US) '
          'for symbols to come out right. Avoid saving passwords here: snippets are stored on the phone unencrypted.',
          style: Theme.of(context).textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
        ),
      ]),
    );
  }
}
