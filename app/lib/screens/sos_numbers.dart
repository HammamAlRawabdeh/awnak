import 'package:material_ui/material_ui.dart';

import '../models.dart';
import '../store.dart';
import '../strings.dart';
import '../theme.dart';
import 'common.dart';

class SosNumbersScreen extends StatefulWidget {
  const SosNumbersScreen({super.key, required this.watch});
  final Watch watch;
  @override
  State<SosNumbersScreen> createState() => _SosNumbersScreenState();
}

class _SosNumbersScreenState extends State<SosNumbersScreen> {
  late final _family = [
    for (var i = 0; i < 2; i++) TextEditingController(text: widget.watch.sosNumbers.elementAtOrNull(i) ?? ''),
  ];
  late final _final = TextEditingController(text: widget.watch.finalNumber);
  late bool _last911 = widget.watch.last911;
  bool _busy = false;

  @override
  void dispose() {
    for (final c in [..._family, _final]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _choose911() async {
    final s = S.of(context);
    final yes = await confirm(context, title: s('confirm911Title'), text: s('confirm911'), action: s('use911'));
    if (yes && mounted) setState(() => _last911 = true);
  }

  Future<void> _save() async {
    final s = S.of(context);
    final store = StoreScope.of(context);
    setState(() => _busy = true);
    final ok = await attempt(context, () async {
      final sent = await store.saveSosNumbers([for (final c in _family) c.text], _final.text, last911: _last911);
      return s(sent ? 'sentToWatch' : 'savedForLater');
    });
    if (!mounted) return;
    setState(() => _busy = false);
    if (ok) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    Widget number(TextEditingController c, String label) => TextField(
      controller: c,
      keyboardType: TextInputType.phone,
      textDirection: TextDirection.ltr,
      decoration: InputDecoration(labelText: label),
    );
    Widget option({required bool selected, required String title, required String help, required VoidCallback onTap}) =>
        ListTile(
          contentPadding: const EdgeInsets.symmetric(horizontal: 12),
          selected: selected,
          leading: Icon(selected ? Icons.radio_button_checked : Icons.radio_button_off),
          title: Text(s(title), style: const TextStyle(fontWeight: FontWeight.w600)),
          subtitle: Text(s(help)),
          onTap: onTap,
        );
    return Scaffold(
      appBar: AppBar(title: Text(s('sosNumbers'))),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text(s('sosNumbersHelp')),
          const SizedBox(height: 16),
          for (final (i, c) in _family.indexed) ...[number(c, s('numberN', i + 1)), const SizedBox(height: 12)],
          const SizedBox(height: 8),
          Text(
            s('lastCallTitle'),
            style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700, color: Brand.teal),
          ),
          Text(s('lastCallHelp'), style: captionStyle),
          const SizedBox(height: 8),
          Panel(
            padding: EdgeInsets.zero,
            child: Column(
              children: [
                option(
                  selected: !_last911,
                  title: 'lastNumber',
                  help: 'lastNumberHelp',
                  onTap: () => setState(() => _last911 = false),
                ),
                if (!_last911)
                  Padding(padding: const EdgeInsets.fromLTRB(16, 0, 16, 16), child: number(_final, s('lastNumber'))),
                const Divider(height: 1),
                option(
                  selected: _last911,
                  title: 'last911',
                  help: 'last911Help',
                  onTap: () => _last911 ? null : _choose911(),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          Text('${s('fallNote')}\n\n${s('voicemailNote')}', style: captionStyle),
          const SizedBox(height: 16),
          BusyButton(label: s('save'), busy: _busy, onPressed: _save),
        ],
      ),
    );
  }
}
