import 'package:flutter/material.dart';

import '../../core/app_colors.dart';
import '../../core/app_config.dart';
import '../../core/app_text.dart';
import '../../core/formatadores.dart';
import '../../data/models/modelos.dart';
import '../../data/services/cliente_api_service.dart';
import '../../widgets/componentes.dart';
import '../../widgets/decoracao.dart';
import '../../widgets/folhas.dart';
import '../../widgets/responsivo.dart';
import 'folha_perfil_cliente.dart';

/// Aba 1 — Início do Cliente:
/// - Cabeçalho com data atual, saudação com primeiro nome e mensagem de bem-estar;
/// - Card da próxima sessão (ou sessão em andamento) com detalhes e botão;
/// - Card de resumo de fidelidade ("7 de 8 selos", barra de progresso e atalho para Clube Rokuzen);
/// - Botão principal destacado "Agendar nova sessão".
class AbaInicioCliente extends StatelessWidget {
  const AbaInicioCliente({
    super.key,
    required this.perfil,
    required this.sessoes,
    required this.fidelidade,
    required this.carregando,
    required this.erro,
    required this.aoRecarregar,
    required this.aoIrParaAgendar,
    required this.aoIrParaFidelidade,
    required this.aoIrParaHistorico,
    required this.aoAtualizarPerfil,
    required this.aoSair,
  });

  final ClientePerfil perfil;
  final List<SessaoCliente>? sessoes;
  final ResumoFidelidadeCliente? fidelidade;
  final bool carregando;
  final String? erro;
  final Future<void> Function() aoRecarregar;
  final VoidCallback aoIrParaAgendar;
  final VoidCallback aoIrParaFidelidade;
  final VoidCallback aoIrParaHistorico;
  final ValueChanged<ClientePerfil> aoAtualizarPerfil;
  final VoidCallback aoSair;

  SessaoCliente? _proximaSessao(List<SessaoCliente> todas) {
    final ref = agora();
    final emAndamento = todas
        .where((s) => s.status == StatusAtendimento.andamento)
        .toList();
    if (emAndamento.isNotEmpty) return emAndamento.first;

    final futuras = todas
        .where((s) =>
            (s.status == StatusAtendimento.confirmado ||
                s.status == StatusAtendimento.pendente) &&
            !s.fim.isBefore(ref))
        .toList()
      ..sort((a, b) => a.inicio.compareTo(b.inicio));
    return futuras.isEmpty ? null : futuras.first;
  }

  @override
  Widget build(BuildContext context) {
    final hoje = agora();
    final lista = sessoes ?? const [];
    final proxima = _proximaSessao(lista);
    final fid = fidelidade;

    return Scaffold(
      backgroundColor: AppColors.fundo,
      body: SafeArea(
        bottom: false,
        child: RefreshIndicator(
          onRefresh: aoRecarregar,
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
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        // 1. Cabeçalho
                        Padding(
                          padding: const EdgeInsets.fromLTRB(24, 20, 24, 0),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      dataPorExtenso(hoje).toUpperCase(),
                                      style: AppText.sobretitulo(),
                                    ),
                                    const SizedBox(height: 4),
                                    Text(
                                      'Olá, ${perfil.primeiroNome}',
                                      style: AppText.tituloTela(),
                                    ),
                                    const SizedBox(height: 4),
                                    Text(
                                      'Reserve um momento para cuidar do seu equilíbrio e bem-estar.',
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
                                Tooltip(
                                  message: 'Meu perfil',
                                  child: InkWell(
                                    onTap: () => abrirPerfilCliente(
                                      context,
                                      perfilInicial: perfil,
                                      aoAtualizar: aoAtualizarPerfil,
                                      aoSair: aoSair,
                                    ),
                                    customBorder: const CircleBorder(),
                                    child: AvatarClienteWidget(
                                      nome: perfil.nome,
                                      foto: perfil.foto,
                                      tamanho: 48,
                                    ),
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ),
                        const SizedBox(height: 24),

                        if (erro != null)
                          Padding(
                            padding: const EdgeInsets.fromLTRB(24, 0, 24, 16),
                            child: Container(
                              padding: const EdgeInsets.all(14),
                              decoration: BoxDecoration(
                                color: AppColors.erroFundo,
                                borderRadius: BorderRadius.circular(16),
                              ),
                              child: Row(
                                children: [
                                  const Icon(
                                    Icons.error_outline_rounded,
                                    color: AppColors.erro,
                                  ),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: Text(
                                      erro!,
                                      style: AppText.s(
                                        13,
                                        peso: FontWeight.w600,
                                        cor: AppColors.erroTexto,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),

                        // 2. Card de Fidelidade — Clube Rokuzen
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 24),
                          child: _CardResumoFidelidade(
                            fidelidade: fid,
                            aoTocar: aoIrParaFidelidade,
                          ),
                        ),
                        const SizedBox(height: 24),

                        // 3. Próxima Sessão
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 24),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Text(
                                proxima?.status == StatusAtendimento.andamento
                                    ? 'Sessão em andamento'
                                    : 'Próxima sessão',
                                style: AppText.tituloSecao(),
                              ),
                              TextButton(
                                onPressed: aoIrParaHistorico,
                                child: Text(
                                  'Ver histórico',
                                  style: AppText.s(
                                    13,
                                    peso: FontWeight.w700,
                                    cor: AppColors.primariaForte,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 8),
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 24),
                          child: proxima != null
                              ? _CardProximaSessao(
                                  sessao: proxima,
                                  aoVerDetalhes: () =>
                                      abrirDetalhesSessaoCliente(
                                    context,
                                    sessao: proxima,
                                  ),
                                )
                              : _CardSemSessaoFutura(
                                  aoAgendar: aoIrParaAgendar,
                                ),
                        ),
                        const SizedBox(height: 24),

                        // 4. Ação Principal
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 24),
                          child: BotaoPrimario(
                            rotulo: 'Agendar nova sessão',
                            icone: Icons.calendar_month_rounded,
                            aoPressionar: aoIrParaAgendar,
                          ),
                        ),
                      ],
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

class _CardResumoFidelidade extends StatelessWidget {
  const _CardResumoFidelidade({
    required this.fidelidade,
    required this.aoTocar,
  });

  final ResumoFidelidadeCliente? fidelidade;
  final VoidCallback aoTocar;

  @override
  Widget build(BuildContext context) {
    final selosNoCartao = fidelidade?.selosNoCartao ?? 0;
    final meta = fidelidade?.metaSelos ?? 8;
    final recompensas = fidelidade?.recompensasDisponiveis ?? 0;
    final mensagem =
        fidelidade?.mensagem ?? 'Carregando seu cartão Clube Rokuzen...';
    final progresso = (selosNoCartao / meta).clamp(0.0, 1.0);

    return Material(
      color: const Color(0xFF365329),
      borderRadius: BorderRadius.circular(24),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: aoTocar,
        child: Stack(
          children: [
            const Positioned(
              right: -60,
              top: -60,
              child: AnelEnso(tamanho: 200, espessura: 14, intensidade: 0.4),
            ),
            Padding(
              padding: const EdgeInsets.all(20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 5,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.14),
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(
                              Icons.spa_rounded,
                              size: 14,
                              color: Color(0xFFCDE59A),
                            ),
                            const SizedBox(width: 6),
                            Text(
                              'CLUBE ROKUZEN',
                              style: AppText.s(
                                11,
                                peso: FontWeight.w700,
                                espacamento: 1.0,
                                cor: const Color(0xFFCDE59A),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const Spacer(),
                      if (recompensas > 0)
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: AppColors.primaria,
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Text(
                            '$recompensas recompensa${recompensas == 1 ? '' : 's'}',
                            style: AppText.s(
                              12,
                              peso: FontWeight.w700,
                              cor: AppColors.sobrePrimaria,
                            ),
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.baseline,
                    textBaseline: TextBaseline.alphabetic,
                    children: [
                      Text(
                        '$selosNoCartao de $meta selos',
                        style: AppText.s(
                          24,
                          peso: FontWeight.w700,
                          altura: 30,
                          cor: Colors.white,
                        ),
                      ),
                      const Spacer(),
                      Text(
                        '${(progresso * 100).round()}%',
                        style: AppText.s(
                          14,
                          peso: FontWeight.w700,
                          cor: const Color(0xFFCDE59A),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(8),
                    child: LinearProgressIndicator(
                      value: progresso,
                      minHeight: 10,
                      backgroundColor: Colors.white.withValues(alpha: 0.16),
                      valueColor: const AlwaysStoppedAnimation<Color>(
                        Color(0xFFA9CC5C),
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          mensagem,
                          style: AppText.s(
                            13,
                            peso: FontWeight.w500,
                            altura: 18,
                            cor: Colors.white.withValues(alpha: 0.9),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            'Ver selos',
                            style: AppText.s(
                              13,
                              peso: FontWeight.w700,
                              cor: const Color(0xFFCDE59A),
                            ),
                          ),
                          const SizedBox(width: 4),
                          const Icon(
                            Icons.arrow_forward_rounded,
                            size: 16,
                            color: Color(0xFFCDE59A),
                          ),
                        ],
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _CardProximaSessao extends StatelessWidget {
  const _CardProximaSessao({
    required this.sessao,
    required this.aoVerDetalhes,
  });

  final SessaoCliente sessao;
  final VoidCallback aoVerDetalhes;

  @override
  Widget build(BuildContext context) {
    final emAndamento = sessao.status == StatusAtendimento.andamento;
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: emAndamento ? AppColors.texto : AppColors.superficie,
        borderRadius: BorderRadius.circular(24),
        border: emAndamento ? null : Border.all(color: AppColors.borda),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              ChipStatus(sessao.status),
              if (sessao.gratuita) ...[
                const SizedBox(width: 8),
                const Etiqueta(
                  texto: 'Sessão gratuita · Clube Rokuzen',
                  icone: Icons.card_giftcard_rounded,
                  fundo: Color(0xFFCDE59A),
                  cor: AppColors.sobrePrimaria,
                  negrito: true,
                ),
              ],
              const Spacer(),
              Text(
                dataCurta(sessao.inicio),
                style: AppText.s(
                  13,
                  peso: FontWeight.w600,
                  cor: emAndamento
                      ? AppColors.textoSobreEscuro
                      : AppColors.textoSuave,
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Text(
            sessao.servico,
            style: AppText.s(
              20,
              peso: FontWeight.w700,
              altura: 26,
              cor: emAndamento ? Colors.white : AppColors.texto,
            ),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Icon(
                Icons.access_time_rounded,
                size: 16,
                color: emAndamento
                    ? const Color(0xFFCDE59A)
                    : AppColors.primariaForte,
              ),
              const SizedBox(width: 6),
              Text(
                '${hora(sessao.inicio)} – ${hora(sessao.fim)} · ${duracaoTexto(sessao.duracao)}',
                style: AppText.s(
                  14,
                  peso: FontWeight.w600,
                  cor: emAndamento
                      ? AppColors.textoSobreEscuro2
                      : AppColors.textoSecundario,
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Row(
            children: [
              Icon(
                Icons.location_on_outlined,
                size: 16,
                color: emAndamento
                    ? const Color(0xFFCDE59A)
                    : AppColors.primariaForte,
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  '${sessao.unidade} · Com ${sessao.terapeuta}',
                  style: AppText.s(
                    14,
                    peso: FontWeight.w500,
                    cor: emAndamento
                        ? AppColors.textoSobreEscuro
                        : AppColors.textoSuave,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          Align(
            alignment: Alignment.centerRight,
            child: OutlinedButton.icon(
              onPressed: aoVerDetalhes,
              icon: Icon(
                Icons.info_outline_rounded,
                size: 18,
                color: emAndamento ? Colors.white : AppColors.primariaEscura,
              ),
              label: Text(
                'Ver detalhes',
                style: AppText.s(
                  13,
                  peso: FontWeight.w700,
                  cor: emAndamento ? Colors.white : AppColors.primariaEscura,
                ),
              ),
              style: OutlinedButton.styleFrom(
                side: BorderSide(
                  color: emAndamento
                      ? Colors.white.withValues(alpha: 0.3)
                      : AppColors.borda,
                ),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _CardSemSessaoFutura extends StatelessWidget {
  const _CardSemSessaoFutura({required this.aoAgendar});
  final VoidCallback aoAgendar;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: AppColors.superficie,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: AppColors.borda),
      ),
      child: Column(
        children: [
          Container(
            width: 56,
            height: 56,
            decoration: const BoxDecoration(
              color: AppColors.primariaSuave,
              shape: BoxShape.circle,
            ),
            child: const Icon(
              Icons.spa_outlined,
              size: 28,
              color: AppColors.primariaForte,
            ),
          ),
          const SizedBox(height: 12),
          Text(
            'Nenhuma sessão futura agendada',
            style: AppText.s(16, peso: FontWeight.w700),
          ),
          const SizedBox(height: 4),
          Text(
            'Escolha sua unidade e horário preferidos para sua próxima experiência Rokuzen.',
            textAlign: TextAlign.center,
            style: AppText.s(13, altura: 18, cor: AppColors.textoSuave),
          ),
          const SizedBox(height: 16),
          OutlinedButton.icon(
            onPressed: aoAgendar,
            icon: const Icon(Icons.add_rounded, size: 18),
            label: const Text('Agendar agora'),
            style: OutlinedButton.styleFrom(
              foregroundColor: AppColors.primariaEscura,
              side: const BorderSide(color: AppColors.primariaForte),
            ),
          ),
        ],
      ),
    );
  }
}

/// Folha de detalhes de uma sessão do Cliente.
Future<void> abrirDetalhesSessaoCliente(
  BuildContext context, {
  required SessaoCliente sessao,
  VoidCallback? aoCancelar,
  VoidCallback? aoAgendarNovamente,
}) {
  return abrirFolha<void>(
    context,
    builder: (ctx) => FolhaFormulario(
      titulo: sessao.servico,
      subtitulo: '${dataPorExtenso(sessao.inicio)} · ${hora(sessao.inicio)} – ${hora(sessao.fim)}',
      aoFechar: () => Navigator.of(ctx).pop(),
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            ChipStatus(sessao.status),
            if (sessao.gratuita)
              const Etiqueta(
                texto: 'Sessão gratuita · Clube Rokuzen',
                icone: Icons.card_giftcard_rounded,
                fundo: Color(0xFFCDE59A),
                cor: AppColors.sobrePrimaria,
                negrito: true,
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
        const SizedBox(height: 16),
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: AppColors.fundo,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: AppColors.borda),
          ),
          child: Column(
            children: [
              _LinhaDetalhe(
                icone: Icons.storefront_rounded,
                rotulo: 'Unidade',
                valor: sessao.unidade,
              ),
              const Divider(height: 20, color: AppColors.divisor),
              _LinhaDetalhe(
                icone: Icons.person_outline_rounded,
                rotulo: 'Terapeuta',
                valor: sessao.terapeuta,
              ),
              const Divider(height: 20, color: AppColors.divisor),
              _LinhaDetalhe(
                icone: Icons.timer_outlined,
                rotulo: 'Duração total',
                valor: duracaoTexto(sessao.duracao),
              ),
              const Divider(height: 20, color: AppColors.divisor),
              _LinhaDetalhe(
                icone: Icons.payments_outlined,
                rotulo: 'Valor',
                valor: sessao.gratuita
                    ? 'R\$ 0,00 (Recompensa Clube Rokuzen)'
                    : 'R\$ ${sessao.valor.toStringAsFixed(2).replaceAll('.', ',')}',
              ),
            ],
          ),
        ),
        if (aoAgendarNovamente != null) ...[
          const SizedBox(height: 16),
          BotaoPrimario(
            rotulo: 'Agendar novamente',
            icone: Icons.replay_rounded,
            aoPressionar: () {
              Navigator.of(ctx).pop();
              aoAgendarNovamente();
            },
          ),
        ],
        if (aoCancelar != null) ...[
          const SizedBox(height: 12),
          OutlinedButton.icon(
            onPressed: () {
              Navigator.of(ctx).pop();
              aoCancelar();
            },
            icon: const Icon(
              Icons.event_busy_rounded,
              size: 18,
              color: AppColors.erro,
            ),
            label: Text(
              'Cancelar agendamento',
              style: AppText.s(14, peso: FontWeight.w700, cor: AppColors.erro),
            ),
            style: OutlinedButton.styleFrom(
              side: const BorderSide(color: AppColors.borda),
              padding: const EdgeInsets.symmetric(vertical: 14),
            ),
          ),
        ],
      ],
    ),
  );
}

class _LinhaDetalhe extends StatelessWidget {
  const _LinhaDetalhe({
    required this.icone,
    required this.rotulo,
    required this.valor,
  });

  final IconData icone;
  final String rotulo;
  final String valor;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Icon(icone, size: 18, color: AppColors.primariaForte),
        const SizedBox(width: 10),
        Text(
          rotulo,
          style: AppText.s(13, peso: FontWeight.w500, cor: AppColors.textoSuave),
        ),
        const Spacer(),
        Flexible(
          child: Text(
            valor,
            textAlign: TextAlign.right,
            style: AppText.s(14, peso: FontWeight.w700),
          ),
        ),
      ],
    );
  }
}
