import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../app/theme.dart';
import '../data/app_state.dart';
import '../ui/kit.dart';

class SignInScreen extends StatefulWidget {
  const SignInScreen({super.key, this.login = false});
  final bool login;

  @override
  State<SignInScreen> createState() => _SignInScreenState();
}

class _SignInScreenState extends State<SignInScreen> {
  late bool login = widget.login;
  final email = TextEditingController();
  final password = TextEditingController();
  bool busy = false;
  String? error, info;

  bool get valid => RegExp(r'\S+@\S+\.\S+').hasMatch(email.text) && password.text.length >= 8;

  Future<void> submit() async {
    final app = context.read<AppState>();
    setState(() {
      busy = true;
      error = null;
      info = null;
    });
    try {
      if (login) {
        await app.signIn(email.text, password.text);
      } else if (await app.signUp(email.text, password.text)) {
        info = 'Check your inbox and tap the link to confirm your email, then log in.';
        login = true;
      }
    } catch (e) {
      error = errorText(e);
    }
    if (mounted) setState(() => busy = false);
  }

  Future<void> forgot() async {
    if (!RegExp(r'\S+@\S+\.\S+').hasMatch(email.text)) {
      setState(() => error = 'Enter your email first.');
      return;
    }
    try {
      await context.read<AppState>().resetPassword(email.text);
      setState(() => info = 'If that email has an account, a reset link is on its way.');
    } catch (e) {
      setState(() => error = errorText(e));
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.mx;
    return AutofillGroup(
      child: MxPage(
        children: [
          Header(
            login ? 'Welcome back' : 'Create your account',
            subtitle: login ? 'Log in to keep your streak going.' : 'Start your journey in under two minutes.',
            back: true,
          ),
          Segmented(options: const [(false, 'Sign up'), (true, 'Log in')], value: login, onChanged: (v) => setState(() => login = v)),
          Field(
            label: 'Email',
            controller: email,
            hint: 'you@example.com',
            keyboard: TextInputType.emailAddress,
            autofill: const [AutofillHints.email],
            onChanged: (_) => setState(() {}),
            textInputAction: TextInputAction.next,
          ),
          Field(
            label: 'Password',
            controller: password,
            hint: 'At least 8 characters',
            obscure: true,
            autofill: [login ? AutofillHints.password : AutofillHints.newPassword],
            onChanged: (_) => setState(() {}),
          ),
          if (login)
            Align(
              alignment: Alignment.centerRight,
              child: TextButton(
                onPressed: forgot,
                child: Txt('Forgot password?', v: TV.bodyStrong, color: c.accentInk),
              ),
            ),
          ErrorNote(error),
          if (info != null)
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(color: c.accentSoft, borderRadius: BorderRadius.circular(12)),
              child: Txt(info!, v: TV.small),
            ),
          Btn(login ? 'Log in' : 'Create account', onTap: valid ? submit : null, loading: busy),
          const Txt('By continuing you agree to the MuscleX Terms and Privacy Policy.', v: TV.small, muted: true, align: TextAlign.center),
        ],
      ),
    );
  }
}
