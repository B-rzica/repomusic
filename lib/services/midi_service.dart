import 'dart:async';
import 'dart:typed_data';
import 'package:android_midi/android_midi.dart';
import 'package:android_midi/models/midi_device.dart'; 
import 'package:android_midi/models/midi_port.dart';  
import 'package:flutter/foundation.dart';
import '../state/rig_controller.dart';

class MidiService {
  MidiService(this._controller);
  final RigController _controller;
  final AndroidMidi _midi = AndroidMidi();
  int? _handle;
  StreamSubscription? _sub;

  // Ajuste os números CC conforme o seu controlador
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

  // CCs para funções globais
  static const int ccPresetDown = 80;
  static const int ccPresetUp = 81;
  static const int ccTuner = 82;
  static const int ccAudioToggle = 83;

  Future<void> init() async {
    try {
      final devices = await _midi.listDevices();
      if (devices.isEmpty) {
        debugPrint('MIDI: nenhum dispositivo encontrado.');
        return;
      }

      MidiDevice? chosen;
      MidiPort? inPort;

      for (final d in devices) {
        for (final p in d.ports) {
          // CORREÇÃO: o tipo é o enum MidiPortType.IN, não string
         if (p.type == 'IN') { 
            chosen = d;
            inPort = p;
            break;
          }
        }
        if (chosen != null) break;
      }

      if (chosen == null || inPort == null) {
        debugPrint('MIDI: nenhuma porta IN encontrada.');
        return;
      }

      _handle = await _midi.openMidiDevice(chosen, inPort);
      if (_handle == null) {
        debugPrint('MIDI: falha ao abrir o dispositivo.');
        return;
      }

      debugPrint('MIDI: conectado a ${chosen.name}');
      _sub = _midi
          .receiveMidiStream(_handle!, pollInterval: const Duration(milliseconds: 20))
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
      final cc = data[1];
      final value = data[2];
      if (value >= 64) {
        _handleControlChange(cc, value);
      }
    }
    // Program Change
    else if (type == 0xC0 && data.length >= 2) {
      _loadPresetByIndex(data[1]);
    }
  }

  void _handleControlChange(int cc, int value) {
    // Navegação de presets
    if (cc == ccPresetDown) {
      _controller.stepPreset(-1);
      return;
    }
    if (cc == ccPresetUp) {
      _controller.stepPreset(1);
      return;
    }
    if (cc == ccTuner) {
      _controller.tunerOn();
      return;
    }
    if (cc == ccAudioToggle) {
      _controller.toggleAudio();
      return;
    }

    // Alternar pedal por tipo
    final typeId = ccToPedal[cc];
    if (typeId != null) {
      for (final b in _controller.blocks) {
        if (b.typeId == typeId) {
          _controller.toggleBypass(b.uid);
          debugPrint('MIDI: toggle $typeId');
          return;
        }
      }
      debugPrint('MIDI: pedal $typeId não está na cadeia atual.');
    }
  }

  void _loadPresetByIndex(int index) {
    final list = _controller.allPresets;
    if (index >= 0 && index < list.length) {
      _controller.loadPreset(list[index]);
    }
  }

  void dispose() {
    _sub?.cancel();
    if (_handle != null) {
      _midi.closeMidiDevice(_handle!);
    }
  }
}
