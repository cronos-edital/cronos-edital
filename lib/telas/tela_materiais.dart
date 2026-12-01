import 'dart:async';
import 'dart:io';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/material.dart';
import 'package:open_file/open_file.dart';

import '../log_utils.dart';
import '../servicos/materiais_premium_service.dart';
import '../servicos/premium_gate.dart';
import '../widgets/paywall_sheet.dart';

/// Mapas mentais e áudios de um edital Premium (#37).
class TelaMateriais extends StatefulWidget {
  const TelaMateriais({
    super.key,
    required this.titulo,
    required this.materiais,
    this.baixar,
  });

  final String titulo;
  final List<MaterialPremium> materiais;
  final BaixarArquivo? baixar;

  @override
  State<TelaMateriais> createState() => _TelaMateriaisState();
}

class _TelaMateriaisState extends State<TelaMateriais> {
  late final BaixarArquivo _baixar =
      widget.baixar ?? MateriaisPremiumService().obter;
  MaterialPremium? _baixando;

  Future<void> _abrir(MaterialPremium material) async {
    setState(() => _baixando = material);
    try {
      final arquivo = await _baixar(material);
      if (!mounted) return;
      if (material.audio) {
        await showModalBottomSheet<void>(
          context: context,
          showDragHandle: true,
          builder: (_) =>
              _Player(titulo: material.titulo, caminho: arquivo.path),
        );
      } else if (material.extensao == '.pdf') {
        final resultado = await OpenFile.open(arquivo.path);
        if (resultado.type != ResultType.done) {
          _avisar('Instale um leitor de PDF para abrir este material.');
        }
      } else {
        await Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => _Imagem(titulo: material.titulo, arquivo: arquivo),
          ),
        );
      }
    } catch (erro) {
      logErroTratado('TelaMateriais._abrir', erro);
      _avisar('Não foi possível abrir o material. Tente novamente.');
    } finally {
      if (mounted) setState(() => _baixando = null);
    }
  }

  void _avisar(String mensagem) {
    if (!mounted) return;
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(mensagem)));
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<bool>(
      valueListenable: PremiumGate.instance.premiumNotifier,
      builder: (context, premium, _) => Scaffold(
        appBar: AppBar(title: Text(widget.titulo)),
        body: !premium
            ? Center(
                child: FilledButton(
                  onPressed: () => PaywallSheet.show(context),
                  child: const Text('Assinar Premium'),
                ),
              )
            : ListView(
                children: [
                  for (final material in widget.materiais)
                    ListTile(
                      leading: Icon(
                        material.audio
                            ? Icons.headphones
                            : Icons.account_tree_outlined,
                      ),
                      title: Text(material.titulo),
                      subtitle: Text(
                        '${material.audio ? 'Áudio' : 'Mapa mental'} · '
                        '${(material.tamanhoBytes / (1024 * 1024)).toStringAsFixed(1)} MB',
                      ),
                      trailing: identical(_baixando, material)
                          ? const SizedBox(
                              width: 20,
                              height: 20,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.chevron_right),
                      onTap: _baixando == null ? () => _abrir(material) : null,
                    ),
                ],
              ),
      ),
    );
  }
}

class _Imagem extends StatelessWidget {
  const _Imagem({required this.titulo, required this.arquivo});

  final String titulo;
  final File arquivo;

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(titulo)),
    body: InteractiveViewer(
      maxScale: 8,
      child: Center(child: Image.file(arquivo)),
    ),
  );
}

/// Player básico: tocar, pausar e posição.
class _Player extends StatefulWidget {
  const _Player({required this.titulo, required this.caminho});

  final String titulo;
  final String caminho;

  @override
  State<_Player> createState() => _PlayerState();
}

class _PlayerState extends State<_Player> {
  final _audio = AudioPlayer();
  final _assinaturas = <StreamSubscription<Object?>>[];
  Duration _posicao = Duration.zero;
  Duration _duracao = Duration.zero;
  bool _tocando = false;

  @override
  void initState() {
    super.initState();
    _assinaturas.addAll([
      _audio.onPositionChanged.listen((v) => setState(() => _posicao = v)),
      _audio.onDurationChanged.listen((v) => setState(() => _duracao = v)),
      _audio.onPlayerStateChanged.listen(
        (v) => setState(() => _tocando = v == PlayerState.playing),
      ),
    ]);
    unawaited(_audio.play(DeviceFileSource(widget.caminho)));
  }

  @override
  void dispose() {
    for (final assinatura in _assinaturas) {
      unawaited(assinatura.cancel());
    }
    unawaited(_audio.dispose());
    super.dispose();
  }

  String _tempo(Duration valor) =>
      '${valor.inMinutes}:${(valor.inSeconds % 60).toString().padLeft(2, '0')}';

  @override
  Widget build(BuildContext context) {
    final total = _duracao.inMilliseconds.toDouble();
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(widget.titulo, textAlign: TextAlign.center),
          Slider(
            max: total <= 0 ? 1 : total,
            value: total <= 0
                ? 0
                : _posicao.inMilliseconds.toDouble().clamp(0, total),
            onChanged: total <= 0
                ? null
                : (v) => _audio.seek(Duration(milliseconds: v.round())),
          ),
          Text('${_tempo(_posicao)} / ${_tempo(_duracao)}'),
          IconButton.filled(
            iconSize: 36,
            tooltip: _tocando ? 'Pausar' : 'Tocar',
            icon: Icon(_tocando ? Icons.pause : Icons.play_arrow),
            onPressed: () => _tocando
                ? _audio.pause()
                : _audio.play(
                    DeviceFileSource(widget.caminho),
                    position: _posicao < _duracao ? _posicao : Duration.zero,
                  ),
          ),
        ],
      ),
    );
  }
}
