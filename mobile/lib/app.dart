import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'api/pulse_api.dart';
import 'screens/main_shell.dart';
import 'widgets/call_overlay_host.dart';
import 'landing_screen.dart';

class PulseApp extends StatefulWidget {
  const PulseApp({super.key});

  @override
  State<PulseApp> createState() => _PulseAppState();
}

class _PulseAppState extends State<PulseApp> {
  bool _restored = false;

  @override
  void initState() {
    super.initState();
    Provider.of<PulseApi>(context, listen: false).restoreSession().whenComplete(() {
      if (mounted) setState(() => _restored = true);
    });
  }

  @override
  Widget build(BuildContext context) {
    final api = context.watch<PulseApi>();
    return MaterialApp(
      title: 'Pulse',
      debugShowCheckedModeBanner: false,
      builder: (context, child) => CallOverlayHost(
        child: child ?? const SizedBox.shrink(),
      ),
      themeMode: ThemeMode.system,
      theme: ThemeData(
        useMaterial3: true,
        colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF6C63FF), brightness: Brightness.light),
      ),
      darkTheme: ThemeData(
        useMaterial3: true,
        colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF8B83FF), brightness: Brightness.dark),
      ),
      home: !_restored
          ? const Scaffold(body: Center(child: CircularProgressIndicator()))
          : api.currentUser == null
          ? const LandingScreen()
              : const MainShell(),
    );
  }
}
