import 'package:flutter/material.dart';

import '../../core/app_colors.dart';
import '../../core/app_text.dart';
import '../../core/formatadores.dart';
import '../../data/services/cliente_api_service.dart';
import '../../widgets/decoracao.dart';
import '../../widgets/responsivo.dart';
import 'folha_perfil_cliente.dart';

/// Aba 4 — Selos de Fidelidade (Clube Rokuzen):
/// - Card principal verde escuro (`#365329`) com detalhes em verde claro;
/// - 8 espaços circulares para selos organizados em 2 linhas de 4;
/// - Selos conquistados preenchidos com símbolo Rokuzen; não conquistados com contorno discreto;
/// - Contador de selos acumulados, barra de progresso animada, porcentagem de conclusão;
/// - Distinção clara entre saldo total, recompensas disponíveis e progresso do cartão atual;
/// - Botão destacado para resgatar uma sessão gratuita (direciona ao fluxo de agendamento);
/// - Histórico auditável de selos conquistados e recompensas utilizadas/estornadas.
class AbaFidelidadeCliente extends StatelessWidget {
  const AbaFidelidadeCliente({
    super.key,
    required this.perfil,
    required this.fidelidade,
    required this.aoRecarregar,
    required this.aoResgatarSessaoGratuita,
    required this.aoAtualizarPerfil,
    required this.aoSair,
  });

  final ClientePerfil perfil;
  final ResumoFidelidadeCliente? fidelidade;
  final Future<void> Function() aoRecarregar;
  final VoidCallback aoResgatarSessaoGratuita;
  final ValueChanged<ClientePerfil> aoAtualizarPerfil;
  final VoidCallback aoSair;

  @override
  Widget build(BuildContext context) {
    final fid = fidelidade;
    final selosNoCartao = fid?.selosNoCartao ?? 0;
    final meta = fid?.metaSelos ?? 8;
    final saldoTotal = fid?.saldoTotal ?? 0;
    final recompensas = fid?.recompensasDisponiveis ?? 0;
    final excedentes = fid?.selosExcedentes ?? 0;
    final pct = fid?.progressoPercentual ?? 0;
    final mensagem = fid?.mensagem ?? 'Comece sua jornada de bem-estar.';
    final historico = fid?.historico ?? const [];
    final podeResgatar = fid?.podeResgatar ?? false;
    // Cartão completo (8 selos): visual dourado de recompensa liberada.
    final completo = podeResgatar;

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
                                      'PROGRAMA DE FIDELIDADE',
                                      style: AppText.sobretitulo(),
                                    ),
                                    const SizedBox(height: 4),
                                    Text(
                                      'Clube Rokuzen',
                                      style: AppText.tituloTela(),
                                    ),
                                    const SizedBox(height: 4),
                                    Text(
                                      'A cada 8 sessões pagas concluídas, você conquista 1 sessão gratuita em qualquer serviço.',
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
                              ],
                            ],
                          ),
                          const SizedBox(height: 20),

                          // CARTÃO DIGITAL CLUBE ROKUZEN (VERDE ESCURO #365329)
                          AnimatedContainer(
                            duration: const Duration(milliseconds: 400),
                            decoration: BoxDecoration(
                              color: completo ? null : const Color(0xFF365329),
                              gradient: completo
                                  ? const LinearGradient(
                                      begin: Alignment.topLeft,
                                      end: Alignment.bottomRight,
                                      colors: [
                                        Color(0xFF2B4419),
                                        Color(0xFF3D5A12),
                                        Color(0xFF5B7A1F),
                                      ],
                                    )
                                  : null,
                              borderRadius: BorderRadius.circular(28),
                              border: completo
                                  ? Border.all(color: _ouro, width: 2)
                                  : null,
                              boxShadow: [
                                BoxShadow(
                                  color: (completo
                                          ? _ouro
                                          : const Color(0xFF365329))
                                      .withValues(alpha: completo ? 0.35 : 0.25),
                                  blurRadius: completo ? 28 : 20,
                                  offset: const Offset(0, 8),
                                ),
                              ],
                            ),
                            clipBehavior: Clip.antiAlias,
                            child: Stack(
                              children: [
                                const Positioned(
                                  top: -80,
                                  right: -80,
                                  child: AnelEnso(
                                    tamanho: 240,
                                    espessura: 16,
                                    intensidade: 0.35,
                                  ),
                                ),
                                Padding(
                                  padding: const EdgeInsets.all(24),
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.stretch,
                                    children: [
                                      Row(
                                        children: [
                                          Flexible(
                                            child: Container(
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                horizontal: 10,
                                                vertical: 5,
                                              ),
                                              decoration: BoxDecoration(
                                                color: Colors.white
                                                    .withValues(alpha: 0.14),
                                                borderRadius:
                                                    BorderRadius.circular(20),
                                              ),
                                              child: Row(
                                                mainAxisSize: MainAxisSize.min,
                                                children: [
                                                  Icon(
                                                    completo
                                                        ? Icons
                                                            .emoji_events_rounded
                                                        : Icons.spa_rounded,
                                                    size: 15,
                                                    color: completo
                                                        ? _ouroClaro
                                                        : const Color(
                                                            0xFFCDE59A),
                                                  ),
                                                  const SizedBox(width: 6),
                                                  Flexible(
                                                    child: Text(
                                                      completo
                                                          ? 'CARTÃO COMPLETO'
                                                          : 'CARTÃO FIDELIDADE',
                                                      overflow:
                                                          TextOverflow.ellipsis,
                                                      style: AppText.s(
                                                        11,
                                                        peso: FontWeight.w700,
                                                        espacamento: 0.8,
                                                        cor: completo
                                                            ? _ouroClaro
                                                            : const Color(
                                                                0xFFCDE59A,
                                                              ),
                                                      ),
                                                    ),
                                                  ),
                                                ],
                                              ),
                                            ),
                                          ),
                                          const SizedBox(width: 8),
                                          Text(
                                            completo
                                                ? 'Recompensa liberada'
                                                : '$pct% concluído',
                                            style: AppText.s(
                                              13,
                                              peso: FontWeight.w700,
                                              cor: completo
                                                  ? _ouroClaro
                                                  : const Color(0xFFCDE59A),
                                            ),
                                          ),
                                        ],
                                      ),
                                      const SizedBox(height: 16),
                                      Row(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.end,
                                        children: [
                                          Expanded(
                                            child: Column(
                                              crossAxisAlignment:
                                                  CrossAxisAlignment.start,
                                              children: [
                                                Text(
                                                  completo
                                                      ? 'Sessão gratuita liberada!'
                                                      : 'Clube Rokuzen',
                                                  style: AppText.s(
                                                    26,
                                                    peso: FontWeight.w700,
                                                    altura: 32,
                                                    cor: Colors.white,
                                                  ),
                                                ),
                                                const SizedBox(height: 2),
                                                Text(
                                                  perfil.nome,
                                                  style: AppText.s(
                                                    14,
                                                    peso: FontWeight.w500,
                                                    cor: Colors.white
                                                        .withValues(alpha: 0.8),
                                                  ),
                                                ),
                                              ],
                                            ),
                                          ),
                                          Container(
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 14,
                                              vertical: 8,
                                            ),
                                            decoration: BoxDecoration(
                                              color: const Color(0xFF283F1D),
                                              borderRadius:
                                                  BorderRadius.circular(16),
                                              border: Border.all(
                                                color: completo
                                                    ? _ouro
                                                    : const Color(0xFFA9CC5C)
                                                        .withValues(alpha: 0.4),
                                              ),
                                            ),
                                            child: Text(
                                              '$selosNoCartao / $meta selos',
                                              style: AppText.s(
                                                16,
                                                peso: FontWeight.w700,
                                                cor: completo
                                                    ? _ouroClaro
                                                    : const Color(0xFFCDE59A),
                                              ),
                                            ),
                                          ),
                                        ],
                                      ),
                                      const SizedBox(height: 22),

                                      // 8 ESPAÇOS CIRCULARES EM 2 LINHAS DE 4
                                      for (int linha = 0; linha < 2; linha++) ...[
                                        if (linha > 0)
                                          const SizedBox(height: 14),
                                        Row(
                                          mainAxisAlignment:
                                              MainAxisAlignment.spaceEvenly,
                                          children: [
                                            for (int col = 0; col < 4; col++)
                                              _CirculoSeloRokuzen(
                                                numero: linha * 4 + col + 1,
                                                conquistado:
                                                    (linha * 4 + col + 1) <=
                                                        selosNoCartao,
                                                completo: completo,
                                              ),
                                          ],
                                        ),
                                      ],
                                      const SizedBox(height: 22),

                                      // BARRA DE PROGRESSO ANIMADA
                                      TweenAnimationBuilder<double>(
                                        tween: Tween<double>(
                                          begin: 0,
                                          end: (selosNoCartao / meta)
                                              .clamp(0.0, 1.0),
                                        ),
                                        duration:
                                            const Duration(milliseconds: 500),
                                        curve: Curves.easeOutCubic,
                                        builder: (context, valor, _) {
                                          return ClipRRect(
                                            borderRadius:
                                                BorderRadius.circular(10),
                                            child: LinearProgressIndicator(
                                              value: valor,
                                              minHeight: 12,
                                              backgroundColor: Colors.white
                                                  .withValues(alpha: 0.16),
                                              valueColor:
                                                  AlwaysStoppedAnimation<Color>(
                                                completo
                                                    ? _ouro
                                                    : const Color(0xFFA9CC5C),
                                              ),
                                            ),
                                          );
                                        },
                                      ),
                                      const SizedBox(height: 14),
                                      Text(
                                        mensagem,
                                        style: AppText.s(
                                          15,
                                          peso: FontWeight.w700,
                                          altura: 20,
                                          cor: Colors.white,
                                        ),
                                      ),
                                      const SizedBox(height: 18),

                                      // BOTÃO DE RESGATE
                                      FilledButton.icon(
                                        onPressed: podeResgatar
                                            ? aoResgatarSessaoGratuita
                                            : null,
                                        style: FilledButton.styleFrom(
                                          backgroundColor: completo
                                              ? _ouro
                                              : const Color(0xFFA9CC5C),
                                          disabledBackgroundColor: Colors.white
                                              .withValues(alpha: 0.12),
                                          foregroundColor:
                                              AppColors.sobrePrimaria,
                                          disabledForegroundColor: Colors.white
                                              .withValues(alpha: 0.45),
                                          padding: const EdgeInsets.symmetric(
                                            vertical: 16,
                                            horizontal: 20,
                                          ),
                                          shape: RoundedRectangleBorder(
                                            borderRadius:
                                                BorderRadius.circular(16),
                                          ),
                                        ),
                                        icon: const Icon(
                                          Icons.card_giftcard_rounded,
                                          size: 20,
                                        ),
                                        label: Text(
                                          podeResgatar
                                              ? 'Resgatar sessão gratuita agora'
                                              : 'Acumule 8 selos para liberar o resgate',
                                          style: AppText.s(
                                            15,
                                            peso: FontWeight.w700,
                                            cor: podeResgatar
                                                ? AppColors.sobrePrimaria
                                                : Colors.white
                                                    .withValues(alpha: 0.6),
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 18),

                          // MÉTRICAS DISTINGUINDO SALDO TOTAL, RECOMPENSAS E CARTÃO ATUAL
                          Row(
                            children: [
                              Expanded(
                                child: _CardMetricaFidelidade(
                                  rotulo: 'Saldo total',
                                  valor: '$saldoTotal selo${saldoTotal == 1 ? '' : 's'}',
                                  subtitulo: excedentes > 0 && recompensas > 0
                                      ? '+$excedentes excedente${excedentes == 1 ? '' : 's'}'
                                      : 'Acumulados',
                                  icone: Icons.stars_rounded,
                                ),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: _CardMetricaFidelidade(
                                  rotulo: 'Recompensas',
                                  valor: '$recompensas disponível${recompensas == 1 ? '' : 'is'}',
                                  subtitulo:
                                      '${fid?.totalRecompensasUsadas ?? 0} já utilizada${(fid?.totalRecompensasUsadas ?? 0) == 1 ? '' : 's'}',
                                  icone: Icons.card_giftcard_rounded,
                                  destaque: recompensas > 0,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 24),

                          // HISTÓRICO DE SELOS E RECOMPENSAS
                          Text(
                            'Histórico de selos e recompensas',
                            style: AppText.tituloSecao(),
                          ),
                          const SizedBox(height: 10),
                          if (historico.isEmpty)
                            Container(
                              padding: const EdgeInsets.all(24),
                              decoration: BoxDecoration(
                                color: AppColors.superficie,
                                borderRadius: BorderRadius.circular(20),
                                border: Border.all(color: AppColors.borda),
                              ),
                              child: Text(
                                'Suas sessões pagas concluídas aparecerão aqui automaticamente como selos do Clube Rokuzen.',
                                textAlign: TextAlign.center,
                                style: AppText.s(13, cor: AppColors.textoSuave),
                              ),
                            )
                          else
                            for (final m in historico)
                              _ItemMovimentoFidelidade(movimento: m),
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

/// Dourado do cartão completo (8 selos).
const _ouro = Color(0xFFE2BE5A);
const _ouroClaro = Color(0xFFF6E3A8);

class _CirculoSeloRokuzen extends StatelessWidget {
  const _CirculoSeloRokuzen({
    required this.numero,
    required this.conquistado,
    this.completo = false,
  });

  final int numero;
  final bool conquistado;

  /// Cartão com os 8 selos: selos dourados.
  final bool completo;

  @override
  Widget build(BuildContext context) {
    return AnimatedContainer(
      duration: const Duration(milliseconds: 300),
      width: 58,
      height: 58,
      decoration: BoxDecoration(
        color: conquistado
            ? (completo ? _ouro : const Color(0xFFA9CC5C))
            : Colors.white.withValues(alpha: 0.06),
        shape: BoxShape.circle,
        border: Border.all(
          color: conquistado
              ? (completo ? _ouroClaro : const Color(0xFFCDE59A))
              : Colors.white.withValues(alpha: 0.25),
          width: conquistado ? 2.5 : 1.5,
        ),
        boxShadow: conquistado
            ? [
                BoxShadow(
                  color: (completo ? _ouro : const Color(0xFFA9CC5C))
                      .withValues(alpha: 0.35),
                  blurRadius: 10,
                  offset: const Offset(0, 3),
                ),
              ]
            : null,
      ),
      child: conquistado
          ? Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const Icon(
                  Icons.spa_rounded,
                  size: 22,
                  color: AppColors.sobrePrimaria,
                ),
                Text(
                  '六',
                  style: AppText.s(
                    11,
                    peso: FontWeight.w800,
                    altura: 13,
                    cor: AppColors.sobrePrimaria,
                  ),
                ),
              ],
            )
          : Center(
              child: Text(
                '$numero',
                style: AppText.s(
                  15,
                  peso: FontWeight.w700,
                  cor: Colors.white.withValues(alpha: 0.45),
                ),
              ),
            ),
    );
  }
}

class _CardMetricaFidelidade extends StatelessWidget {
  const _CardMetricaFidelidade({
    required this.rotulo,
    required this.valor,
    required this.subtitulo,
    required this.icone,
    this.destaque = false,
  });

  final String rotulo;
  final String valor;
  final String subtitulo;
  final IconData icone;
  final bool destaque;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: destaque ? AppColors.primariaSuave : AppColors.superficie,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: destaque ? AppColors.primaria : AppColors.borda,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                icone,
                size: 18,
                color: AppColors.primariaEscura,
              ),
              const SizedBox(width: 6),
              Text(
                rotulo,
                style: AppText.s(
                  12,
                  peso: FontWeight.w600,
                  cor: AppColors.textoSuave,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            valor,
            style: AppText.s(
              18,
              peso: FontWeight.w700,
              cor: AppColors.texto,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            subtitulo,
            style: AppText.s(
              12,
              cor: AppColors.primariaEscura,
              peso: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}

class _ItemMovimentoFidelidade extends StatelessWidget {
  const _ItemMovimentoFidelidade({required this.movimento});
  final MovimentoFidelidadeCliente movimento;

  @override
  Widget build(BuildContext context) {
    final ehResgate = movimento.tipo == 'resgate';
    final ehEstorno = movimento.tipo == 'estorno';
    final cor = ehResgate
        ? const Color(0xFF7A4A00)
        : AppColors.primariaEscura;
    final fundo = ehResgate
        ? const Color(0xFFFDF0D9)
        : AppColors.primariaSuave;
    final icone = ehResgate
        ? Icons.card_giftcard_rounded
        : (ehEstorno ? Icons.restore_rounded : Icons.verified_rounded);
    final textoSelos =
        movimento.selos > 0 ? '+${movimento.selos} selo${movimento.selos == 1 ? '' : 's'}' : '${movimento.selos} selos';

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.superficie,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.borda),
      ),
      child: Row(
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: fundo,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(icone, color: cor, size: 20),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  movimento.descricao,
                  style: AppText.s(14, peso: FontWeight.w700),
                ),
                const SizedBox(height: 2),
                Text(
                  '${dataCurta(movimento.data)} às ${hora(movimento.data)}',
                  style: AppText.s(12, cor: AppColors.textoSuave),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            decoration: BoxDecoration(
              color: fundo,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Text(
              textoSelos,
              style: AppText.s(12, peso: FontWeight.w700, cor: cor),
            ),
          ),
        ],
      ),
    );
  }
}
