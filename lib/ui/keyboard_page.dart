import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../hid/hid.dart';
import '../hid/usages.dart';
import '../settings.dart';
import 'widgets/not_connected.dart';

enum HostStyle { pc, mac }

/// Typing field plus every key a phone keyboard lacks: modifiers, F-keys,
/// arrows, navigation, and common shortcuts for PC or Mac.
class KeyboardPage extends StatefulWidget {
  const KeyboardPage({super.key});

  @override
  State<KeyboardPage> createState() => _KeyboardPageState();
}

class _KeyboardPageState extends State<KeyboardPage> {
  final _hid = Hid.instance;
  final _controller = TextEditingController();
  final _focus = FocusNode();
  String _last = '';
  int _mods = 0; // latched modifiers for the next key
  HostStyle _style = HostStyle.pc;

  @override
  void dispose() {
    _controller.dispose();
    _focus.dispose();
    super.dispose();
  }

  void _haptic() {
    if (AppSettings.instance.haptics) HapticFeedback.selectionClick();
  }

  /// Sends only what changed in the text field, so autocorrect and swipe typing work.
  Future<void> _onChanged(String text) async {
    final old = _last;
    _last = text;
    var common = 0;
    while (common < old.length && common < text.length && old[common] == text[common]) {
      common++;
    }
    final removed = old.length - common;
    final added = text.substring(common);
    for (var i = 0; i < removed; i++) {
      _hid.tap(HidKey.backspace);
    }
    if (added.isEmpty) return;
    if (_mods != 0 && added.length == 1) {
      final usage = _usageFor(added);
      if (usage != null) {
        _hid.tap(usage, _mods);
        setState(() => _mods = 0);
        // Keep the field in step with the host: the shortcut typed nothing there.
        _last = old.substring(0, common);
        _controller.value = TextEditingValue(text: _last, selection: TextSelection.collapsed(offset: _last.length));
        return;
      }
    }
    final skipped = await _hid.type(added);
    if (skipped > 0 && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text('$skipped character${skipped == 1 ? '' : 's'} can\'t be typed over Bluetooth on a US layout.'),
        duration: const Duration(seconds: 2),
      ));
    }
  }

  int? _usageFor(String c) {
    final ch = c.toLowerCase();
    if (RegExp(r'^[a-z]$').hasMatch(ch)) return HidKey.letter(ch);
    if (RegExp(r'^[1-9]$').hasMatch(ch)) return 0x1E + int.parse(ch) - 1;
    if (ch == '0') return 0x27;
    if (ch == ' ') return HidKey.space;
    return null;
  }

  void _key(int usage) {
    _haptic();
    _hid.tap(usage, _mods);
    if (_mods != 0) setState(() => _mods = 0);
  }

  void _shortcut(int mods, int usage) {
    _haptic();
    _hid.tap(usage, mods);
  }

  int get _cmd => _style == HostStyle.mac ? Mod.gui : Mod.ctrl;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return NotConnectedGate(
      child: ListenableBuilder(
        listenable: _hid,
        builder: (context, _) => ListView(
          padding: const EdgeInsets.fromLTRB(12, 4, 12, 24),
          children: [
            TextField(
              controller: _controller,
              focusNode: _focus,
              onChanged: _onChanged,
              minLines: 2,
              maxLines: 5,
              keyboardType: TextInputType.multiline,
              decoration: InputDecoration(
                hintText: 'Type here and it appears on the device',
                filled: true,
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(20), borderSide: BorderSide.none),
                suffixIcon: IconButton(
                  tooltip: 'Clear the field (nothing is sent)',
                  icon: const Icon(Icons.clear),
                  onPressed: () {
                    _controller.clear();
                    _last = '';
                  },
                ),
              ),
            ),
            const SizedBox(height: 12),
            Row(children: [
              Expanded(
                child: SegmentedButton<HostStyle>(
                  segments: const [
                    ButtonSegment(value: HostStyle.pc, label: Text('PC'), icon: Icon(Icons.window)),
                    ButtonSegment(value: HostStyle.mac, label: Text('Mac'), icon: Icon(Icons.laptop_mac)),
                  ],
                  selected: {_style},
                  onSelectionChanged: (v) => setState(() => _style = v.first),
                ),
              ),
              const SizedBox(width: 12),
              _Led(label: 'Caps', on: _hid.state.capsLock),
            ]),
            const SizedBox(height: 12),
            _modifierRow(scheme),
            const SizedBox(height: 10),
            _grid([
              ('Esc', HidKey.escape), ('Tab', HidKey.tab), ('Caps', HidKey.capsLock), ('⌫', HidKey.backspace),
              ('Del', HidKey.delete), ('Ins', HidKey.insert), ('Home', HidKey.home), ('End', HidKey.end),
              ('PgUp', HidKey.pageUp), ('PgDn', HidKey.pageDown), ('PrtSc', HidKey.printScreen), ('Enter', HidKey.enter),
            ]),
            const SizedBox(height: 10),
            _arrows(),
            const SizedBox(height: 10),
            _grid([for (var i = 1; i <= 12; i++) ('F$i', HidKey.fn(i))]),
            const SizedBox(height: 16),
            Text('Shortcuts', style: Theme.of(context).textTheme.titleSmall),
            const SizedBox(height: 8),
            Wrap(spacing: 8, runSpacing: 8, children: [
              _chip('Copy', _cmd, HidKey.letter('c')),
              _chip('Paste', _cmd, HidKey.letter('v')),
              _chip('Cut', _cmd, HidKey.letter('x')),
              _chip('Undo', _cmd, HidKey.letter('z')),
              _chip('Redo', _cmd | Mod.shift, HidKey.letter('z')),
              _chip('Select all', _cmd, HidKey.letter('a')),
              _chip('Find', _cmd, HidKey.letter('f')),
              _chip('Save', _cmd, HidKey.letter('s')),
              _chip('New tab', _cmd, HidKey.letter('t')),
              _chip('Close tab', _cmd, HidKey.letter('w')),
              if (_style == HostStyle.pc) ...[
                _chip('Alt+Tab', Mod.alt, HidKey.tab),
                _chip('Show desktop', Mod.gui, HidKey.letter('d')),
                _chip('Lock', Mod.gui, HidKey.letter('l')),
                _chip('Task view', Mod.gui, HidKey.tab),
                _chip('Snip', Mod.gui | Mod.shift, HidKey.letter('s')),
                _chip('Start', 0, HidKey.leftGui),
              ] else ...[
                _chip('Cmd+Tab', Mod.gui, HidKey.tab),
                _chip('Spotlight', Mod.gui, HidKey.space),
                _chip('Mission Control', Mod.ctrl, HidKey.up),
                _chip('Lock', Mod.ctrl | Mod.gui, HidKey.letter('q')),
                _chip('Screenshot', Mod.gui | Mod.shift, 0x21),
                _chip('Quit app', Mod.gui, HidKey.letter('q')),
              ],
            ]),
          ],
        ),
      ),
    );
  }

  Widget _modifierRow(ColorScheme scheme) {
    final mods = <(String, int)>[
      ('Ctrl', Mod.ctrl),
      ('Shift', Mod.shift),
      (_style == HostStyle.mac ? 'Option' : 'Alt', Mod.alt),
      (_style == HostStyle.mac ? 'Cmd' : 'Win', Mod.gui),
    ];
    return Row(children: [
      for (final (label, bit) in mods)
        Expanded(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 3),
            child: FilterChip(
              label: SizedBox(width: double.infinity, child: Text(label, textAlign: TextAlign.center)),
              selected: _mods & bit != 0,
              showCheckmark: false,
              onSelected: (on) {
                _haptic();
                setState(() => _mods = on ? _mods | bit : _mods & ~bit);
              },
            ),
          ),
        ),
    ]);
  }

  Widget _grid(List<(String, int)> keys) {
    return GridView.count(
      crossAxisCount: 4,
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      mainAxisSpacing: 6,
      crossAxisSpacing: 6,
      childAspectRatio: 2.1,
      children: [for (final (label, usage) in keys) _KeyButton(label: label, onTap: () => _key(usage))],
    );
  }

  Widget _arrows() {
    return SizedBox(
      height: 104,
      child: Column(children: [
        Expanded(
          child: Row(children: [
            const Spacer(),
            Expanded(child: _KeyButton(icon: Icons.keyboard_arrow_up, onTap: () => _key(HidKey.up))),
            const Spacer(),
          ]),
        ),
        const SizedBox(height: 6),
        Expanded(
          child: Row(children: [
            Expanded(child: _KeyButton(icon: Icons.keyboard_arrow_left, onTap: () => _key(HidKey.left))),
            const SizedBox(width: 6),
            Expanded(child: _KeyButton(icon: Icons.keyboard_arrow_down, onTap: () => _key(HidKey.down))),
            const SizedBox(width: 6),
            Expanded(child: _KeyButton(icon: Icons.keyboard_arrow_right, onTap: () => _key(HidKey.right))),
          ]),
        ),
      ]),
    );
  }

  Widget _chip(String label, int mods, int usage) =>
      ActionChip(label: Text(label), onPressed: () => _shortcut(mods, usage));
}

class _KeyButton extends StatelessWidget {
  const _KeyButton({this.label, this.icon, required this.onTap});

  final String? label;
  final IconData? icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return FilledButton.tonal(
      style: FilledButton.styleFrom(
        padding: EdgeInsets.zero,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      ),
      onPressed: onTap,
      child: icon != null ? Icon(icon) : Text(label!, maxLines: 1),
    );
  }
}

class _Led extends StatelessWidget {
  const _Led({required this.label, required this.on});

  final String label;
  final bool on;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Row(mainAxisSize: MainAxisSize.min, children: [
      AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        width: 8,
        height: 8,
        decoration: BoxDecoration(shape: BoxShape.circle, color: on ? Colors.greenAccent : scheme.outlineVariant),
      ),
      const SizedBox(width: 6),
      Text(label, style: Theme.of(context).textTheme.labelMedium),
    ]);
  }
}
