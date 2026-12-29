import 'package:material_ui/material_ui.dart';

import '../store.dart';
import '../strings.dart';
import 'common.dart';

/// For someone who was invited to an already paired watch.
class JoinScreen extends StatefulWidget {
  const JoinScreen({super.key});
  @override
  State<JoinScreen> createState() => _JoinScreenState();
}

class _JoinScreenState extends State<JoinScreen> {
  final _code = TextEditingController();
  bool _busy = false;

  @override
  void dispose() {
    _code.dispose();
    super.dispose();
  }

  Future<void> _join() async {
    final store = StoreScope.of(context);
    setState(() => _busy = true);
    final ok = await attempt(context, () async {
      await store.join(_code.text);
      return null;
    });
    if (!mounted) return;
    setState(() => _busy = false);
    if (ok) Navigator.of(context).popUntil((route) => route.isFirst);
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(s('haveCode'))),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          TextField(
            controller: _code,
            textDirection: TextDirection.ltr,
            textCapitalization: TextCapitalization.characters,
            autocorrect: false,
            decoration: InputDecoration(labelText: s('inviteCode'), hintText: 'ABCD-2345'),
          ),
          const SizedBox(height: 16),
          BusyButton(label: s('join'), busy: _busy, onPressed: _join),
        ],
      ),
    );
  }
}
