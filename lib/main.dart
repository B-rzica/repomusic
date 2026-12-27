import 'package:flutter/material.dart';

import 'services/midi_service.dart';
import 'state/rig_controller.dart';
import 'ui/home_screen.dart';
import 'ui/theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final controller = RigController();
  await controller.init();

  final midi = MidiService(controller);
  await midi.init();

  runApp(PedaleiraApp(controller: controller, midi: midi));
}

class PedaleiraApp extends StatefulWidget {
  const PedaleiraApp({super.key, required this.controller, required this.midi});
  final RigController controller;
  final MidiService midi;

  @override
  State<PedaleiraApp> createState() => _PedaleiraAppState();
}

class _PedaleiraAppState extends State<PedaleiraApp> {
  @override
  void dispose() {
    widget.midi.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'PedalFX',
      debugShowCheckedModeBanner: false,
      theme: buildTheme(),
      darkTheme: buildTheme(),
      themeMode: ThemeMode.dark,
      home: HomeScreen(controller: widget.controller),
    );
  }
}
