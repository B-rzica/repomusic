import 'package:flutter/material.dart';

import 'services/midi_service.dart';
import 'state/rig_controller.dart';
import 'ui/home_screen.dart';
import 'ui/midi_settings_dialog.dart';
import 'ui/theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final controller = RigController();
  await controller.init();

  final filesDir = await controller.platform.filesDir();
  final midi = MidiService(controller, filesDir: filesDir);
  await midi.init();

  runApp(PedaleiraApp(controller: controller, midi: midi));
}

class PedaleiraApp extends StatefulWidget {
  const PedaleiraApp({
    super.key,
    required this.controller,
    required this.midi,
  });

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
      builder: (context, child) {
        return Stack(
          children: [
            if (child != null) child,
            Positioned(
              right: 8,
              top: MediaQuery.of(context).padding.top + 56,
              child: Material(
                color: Colors.black54,
                shape: const CircleBorder(),
                child: IconButton(
                  icon: const Icon(Icons.midi, color: Colors.white),
                  tooltip: 'Configurações MIDI',
                  onPressed: () {
                    showDialog(
                      context: context,
                      builder: (_) => MidiSettingsDialog(
                        midi: widget.midi,
                        controller: widget.controller,
                      ),
                    );
                  },
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}
