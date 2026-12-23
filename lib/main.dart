import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'features/auth/screens/auth_page.dart';
import 'features/workspace/screens/workspace_home_page.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  await Supabase.initialize(
    url: 'https://vwbfznhlopnxpixaqqtj.supabase.co',
    publishableKey: 'sb_publishable_q2AYCdSVLpkovgO9T4qaoA_Q1OxhOLj',
  );
  runApp(const LaciApp());
}

class LaciApp extends StatelessWidget {
  const LaciApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Laci',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        useMaterial3: true,
        colorScheme: ColorScheme.fromSeed(seedColor: Colors.teal),
      ),
      home: const _AuthGate(),
    );
  }
}

class _AuthGate extends StatelessWidget {
  const _AuthGate();

  @override
  Widget build(BuildContext context) {
    final auth = Supabase.instance.client.auth;
    return StreamBuilder<AuthState>(
      stream: auth.onAuthStateChange,
      builder: (context, snapshot) {
        final session =
        snapshot.hasData ? snapshot.data!.session : auth.currentSession;
        if (session == null) {
          return const AuthPage();
        }
        return WorkspaceHomePage(key: ValueKey(session.user.id));
      },
    );
  }
}