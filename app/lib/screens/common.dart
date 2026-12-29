import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../api.dart';
import '../models.dart';
import '../strings.dart';
import '../theme.dart';

/// Runs an action, shows `done` when it succeeds and the reason when it fails.
Future<bool> attempt(BuildContext context, Future<String?> Function() action) async {
  final messenger = ScaffoldMessenger.of(context);
  final s = S.of(context);
  String? message;
  var ok = true;
  try {
    message = await action();
  } on ApiException catch (e) {
    message = s.error(e.code);
    ok = false;
  }
  if (message != null) {
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }
  return ok;
}

Future<void> openMaps(double lat, double lon) async {
  await launchUrl(
    Uri.parse('https://www.google.com/maps/search/?api=1&query=$lat,$lon'),
    mode: LaunchMode.externalApplication,
  );
}

Future<void> open(BuildContext context, Widget screen) {
  // A message still showing would cover the button at the bottom of the next screen.
  ScaffoldMessenger.of(context).hideCurrentSnackBar();
  return Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => screen));
}

/// Opens the phone's dialer with the number filled in. The person still has to press call.
Future<void> dial(BuildContext context, String number) => attempt(context, () async {
  try {
    await launchUrl(Uri(scheme: 'tel', path: number));
  } on PlatformException {
    throw const ApiException('no_dialer');
  }
  return null;
});

Future<bool> confirm(
  BuildContext context, {
  required String title,
  required String text,
  required String action,
}) async =>
    await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        scrollable: true,
        title: Text(title),
        content: Text(text),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: Text(S.of(context)('cancel'))),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(action, style: const TextStyle(color: Brand.danger)),
          ),
        ],
      ),
    ) ??
    false;

IconData alertIcon(String kind) => switch (kind) {
  'sos' => Icons.sos,
  'fall' => Icons.personal_injury_outlined,
  'low_battery' => Icons.battery_alert,
  'health' => Icons.monitor_heart_outlined,
  'zone_exit' => Icons.wrong_location_outlined,
  'zone_enter' => Icons.where_to_vote_outlined,
  'not_worn' => Icons.watch_off_outlined,
  _ => Icons.notifications_outlined,
};

/// "Blood oxygen 87%, measured twice".
String healthDetail(S s, WatchAlert alert) {
  final (reading, value, confirmed) = alert.health!;
  final unit = reading == 'spo2' ? '%' : '';
  return '${s(reading)} \u2066$value$unit\u2069\n${s(confirmed ? 'healthConfirmed' : 'healthSingle')}';
}

/// Shown in place of an empty list.
class Empty extends StatelessWidget {
  const Empty({super.key, required this.icon, required this.title, required this.help});
  final IconData icon;
  final String title, help;

  @override
  Widget build(BuildContext context) => Center(
    child: SingleChildScrollView(
      padding: const EdgeInsets.all(32),
      child: Column(
        children: [
          CircleAvatar(
            radius: 40,
            backgroundColor: Brand.peach,
            foregroundColor: Brand.orange,
            child: Icon(icon, size: 36),
          ),
          const SizedBox(height: 16),
          Text(
            title,
            style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 4),
          Text(help, style: captionStyle, textAlign: TextAlign.center),
        ],
      ),
    ),
  );
}

/// Filled button that shows progress and blocks double taps.
class BusyButton extends StatelessWidget {
  const BusyButton({super.key, required this.label, required this.busy, required this.onPressed});
  final String label;
  final bool busy;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) => FilledButton(
    onPressed: busy ? null : onPressed,
    child: busy
        ? const SizedBox.square(dimension: 22, child: CircularProgressIndicator(strokeWidth: 2.5))
        : Text(label),
  );
}

class Notice extends StatelessWidget {
  const Notice(this.text, {super.key, this.icon = Icons.info_outline});
  final String text;
  final IconData icon;

  @override
  Widget build(BuildContext context) => Container(
    width: double.infinity,
    color: Brand.peach,
    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
    child: Row(
      children: [
        Icon(icon, size: 18, color: Brand.orange),
        const SizedBox(width: 8),
        Expanded(
          child: Text(text, style: const TextStyle(color: Color(0xFF6B340C), fontSize: 13)),
        ),
      ],
    ),
  );
}

const captionStyle = TextStyle(color: Brand.muted, fontSize: 13, height: 1.45);

class TextDialog extends StatefulWidget {
  const TextDialog({
    super.key,
    required this.title,
    required this.action,
    this.help,
    this.initial = '',
    this.secret = false,
    this.phone = false,
    this.allowEmpty = false,
  });
  final String title, action, initial;
  final String? help;
  final bool secret, phone, allowEmpty;
  @override
  State<TextDialog> createState() => _TextDialogState();
}

class _TextDialogState extends State<TextDialog> {
  late final _text = TextEditingController(text: widget.initial);

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  void _submit() {
    final value = widget.secret ? _text.text : _text.text.trim();
    if (value.isNotEmpty || widget.allowEmpty) Navigator.pop(context, value);
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    scrollable: true,
    title: Text(widget.title),
    content: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (widget.help != null) Padding(padding: const EdgeInsets.only(bottom: 16), child: Text(widget.help!)),
        TextField(
          controller: _text,
          autofocus: true,
          obscureText: widget.secret,
          keyboardType: widget.phone ? TextInputType.phone : null,
          textDirection: widget.phone ? TextDirection.ltr : null,
          onSubmitted: (_) => _submit(),
        ),
      ],
    ),
    actions: [
      TextButton(onPressed: () => Navigator.pop(context), child: Text(S.of(context)('cancel'))),
      TextButton(
        onPressed: _submit,
        child: Text(widget.action, style: widget.secret ? const TextStyle(color: Brand.danger) : null),
      ),
    ],
  );
}
