import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../logic/push.dart';
import '../logic/reminders.dart';
import 'models.dart';
import 'repo.dart';

/// Signed-in user and their profile. The router listens to this.
class AppState extends ChangeNotifier {
  AppState() {
    _sub = Supabase.instance.client.auth.onAuthStateChange.listen((data) {
      if (data.event == AuthChangeEvent.signedIn || data.event == AuthChangeEvent.signedOut || data.event == AuthChangeEvent.initialSession) {
        _loadProfile();
      }
    });
  }

  late final StreamSubscription<AuthState> _sub;

  Session? get session => Supabase.instance.client.auth.currentSession;
  bool get signedIn => session != null;
  String? get email => Supabase.instance.client.auth.currentUser?.email;

  Profile? profile;
  bool loading = true;
  String? error;

  Future<void> _loadProfile() async {
    if (!signedIn) {
      profile = null;
      loading = false;
      notifyListeners();
      return;
    }
    loading = true;
    notifyListeners();
    try {
      profile = await Repo.getProfile();
      error = null;
    } catch (e) {
      error = 'Could not load your profile. Check your connection.';
    }
    loading = false;
    notifyListeners();
  }

  Future<void> reload() => _loadProfile();

  Future<void> save(Profile p) async {
    await Repo.saveProfile(p);
    profile = p;
    notifyListeners();
  }

  Future<void> update(void Function(Profile p) change) async {
    final p = profile?.copy();
    if (p == null) return;
    change(p);
    profile = p;
    notifyListeners();
    await Repo.saveProfile(p);
  }

  Future<void> signIn(String email, String password) => Supabase.instance.client.auth.signInWithPassword(email: email.trim(), password: password);

  /// Returns true when the user must confirm their email first.
  Future<bool> signUp(String email, String password) async {
    final r = await Supabase.instance.client.auth.signUp(email: email.trim(), password: password);
    return r.session == null;
  }

  Future<void> resetPassword(String email) => Supabase.instance.client.auth.resetPasswordForEmail(email.trim());

  Future<void> signOut() async {
    await Reminders.cancelAll();
    await Push.unregister();
    await Supabase.instance.client.auth.signOut();
  }

  @override
  void dispose() {
    _sub.cancel();
    super.dispose();
  }
}
