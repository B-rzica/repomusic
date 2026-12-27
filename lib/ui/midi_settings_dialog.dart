import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../services/midi_service.dart';
import '../state/rig_controller.dart';

class MidiSettingsDialog extends StatelessWidget {
  const MidiSettingsDialog({
    super.key,
    required this.midi,
    required this.controller,
  });

  final MidiService midi;
  final RigController controller;

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: Listenable.merge([midi, controller]),
      builder: (context, _) {
        final pedalTypes = <String>{
          ...controller.blocks.map((b) => b.typeId),
          ...midi.mappings.keys
              .where((k) => k.startsWith('pedal:'))
              .map((k) => k.substring(6)),
        }.toList();

        return AlertDialog(
          title: Row(
            children: [
              const Expanded(child: Text('MIDI')),
              IconButton(
                icon: const Icon(Icons.refresh),
                tooltip: 'Reconectar controlador',
                onPressed: () => midi.reconnect(),
              ),
            ],
          ),
          content: SizedBox(
            width: double.maxFinite,
            child: ListView(
              shrinkWrap: true,
              children: [
                Text(
                  midi.connectedName == null
                      ? 'Status: desconectado'
                      : 'Conectado: ${midi.connectedName}',
                  style: TextStyle(
                    color: midi.connectedName == null
                        ? Colors.orangeAccent
                        : Colors.greenAccent,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                if (midi.learningTarget != null)
                  Container(
                    margin: const EdgeInsets.only(top: 8),
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: Colors.orange.withValues(alpha: 0.15),
                      border: Border.all(color: Colors.orange),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Row(
                      children: [
                        const Expanded(
                          child: Text(
                            'Modo Aprender ativo: pise no footswitch do controlador...',
                            style: TextStyle(color: Colors.orangeAccent),
                          ),
                        ),
                        TextButton(
                          onPressed: midi.cancelLearning,
                          child: const Text('Cancelar'),
                        ),
                      ],
                    ),
                  ),
                const SizedBox(height: 12),
                const Text(
                  'Ações globais',
                  style: TextStyle(fontWeight: FontWeight.bold),
                ),
                _row(context, 'Preset anterior', 'global:presetDown'),
                _row(context, 'Próximo preset', 'global:presetUp'),
                _row(context, 'Afinador (liga/desliga)', 'global:tuner'),
                _row(context, 'Ligar/Desligar áudio', 'global:audioToggle'),
                const SizedBox(height: 12),
                const Text(
                  'Slots da cadeia (1 a 8)',
                  style: TextStyle(fontWeight: FontWeight.bold),
                ),
                for (var i = 0; i < 8; i++)
                  _row(
                    context,
                    'Slot ${i + 1}${i < controller.blocks.length ? ' (${controller.blocks[i].typeId})' : ' (vazio)'}',
                    'slot:$i',
                  ),
                if (pedalTypes.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  const Text(
                    'Por tipo de efeito',
                    style: TextStyle(fontWeight: FontWeight.bold),
                  ),
                  for (final t in pedalTypes)
                    _row(context, 'Efeito: $t', 'pedal:$t'),
                ],
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () {
                midi.cancelLearning();
                midi.resetDefaults();
              },
              child: const Text('Restaurar padrão'),
            ),
            TextButton(
              onPressed: () {
                midi.cancelLearning();
                Navigator.of(context).pop();
              },
              child: const Text('Fechar'),
            ),
          ],
        );
      },
    );
  }

  Widget _row(BuildContext context, String label, String target) {
    final currentCc = midi.mappings[target];
    final isLearning = midi.learningTarget == target;

    return ListTile(
      dense: true,
      contentPadding: EdgeInsets.zero,
      title: Text(label),
      subtitle: Text(currentCc == null ? 'Não mapeado' : 'CC $currentCc'),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (isLearning)
            const Padding(
              padding: EdgeInsets.only(right: 6),
              child: Text(
                'Aguardando...',
                style: TextStyle(color: Colors.orange, fontSize: 12),
              ),
            )
          else
            TextButton(
              onPressed: () => midi.startLearning(target),
              child: const Text('Aprender'),
            ),
          IconButton(
            icon: const Icon(Icons.edit, size: 20),
            tooltip: 'Digitar CC',
            onPressed: () => _editManual(context, label, target, currentCc),
          ),
          if (currentCc != null)
            IconButton(
              icon: const Icon(Icons.clear, size: 20),
              tooltip: 'Remover',
              onPressed: () => midi.assignCcManually(target, null),
            ),
        ],
      ),
    );
  }

  Future<void> _editManual(
    BuildContext context,
    String label,
    String target,
    int? currentCc,
  ) async {
    final ctrl = TextEditingController(
      text: currentCc != null ? '$currentCc' : '',
    );
    final result = await showDialog<int?>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('CC para $label'),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          keyboardType: TextInputType.number,
          inputFormatters: [FilteringTextInputFormatter.digitsOnly],
          decoration: const InputDecoration(
            labelText: 'Número CC (0 a 127)',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Cancelar'),
          ),
          TextButton(
            onPressed: () {
              final v = int.tryParse(ctrl.text);
              if (v != null && v >= 0 && v <= 127) {
                Navigator.of(ctx).pop(v);
              }
            },
            child: const Text('Salvar'),
          ),
        ],
      ),
    );
    if (result != null) {
      midi.assignCcManually(target, result);
    }
  }
}
