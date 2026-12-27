import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'package:android_midi/android_midi.dart';
import 'package:android_midi/models/midi_device.dart';
import 'package:android_midi/models/midi_port.dart';
import 'package:flutter/foundation.dart';
import '../state/rig_controller.dart';

class MidiService extends ChangeNotifier {
  MidiService(this._controller, {required this.filesDir});

  final RigController _controller;
  final String filesDir;
  final AndroidMidi _midi = AndroidMidi();
  int? _handle;
  StreamSubscription? _sub;
  bool _tunerOn = false;

  String? _connectedName;
  String? get connectedName => _connectedName;

  /// Mapa target -> número CC.
  /// Exemplos de target:
  /// - global:presetDown, global:presetUp, global:tuner, global:audioToggle
  /// - slot:0 .. slot:7 (posição na cadeia)
  /// - pedal:<typeId> (ex: pedal:delay)
  Map<String, int> mappings = {
    'global:presetDown': 80,
    'global:presetUp': 81,
    'global:tuner': 82,
    'global:audioToggle': 83,
  };

  String? _learningTarget;
  String? get learningTarget => _learningTarget;

  File get _configFile => File('$filesDir/midi_config.json');

  Future<void> init() async {
    await _loadConfig();
    await _connect();
  }

  Future<void> _loadConfig() async {
    try {
      if (await _configFile.exists()) {
        final raw = await _configFile.readAsString();
        final j = jsonDecode(raw) as Map<String, dynamic>;
        final m = j['mappings'] as Map<String, dynamic>?;
        if (m != null) {
          mappings = m.map((k, v) => MapEntry(k, (v as num).toInt()));
        }
      }
    } catch (e) {
      debugPrint('MIDI: erro ao carregar config: $e');
    }
  }

  Future<void> _saveConfig() async {
    try {
      final j = {'mappings': mappings};
      await _configFile.writeAsString(jsonEncode(j));
    } catch (e) {
      debugPrint('MIDI: erro ao salvar config: $e');
    }
  }

  Future<void> reconnect() async {
    await _sub?.cancel();
    _sub = null;
    if (_handle != null) {
      try {
        await _midi.closeMidiDevice(_handle!);
      } catch (_) {}
      _handle = null;
    }
    _connectedName = null;
    notifyListeners();
    await _connect();
  }

  Future<void> _connect() async {
    try {
      final devices = await _midi.listDevices();
      if (devices.isEmpty) {
        debugPrint('MIDI: nenhum dispositivo encontrado.');
        notifyListeners();
        return;
      }

      MidiDevice? chosen;
      MidiPort? inPort;
      for (final d in devices) {
        for (final p in d.ports) {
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
        notifyListeners();
        return;
      }

      _handle = await _midi.openMidiDevice(chosen, inPort);
      if (_handle == null) {
        debugPrint('MIDI: falha ao abrir o dispositivo.');
        notifyListeners();
        return;
      }

      _connectedName = chosen.name;
      debugPrint('MIDI: conectado a ${chosen.name}');
      _sub = _midi
          .receiveMidiStream(
            _handle!,
            pollInterval: const Duration(milliseconds: 20),
          )
          .listen(_onMidiData);
    } catch (e) {
      debugPrint('MIDI: erro $e');
    }
    notifyListeners();
  }

  void _onMidiData(Uint8List data) {
    if (data.isEmpty) return;
    final type = data[0] & 0xF0;

    // Control Change
    if (type == 0xB0 && data.length >= 3) {
      final cc = data[1];
      final value = data[2];
      if (value >= 64) {
        if (_learningTarget != null) {
          _assignCc(cc);
          return;
        }
        _handleControlChange(cc);
      }
    }
    // Program Change
    else if (type == 0xC0 && data.length >= 2) {
      _loadPresetByIndex(data[1]);
    }
  }

  void startLearning(String target) {
    _learningTarget = target;
    notifyListeners();
  }

  void cancelLearning() {
    _learningTarget = null;
    notifyListeners();
  }

  void assignCcManually(String target, int? cc) {
    if (cc == null) {
      mappings.remove(target);
    } else {
      // Remove conflito se outro alvo já usa o mesmo CC
      mappings.removeWhere((k, v) => v == cc && k != target);
      mappings[target] = cc;
    }
    _saveConfig();
    notifyListeners();
  }

  void _assignCc(int cc) {
    final target = _learningTarget!;
    _learningTarget = null;
    assignCcManually(target, cc);
  }

  void resetDefaults() {
    mappings = {
      'global:presetDown': 80,
      'global:presetUp': 81,
      'global:tuner': 82,
      'global:audioToggle': 83,
    };
    _saveConfig();
    notifyListeners();
  }

  void _handleControlChange(int cc) {
    final targets = mappings.entries
        .where((e) => e.value == cc)
        .map((e) => e.key)
        .toList();

    for (final target in targets) {
      if (target == 'global:presetDown') {
        _controller.stepPreset(-1);
        return;
      }
      if (target == 'global:presetUp') {
        _controller.stepPreset(1);
        return;
      }
      if (target == 'global:tuner') {
        if (_tunerOn) {
          _controller.tunerOff();
        } else {
          _controller.tunerOn();
        }
        _tunerOn = !_tunerOn;
        return;
      }
      if (target == 'global:audioToggle') {
        _controller.toggleAudio();
        return;
      }
      if (target.startsWith('slot:')) {
        final idx = int.tryParse(target.substring(5));
        if (idx != null && idx >= 0 && idx < _controller.blocks.length) {
          _controller.toggleBypass(_controller.blocks[idx].uid);
        }
        return;
      }
      if (target.startsWith('pedal:')) {
        final typeId = target.substring(6);
        for (final b in _controller.blocks) {
          if (b.typeId == typeId) {
            _controller.toggleBypass(b.uid);
            return;
          }
        }
        debugPrint('MIDI: pedal $typeId não está na cadeia atual.');
        return;
      }
    }
  }

  void _loadPresetByIndex(int index) {
    final list = _controller.allPresets;
    if (index >= 0 && index < list.length) {
      _controller.loadPreset(list[index]);
    }
  }

  @override
  void dispose() {
    _sub?.cancel();
    if (_handle != null) {
      _midi.closeMidiDevice(_handle!);
    }
    super.dispose();
  }
}
