import 'package:material_ui/material_ui.dart';

import '../models.dart';
import '../store.dart';
import '../strings.dart';
import '../theme.dart';
import 'common.dart';

class AlertsScreen extends StatelessWidget {
  const AlertsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final watch = StoreScope.of(context).watch;
    return Scaffold(
      appBar: AppBar(title: Text(S.of(context)('alerts'))),
      body: watch == null ? null : _List(watch: watch),
    );
  }
}

class _List extends StatelessWidget {
  const _List({required this.watch});
  final Watch watch;

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final store = StoreScope.of(context);
    if (watch.alerts.isEmpty) {
      return Empty(icon: Icons.notifications_none, title: s('noAlerts'), help: s('noAlertsHelp'));
    }
    return ListView(
      padding: const EdgeInsets.only(bottom: 24),
      children: [
        if (watch.unseen.isNotEmpty)
          Align(
            alignment: AlignmentDirectional.centerEnd,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: TextButton(
                onPressed: () => attempt(context, () async {
                  await store.markSeen();
                  return null;
                }),
                child: Text(s('markSeen')),
              ),
            ),
          ),
        for (final a in watch.alerts) _AlertTile(a),
      ],
    );
  }
}

class _AlertTile extends StatelessWidget {
  const _AlertTile(this.alert);
  final WatchAlert alert;

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final located = alert.lat != null;
    final detail = switch (alert.kind) {
      'low_battery' when alert.detail != null => ' (${alert.detail}%)',
      'zone_exit' || 'zone_enter' => ': ${alert.detail}',
      _ => '',
    };
    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 4),
      tileColor: alert.seen ? null : Colors.white,
      leading: Icon(alertIcon(alert.kind), size: 30, color: alert.urgent ? Brand.danger : Brand.orange),
      title: Text(
        '${s.alert(alert.kind)}$detail',
        style: TextStyle(fontWeight: alert.seen ? FontWeight.w500 : FontWeight.w700),
      ),
      subtitle: Text(
        [
          if (alert.health != null) healthDetail(s, alert),
          s.ago(alert.at),
          if (alert.emergency) located ? s('positionFrom', s.ago(alert.locationAt ?? alert.at)) : s('noPosition'),
          if (alert.seenBy != null) s('seenBy', alert.seenBy),
        ].join('\n'),
      ),
      trailing: located
          ? IconButton(
              tooltip: s('openMaps'),
              onPressed: () => openMaps(alert.lat!, alert.lon!),
              icon: const Icon(Icons.map_outlined, color: Brand.teal),
            )
          : null,
    );
  }
}
