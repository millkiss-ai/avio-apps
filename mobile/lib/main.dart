import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'api/chat_socket.dart';
import 'api/pulse_api.dart';
import 'app.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(
    MultiProvider(
      providers: [
        ChangeNotifierProvider(create: (_) => PulseApi()),
        ChangeNotifierProvider(
          create: (context) => ChatRealtime(context.read<PulseApi>()),
        ),
      ],
      child: const PulseApp(),
    ),
  );
}
