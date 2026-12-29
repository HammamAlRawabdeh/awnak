import 'package:material_ui/material_ui.dart';

import '../models.dart';
import '../store.dart';
import '../strings.dart';
import '../theme.dart';
import 'common.dart';

/// Asks for the number of the SIM in the watch, which the Call button uses.
Future<void> editWatchPhone(BuildContext context) async {
  final s = S.of(context);
  final store = StoreScope.of(context);
  final phone = await showDialog<String>(
    context: context,
    builder: (_) => TextDialog(
      title: s('watchPhone'),
      help: s('watchPhoneHelp'),
      action: s('save'),
      initial: store.watch!.phone,
      phone: true,
      allowEmpty: true,
    ),
  );
  if (phone == null || !context.mounted) return;
  await attempt(context, () async {
    await store.savePhone(phone);
    return null;
  });
}

/// The phone book of the watch.
class ContactsScreen extends StatelessWidget {
  const ContactsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final store = StoreScope.of(context);
    final watch = store.watch;
    if (watch == null) return const Scaffold();
    final all = watch.contacts;

    Future<void> save(List<Contact> contacts, {bool? only}) => attempt(context, () async {
      final sent = await store.saveContacts(contacts, only: only ?? watch.contactsOnly);
      return s(sent ? 'sentToWatch' : 'savedForLater');
    });

    return Scaffold(
      appBar: AppBar(title: Text(s('contacts'))),
      floatingActionButton: watch.canEdit && all.length < 10
          ? FloatingActionButton.extended(
              onPressed: () async {
                final contact = await showDialog<Contact>(context: context, builder: (_) => const _ContactDialog());
                if (contact != null && context.mounted) await save([...all, contact]);
              },
              icon: const Icon(Icons.add),
              label: Text(s('addContact')),
            )
          : null,
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 96),
        children: [
          Text(s('contactsHelp')),
          const SizedBox(height: 12),
          if (all.isEmpty)
            Padding(
              padding: const EdgeInsets.all(24),
              child: Text(s('noContacts'), textAlign: TextAlign.center, style: captionStyle),
            ),
          for (final (i, c) in all.indexed) ...[
            Panel(
              padding: EdgeInsets.zero,
              child: ListTile(
                leading: const Icon(Icons.person_outline, color: Brand.teal),
                title: Text(c.name, style: const TextStyle(fontWeight: FontWeight.w600)),
                subtitle: Text('\u2066${c.number}\u2069'),
                trailing: watch.canEdit
                    ? IconButton(
                        tooltip: s('remove'),
                        onPressed: () => save([...all]..removeAt(i)),
                        icon: const Icon(Icons.delete_outline),
                      )
                    : null,
              ),
            ),
            const SizedBox(height: 10),
          ],
          Panel(
            padding: EdgeInsets.zero,
            child: SwitchListTile(
              value: watch.contactsOnly,
              onChanged: watch.canEdit ? (on) => save(all, only: on) : null,
              title: Text(s('contactsOnly')),
              subtitle: Text(s('contactsOnlyHelp')),
            ),
          ),
        ],
      ),
    );
  }
}

class _ContactDialog extends StatefulWidget {
  const _ContactDialog();
  @override
  State<_ContactDialog> createState() => _ContactDialogState();
}

class _ContactDialogState extends State<_ContactDialog> {
  final _name = TextEditingController();
  final _number = TextEditingController();

  @override
  void dispose() {
    _name.dispose();
    _number.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    return AlertDialog(
      scrollable: true,
      title: Text(s('addContact')),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          TextField(
            controller: _name,
            autofocus: true,
            maxLength: 20,
            decoration: InputDecoration(labelText: s('name'), counterText: ''),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _number,
            keyboardType: TextInputType.phone,
            textDirection: TextDirection.ltr,
            decoration: InputDecoration(labelText: s('phoneNumber')),
          ),
        ],
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: Text(s('cancel'))),
        TextButton(
          onPressed: () => Navigator.pop(context, Contact(_name.text.trim(), _number.text.trim())),
          child: Text(s('save')),
        ),
      ],
    );
  }
}
