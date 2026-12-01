import 'dart:async';

import 'package:flutter/material.dart';

import '../../core/app_colors.dart';
import '../../core/app_config.dart';
import '../../core/app_text.dart';
import '../../core/formatadores.dart';
import '../../data/models/modelos.dart';
import '../../data/repositorio.dart';
import '../../widgets/componentes.dart';
import '../../widgets/decoracao.dart';
import '../../widgets/responsivo.dart';
import 'folha_escala_mensal.dart';

/// Aba "Disponibilidade": a escala de trabalho do terapeuta.
///
/// Não existe dia nem carga horária fixa: a cada mês o terapeuta escolhe um
/// dos turnos padrão da Rokuzen e os dias em que vai trabalhar (pode tirar
/// folga em dias soltos). Quando o mês começa e a escala ainda não foi
/// escolhida, a folha de escolha abre sozinha ao entrar nesta aba.
class TelaDisponibilidade extends StatefulWidget {
  const TelaDisponibilidade({
    super.key,
    required this.terapeuta,
    required this.aoSair,
    this.ativa = false,
  });

  final Terapeuta terapeuta;
  final VoidCallback aoSair;

  /// true quando esta aba está aberta na tela principal.
  final bool ativa;

  @override
  State<TelaDisponibilidade> createState() => _TelaDisponibilidadeState();
}

typedef _DadosMes = ({EscalaMensal? definida, EscalaMensal? sugestao});

class _TelaDisponibilidadeState extends State<TelaDisponibilidade> {
  /// Escala de cada mês já buscada (chave: ano e mês).
  final Map<(int, int), _DadosMes> _meses = {};
  late DateTime _mes = _inicioDoMes(agora());
  bool _carregando = true;
  bool _folhaAberta = false;
  Aviso? _aviso;
  Timer? _timerAviso;

  /// Quantos meses à frente o terapeuta pode definir.
  static const _mesesAFrente = 2;

  DateTime get _hoje => soData(agora());
  DateTime get _mesAtual => _inicioDoMes(_hoje);

  static DateTime _inicioDoMes(DateTime d) => DateTime(d.year, d.month, 1);

  @override
  void initState() {
    super.initState();
    _carregarInicio();
  }

  @override
  void didUpdateWidget(TelaDisponibilidade oldWidget) {
    super.didUpdateWidget(oldWidget);
    // Toda vez que a aba é aberta, confere se o mês já tem escala.
    if (widget.ativa && !oldWidget.ativa) _conferirMesAtual();
  }

  @override
  void dispose() {
    _timerAviso?.cancel();
    super.dispose();
  }

  Future<void> _carregarInicio() async {
    await Future.wait([
      _buscar(_mesAtual),
      _buscar(_inicioDoMes(DateTime(_hoje.year, _hoje.month + 1, 1))),
    ]);
    if (!mounted) return;
    setState(() => _carregando = false);
    if (widget.ativa) _conferirMesAtual();
  }

  Future<_DadosMes> _buscar(DateTime mes, {bool deNovo = false}) async {
    final chave = (mes.year, mes.month);
    final guardado = _meses[chave];
    if (guardado != null && !deNovo) return guardado;
    final dados = await repositorio.buscarEscalaMensal(mes.year, mes.month);
    _meses[chave] = dados;
    return dados;
  }

  /// Início do mês sem escala definida: abre a folha de escolha.
  Future<void> _conferirMesAtual() async {
    if (_carregando || _folhaAberta) return;
    final dados = await _buscar(_mesAtual, deNovo: true);
    if (!mounted || !widget.ativa) return;
    if (dados.definida == null && repositorio.erroConexao.value == null) {
      setState(() => _mes = _mesAtual);
      await _abrirFolha(_mesAtual, primeiraVez: true);
    } else {
      setState(() {});
    }
  }

  void _mostrarAviso(Aviso aviso) {
    _timerAviso?.cancel();
    setState(() => _aviso = aviso);
    _timerAviso = Timer(const Duration(seconds: 5), () {
      if (mounted) setState(() => _aviso = null);
    });
  }

  /// Escala usada para abrir o formulário: a já definida, a sugestão
  /// (mês anterior) ou o turno do cadastro, de segunda a sexta.
  EscalaMensal _inicialDoFormulario(DateTime mes) {
    final dados = _meses[(mes.year, mes.month)];
    final pronta = dados?.definida ?? dados?.sugestao;
    if (pronta != null) return pronta;
    final t = widget.terapeuta;
    final turno = t.fimTurno > t.inicioTurno
        ? TurnoRokuzen.qualquer(t.inicioTurno, t.fimTurno)
        : TurnoRokuzen.todos[1];
    const semana = {1, 2, 3, 4, 5};
    return EscalaMensal(
      ano: mes.year,
      mes: mes.month,
      turno: turno,
      diasSemana: semana,
      dias: EscalaMensal.diasDaSemana(mes.year, mes.month, semana),
    );
  }

  Future<void> _abrirFolha(DateTime mes, {bool primeiraVez = false}) async {
    if (_folhaAberta) return;
    _folhaAberta = true;
    final salva = await abrirFolhaEscalaMensal(
      context,
      inicial: _inicialDoFormulario(mes),
      hoje: agora(),
      primeiraVez: primeiraVez,
      jaDefinida: _meses[(mes.year, mes.month)]?.definida != null,
    );
    _folhaAberta = false;
    if (salva == null || !mounted) return;
    setState(() {
      _meses[(salva.ano, salva.mes)] = (definida: salva, sugestao: null);
      _mes = DateTime(salva.ano, salva.mes, 1);
    });
    _mostrarAviso(Aviso(texto: 'Escala de ${meses[salva.mes - 1]} salva'));
  }

  Future<void> _irPara(DateTime mes) async {
    setState(() => _mes = mes);
    if (_meses.containsKey((mes.year, mes.month))) return;
    await _buscar(mes);
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        SafeArea(
          bottom: false,
          child: SingleChildScrollView(
            padding: const EdgeInsets.only(bottom: 104),
            child: LarguraConteudo(
              child: Stack(
                clipBehavior: Clip.none,
                children: [
                  const Positioned(
                    top: -157,
                    right: -120,
                    child: AnelEnso(tamanho: 300, espessura: 13),
                  ),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      CabecalhoTela(
                        sobretitulo: 'ESCALA DE TRABALHO',
                        titulo: 'Minha Disponibilidade',
                        subtitulo: 'Escolha seu turno e os dias em que vai '
                            'trabalhar a cada mês.',
                        terapeuta: widget.terapeuta,
                        aoSair: widget.aoSair,
                      ),
                      Padding(
                        padding: const EdgeInsets.fromLTRB(24, 24, 24, 0),
                        child: _carregando
                            ? const _EsqueletoEscala()
                            : _conteudo(),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
        if (_aviso != null)
          Positioned(
            left: 16,
            right: 16,
            bottom: 16,
            child: Center(
              child: ConstrainedBox(
                constraints:
                    const BoxConstraints(maxWidth: Responsivo.larguraFolha),
                child: AvisoFlutuante(aviso: _aviso!),
              ),
            ),
          ),
      ],
    );
  }

  Widget _conteudo() {
    final mes = _mes;
    final dados = _meses[(mes.year, mes.month)];
    final definida = dados?.definida;
    final proximo = DateTime(_mesAtual.year, _mesAtual.month + 1, 1);
    final dadosProximo = _meses[(proximo.year, proximo.month)];
    // Perto do fim do mês, lembra de escolher a escala do mês seguinte.
    final lembrarProximo = mes == _mesAtual &&
        _hoje.day >= 20 &&
        dadosProximo != null &&
        dadosProximo.definida == null;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _seletorMes(),
        const SizedBox(height: 16),
        if (lembrarProximo) ...[
          _LembreteProximoMes(
            mes: proximo,
            aoDefinir: () async {
              await _irPara(proximo);
              if (mounted) await _abrirFolha(proximo);
            },
          ),
          const SizedBox(height: 16),
        ],
        if (dados == null)
          const _EsqueletoEscala()
        else if (definida == null)
          EstadoVazio(
            icone: Icons.edit_calendar_outlined,
            titulo: 'Escala de ${meses[mes.month - 1]} não definida',
            texto: 'Escolha o turno e os dias em que vai trabalhar em '
                '${meses[mes.month - 1]}. A recepção só marca atendimentos '
                'dentro da sua escala.',
            acao: BotaoPrimario(
              rotulo: 'Definir escala',
              icone: Icons.edit_calendar_rounded,
              aoPressionar: () => _abrirFolha(mes, primeiraVez: mes == _mesAtual),
            ),
          )
        else
          ..._escalaDefinida(definida),
      ],
    );
  }

  Widget _seletorMes() {
    final podeVoltar = _mes.isAfter(_mesAtual);
    final limite =
        DateTime(_mesAtual.year, _mesAtual.month + _mesesAFrente, 1);
    final podeAvancar = _mes.isBefore(limite);
    return CardBranco(
      padding: const EdgeInsets.fromLTRB(20, 4, 4, 4),
      child: Row(
        children: [
          Expanded(
            child: Text(mesAno(_mes),
                style: AppText.s(16, peso: FontWeight.w700, altura: 24)),
          ),
          BotaoIcone(
            icone: Icons.chevron_left_rounded,
            dica: 'Mês anterior',
            aoPressionar: podeVoltar
                ? () => _irPara(DateTime(_mes.year, _mes.month - 1, 1))
                : null,
          ),
          BotaoIcone(
            icone: Icons.chevron_right_rounded,
            dica: 'Próximo mês',
            aoPressionar: podeAvancar
                ? () => _irPara(DateTime(_mes.year, _mes.month + 1, 1))
                : null,
          ),
        ],
      ),
    );
  }

  List<Widget> _escalaDefinida(EscalaMensal e) {
    final folgas = e.folgasExtras;
    final extras = e.diasExtras;
    final temDomingo = e.dias
        .any((d) => DateTime(e.ano, e.mes, d).weekday == DateTime.sunday);
    final hoje = _hoje;
    final ehMesAtual = e.ano == hoje.year && e.mes == hoje.month;
    final restantes = ehMesAtual
        ? e.dias.where((d) => d >= hoje.day).length
        : e.dias.length;

    return [
      CardResumo(children: [
        Text(
          ehMesAtual
              ? 'ESTE MÊS · ${meses[e.mes - 1].toUpperCase()}'
              : meses[e.mes - 1].toUpperCase(),
          style: AppText.sobretitulo(),
        ),
        Text('Turno da ${e.turno.nome.toLowerCase()} · ${e.turno.faixa}',
            style: AppText.s(20,
                peso: FontWeight.w700, altura: 28, espacamento: -0.2)),
        LinhaInfo(
          icone: Icons.event_available_outlined,
          texto: '${e.dias.length} dias de trabalho · ${e.horasNoMes}h no mês'
              '${ehMesAtual ? ' · faltam $restantes' : ''}',
          destaque: true,
        ),
        LinhaInfo(
          icone: Icons.date_range_outlined,
          texto: resumoDiasSemana(e.diasSemana),
        ),
        if (folgas.isNotEmpty)
          LinhaInfo(
            icone: Icons.beach_access_outlined,
            texto: (folgas.length == 1 ? 'Folga no dia ' : 'Folgas nos dias ') +
                listaComE([for (final d in folgas) '$d']),
          ),
        if (extras.isNotEmpty)
          LinhaInfo(
            icone: Icons.add_circle_outline_rounded,
            texto: (e.diasSemana.isEmpty
                    ? 'Dias de trabalho: '
                    : 'Dia${extras.length == 1 ? '' : 's'} '
                        'extra${extras.length == 1 ? '' : 's'}: ') +
                listaComE([for (final d in extras) '$d']),
          ),
        if (temDomingo)
          LinhaInfo(
            icone: Icons.schedule_rounded,
            texto: 'Domingos das ${horaDeMinutos(TurnoRokuzen.domingo.$1)} '
                'às ${horaDeMinutos(TurnoRokuzen.domingo.$2)}',
          ),
        LinhaInfo(
          icone: Icons.location_on_outlined,
          texto: widget.terapeuta.unidade,
        ),
      ]),
      const SizedBox(height: 16),
      CalendarioEscala(escala: e, hoje: hoje),
      const SizedBox(height: 24),
      BotaoPrimario(
        rotulo: 'Alterar escala de ${meses[e.mes - 1]}',
        icone: Icons.edit_calendar_rounded,
        aoPressionar: () => _abrirFolha(DateTime(e.ano, e.mes, 1)),
      ),
      const SizedBox(height: 12),
      Text(
        'Dias que já passaram não mudam. Se houver atendimento marcado num '
        'dia que você quer trocar, peça à recepção para remarcá-lo antes.',
        textAlign: TextAlign.center,
        style: AppText.s(12, altura: 16, cor: AppColors.textoSuave),
      ),
    ];
  }
}

class _LembreteProximoMes extends StatelessWidget {
  const _LembreteProximoMes({required this.mes, required this.aoDefinir});
  final DateTime mes;
  final VoidCallback aoDefinir;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppColors.superficie,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: const BorderSide(color: AppColors.primariaForte),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: aoDefinir,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 8, 12),
          child: Row(
            children: [
              const Icon(Icons.notifications_active_outlined,
                  color: AppColors.primariaForte),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  'A escala de ${meses[mes.month - 1]} ainda não foi '
                  'definida. Toque para escolher.',
                  style: AppText.s(14,
                      peso: FontWeight.w600, altura: 20),
                ),
              ),
              const Icon(Icons.chevron_right_rounded,
                  color: AppColors.textoSuave),
            ],
          ),
        ),
      ),
    );
  }
}

class _EsqueletoEscala extends StatelessWidget {
  const _EsqueletoEscala();

  @override
  Widget build(BuildContext context) {
    return const Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Esqueleto(altura: 180, raio: 24),
        SizedBox(height: 16),
        Esqueleto(altura: 320, raio: 20),
      ],
    );
  }
}
