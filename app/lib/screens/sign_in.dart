import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../store.dart';
import '../strings.dart';
import '../theme.dart';
import 'common.dart';

class SignInScreen extends StatefulWidget {
  const SignInScreen({super.key});
  @override
  State<SignInScreen> createState() => _SignInScreenState();
}

class _SignInScreenState extends State<SignInScreen> {
  final _form = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _email = TextEditingController();
  final _password = TextEditingController();
  final _server = TextEditingController();
  bool _creating = false;
  bool _busy = false;
  bool _hidden = true;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_server.text.isEmpty) _server.text = StoreScope.of(context).server;
  }

  @override
  void dispose() {
    for (final c in [_name, _email, _password, _server]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_form.currentState!.validate()) return;
    final store = StoreScope.of(context);
    setState(() => _busy = true);
    await attempt(context, () async {
      await store.signIn(
        server: _server.text,
        email: _email.text.trim(),
        password: _password.text,
        name: _creating ? _name.text.trim() : null,
      );
      return null;
    });
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final store = StoreScope.of(context);
    String? required(String? v) => (v ?? '').trim().isEmpty ? s('required') : null;

    return Scaffold(
      body: CustomPaint(
        painter: const _Backdrop(),
        child: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(24),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 420),
                child: Form(
                  key: _form,
                  child: AutofillGroup(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Align(
                          alignment: AlignmentDirectional.centerEnd,
                          child: TextButton(
                            onPressed: () => store.setLanguage(s.arabic ? 'en' : 'ar'),
                            child: Text(s.arabic ? 'English' : 'العربية'),
                          ),
                        ),
                        Center(child: Image.asset('assets/logo.png', width: 190, semanticLabel: 'Awnak عونك')),
                        const SizedBox(height: 14),
                        Text(
                          s('tagline'),
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            fontSize: 22,
                            height: 1.4,
                            fontWeight: FontWeight.w800,
                            color: Brand.teal,
                          ),
                        ),
                        Text(s('taglineLong'), textAlign: TextAlign.center, style: captionStyle.copyWith(fontSize: 14)),
                        const SizedBox(height: 28),
                        if (builtInServer.isEmpty) ...[
                          TextFormField(
                            controller: _server,
                            validator: required,
                            keyboardType: TextInputType.url,
                            autocorrect: false,
                            textDirection: TextDirection.ltr,
                            decoration: InputDecoration(labelText: s('serverAddress'), hintText: 'https://'),
                          ),
                          const SizedBox(height: 12),
                        ],
                        if (_creating) ...[
                          TextFormField(
                            controller: _name,
                            validator: required,
                            textCapitalization: TextCapitalization.words,
                            autofillHints: const [AutofillHints.name],
                            decoration: InputDecoration(labelText: s('yourName')),
                          ),
                          const SizedBox(height: 12),
                        ],
                        TextFormField(
                          controller: _email,
                          validator: required,
                          keyboardType: TextInputType.emailAddress,
                          autocorrect: false,
                          textDirection: TextDirection.ltr,
                          autofillHints: const [AutofillHints.email],
                          decoration: InputDecoration(labelText: s('email')),
                        ),
                        const SizedBox(height: 12),
                        TextFormField(
                          controller: _password,
                          validator: (v) => _creating && (v ?? '').length < 8 ? s('err_short_password') : required(v),
                          obscureText: _hidden,
                          textDirection: TextDirection.ltr,
                          autofillHints: [_creating ? AutofillHints.newPassword : AutofillHints.password],
                          onFieldSubmitted: (_) => _submit(),
                          decoration: InputDecoration(
                            labelText: s('password'),
                            helperText: _creating ? s('passwordHint') : null,
                            suffixIcon: IconButton(
                              onPressed: () => setState(() => _hidden = !_hidden),
                              icon: Icon(_hidden ? Icons.visibility_outlined : Icons.visibility_off_outlined),
                            ),
                          ),
                        ),
                        const SizedBox(height: 20),
                        BusyButton(label: s(_creating ? 'createAccount' : 'signIn'), busy: _busy, onPressed: _submit),
                        const SizedBox(height: 4),
                        TextButton(
                          onPressed: () => setState(() => _creating = !_creating),
                          child: Text(s(_creating ? 'haveAccount' : 'createAccount')),
                        ),
                        TextButton(onPressed: store.startDemo, child: Text(s('tryDemo'))),
                        if (store.server.isNotEmpty)
                          TextButton(
                            onPressed: () => launchUrl(Uri.parse('${store.server}/privacy')),
                            child: Text(s('privacyPolicy')),
                          ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The two soft circles from the launch video.
class _Backdrop extends CustomPainter {
  const _Backdrop();

  @override
  void paint(Canvas canvas, Size size) {
    canvas
      ..drawCircle(Offset(size.width * 0.92, size.height * 0.08), size.width * 0.38, Paint()..color = Brand.peach)
      ..drawCircle(Offset(size.width * 0.02, size.height), size.width * 0.45, Paint()..color = const Color(0xFFF3E8E3));
  }

  @override
  bool shouldRepaint(_Backdrop old) => false;
}
