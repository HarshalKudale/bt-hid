import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../hid/hid.dart';
import '../settings.dart';
import '../text/sender.dart';
import '../text/typing.dart';
import '../voice/voice.dart';

/// Voices the app offers. Only Latin letters can be typed over the keyboard,
/// so these are English variants plus the phone's own setting.
const voiceLanguages = <(String, String)>[
  ('', 'Phone language'),
  ('en-IN', 'English (India)'),
  ('en-US', 'English (US)'),
  ('en-GB', 'English (UK)'),
  ('en-AU', 'English (Australia)'),
];

String voiceLanguageLabel(String tag) =>
    voiceLanguages.firstWhere((l) => l.$1 == tag, orElse: () => (tag, tag)).$2;

/// Opens voice typing over whatever screen is showing.
Future<void> showVoiceSheet(BuildContext context) => showModalBottomSheet<void>(
  context: context,
  isScrollControlled: true,
  showDragHandle: true,
  builder: (_) => const VoicePanel(),
);

/// Speak on the phone; the words are typed on the connected device, either
/// after you check them or as soon as each phrase is heard.
class VoicePanel extends StatefulWidget {
  const VoicePanel({super.key});

  @override
  State<VoicePanel> createState() => _VoicePanelState();
}

class _VoicePanelState extends State<VoicePanel> {
  final _voice = Voice.instance;
  final _settings = AppSettings.instance;
  final _review = TextEditingController();
  final _typed = <String>[];
  StreamSubscription<String>? _phraseSub;
  StreamSubscription<void>? _endSub;
  bool _keepGoing = false;
  bool _enterAfter = false;
  int _quietInARow = 0;
  bool? _available;
  String? _note;

  bool get _direct => _settings.voiceTypeRightAway;

  @override
  void initState() {
    super.initState();
    _review.addListener(() => setState(() {}));
    _phraseSub = _voice.phrases.listen(_onPhrase);
    _endSub = _voice.ends.listen((_) => _onEnd());
    _voice.available().then((ok) {
      if (mounted) setState(() => _available = ok);
    });
  }

  @override
  void dispose() {
    _keepGoing = false;
    _phraseSub?.cancel();
    _endSub?.cancel();
    if (_voice.listening) _voice.cancel();
    _review.dispose();
    super.dispose();
  }

  void _haptic() {
    if (_settings.haptics) HapticFeedback.selectionClick();
  }

  Future<void> _onPhrase(String phrase) async {
    _quietInARow = 0;
    if (!mounted) return;
    if (_direct) {
      final text = _typed.isEmpty ? phrase.trim() : ' ${phrase.trim()}';
      final sent = await sendText(context, text);
      if (sent && mounted) setState(() => _typed.add(phrase.trim()));
    } else {
      final t = joinPhrase(_review.text, phrase);
      _review.value = TextEditingValue(text: t, selection: TextSelection.collapsed(offset: t.length));
    }
  }

  void _onEnd() {
    if (!mounted) return;
    final code = _voice.errorCode;
    if (_voice.error != null && Voice.isSilence(code)) _quietInARow++;
    final silenceOk = _voice.error == null || Voice.isSilence(code);
    if (_direct && _keepGoing && silenceOk && _quietInARow < 3) {
      // Keep listening for the next phrase.
      Future.delayed(const Duration(milliseconds: 250), () {
        if (mounted && _keepGoing && !_voice.listening) _voice.start(_settings.voiceLanguage);
      });
      return;
    }
    setState(() {
      if (_keepGoing && _quietInARow >= 3) _note = 'Stopped listening after a quiet spell.';
      _keepGoing = false;
      _quietInARow = 0;
    });
  }

  Future<void> _toggle() async {
    _haptic();
    if (_voice.listening || _keepGoing) {
      setState(() => _keepGoing = false);
      await _voice.stop();
      return;
    }
    setState(() => _note = null);
    if (!await _voice.hasMic()) {
      final granted = await _voice.requestMic();
      if (!granted) {
        if (mounted) setState(() => _note = 'Voice typing needs the microphone. Allow it in the app\'s Android settings.');
        return;
      }
    }
    if (!mounted) return;
    _quietInARow = 0;
    setState(() => _keepGoing = _direct);
    final ok = await _voice.start(_settings.voiceLanguage);
    if (!ok && mounted) setState(() => _keepGoing = false);
  }

  String _status(bool connected) {
    if (_available == false) {
      return 'This phone has no speech recognition service. Turn on Google\'s speech services or install one.';
    }
    if (_voice.listening) return _direct ? 'Listening. Each phrase types when you pause.' : 'Listening…';
    if (_keepGoing) return 'Listening…';
    final err = _voice.error;
    if (err != null && !Voice.isSilence(_voice.errorCode)) return err;
    if (_note != null) return _note!;
    if (_direct && !connected) return 'Connect a device to type right away.';
    return 'Tap the mic and speak.';
  }

  Future<void> _sendReview() async {
    _haptic();
    final t = _review.text;
    if (t.trim().isEmpty) return;
    final ok = await sendText(context, _enterAfter ? '$t\n' : t);
    if (ok) _review.clear();
  }

  void _setMode(bool direct) {
    if (_voice.listening) _voice.cancel();
    setState(() => _keepGoing = false);
    _settings.update((s) => s.voiceTypeRightAway = direct);
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final bottom = MediaQuery.viewInsetsOf(context).bottom;
    return ListenableBuilder(
      listenable: Listenable.merge([_voice, _settings, Hid.instance]),
      builder: (context, _) {
        final connected = Hid.instance.state.isConnected;
        final active = _voice.listening || _keepGoing;
        final canStart = _available != false && (!_direct || connected);
        final status = _status(connected);
        return Padding(
          padding: EdgeInsets.fromLTRB(16, 0, 16, 16 + bottom),
          child: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Row(children: [
                Expanded(child: Text('Voice typing', style: Theme.of(context).textTheme.titleLarge)),
                PopupMenuButton<String>(
                  tooltip: 'Language',
                  initialValue: _settings.voiceLanguage,
                  onSelected: (v) {
                    if (_voice.listening) _voice.cancel();
                    setState(() => _keepGoing = false);
                    _settings.update((s) => s.voiceLanguage = v);
                  },
                  itemBuilder: (_) => [
                    for (final (tag, label) in voiceLanguages) PopupMenuItem(value: tag, child: Text(label)),
                  ],
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                    child: Row(mainAxisSize: MainAxisSize.min, children: [
                      const Icon(Icons.translate, size: 18),
                      const SizedBox(width: 6),
                      Text(voiceLanguageLabel(_settings.voiceLanguage)),
                      const Icon(Icons.arrow_drop_down),
                    ]),
                  ),
                ),
              ]),
              const SizedBox(height: 8),
              SegmentedButton<bool>(
                segments: const [
                  ButtonSegment(value: false, label: Text('Check first'), icon: Icon(Icons.edit_note)),
                  ButtonSegment(value: true, label: Text('Type right away'), icon: Icon(Icons.bolt)),
                ],
                selected: {_direct},
                onSelectionChanged: (v) => _setMode(v.first),
              ),
              const SizedBox(height: 20),
              Center(child: _MicButton(active: active, level: _voice.level, enabled: canStart, onTap: _toggle)),
              const SizedBox(height: 12),
              Text(status, textAlign: TextAlign.center, style: TextStyle(color: scheme.onSurfaceVariant)),
              if (_voice.partial.isNotEmpty) ...[
                const SizedBox(height: 8),
                Text(
                  _voice.partial,
                  textAlign: TextAlign.center,
                  style: TextStyle(fontStyle: FontStyle.italic, color: scheme.onSurfaceVariant),
                ),
              ],
              const SizedBox(height: 16),
              if (_direct) _typedLog(context, scheme) else _reviewBox(context, scheme, connected),
              const SizedBox(height: 8),
              Text(
                'Only English letters, numbers and symbols can be typed, so pick an English voice. '
                'Your phone\'s speech service does the listening; it may use the internet unless you have its offline pack.',
                style: Theme.of(context).textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
              ),
            ]),
          ),
        );
      },
    );
  }

  Widget _reviewBox(BuildContext context, ColorScheme scheme, bool connected) {
    final note = untypableNote(normalizeForTyping(_review.text));
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      TextField(
        controller: _review,
        minLines: 2,
        maxLines: 6,
        keyboardType: TextInputType.multiline,
        decoration: InputDecoration(
          hintText: 'What you say shows here. Fix it, then type it.',
          filled: true,
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: BorderSide.none),
          suffixIcon: _review.text.isEmpty
              ? null
              : IconButton(tooltip: 'Clear', icon: const Icon(Icons.clear), onPressed: _review.clear),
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
            value: _enterAfter,
            onChanged: (v) => setState(() => _enterAfter = v ?? false),
          ),
        ),
        FilledButton.icon(
          onPressed: connected && _review.text.trim().isNotEmpty ? _sendReview : null,
          icon: const Icon(Icons.send, size: 18),
          label: Text(connected ? 'Type it' : 'Not connected'),
        ),
      ]),
    ]);
  }

  Widget _typedLog(BuildContext context, ColorScheme scheme) {
    if (_typed.isEmpty) {
      return Text(
        'Nothing typed yet. Tap the mic once; it keeps listening until you tap it again.',
        textAlign: TextAlign.center,
        style: Theme.of(context).textTheme.bodyMedium?.copyWith(color: scheme.onSurfaceVariant),
      );
    }
    final recent = _typed.length > 4 ? _typed.sublist(_typed.length - 4) : _typed;
    return Card.outlined(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('Typed', style: Theme.of(context).textTheme.labelLarge),
          const SizedBox(height: 4),
          for (final p in recent) Text(p, maxLines: 2, overflow: TextOverflow.ellipsis),
        ]),
      ),
    );
  }
}

class _MicButton extends StatelessWidget {
  const _MicButton({required this.active, required this.level, required this.enabled, required this.onTap});

  final bool active;
  final double level;
  final bool enabled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final ring = active ? 88.0 + 28 * level : 88.0;
    return SizedBox(
      width: 120,
      height: 120,
      child: Stack(alignment: Alignment.center, children: [
        AnimatedContainer(
          duration: const Duration(milliseconds: 90),
          width: ring,
          height: ring,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: active ? scheme.primary.withValues(alpha: 0.25) : Colors.transparent,
          ),
        ),
        SizedBox(
          width: 80,
          height: 80,
          child: FloatingActionButton(
            heroTag: null,
            elevation: 0,
            tooltip: active ? 'Stop listening' : 'Start listening',
            backgroundColor: active ? scheme.primary : scheme.primaryContainer,
            foregroundColor: active ? scheme.onPrimary : scheme.onPrimaryContainer,
            onPressed: enabled || active ? onTap : null,
            shape: const CircleBorder(),
            child: Icon(active ? Icons.stop : Icons.mic, size: 36),
          ),
        ),
      ]),
    );
  }
}
