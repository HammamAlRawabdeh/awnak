import 'package:material_ui/material_ui.dart';

import '../models.dart';
import '../store.dart';
import '../strings.dart';
import '../theme.dart';
import 'alerts.dart';
import 'common.dart';
import 'contacts.dart';
import 'location_card.dart';
import 'more.dart';
import 'ratings.dart';
import 'reports.dart';
import 'voice.dart';

const _more = 0, _home = 1, _reports = 2;

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});
  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  int _tab = _home;

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final store = StoreScope.of(context);
    final watch = store.watch;

    if (watch == null) {
      return Scaffold(
        body: Center(
          child: !store.offline
              ? const CircularProgressIndicator()
              : Padding(
                  padding: const EdgeInsets.all(32),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(s('err_network'), textAlign: TextAlign.center),
                      const SizedBox(height: 16),
                      FilledButton(onPressed: store.refresh, child: Text(s('retry'))),
                      TextButton(onPressed: store.signOut, child: Text(s('signOut'))),
                    ],
                  ),
                ),
        ),
      );
    }

    final unseen = watch.unseen.length;
    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          tooltip: s('alerts'),
          onPressed: () => open(context, const AlertsScreen()),
          icon: Badge(
            isLabelVisible: unseen > 0,
            backgroundColor: Brand.danger,
            label: Text('$unseen'),
            child: const Icon(Icons.notifications),
          ),
        ),
        title: Text(
          s(switch (_tab) {
            _more => 'more',
            _reports => 'reports',
            _ => 'brand',
          }),
        ),
        actions: [
          IconButton(tooltip: s('more'), onPressed: () => setState(() => _tab = _more), icon: const Icon(Icons.menu)),
        ],
      ),
      body: Column(
        children: [
          if (store.demo) Notice(s('demoBanner')),
          if (store.offline) Notice(s('err_offline'), icon: Icons.cloud_off),
          Expanded(
            child: switch (_tab) {
              _more => MoreTab(watch: watch),
              _reports => ReportsTab(key: ValueKey(watch.imei), watch: watch),
              _ => _Overview(watch: watch),
            },
          ),
        ],
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _tab,
        onDestinationSelected: (i) => setState(() => _tab = i),
        destinations: [
          NavigationDestination(
            icon: const Icon(Icons.settings_outlined),
            selectedIcon: const Icon(Icons.settings),
            label: s('more'),
          ),
          NavigationDestination(
            icon: const Icon(Icons.home_outlined),
            selectedIcon: const Icon(Icons.home),
            label: s('home'),
          ),
          NavigationDestination(
            icon: const Icon(Icons.insert_chart_outlined),
            selectedIcon: const Icon(Icons.insert_chart),
            label: s('reports'),
          ),
        ],
      ),
    );
  }
}

class _Overview extends StatelessWidget {
  const _Overview({required this.watch});
  final Watch watch;

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final urgent = watch.unseen.where((a) => a.urgent).firstOrNull;
    const gap = SizedBox(height: 12);
    return RefreshIndicator(
      onRefresh: StoreScope.of(context).refresh,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
        children: [
          if (urgent != null) ...[_UrgentPanel(alert: urgent, watch: watch), gap],
          Panel(child: _Status(watch: watch)),
          gap,
          LocationCard(watch: watch),
          gap,
          _ReadingRow(watch: watch, kind: 'heart_rate', icon: Icons.favorite, color: Brand.danger, unit: s('bpm')),
          gap,
          _SafetyCard(watch: watch),
          gap,
          _TalkCard(watch: watch),
          gap,
          _ReadingRow(watch: watch, kind: 'blood_pressure', icon: Icons.speed, color: Brand.orange, unit: 'mmHg'),
          gap,
          _ReadingRow(watch: watch, kind: 'spo2', icon: Icons.water_drop, color: const Color(0xFF4A90C2), unit: '%'),
          gap,
          Text(s('notMedical'), style: captionStyle),
        ],
      ),
    );
  }
}

/// One line that says whether anything needs attention.
class _SafetyCard extends StatelessWidget {
  const _SafetyCard({required this.watch});
  final Watch watch;

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final unseen = watch.unseen.length;
    final outside = watch.zones.where((z) => z.inside == false).firstOrNull;
    final battery = watch.battery;
    final problem = unseen > 0
        ? s('safetyNew', unseen)
        : !watch.online
        ? s('safetyOffline')
        : outside != null && !watch.zones.any((z) => z.inside == true)
        ? s('safetyAway', outside.name)
        : battery != null && battery <= 20
        ? s('safetyBattery')
        : null;
    final ok = problem == null;
    return Material(
      color: ok ? Brand.mint : Brand.peach,
      borderRadius: BorderRadius.circular(18),
      clipBehavior: Clip.antiAlias,
      child: ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
        onTap: () => open(context, const AlertsScreen()),
        leading: Icon(ok ? Icons.verified_user : Icons.gpp_maybe, size: 36, color: ok ? Brand.teal : Brand.orange),
        title: Text(ok ? s('safetyOk') : problem, style: const TextStyle(fontWeight: FontWeight.w700)),
        subtitle: ok ? Text(s('safetyOkHelp'), style: captionStyle) : null,
        trailing: const Icon(Icons.chevron_right),
      ),
    );
  }
}

class _TalkCard extends StatelessWidget {
  const _TalkCard({required this.watch});
  final Watch watch;

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    return Row(
      children: [
        Expanded(
          child: FilledButton.icon(
            onPressed: () => watch.phone.isNotEmpty
                ? dial(context, watch.phone)
                : watch.canEdit
                ? editWatchPhone(context)
                : null,
            icon: const Icon(Icons.call),
            label: Text(s('call')),
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: OutlinedButton.icon(
            onPressed: () => open(context, const VoiceScreen()),
            icon: Badge(
              isLabelVisible: watch.unheard > 0,
              backgroundColor: Brand.danger,
              label: Text('${watch.unheard}'),
              child: const Icon(Icons.mic),
            ),
            label: Text(s('voiceButton'), textAlign: TextAlign.center),
          ),
        ),
      ],
    );
  }
}

class _UrgentPanel extends StatelessWidget {
  const _UrgentPanel({required this.alert, required this.watch});
  final WatchAlert alert;
  final Watch watch;

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final store = StoreScope.of(context);
    const white = TextStyle(color: Colors.white);
    final solid = FilledButton.styleFrom(backgroundColor: Colors.white, foregroundColor: Brand.danger);
    final outlined = OutlinedButton.styleFrom(
      foregroundColor: Colors.white,
      side: const BorderSide(color: Colors.white),
    );
    final lastNumber = watch.last911 ? '911' : watch.finalNumber;
    return Semantics(
      liveRegion: true,
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(color: Brand.danger, borderRadius: BorderRadius.circular(18)),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Icon(alertIcon(alert.kind), color: Colors.white, size: 36),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(s.alert(alert.kind), style: white.copyWith(fontSize: 20, fontWeight: FontWeight.w700)),
                      Text(switch (alert.kind) {
                        'zone_exit' => '${alert.detail}, ${s.ago(alert.at)}',
                        'health' => '${healthDetail(s, alert)}\n${s.ago(alert.at)}',
                        _ => s.ago(alert.at),
                      }, style: white),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            if (watch.phone.isNotEmpty) ...[
              FilledButton.icon(
                style: solid,
                onPressed: () => dial(context, watch.phone),
                icon: const Icon(Icons.call),
                label: Text(s('call')),
              ),
              const SizedBox(height: 8),
            ],
            if (alert.emergency && lastNumber.isNotEmpty) ...[
              OutlinedButton.icon(
                style: outlined,
                onPressed: () => dial(context, lastNumber),
                icon: const Icon(Icons.phone_forwarded),
                label: Text(s(watch.last911 ? 'call911' : 'callFinal'), textAlign: TextAlign.center),
              ),
              const SizedBox(height: 8),
            ],
            Row(
              children: [
                if (alert.lat != null) ...[
                  Expanded(
                    child: OutlinedButton(
                      style: outlined,
                      onPressed: () => openMaps(alert.lat!, alert.lon!),
                      child: Text(s('openMaps'), textAlign: TextAlign.center),
                    ),
                  ),
                  const SizedBox(width: 8),
                ],
                Expanded(
                  child: OutlinedButton(
                    style: outlined,
                    onPressed: () => attempt(context, () async {
                      await store.markSeen();
                      return null;
                    }),
                    child: Text(s('markSeen'), textAlign: TextAlign.center),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// The wearer's name, or a menu when there are several watches.
class _WatchName extends StatelessWidget {
  const _WatchName();

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final name = Text(
      store.watch!.name,
      overflow: TextOverflow.ellipsis,
      style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: Brand.teal),
    );
    if (store.watches!.length == 1) return name;
    return PopupMenuButton<String>(
      onSelected: store.select,
      itemBuilder: (_) => [for (final w in store.watches!) PopupMenuItem(value: w.imei, child: Text(w.name))],
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Flexible(child: name),
          const Icon(Icons.arrow_drop_down),
        ],
      ),
    );
  }
}

class _Status extends StatelessWidget {
  const _Status({required this.watch});
  final Watch watch;

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final battery = watch.battery;
    final seen = watch.lastSeen;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const _WatchName(),
        const SizedBox(height: 6),
        Row(
          children: [
            Icon(
              watch.online ? Icons.watch : Icons.watch_off_outlined,
              color: watch.online ? Brand.softTeal : Brand.muted,
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                s(
                  watch.online
                      ? 'connected'
                      : seen == null
                      ? 'neverConnected'
                      : 'notConnected',
                ),
                style: TextStyle(fontWeight: FontWeight.w600, color: watch.online ? Brand.softTeal : Brand.muted),
              ),
            ),
            if (battery != null)
              Semantics(
                label: s('battery'),
                child: Row(
                  children: [
                    Icon(
                      battery <= 20 ? Icons.battery_alert : Icons.battery_std,
                      size: 20,
                      color: battery <= 20 ? Brand.danger : Brand.ink,
                    ),
                    Text('$battery%', style: const TextStyle(fontWeight: FontWeight.w600)),
                  ],
                ),
              ),
            if (watch.steps != null) ...[
              const SizedBox(width: 16),
              Semantics(
                label: s('steps'),
                child: Row(
                  children: [
                    const Icon(Icons.directions_walk, size: 20),
                    Text('${watch.steps}', style: const TextStyle(fontWeight: FontWeight.w600)),
                  ],
                ),
              ),
            ],
          ],
        ),
        if (seen == null)
          Text(s('neverConnectedHelp'), style: captionStyle)
        else if (!watch.online)
          Text(s('lastSeen', s.ago(seen)), style: captionStyle),
      ],
    );
  }
}

class _ReadingRow extends StatelessWidget {
  const _ReadingRow({
    required this.watch,
    required this.kind,
    required this.icon,
    required this.color,
    required this.unit,
  });
  final Watch watch;
  final String kind, unit;
  final IconData icon;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final store = StoreScope.of(context);
    final r = watch.health[kind];
    final busy = watch.pending.contains(kind);
    return Panel(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      child: Row(
        children: [
          Icon(icon, color: color, size: 30),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(s(kind), style: captionStyle),
                if (r == null)
                  Text(s('noReading'))
                else ...[
                  Text.rich(
                    TextSpan(
                      children: [
                        // Kept left to right, or 122/78 reads backwards in Arabic.
                        TextSpan(
                          text: '\u2066${r.value}${r.value2 == null ? '' : '/${r.value2}'}\u2069',
                          style: const TextStyle(fontSize: 24, height: 1.3, fontWeight: FontWeight.w700),
                        ),
                        TextSpan(text: ' $unit', style: captionStyle),
                      ],
                    ),
                  ),
                  Text(s.ago(r.at), style: captionStyle),
                  if (r.level != null) ...[const SizedBox(height: 6), RatingChip(reading: r)],
                ],
              ],
            ),
          ),
          if (watch.canEdit)
            TextButton(
              onPressed: busy
                  ? null
                  : () => attempt(context, () async => s(await store.command(kind) ? 'sentToWatch' : 'watchOffline')),
              child: Text(
                s(
                  busy && watch.online
                      ? 'measuring'
                      : busy
                      ? 'waitingForWatch'
                      : 'measure',
                ),
              ),
            ),
        ],
      ),
    );
  }
}
