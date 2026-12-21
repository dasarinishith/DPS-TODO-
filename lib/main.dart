import 'package:flutter/foundation.dart' show kDebugMode;
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'screens/app_shell.dart';
import 'services/notification_service.dart';
import 'state/task_store.dart';
import 'theme/app_theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await NotificationService.instance.init();
  final prefs = await SharedPreferences.getInstance();
  final store = TaskStore(prefs: prefs);
  try {
    await store.load();
  } catch (_) {
    if (kDebugMode) debugPrint('Failed to load local data.');
  }

  runApp(DpsTodoApp(store: store));
}

class DpsTodoApp extends StatelessWidget {
  const DpsTodoApp({super.key, required this.store});

  final TaskStore store;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: store,
      builder: (context, _) {
        return MaterialApp(
          title: 'DPS TODO',
          debugShowCheckedModeBanner: false,
          theme: AppTheme.light(),
          darkTheme: AppTheme.dark(),
          themeMode: store.themeMode,
          home: AppShell(store: store),
        );
      },
    );
  }
}
