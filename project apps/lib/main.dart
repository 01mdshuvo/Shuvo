import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'core/app_theme.dart';
import 'core/providers.dart';
import 'features/setup/setup_wizard.dart';
import 'features/shell/app_shell.dart';
import 'services/app_sync.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const ProviderScope(child: LifePilotApp()));
}

class LifePilotApp extends ConsumerWidget {
  const LifePilotApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(settingsProvider).valueOrNull;
    return MaterialApp(
      title: 'LifePilot',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light,
      darkTheme: AppTheme.dark,
      themeMode: themeModeOf(s?.themeMode ?? 'dark'),
      home: const _Gate(),
    );
  }
}

/// First launch shows the Setup Wizard. Afterwards the app syncs alarms on start and on every resume.
class _Gate extends ConsumerStatefulWidget {
  const _Gate();

  @override
  ConsumerState<_Gate> createState() => _GateState();
}

class _GateState extends ConsumerState<_Gate> with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) => _sync());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _sync();
  }

  Future<void> _sync() async {
    try {
      await AppSync.run(ref.read(databaseProvider));
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    final s = ref.watch(settingsProvider);
    return s.when(
      loading: () => const Scaffold(body: Center(child: CircularProgressIndicator())),
      error: (e, _) => Scaffold(body: Center(child: Text('Database error: $e'))),
      data: (v) => v.setupDone ? const AppShell() : const SetupWizard(),
    );
  }
}
