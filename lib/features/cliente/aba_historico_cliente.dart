import 'package:flutter/material.dart';

import '../../core/app_colors.dart';
import '../../core/app_config.dart';
import '../../core/app_text.dart';
import '../../core/formatadores.dart';
import '../../data/models/modelos.dart';
import '../../data/services/cliente_api_service.dart';
import '../../widgets/componentes.dart';
import '../../widgets/decoracao.dart';
import '../../widgets/responsivo.dart';
import 'aba_inicio_cliente.dart';
import 'folha_perfil_cliente.dart';

enum FiltroHistoricoCliente {
  todas('Todas'),
  proximas('Próximas'),
  concluidas('Concluídas'),
  canceladas('Canceladas');

  const FiltroHistoricoCliente(this.rotulo);
  final String rotulo;
}

/// Aba 3 — Meu Histórico do Cliente:
/// - Filtros: Todas, Próximas, Concluídas e Canceladas;
/// - Listagem cronológica com serviço, data/horário, unidade, terapeuta, duração,
///   status e indicação de sessão gratuita ou selo conquistado;
/// - Abertura de detalhes, cancelamento com confirmação (e devolução de 8 selos
///   se gratuita) e botão "Agendar novamente".
class AbaHistoricoCliente extends StatefulWidget {
  const AbaHistoricoCliente({
    super.key,
    required this.perfil,
    required this.sessoes,
    required this.aoRecarregar,
    required this.aoAgendarNovamente,
    required this.aoAtualizarPerfil,
    required this.aoSair,
  });

  final ClientePerfil perfil;
  final List<SessaoCliente>? sessoes;
  final Future<void> Function() aoRecarregar;
  final ValueChanged<String> aoAgendarNovamente;
  final ValueChanged<ClientePerfil> aoAtualizarPerfil;
  final VoidCallback aoSair;

  @override
  State<AbaHistoricoCliente> createState() => _AbaHistoricoClienteState();
}

class _AbaHistoricoClienteState extends State<AbaHistoricoCliente> {
  final _api = ClienteApiService();
  FiltroHistoricoCliente _filtro = FiltroHistoricoCliente.todas;
  final Set<String> _cancelando = {};

  bool _podeCancelar(SessaoCliente s) {
    final ehAberto = s.status == StatusAtendimento.confirmado ||
        s.status == StatusAtendimento.pendente;
    return ehAberto && s.inicio.isAfter(agora());
  }

  List<SessaoCliente> _filtradas(List<SessaoCliente> todas) {
    final ref = agora();
    return todas.where((s) {
      return switch (_filtro) {
        FiltroHistoricoCliente.todas => true,
        FiltroHistoricoCliente.proximas =>
          s.status == StatusAtendimento.andamento ||
              ((s.status == StatusAtendimento.confirmado ||
                      s.status == StatusAtendimento.pendente) &&
                  !s.fim.isBefore(ref)),
        FiltroHistoricoCliente.concluidas =>
          s.status == StatusAtendimento.concluido,
        FiltroHistoricoCliente.canceladas =>
          s.status == StatusAtendimento.cancelado ||
              s.status == StatusAtendimento.faltou,
      };
    }).toList();
  }

  Future<void> _confirmarCancelamento(SessaoCliente s) async {
    final confirmar = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.superficie,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
        title: Text(
          'Cancelar sessão?',
          style: AppText.s(18, peso: FontWeight.w700),
        ),
        content: Text(
          '${s.servico} em ${dataCurta(s.inicio)} às ${hora(s.inicio)} (${s.unidade}).'
          '${s.gratuita ? "\n\nOs 8 selos do Clube Rokuzen utilizados neste agendamento serão devolvidos ao seu saldo." : ""}',
          style: AppText.s(14, altura: 20, cor: AppColors.textoSecundario),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: Text(
              'Voltar',
              style: AppText.s(14, peso: FontWeight.w600, cor: AppColors.textoSuave),
            ),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: AppColors.erro,
              foregroundColor: Colors.white,
            ),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Sim, cancelar'),
          ),
        ],
      ),
    );

    if (confirmar != true || !mounted) return;

    setState(() => _cancelando.add(s.id));
    try {
      await _api.cancelarSessao(atendimentoId: s.id, agora: agora());
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            s.gratuita
                ? 'Sessão cancelada e 8 selos devolvidos ao Clube Rokuzen.'
                : 'Sessão cancelada com sucesso.',
          ),
        ),
      );
      await widget.aoRecarregar();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          backgroundColor: AppColors.erro,
          content: Text('Não foi possível cancelar: $e'),
        ),
      );
    } finally {
      if (mounted) setState(() => _cancelando.remove(s.id));
    }
  }

  @override
  Widget build(BuildContext context) {
    final todas = widget.sessoes ?? const [];
    final itens = _filtradas(todas);

    return Scaffold(
      backgroundColor: AppColors.fundo,
      body: SafeArea(
        bottom: false,
        child: RefreshIndicator(
          onRefresh: widget.aoRecarregar,
          child: ListView(
            padding: const EdgeInsets.only(bottom: 48),
            children: [
              LarguraConteudo(
                child: Stack(
                  clipBehavior: Clip.none,
                  children: [
                    const Positioned(
                      top: -135,
                      right: -130,
                      child: AnelEnso(tamanho: 320, espessura: 14),
                    ),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 24),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          const SizedBox(height: 20),
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      'MINHAS SESSÕES',
                                      style: AppText.sobretitulo(),
                                    ),
                                    const SizedBox(height: 4),
                                    Text(
                                      'Meu Histórico',
                                      style: AppText.tituloTela(),
                                    ),
                                    const SizedBox(height: 4),
                                    Text(
                                      'Consulte seus agendamentos futuros, sessões realizadas e selos acumulados.',
                                      style: AppText.s(
                                        14,
                                        altura: 20,
                                        cor: AppColors.textoSuave,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              if (!ehTelaLarga(context)) ...[
                                const SizedBox(width: 12),
                                InkWell(
                                  onTap: () => abrirPerfilCliente(
                                    context,
                                    perfilInicial: widget.perfil,
                                    aoAtualizar: widget.aoAtualizarPerfil,
                                    aoSair: widget.aoSair,
                                  ),
                                  customBorder: const CircleBorder(),
                                  child: AvatarClienteWidget(
                                    nome: widget.perfil.nome,
                                    foto: widget.perfil.foto,
                                    tamanho: 48,
                                  ),
                                ),
                              ],
                            ],
                          ),
                          const SizedBox(height: 18),

                          // Filtros
                          SingleChildScrollView(
                            scrollDirection: Axis.horizontal,
                            child: Row(
                              children: [
                                for (final f in FiltroHistoricoCliente.values)
                                  Padding(
                                    padding: const EdgeInsets.only(right: 8),
                                    child: ChoiceChip(
                                      label: Text(f.rotulo),
                                      selected: _filtro == f,
                                      onSelected: (_) =>
                                          setState(() => _filtro = f),
                                      selectedColor: AppColors.primariaSuave,
                                      backgroundColor: AppColors.superficie,
                                      labelStyle: AppText.s(
                                        13,
                                        peso: _filtro == f
                                            ? FontWeight.w700
                                            : FontWeight.w600,
                                        cor: _filtro == f
                                            ? AppColors.primariaEscura
                                            : AppColors.textoSecundario,
                                      ),
                                      side: BorderSide(
                                        color: _filtro == f
                                            ? AppColors.primariaForte
                                            : AppColors.borda,
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 16),

                          if (itens.isEmpty)
                            Container(
                              padding: const EdgeInsets.all(28),
                              decoration: BoxDecoration(
                                color: AppColors.superficie,
                                borderRadius: BorderRadius.circular(24),
                                border: Border.all(color: AppColors.borda),
                              ),
                              child: Column(
                                children: [
                                  const Icon(
                                    Icons.history_rounded,
                                    size: 36,
                                    color: AppColors.textoSuave,
                                  ),
                                  const SizedBox(height: 12),
                                  Text(
                                    'Nenhuma sessão neste filtro',
                                    style: AppText.s(16, peso: FontWeight.w700),
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    'Altere o filtro acima ou agende uma nova sessão.',
                                    textAlign: TextAlign.center,
                                    style: AppText.s(
                                      13,
                                      cor: AppColors.textoSuave,
                                    ),
                                  ),
                                ],
                              ),
                            )
                          else
                            for (final s in itens)
                              _CardSessaoHistorico(
                                sessao: s,
                                podeCancelar: _podeCancelar(s),
                                cancelando: _cancelando.contains(s.id),
                                aoVerDetalhes: () => abrirDetalhesSessaoCliente(
                                  context,
                                  sessao: s,
                                  aoCancelar: _podeCancelar(s)
                                      ? () => _confirmarCancelamento(s)
                                      : null,
                                  aoAgendarNovamente: () =>
                                      widget.aoAgendarNovamente(s.servico),
                                ),
                                aoCancelar: () => _confirmarCancelamento(s),
                                aoAgendarNovamente: () =>
                                    widget.aoAgendarNovamente(s.servico),
                              ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _CardSessaoHistorico extends StatelessWidget {
  const _CardSessaoHistorico({
    required this.sessao,
    required this.podeCancelar,
    required this.cancelando,
    required this.aoVerDetalhes,
    required this.aoCancelar,
    required this.aoAgendarNovamente,
  });

  final SessaoCliente sessao;
  final bool podeCancelar;
  final bool cancelando;
  final VoidCallback aoVerDetalhes;
  final VoidCallback aoCancelar;
  final VoidCallback aoAgendarNovamente;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        color: AppColors.superficie,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AppColors.borda),
      ),
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(20),
        child: InkWell(
          onTap: aoVerDetalhes,
          borderRadius: BorderRadius.circular(20),
          child: Padding(
            padding: const EdgeInsets.all(18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Text(
                      dataEtiqueta(sessao.inicio),
                      style: AppText.sobretitulo(),
                    ),
                    const Spacer(),
                    ChipStatus(sessao.status),
                  ],
                ),
                const SizedBox(height: 8),
                Text(
                  sessao.servico,
                  style: AppText.s(17, peso: FontWeight.w700, altura: 22),
                ),
                const SizedBox(height: 4),
                Text(
                  '${hora(sessao.inicio)} – ${hora(sessao.fim)} · ${duracaoTexto(sessao.duracao)} · ${sessao.unidade}',
                  style: AppText.s(13, peso: FontWeight.w600, cor: AppColors.textoSecundario),
                ),
                const SizedBox(height: 2),
                Text(
                  'Terapeuta: ${sessao.terapeuta}',
                  style: AppText.s(13, cor: AppColors.textoSuave),
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    if (sessao.gratuita)
                      const Etiqueta(
                        texto: 'Sessão gratuita · Clube Rokuzen',
                        icone: Icons.card_giftcard_rounded,
                        fundo: Color(0xFFCDE59A),
                        cor: AppColors.sobrePrimaria,
                        negrito: true,
                      )
                    else
                      Text(
                        'R\$ ${sessao.valor.toStringAsFixed(2).replaceAll('.', ',')}',
                        style: AppText.s(
                          13,
                          peso: FontWeight.w700,
                          cor: AppColors.primariaEscura,
                        ),
                      ),
                    if (sessao.gerouSelo)
                      const Etiqueta(
                        texto: '+1 selo Clube Rokuzen',
                        icone: Icons.verified_rounded,
                        fundo: AppColors.primariaSuave,
                        cor: AppColors.primariaEscura,
                        negrito: true,
                      ),
                  ],
                ),
                const SizedBox(height: 12),
                Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    TextButton.icon(
                      onPressed: aoAgendarNovamente,
                      icon: const Icon(Icons.replay_rounded, size: 16),
                      label: const Text('Agendar novamente'),
                      style: TextButton.styleFrom(
                        foregroundColor: AppColors.primariaEscura,
                      ),
                    ),
                    if (podeCancelar) ...[
                      const SizedBox(width: 8),
                      TextButton.icon(
                        onPressed: cancelando ? null : aoCancelar,
                        icon: const Icon(
                          Icons.event_busy_rounded,
                          size: 16,
                          color: AppColors.erro,
                        ),
                        label: Text(
                          cancelando ? 'Cancelando...' : 'Cancelar',
                          style: AppText.s(
                            13,
                            peso: FontWeight.w700,
                            cor: AppColors.erro,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
