import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'api/pulse_api.dart';
import 'app.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(
    ChangeNotifierProvider(
      create: (_) => PulseApi(),
      child: const PulseApp(),
    ),
  );
}
