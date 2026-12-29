import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../models.dart';
import '../store.dart';
import '../strings.dart';
import '../theme.dart';
import 'common.dart';

class CaregiversScreen extends StatelessWidget {
  const CaregiversScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final store = StoreScope.of(context);
    final watch = store.watch;
    if (watch == null) return const Scaffold();

    Future<void> change(Caregiver c, String action) async {
      if (action == 'remove') {
        final yes = await confirm(
          context,
          title: s('removePerson', c.name),
          text: s('caregiversHelp'),
          action: s('remove'),
        );
        if (!yes || !context.mounted) return;
      }
      await attempt(context, () async {
        await (action == 'remove' ? store.removeCaregiver(c.id) : store.setRole(c.id, action));
        return null;
      });
    }

    return Scaffold(
      appBar: AppBar(title: Text(s('caregivers'))),
      floatingActionButton: watch.isOwner
          ? FloatingActionButton.extended(
              onPressed: () => open(context, const _InviteScreen()),
              icon: const Icon(Icons.person_add_alt),
              label: Text(s('invite')),
            )
          : null,
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 96),
        children: [
          Text(s('caregiversHelp')),
          const SizedBox(height: 12),
          for (final c in watch.caregivers) ...[
            Panel(
              padding: EdgeInsets.zero,
              child: ListTile(
                leading: const CircleAvatar(
                  backgroundColor: Brand.mint,
                  foregroundColor: Brand.teal,
                  child: Icon(Icons.person),
                ),
                title: Text(
                  c.me ? '${c.name} ${s('you')}' : c.name,
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
                subtitle: Text([s('role_${c.role}'), ?c.email].join('\n')),
                trailing: watch.isOwner && c.role != 'owner'
                    ? PopupMenuButton<String>(
                        onSelected: (action) => change(c, action),
                        itemBuilder: (_) => [
                          for (final role in ['view', 'full'])
                            if (role != c.role) PopupMenuItem(value: role, child: Text(s('role_$role'))),
                          PopupMenuItem(
                            value: 'remove',
                            child: Text(s('remove'), style: const TextStyle(color: Brand.danger)),
                          ),
                        ],
                      )
                    : null,
              ),
            ),
            const SizedBox(height: 10),
          ],
        ],
      ),
    );
  }
}

class _InviteScreen extends StatefulWidget {
  const _InviteScreen();
  @override
  State<_InviteScreen> createState() => _InviteScreenState();
}

class _InviteScreenState extends State<_InviteScreen> {
  String _role = 'view';
  bool _consent = false;
  bool _busy = false;
  String? _code;

  Future<void> _create() async {
    final store = StoreScope.of(context);
    setState(() => _busy = true);
    await attempt(context, () async {
      _code = await store.invite(_role);
      return null;
    });
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final code = _code;
    return Scaffold(
      appBar: AppBar(title: Text(s('invite'))),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: code == null
            ? [
                Panel(
                  padding: EdgeInsets.zero,
                  child: Column(
                    children: [
                      for (final role in ['view', 'full'])
                        ListTile(
                          leading: Icon(_role == role ? Icons.radio_button_checked : Icons.radio_button_off),
                          selected: _role == role,
                          title: Text(s('role_$role')),
                          onTap: () => setState(() => _role = role),
                        ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                CheckboxListTile(
                  value: _consent,
                  onChanged: (v) => setState(() => _consent = v!),
                  controlAffinity: ListTileControlAffinity.leading,
                  contentPadding: EdgeInsets.zero,
                  title: Text(s('inviteConsent'), style: const TextStyle(fontSize: 14)),
                ),
                const SizedBox(height: 16),
                BusyButton(label: s('createCode'), busy: _busy, onPressed: _consent ? _create : null),
              ]
            : [
                Text(s('inviteCode'), textAlign: TextAlign.center, style: captionStyle),
                SelectableText(
                  '\u2066${code.substring(0, 4)}-${code.substring(4)}\u2069',
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontSize: 34, height: 1.6, fontWeight: FontWeight.w800, color: Brand.teal),
                ),
                const SizedBox(height: 12),
                OutlinedButton.icon(
                  onPressed: () => attempt(context, () async {
                    await Clipboard.setData(ClipboardData(text: code));
                    return s('copied');
                  }),
                  icon: const Icon(Icons.copy),
                  label: Text(s('copy')),
                ),
                const SizedBox(height: 16),
                Text(s('inviteCodeHelp')),
              ],
      ),
    );
  }
}
