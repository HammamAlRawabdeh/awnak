import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../models.dart';
import '../strings.dart';
import '../theme.dart';
import 'common.dart';

(Color, IconData) _look(String level) => switch (level) {
  'normal' => (const Color(0xFF2E7D5B), Icons.check_circle),
  'slight' => (const Color(0xFF8A6100), Icons.info),
  'marked' => (const Color(0xFFB4530F), Icons.warning),
  _ => (Brand.danger, Icons.error),
};

String _text(S s, String level, String? direction) => s(switch (level) {
  'normal' || 'critical' => 'rate_$level',
  _ => 'rate_${level}_$direction',
});

/// Says how a reading compares with the usual range. Tapping it explains the ranges.
class RatingChip extends StatelessWidget {
  const RatingChip({super.key, required this.reading});
  final Reading reading;

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final (color, icon) = _look(reading.level!);
    return Material(
      color: color.withValues(alpha: 0.12),
      borderRadius: BorderRadius.circular(20),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => open(context, const RangesScreen()),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 16, color: color),
              const SizedBox(width: 6),
              Flexible(
                child: Text(
                  _text(s, reading.level!, reading.direction),
                  style: TextStyle(color: color, fontSize: 13, fontWeight: FontWeight.w700),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The ranges behind the ratings. They are applied by the server (src/health.js).
class RangesScreen extends StatelessWidget {
  const RangesScreen({super.key});

  static const _ranges = {
    'heart_rate': [
      ('normal', null, '51 – 90'),
      ('slight', 'low', '41 – 50'),
      ('slight', 'high', '91 – 110'),
      ('marked', 'high', '111 – 130'),
      ('critical', null, '≤ 40   ≥ 131'),
    ],
    'blood_pressure': [
      ('normal', null, '< 120/80'),
      ('slight', 'high', '120/80 – 139/89'),
      ('marked', 'high', '≥ 140/90'),
      ('marked', 'low', '91 – 100'),
      ('critical', null, '> 180/120   ≤ 90'),
    ],
    'spo2': [
      ('normal', null, '96 – 100%'),
      ('slight', 'low', '94 – 95%'),
      ('marked', 'low', '92 – 93%'),
      ('critical', null, '≤ 91%'),
    ],
  };

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    Widget source(String title, String url) => Align(
      alignment: AlignmentDirectional.centerStart,
      child: TextButton(
        onPressed: () => launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication),
        child: Text(title),
      ),
    );
    return Scaffold(
      appBar: AppBar(title: Text(s('ranges'))),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text(s('rangesHelp')),
          const SizedBox(height: 12),
          for (final MapEntry(key: kind, value: rows) in _ranges.entries) ...[
            Panel(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(s(kind), style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700)),
                  for (final (level, direction, range) in rows)
                    Padding(
                      padding: const EdgeInsets.only(top: 10),
                      child: Row(
                        children: [
                          Icon(_look(level).$2, size: 18, color: _look(level).$1),
                          const SizedBox(width: 8),
                          Expanded(child: Text(_text(s, level, direction))),
                          Text('\u2066$range\u2069', style: const TextStyle(fontWeight: FontWeight.w600)),
                        ],
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 12),
          ],
          Text(s('criticalHelp')),
          const SizedBox(height: 12),
          Text(s('sources'), style: captionStyle),
          source(
            'NEWS2, Royal College of Physicians',
            'https://www.rcp.ac.uk/media/a4ibkkbf/news2-final-report_0_0.pdf',
          ),
          source(
            'American Heart Association',
            'https://www.heart.org/en/health-topics/high-blood-pressure/understanding-blood-pressure-readings',
          ),
          Text(s('notMedical'), style: captionStyle),
        ],
      ),
    );
  }
}
