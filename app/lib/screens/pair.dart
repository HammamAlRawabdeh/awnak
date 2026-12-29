import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

import '../store.dart';
import '../strings.dart';
import 'common.dart';
import 'join.dart';

class PairScreen extends StatefulWidget {
  const PairScreen({super.key, this.first = false});

  /// True when shown instead of the home screen because no watch is paired yet.
  final bool first;
  @override
  State<PairScreen> createState() => _PairScreenState();
}

class _PairScreenState extends State<PairScreen> {
  final _form = GlobalKey<FormState>();
  final _imei = TextEditingController();
  final _name = TextEditingController();
  bool _consent = false;
  bool _busy = false;

  @override
  void dispose() {
    _imei.dispose();
    _name.dispose();
    super.dispose();
  }

  Future<void> _scan() async {
    final imei = await Navigator.of(context).push<String>(MaterialPageRoute(builder: (_) => const _ScanScreen()));
    if (imei != null) _imei.text = imei;
  }

  Future<void> _pair() async {
    if (!_form.currentState!.validate()) return;
    final store = StoreScope.of(context);
    setState(() => _busy = true);
    final ok = await attempt(context, () async {
      await store.pair(_imei.text, _name.text.trim());
      return null;
    });
    if (!mounted) return;
    setState(() => _busy = false);
    if (ok && !widget.first) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final store = StoreScope.of(context);
    return Scaffold(
      appBar: AppBar(
        title: Text(s('pairTitle')),
        actions: [
          if (widget.first)
            TextButton(
              style: TextButton.styleFrom(foregroundColor: Colors.white),
              onPressed: store.signOut,
              child: Text(s('signOut')),
            ),
        ],
      ),
      body: Form(
        key: _form,
        child: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            Text(s('pairIntro')),
            const SizedBox(height: 20),
            TextFormField(
              controller: _imei,
              keyboardType: TextInputType.number,
              textDirection: TextDirection.ltr,
              maxLength: 15,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              validator: (v) => (v ?? '').length == 15 ? null : s('err_bad_imei'),
              decoration: InputDecoration(labelText: s('imei')),
            ),
            OutlinedButton.icon(onPressed: _scan, icon: const Icon(Icons.qr_code_scanner), label: Text(s('scan'))),
            const SizedBox(height: 24),
            TextFormField(
              controller: _name,
              textCapitalization: TextCapitalization.words,
              validator: (v) => (v ?? '').trim().isEmpty ? s('required') : null,
              decoration: InputDecoration(labelText: s('wearerName'), hintText: s('wearerHint')),
            ),
            const SizedBox(height: 12),
            CheckboxListTile(
              value: _consent,
              onChanged: (v) => setState(() => _consent = v!),
              controlAffinity: ListTileControlAffinity.leading,
              contentPadding: EdgeInsets.zero,
              title: Text(s('consent'), style: const TextStyle(fontSize: 14)),
            ),
            const SizedBox(height: 16),
            BusyButton(label: s('pair'), busy: _busy, onPressed: _consent ? _pair : null),
            if (widget.first) ...[
              const SizedBox(height: 8),
              TextButton(onPressed: () => open(context, const JoinScreen()), child: Text(s('haveCode'))),
            ],
          ],
        ),
      ),
    );
  }
}

class _ScanScreen extends StatefulWidget {
  const _ScanScreen();
  @override
  State<_ScanScreen> createState() => _ScanScreenState();
}

class _ScanScreenState extends State<_ScanScreen> {
  bool _done = false;

  void _onDetect(BarcodeCapture capture) {
    for (final code in capture.barcodes) {
      final imei = RegExp(r'(?<!\d)\d{15}(?!\d)').firstMatch(code.rawValue ?? '')?.group(0);
      if (imei != null && !_done) {
        _done = true;
        Navigator.of(context).pop(imei);
        return;
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(s('scan'))),
      body: MobileScanner(
        onDetect: _onDetect,
        errorBuilder: (_, _) => Center(
          child: Padding(
            padding: const EdgeInsets.all(32),
            child: Text(s('scanFailed'), textAlign: TextAlign.center),
          ),
        ),
      ),
    );
  }
}
