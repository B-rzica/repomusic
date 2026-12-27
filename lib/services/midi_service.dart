import 'dart:async';
import 'dart:typed_data';
import 'package:android_midi/android_midi.dart';
import 'package:flutter/foundation.dart';
import '../state/rig_controller.dart';

class MidiService {
  MidiService(this._controller);
  final RigController _controller;
  final AndroidMidi _midi = AndroidMidi();
  int? _handle;
  StreamSubscription? _sub;

  // Ajuste estes números conforme os CCs do seu controlador
  static const Map<int, String> ccToPedal = {
    20: 'od_green',
    21: 'dist_rodent',
    22: 'delay',
    23: 'reverb',
    24: 'chorus',
    25: 'tremolo',
    26: 'wah',
    27: 'fuzz',
    28: 'metal',
    29: 'octave',
    30: 'phaser',
    31: 'flanger',
  };

  Future init() async {
    try {
      final devices = await _midi.listDevices();
      if (devices.isEmpty) return debugPrint('MIDI: nenhum dispositivo.');

      MidiDevice? chosen;
      MidiPort? inPort;
      for (final d in devices) {
        for (final p in d.ports) {
          if (p.type == 'IN') { chosen = d; inPort = p; break; }
        }
        if (chosen != null) break;
      }
      if (chosen == null || inPort == null) {
        return debugPrint('MIDI: nenhuma porta IN encontrada.');
      }

      _handle = await _midi.openMidiDevice(chosen, inPort);
      if (_handle == null) return debugPrint('MIDI: falha ao abrir.');
      debugPrint('MIDI: conectado a ${chosen.name}');
      // pollInterval menor = menos latência (50ms padrão)
      _sub = _midi.receiveMidiStream(_handle!, pollInterval: const Duration(milliseconds: 20))
          .listen(_onMidiData);
    } catch (e) {
      debugPrint('MIDI: erro $e');
    }
  }

  void _onMidiData(Uint8List data) {
    if (data.isEmpty) return;
    final type = data[0] & 0xF0;

    // Control Change
    if (type == 0xB0 && data.length >= 3) {
      final cc = data[1], value = data[2];
      if (value >= 64) { // só no "pressionar"
        final typeId = ccToPedal[cc];
        if (typeId != null) _togglePedal(typeId);
      }
    }
    // Program Change (troca preset pelo índice)
    else if (type == 0xC0 && data.length >= 2) {
      _loadPresetByIndex(data[1]);
    }
  }

  void _togglePedal(String typeId) {
    for (final b in _controller.blocks) {
      if (b.typeId == typeId) {
        _controller.toggleBypass(b.uid);
        debugPrint('MIDI: toggle $typeId');
        return;
      }
    }
    debugPrint('MIDI: $typeId não está na cadeia atual.');
  }

  void _loadPresetByIndex(int index) {
    final list = _controller.allPresets;
    if (index >= 0 && index < list.length) {
      _controller.loadPreset(list[index]);
    }
  }

  void dispose() {
    _sub?.cancel();
    if (_handle != null) _midi.closeMidiDevice(_handle!);
  }
}
