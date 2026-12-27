import 'package:flutter/material.dart';

import '../theme_controller.dart';

/// Dialogo de escolha do tema (automatico, claro, escuro).
Future<void> abrirSeletorDeTema(BuildContext context) async {
  final modoAtual = ThemeController.instance.modeNotifier.value;
  final escolhido = await showDialog<ThemeMode>(
    context: context,
    builder: (context) => AlertDialog(
      title: const Text('Tema do app'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          RadioGroup<ThemeMode>(
            groupValue: modoAtual,
            onChanged: (v) => Navigator.pop(context, v),
            child: Column(
              children: [
                const RadioListTile<ThemeMode>(
                  title: Text('Automático (segue o sistema)'),
                  value: ThemeMode.system,
                ),
                const RadioListTile<ThemeMode>(
                  title: Text('Claro'),
                  value: ThemeMode.light,
                ),
                const RadioListTile<ThemeMode>(
                  title: Text('Escuro'),
                  value: ThemeMode.dark,
                ),
              ],
            ),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Fechar'),
        ),
      ],
    ),
  );
  if (escolhido != null) await ThemeController.instance.definir(escolhido);
}
