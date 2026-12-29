import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'screens/home_shell.dart';
import 'services/app_state.dart';
import 'theme/aureon_theme.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  SystemChrome.setSystemUIOverlayStyle(
    const SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      statusBarIconBrightness: Brightness.light,
      systemNavigationBarColor: Color(0xFF0A0908),
      systemNavigationBarIconBrightness: Brightness.light,
    ),
  );
  runApp(const AureonVaultApp());
}

class AureonVaultApp extends StatefulWidget {
  final AppState? overrideState;

  const AureonVaultApp({super.key, this.overrideState});

  @override
  State<AureonVaultApp> createState() => _AureonVaultAppState();
}

class _AureonVaultAppState extends State<AureonVaultApp> {
  late final AppState _appState;

  @override
  void initState() {
    super.initState();
    _appState = widget.overrideState ?? (AppState()..initialize());
  }

  @override
  void dispose() {
    if (widget.overrideState == null) {
      _appState.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isWindowsDesktop =
        !kIsWeb && defaultTargetPlatform == TargetPlatform.windows;
    return MaterialApp(
      title: isWindowsDesktop ? '' : 'Aureon Vault',
      debugShowCheckedModeBanner: false,
      theme: AureonTheme.buildTheme(),
      home: HomeShell(appState: _appState),
    );
  }
}
