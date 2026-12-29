import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../models.dart';
import '../store.dart';
import '../strings.dart';
import '../theme.dart';
import 'common.dart';
import 'caregivers.dart';
import 'contacts.dart';
import 'join.dart';
import 'pair.dart';
import 'ratings.dart';
import 'reminders.dart';
import 'sos_numbers.dart';
import 'voice.dart';
import 'zones.dart';

const _modes = ['normal', 'saving', 'gps', 'emergency'];

class MoreTab extends StatelessWidget {
  const MoreTab({super.key, required this.watch});
  final Watch watch;

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final store = StoreScope.of(context);
    String state(String type, String value) => watch.pending.contains(type)
        ? '$value\n${s('waitingForWatch')}'
        : watch.failed.contains(type)
        ? '$value\n${s('unconfirmed')}'
        : value;

    final edit = watch.canEdit;
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 32),
      children: [
        if (!store.pushWorking) ...[
          const SizedBox(height: 16),
          Notice(s('pushOff'), icon: Icons.notifications_off_outlined),
        ],
        if (!edit) ...[const SizedBox(height: 16), Notice(s('viewOnly'), icon: Icons.visibility_outlined)],
        _Section(s('safetySection')),
        _Group([
          _Item(
            icon: Icons.sos,
            title: s('sosNumbers'),
            value: state('sos_numbers', _sosSummary(s)),
            onTap: edit ? () => open(context, SosNumbersScreen(watch: watch)) : null,
          ),
          _Item(
            icon: Icons.shield_outlined,
            title: s('zones'),
            value: watch.zones.isEmpty ? s('notSet') : watch.zones.map((z) => z.name).join(s.arabic ? '، ' : ', '),
            onTap: () => open(context, const ZonesScreen()),
          ),
          _Item(
            icon: Icons.medication_outlined,
            title: s('reminders'),
            value: state('reminders', watch.reminders.isEmpty ? s('notSet') : s('countItems', watch.reminders.length)),
            onTap: () => open(context, const RemindersScreen()),
          ),
        ]),
        _Section(s('contactSection')),
        _Group([
          _Item(
            icon: Icons.mic_none,
            title: s('voiceTitle'),
            value: watch.unheard > 0 ? s('newVoice') : null,
            onTap: () => open(context, const VoiceScreen()),
          ),
          _Item(
            icon: Icons.call_outlined,
            title: s('watchPhone'),
            value: watch.phone.isEmpty ? s('notSet') : '\u2066${watch.phone}\u2069',
            onTap: edit ? () => editWatchPhone(context) : null,
          ),
          _Item(
            icon: Icons.contacts_outlined,
            title: s('contacts'),
            value: state('contacts', watch.contacts.isEmpty ? s('notSet') : s('countItems', watch.contacts.length)),
            onTap: () => open(context, const ContactsScreen()),
          ),
        ]),
        _Section(s('peopleSection')),
        _Group([
          _Item(
            icon: Icons.group_outlined,
            title: s('caregivers'),
            value: watch.caregivers.map((c) => c.name).join(s.arabic ? '، ' : ', '),
            onTap: () => open(context, const CaregiversScreen()),
          ),
        ]),
        _Section('${s('watchSection')}: ${watch.name}'),
        _Group([
          _Item(
            icon: Icons.my_location,
            title: s('trackingMode'),
            value: state('mode', watch.mode == null ? s('notSet') : s('mode_${watch.mode}')),
            onTap: edit ? () => open(context, _ModeScreen(watch: watch)) : null,
          ),
          _Item(
            icon: Icons.monitor_heart_outlined,
            title: s('measureEvery'),
            value: s('every_${watch.measureEvery}'),
            onTap: edit ? () => open(context, _MeasureScreen(watch: watch)) : null,
          ),
          _Item(
            icon: Icons.personal_injury_outlined,
            title: s('fall'),
            value: _fallState(s, watch),
            onTap: edit ? () => open(context, const _FallScreen()) : null,
          ),
          _Item(icon: Icons.fact_check_outlined, title: s('ranges'), onTap: () => open(context, const RangesScreen())),
          _Item(
            icon: Icons.person_outline,
            title: s('rename'),
            value: watch.name,
            onTap: edit ? () => _rename(context, store) : null,
          ),
          _Item(icon: Icons.numbers, title: s('imei'), value: '\u2066${watch.imei}\u2069'),
          if (!store.demo) ...[
            _Item(icon: Icons.add, title: s('addWatch'), onTap: () => open(context, const PairScreen())),
            _Item(icon: Icons.key, title: s('haveCode'), onTap: () => open(context, const JoinScreen())),
            _Item(
              icon: Icons.link_off,
              title: s(watch.isOwner ? 'unpair' : 'leave'),
              danger: true,
              onTap: () => _unpair(context, store),
            ),
          ],
        ]),
        _Section(s('accountSection')),
        _Group([
          if (store.email.isNotEmpty && !store.demo)
            _Item(icon: Icons.mail_outline, title: s('email'), value: store.email),
          _Item(
            icon: Icons.language,
            title: s('language'),
            value: s.arabic ? 'العربية' : 'English',
            onTap: () => store.setLanguage(s.arabic ? 'en' : 'ar'),
          ),
          if (store.server.isNotEmpty)
            _Item(
              icon: Icons.privacy_tip_outlined,
              title: s('privacyPolicy'),
              onTap: () => launchUrl(Uri.parse('${store.server}/privacy')),
            ),
          _Item(icon: Icons.logout, title: s('signOut'), onTap: store.signOut),
          if (!store.demo)
            _Item(
              icon: Icons.delete_outline,
              title: s('deleteAccount'),
              danger: true,
              onTap: () => _deleteAccount(context, store),
            ),
        ]),
      ],
    );
  }

  String _sosSummary(S s) {
    final all = [
      ...watch.sosNumbers,
      if (watch.last911) '911' else if (watch.finalNumber.isNotEmpty) watch.finalNumber,
    ];
    return all.isEmpty ? s('notSet') : '\u2066${all.join(', ')}\u2069';
  }

  Future<void> _rename(BuildContext context, Store store) async {
    final s = S.of(context);
    final name = await showDialog<String>(
      context: context,
      builder: (_) => TextDialog(title: s('rename'), action: s('save'), initial: watch.name),
    );
    if (name == null || !context.mounted) return;
    await attempt(context, () async {
      await store.rename(name);
      return null;
    });
  }

  Future<void> _unpair(BuildContext context, Store store) async {
    final s = S.of(context);
    final yes = await confirm(
      context,
      title: s(watch.isOwner ? 'unpair' : 'leave'),
      text: s(watch.isOwner ? 'unpairHelp' : 'leaveHelp'),
      action: s(watch.isOwner ? 'remove' : 'leave'),
    );
    if (!yes || !context.mounted) return;
    await attempt(context, () async {
      await store.unpair();
      return null;
    });
  }

  Future<void> _deleteAccount(BuildContext context, Store store) async {
    final s = S.of(context);
    final password = await showDialog<String>(
      context: context,
      builder: (_) => TextDialog(title: s('deleteAccount'), help: s('deleteHelp'), action: s('delete'), secret: true),
    );
    if (password == null || !context.mounted) return;
    await attempt(context, () async {
      await store.deleteAccount(password);
      return null;
    });
  }
}

class _Section extends StatelessWidget {
  const _Section(this.title);
  final String title;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(4, 20, 4, 8),
    child: Text(
      title,
      style: const TextStyle(color: Brand.teal, fontWeight: FontWeight.w700),
    ),
  );
}

class _Group extends StatelessWidget {
  const _Group(this.items);
  final List<Widget> items;

  @override
  Widget build(BuildContext context) => Panel(
    padding: EdgeInsets.zero,
    child: Column(
      children: [
        for (final (i, item) in items.indexed) ...[if (i > 0) const Divider(height: 1, indent: 56), item],
      ],
    ),
  );
}

class _Item extends StatelessWidget {
  const _Item({required this.icon, required this.title, this.value, this.onTap, this.danger = false});
  final IconData icon;
  final String title;
  final String? value;
  final VoidCallback? onTap;
  final bool danger;

  @override
  Widget build(BuildContext context) => ListTile(
    contentPadding: const EdgeInsets.symmetric(horizontal: 16),
    leading: Icon(icon, color: danger ? Brand.danger : Brand.teal),
    title: Text(title, style: danger ? const TextStyle(color: Brand.danger) : null),
    subtitle: value == null ? null : Text(value!),
    trailing: onTap == null || danger ? null : const Icon(Icons.chevron_right, color: Brand.muted),
    onTap: onTap,
  );
}

class _ModeScreen extends StatelessWidget {
  const _ModeScreen({required this.watch});
  final Watch watch;

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final store = StoreScope.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(s('trackingMode'))),
      body: ListView(
        children: [
          for (final mode in _modes)
            ListTile(
              contentPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 4),
              title: Text(s('mode_$mode')),
              subtitle: Text(s('mode_${mode}_help')),
              selected: watch.mode == mode,
              trailing: watch.mode == mode ? const Icon(Icons.check) : null,
              onTap: () async {
                final ok = await attempt(
                  context,
                  () async => s(await store.saveMode(mode) ? 'sentToWatch' : 'savedForLater'),
                );
                if (ok && context.mounted) Navigator.of(context).pop();
              },
            ),
        ],
      ),
    );
  }
}

/// "High sensitivity. Confirmed by the watch".
String _fallState(S s, Watch watch) {
  final level = watch.fallLevel;
  if (level == null) return s('fall_unset');
  bool any(Set<String> types) => types.contains('fall_switch') || types.contains('fall_level');
  final state = any(watch.pending)
      ? 'fallWaiting'
      : any(watch.failed)
      ? 'fallFailed'
      : 'fallConfirmed';
  return '${s('fall_$level')}\n${s(state)}';
}

/// Stays open after a choice, to show whether the watch confirmed it.
class _FallScreen extends StatelessWidget {
  const _FallScreen();

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final store = StoreScope.of(context);
    final watch = store.watch;
    if (watch == null) return const Scaffold();
    return Scaffold(
      appBar: AppBar(title: Text(s('fall'))),
      body: ListView(
        children: [
          Padding(padding: const EdgeInsets.all(16), child: Text(s('fallHelp'))),
          for (final level in const ['off', 'low', 'medium', 'high'])
            ListTile(
              title: Text(s('fall_$level')),
              selected: watch.fallLevel == level,
              trailing: watch.fallLevel == level ? const Icon(Icons.check) : null,
              onTap: () =>
                  attempt(context, () async => s(await store.saveFall(level) ? 'sentToWatch' : 'savedForLater')),
            ),
          const Divider(),
          Padding(padding: const EdgeInsets.all(16), child: Text(_fallState(s, watch))),
        ],
      ),
    );
  }
}

class _MeasureScreen extends StatelessWidget {
  const _MeasureScreen({required this.watch});
  final Watch watch;

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final store = StoreScope.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(s('measureEvery'))),
      body: ListView(
        children: [
          Padding(padding: const EdgeInsets.all(16), child: Text(s('measureEveryHelp'))),
          for (final minutes in const [0, 60, 180, 360])
            ListTile(
              title: Text(s('every_$minutes')),
              selected: watch.measureEvery == minutes,
              trailing: watch.measureEvery == minutes ? const Icon(Icons.check) : null,
              onTap: () async {
                final ok = await attempt(context, () async {
                  await store.saveMeasureEvery(minutes);
                  return null;
                });
                if (ok && context.mounted) Navigator.of(context).pop();
              },
            ),
        ],
      ),
    );
  }
}
