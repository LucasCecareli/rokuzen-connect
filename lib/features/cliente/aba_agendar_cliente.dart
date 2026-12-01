import 'package:flutter/material.dart';

import '../../core/app_colors.dart';
import '../../core/app_config.dart';
import '../../core/app_text.dart';
import '../../core/formatadores.dart';
import '../../data/services/admin_api_service.dart';
import '../../data/services/cliente_api_service.dart';
import '../../widgets/campos.dart';
import '../../widgets/componentes.dart';
import '../../widgets/decoracao.dart';
import '../../widgets/responsivo.dart';
import '../../widgets/seletores.dart';
import 'folha_perfil_cliente.dart';

/// Aba 2 — Agendar Sessão do Cliente:
/// unidade → serviço e duração → data → horário → terapeuta livre nesse
/// horário → revisão. Usa o catálogo e a disponibilidade real dos terapeutas
/// (`agendaTerapeutas`), sempre para o cliente autenticado, e permite usar a
/// sessão gratuita do Clube Rokuzen (valor final R$ 0,00). Depois de
/// confirmar, mostra a tela "Agendamento Confirmado".
class AbaAgendarCliente extends StatefulWidget {
  const AbaAgendarCliente({
    super.key,
    required this.perfil,
    required this.fidelidade,
    this.servicoPreSelecionado,
    this.usarRecompensaInicial = false,
    required this.aoAgendamentoConfirmado,
    required this.aoAtualizarPerfil,
    required this.aoSair,
    this.aoVerHistorico,
    this.ativa = true,
  });

  final ClientePerfil perfil;
  final ResumoFidelidadeCliente? fidelidade;
  final String? servicoPreSelecionado;
  final bool usarRecompensaInicial;
  final VoidCallback aoAgendamentoConfirmado;
  final ValueChanged<ClientePerfil> aoAtualizarPerfil;
  final VoidCallback aoSair;

  /// Leva para a aba "Meu histórico" (botão da confirmação).
  final VoidCallback? aoVerHistorico;

  /// true enquanto esta aba está aberta. Ao sair dela, o formulário volta
  /// ao estado inicial.
  final bool ativa;

  @override
  State<AbaAgendarCliente> createState() => _AbaAgendarClienteState();
}

/// Agendamento já gravado, mostrado na tela de confirmação.
class _AgendamentoFeito {
  const _AgendamentoFeito({
    required this.servico,
    required this.unidade,
    required this.terapeuta,
    required this.inicio,
    required this.duracao,
    required this.valor,
    required this.gratuito,
  });

  final String servico;
  final String unidade;
  final String terapeuta;
  final DateTime inicio;
  final int duracao;
  final double valor;
  final bool gratuito;
}

String _reais(double v) => 'R\$ ${v.toStringAsFixed(2).replaceAll('.', ',')}';

class _AbaAgendarClienteState extends State<AbaAgendarCliente> {
  final _api = ClienteApiService();
  final _rolagem = ScrollController();

  List<UnidadeAdmin> _unidades = const [];
  UnidadeAdmin? _unidade;

  List<ServicoAdmin> _servicos = const [];
  ServicoAdmin? _servico;
  OpcaoServico? _opcao;
  bool _comCombo = false;

  late DateTime _data = soData(agora());

  List<AgendaTerapeuta>? _agenda;
  bool _carregandoAgenda = false;

  /// O cliente escolhe primeiro o horário e depois o terapeuta.
  int? _horario;
  AgendaTerapeuta? _terapeuta;

  bool _usarRecompensa = false;
  bool _salvando = false;
  String? _erro;

  /// Preenchido depois de confirmar: troca o formulário pela confirmação.
  _AgendamentoFeito? _confirmado;

  /// Evita que uma resposta antiga da agenda sobrescreva uma mais nova.
  int _consulta = 0;

  @override
  void initState() {
    super.initState();
    _usarRecompensa = widget.usarRecompensaInicial &&
        (widget.fidelidade?.podeResgatar ?? false);
    _carregarCatalogo();
  }

  @override
  void dispose() {
    _rolagem.dispose();
    super.dispose();
  }

  @override
  void didUpdateWidget(covariant AbaAgendarCliente oldWidget) {
    super.didUpdateWidget(oldWidget);
    // Saiu da aba: na volta, a tela começa do zero.
    if (oldWidget.ativa && !widget.ativa) {
      _reiniciar();
    }
    if (widget.usarRecompensaInicial &&
        !oldWidget.usarRecompensaInicial &&
        (widget.fidelidade?.podeResgatar ?? false)) {
      setState(() => _usarRecompensa = true);
    }
    if (widget.servicoPreSelecionado != null &&
        widget.servicoPreSelecionado != oldWidget.servicoPreSelecionado &&
        _servicos.isNotEmpty) {
      _aplicarServicoPreSelecionado(widget.servicoPreSelecionado!);
    }
  }

  /// Volta o formulário ao estado inicial (primeira unidade e serviço,
  /// data de hoje, nada escolhido).
  void _reiniciar() {
    setState(() {
      _confirmado = null;
      _erro = null;
      _salvando = false;
      _usarRecompensa = false;
      _comCombo = false;
      _data = soData(agora());
      _unidade = _unidades.isNotEmpty ? _unidades.first : null;
      _servico = _servicos.isNotEmpty ? _servicos.first : null;
      _opcao = (_servico?.opcoes.isNotEmpty ?? false)
          ? _servico!.opcoes.first
          : null;
      _horario = null;
      _terapeuta = null;
    });
    if (_rolagem.hasClients) _rolagem.jumpTo(0);
    _buscarHorarios();
  }

  void _aplicarServicoPreSelecionado(String nomeOuId) {
    final alvo = nomeOuId.toLowerCase();
    for (final s in _servicos) {
      if (s.id.toLowerCase() == alvo ||
          alvo.contains(s.nome.toLowerCase()) ||
          s.nome.toLowerCase().contains(alvo)) {
        setState(() {
          _confirmado = null;
          _servico = s;
          _opcao = s.opcoes.isNotEmpty ? s.opcoes.first : null;
          _comCombo = alvo.contains('auriculoterapia') && s.combo != null;
        });
        _buscarHorarios();
        break;
      }
    }
  }

  Future<void> _carregarCatalogo() async {
    try {
      final results = await Future.wait([
        _api.unidades(),
        _api.servicos(),
      ]);
      if (!mounted) return;
      final unidades = results[0] as List<UnidadeAdmin>;
      final servicos = results[1] as List<ServicoAdmin>;
      setState(() {
        _unidades = unidades;
        _servicos = servicos;
        if (_unidade == null && unidades.isNotEmpty) {
          _unidade = unidades.first;
        }
        if (_servico == null && servicos.isNotEmpty) {
          _servico = servicos.first;
          _opcao = servicos.first.opcoes.isNotEmpty
              ? servicos.first.opcoes.first
              : null;
        }
      });
      if (widget.servicoPreSelecionado != null) {
        _aplicarServicoPreSelecionado(widget.servicoPreSelecionado!);
      } else {
        _buscarHorarios();
      }
    } catch (e) {
      if (mounted) {
        setState(() => _erro = 'Não foi possível carregar o catálogo. $e');
      }
    }
  }

  int? get _duracaoTotal {
    final o = _opcao;
    if (o == null) return null;
    final combo = _comCombo ? (_servico?.combo?.duracao ?? 0) : 0;
    return o.duracao + combo;
  }

  double get _precoOriginal {
    final base = _opcao?.preco ?? 0.0;
    final combo = _comCombo ? (_servico?.combo?.preco ?? 0.0) : 0.0;
    return base + combo;
  }

  double get _precoFinal => _usarRecompensa ? 0.0 : _precoOriginal;

  /// Horários livres do dia e os terapeutas livres em cada um.
  Map<int, List<AgendaTerapeuta>> get _livresPorHorario {
    final mapa = <int, List<AgendaTerapeuta>>{};
    for (final t in _agenda ?? const <AgendaTerapeuta>[]) {
      for (final (min, livre) in t.horarios) {
        if (livre) (mapa[min] ??= []).add(t);
      }
    }
    final ordenado = mapa.keys.toList()..sort();
    return {for (final k in ordenado) k: mapa[k]!};
  }

  Future<void> _buscarHorarios() async {
    final u = _unidade;
    final d = _duracaoTotal;
    if (u == null || d == null) return;

    final consulta = ++_consulta;
    setState(() {
      _carregandoAgenda = true;
      _horario = null;
      _terapeuta = null;
      _erro = null;
    });

    try {
      final lista = await _api.agendaTerapeutas(
        unidadeId: u.id,
        dia: _data,
        duracao: d,
        agora: agora(),
      );
      if (!mounted || consulta != _consulta) return;
      setState(() {
        _agenda = lista;
        _carregandoAgenda = false;
      });
    } catch (e) {
      if (!mounted || consulta != _consulta) return;
      setState(() {
        _agenda = const [];
        _carregandoAgenda = false;
        _erro = 'Não foi possível consultar os horários disponíveis. $e';
      });
    }
  }

  void _escolherHorario(int minutos) {
    final livres = _livresPorHorario[minutos] ?? const <AgendaTerapeuta>[];
    setState(() {
      _horario = minutos;
      // Só um terapeuta livre nesse horário: já fica escolhido.
      _terapeuta = livres.length == 1 ? livres.first : null;
      _erro = null;
    });
  }

  Future<void> _escolherData() async {
    final hoje = soData(agora());
    final escolhida = await escolherData(
      context,
      rotulo: 'Data da sessão',
      inicial: _data.isBefore(hoje) ? hoje : _data,
      hoje: agora(),
      mostrarAno: true,
    );
    if (escolhida == null) return;
    if (escolhida.isBefore(hoje)) {
      setState(() => _erro = 'Não é permitido agendar sessões em datas passadas.');
      return;
    }
    setState(() => _data = soData(escolhida));
    _buscarHorarios();
  }

  Future<void> _confirmarAgendamento() async {
    if (_salvando) return;
    final u = _unidade;
    final s = _servico;
    final o = _opcao;
    final t = _terapeuta;
    final h = _horario;

    if (u == null || s == null || o == null || t == null || h == null) {
      setState(() {
        _erro = 'Escolha o horário e o terapeuta para confirmar.';
      });
      return;
    }

    final inicio = DateTime(_data.year, _data.month, _data.day, h ~/ 60, h % 60);
    if (!inicio.isAfter(agora())) {
      setState(() {
        _erro = 'Escolha um horário futuro para realizar o agendamento.';
      });
      return;
    }

    setState(() {
      _salvando = true;
      _erro = null;
    });

    final gratuito = _usarRecompensa;
    try {
      await _api.agendar(
        unidadeId: u.id,
        servicoId: s.id,
        duracao: o.duracao,
        comCombo: _comCombo,
        terapeutaId: t.id,
        inicio: inicio,
        agora: agora(),
        usarRecompensa: gratuito,
      );
      if (!mounted) return;
      setState(() {
        _salvando = false;
        _usarRecompensa = false;
        _confirmado = _AgendamentoFeito(
          servico: '${s.nome}${_comCombo ? ' + Auriculoterapia' : ''}',
          unidade: u.nome,
          terapeuta: t.nome,
          inicio: inicio,
          duracao: _duracaoTotal ?? o.duracao,
          valor: gratuito ? 0 : _precoOriginal,
          gratuito: gratuito,
        );
      });
      if (_rolagem.hasClients) {
        _rolagem.animateTo(0,
            duration: const Duration(milliseconds: 300),
            curve: Curves.easeOut);
      }
      widget.aoAgendamentoConfirmado();
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _salvando = false;
        _erro = '$e';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.fundo,
      body: SafeArea(
        bottom: false,
        child: ListView(
          controller: _rolagem,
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
                        _cabecalho(context),
                        const SizedBox(height: 20),
                        AnimatedSwitcher(
                          duration: const Duration(milliseconds: 250),
                          child: _confirmado != null
                              ? _ConfirmacaoAgendamento(
                                  key: const ValueKey('confirmado'),
                                  agendamento: _confirmado!,
                                  aoNovoAgendamento: _reiniciar,
                                  aoVerHistorico: widget.aoVerHistorico,
                                )
                              : Column(
                                  key: const ValueKey('formulario'),
                                  crossAxisAlignment:
                                      CrossAxisAlignment.stretch,
                                  children: _formulario(),
                                ),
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
    );
  }

  Widget _cabecalho(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('AGENDAMENTO ONLINE', style: AppText.sobretitulo()),
              const SizedBox(height: 4),
              Text('Agendar Sessão', style: AppText.tituloTela()),
              const SizedBox(height: 4),
              Text(
                'Escolha a unidade, a terapia, o dia e o horário. Depois, '
                'veja quem está livre para atender você.',
                style: AppText.s(14, altura: 20, cor: AppColors.textoSuave),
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
    );
  }

  List<Widget> _formulario() {
    final duracao = _duracaoTotal ?? 0;
    return [
      if (_erro != null) ...[
        _AvisoErro(texto: _erro!),
        const SizedBox(height: 16),
      ],

      // ETAPA 1 — UNIDADE
      _SecaoEtapa(
        numero: '1',
        titulo: 'Unidade Rokuzen',
        filho: Wrap(
          spacing: 10,
          runSpacing: 10,
          children: [
            for (final u in _unidades)
              _ChipOpcao(
                rotulo: u.nome,
                icone: Icons.storefront_rounded,
                selecionado: _unidade?.id == u.id,
                aoTocar: () {
                  setState(() => _unidade = u);
                  _buscarHorarios();
                },
              ),
          ],
        ),
      ),
      const SizedBox(height: 16),

      // ETAPA 2 — SERVIÇO, DURAÇÃO E COMBO
      _SecaoEtapa(
        numero: '2',
        titulo: 'Serviço e duração',
        filho: _servicoEDuracao(),
      ),
      const SizedBox(height: 16),

      // ETAPA 3 — DATA
      _SecaoEtapa(
        numero: '3',
        titulo: 'Data da sessão',
        filho: _dataDaSessao(),
      ),
      const SizedBox(height: 16),

      // ETAPA 4 — HORÁRIO
      _SecaoEtapa(
        numero: '4',
        titulo: 'Horário',
        filho: _carregandoAgenda
            ? const Padding(
                padding: EdgeInsets.symmetric(vertical: 20),
                child: Center(child: CircularProgressIndicator()),
              )
            : _escolhaDeHorario(),
      ),

      // ETAPA 5 — TERAPEUTA (só depois de escolher o horário)
      if (_horario != null && !_carregandoAgenda) ...[
        const SizedBox(height: 16),
        _SecaoEtapa(
          numero: '5',
          titulo: 'Terapeuta disponível às ${horaDeMinutos(_horario!)}',
          filho: _escolhaDeTerapeuta(),
        ),
      ],
      const SizedBox(height: 16),

      // ETAPA 6 — REVISÃO
      _SecaoEtapa(
        numero: _horario != null && !_carregandoAgenda ? '6' : '5',
        titulo: 'Revisão do Agendamento',
        filho: _revisao(duracao),
      ),
    ];
  }

  Widget _servicoEDuracao() {
    final servico = _servico;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          spacing: 10,
          runSpacing: 10,
          children: [
            for (final s in _servicos)
              _ChipOpcao(
                rotulo: s.nome,
                icone: Icons.spa_outlined,
                selecionado: _servico?.id == s.id,
                aoTocar: () {
                  setState(() {
                    _servico = s;
                    _opcao = s.opcoes.isNotEmpty ? s.opcoes.first : null;
                    _comCombo = false;
                  });
                  _buscarHorarios();
                },
              ),
          ],
        ),
        if (servico != null) ...[
          const SizedBox(height: 14),
          Text(
            'Duração e investimento:',
            style: AppText.s(13,
                peso: FontWeight.w600, cor: AppColors.textoSuave),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 10,
            runSpacing: 10,
            children: [
              for (final o in servico.opcoes)
                _ChipOpcao(
                  rotulo:
                      '${o.duracao} min · R\$ ${(o.preco ?? 0).toStringAsFixed(0)}',
                  selecionado: _opcao?.duracao == o.duracao,
                  aoTocar: () {
                    setState(() => _opcao = o);
                    _buscarHorarios();
                  },
                ),
            ],
          ),
          if (servico.combo != null) ...[
            const SizedBox(height: 14),
            Container(
              padding:
                  const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              decoration: BoxDecoration(
                color: AppColors.primariaSuave.withValues(alpha: 0.6),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(
                  color: _comCombo ? AppColors.primariaForte : AppColors.borda,
                ),
              ),
              child: Row(
                children: [
                  const Icon(Icons.add_circle_outline_rounded,
                      color: AppColors.primariaForte, size: 20),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Adicionar Combo Auriculoterapia '
                          '(+${servico.combo!.duracao} min)',
                          style: AppText.s(13, peso: FontWeight.w700),
                        ),
                        Text(
                          '+ ${_reais(servico.combo!.preco ?? 50)}',
                          style: AppText.s(12, cor: AppColors.primariaEscura),
                        ),
                      ],
                    ),
                  ),
                  Interruptor(
                    valor: _comCombo,
                    aoMudar: (v) {
                      setState(() => _comCombo = v);
                      _buscarHorarios();
                    },
                  ),
                ],
              ),
            ),
          ],
        ],
      ],
    );
  }

  Widget _dataDaSessao() {
    final hoje = soData(agora());
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        CampoSeletor(
          icone: Icons.event_rounded,
          valor: dataPorExtenso(_data),
          iconeFinal: Icons.edit_calendar_rounded,
          negrito: true,
          aoTocar: _escolherData,
        ),
        const SizedBox(height: 10),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (int i = 0; i < 4; i++)
              Builder(
                builder: (_) {
                  final d = somarDias(hoje, i);
                  final dia = '${doisDigitos(d.day)}/${doisDigitos(d.month)}';
                  final rotulo = i == 0
                      ? 'Hoje ($dia)'
                      : i == 1
                          ? 'Amanhã ($dia)'
                          : '${diaSemanaCurto(d)} ($dia)';
                  return _ChipOpcao(
                    rotulo: rotulo,
                    selecionado: mesmoDia(d, _data),
                    aoTocar: () {
                      setState(() => _data = d);
                      _buscarHorarios();
                    },
                  );
                },
              ),
          ],
        ),
      ],
    );
  }

  /// Todos os horários com pelo menos um terapeuta livre, por período.
  Widget _escolhaDeHorario() {
    final livres = _livresPorHorario;
    if (livres.isEmpty) {
      return _Mensagem(
        icone: Icons.event_busy_rounded,
        texto: 'Nenhum horário disponível nesta data para '
            '${_servico?.nome ?? 'este serviço'} na unidade '
            '${_unidade?.nome ?? ''}. Tente outra data ou unidade.',
      );
    }
    final periodos = [
      ('Manhã', Icons.wb_twilight_rounded, livres.keys.where((m) => m < 12 * 60)),
      (
        'Tarde',
        Icons.wb_sunny_outlined,
        livres.keys.where((m) => m >= 12 * 60 && m < 18 * 60)
      ),
      ('Noite', Icons.nights_stay_outlined, livres.keys.where((m) => m >= 18 * 60)),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'Escolha o horário que prefere. Em seguida mostramos os terapeutas '
          'livres nesse horário.',
          style: AppText.s(13, altura: 18, cor: AppColors.textoSuave),
        ),
        for (final (nome, icone, horarios) in periodos)
          if (horarios.isNotEmpty) ...[
            const SizedBox(height: 14),
            Row(
              children: [
                Icon(icone, size: 16, color: AppColors.primariaForte),
                const SizedBox(width: 6),
                Text(nome,
                    style: AppText.s(13,
                        peso: FontWeight.w700, cor: AppColors.textoSecundario)),
              ],
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final m in horarios)
                  _ChipOpcao(
                    rotulo: horaDeMinutos(m),
                    selecionado: _horario == m,
                    aoTocar: () => _escolherHorario(m),
                  ),
              ],
            ),
          ],
      ],
    );
  }

  /// Só os terapeutas livres no horário escolhido.
  Widget _escolhaDeTerapeuta() {
    final livres = _livresPorHorario[_horario] ?? const <AgendaTerapeuta>[];
    if (livres.isEmpty) {
      return const _Mensagem(
        icone: Icons.person_off_outlined,
        texto: 'Nenhum terapeuta disponível neste horário. Escolha outro.',
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          livres.length == 1
              ? '1 terapeuta livre neste horário.'
              : '${livres.length} terapeutas livres neste horário. '
                  'Escolha com quem prefere.',
          style: AppText.s(13, altura: 18, cor: AppColors.textoSuave),
        ),
        const SizedBox(height: 10),
        for (final t in livres)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: _CartaoTerapeuta(
              terapeuta: t,
              selecionado: _terapeuta?.id == t.id,
              aoTocar: () => setState(() {
                _terapeuta = t;
                _erro = null;
              }),
            ),
          ),
      ],
    );
  }

  Widget _revisao(int duracao) {
    final podeResgatar = widget.fidelidade?.podeResgatar ?? false;
    final pronto = _terapeuta != null && _horario != null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (podeResgatar) ...[
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: const Color(0xFF365329),
              borderRadius: BorderRadius.circular(18),
            ),
            child: Row(
              children: [
                const Icon(Icons.card_giftcard_rounded,
                    color: AppColors.verdeClaroSnack, size: 24),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Usar sessão gratuita do Clube Rokuzen',
                        style: AppText.s(14,
                            peso: FontWeight.w700, cor: Colors.white),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        widget.fidelidade!.recompensasDisponiveis == 1
                            ? 'Você tem 1 sessão gratuita disponível (8 selos).'
                            : 'Você tem ${widget.fidelidade!.recompensasDisponiveis} '
                                'sessões gratuitas disponíveis.',
                        style: AppText.s(12, cor: AppColors.verdeClaroSnack),
                      ),
                    ],
                  ),
                ),
                Switch(
                  value: _usarRecompensa,
                  activeThumbColor: Colors.white,
                  activeTrackColor: AppColors.primaria,
                  onChanged: (v) => setState(() => _usarRecompensa = v),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
        ],
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: AppColors.fundo,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: AppColors.borda),
          ),
          child: Column(
            children: [
              _LinhaResumo(rotulo: 'Cliente', valor: widget.perfil.nome),
              const Divider(height: 18, color: AppColors.divisor),
              _LinhaResumo(rotulo: 'Unidade', valor: _unidade?.nome ?? '—'),
              const Divider(height: 18, color: AppColors.divisor),
              _LinhaResumo(
                rotulo: 'Serviço',
                valor: _servico == null
                    ? '—'
                    : '${_servico!.nome}${_comCombo ? ' + Auriculoterapia' : ''}'
                        ' (${duracaoTexto(duracao)})',
              ),
              const Divider(height: 18, color: AppColors.divisor),
              _LinhaResumo(
                rotulo: 'Data e horário',
                valor: _horario == null
                    ? 'Escolha um horário'
                    : '${dataCurta(_data)} · ${horaDeMinutos(_horario!)}',
                apagado: _horario == null,
              ),
              const Divider(height: 18, color: AppColors.divisor),
              _LinhaResumo(
                rotulo: 'Terapeuta',
                valor: _terapeuta?.nome ??
                    (_horario == null ? '—' : 'Escolha um terapeuta'),
                apagado: _terapeuta == null,
              ),
              const Divider(height: 18, color: AppColors.divisor),
              if (_usarRecompensa) ...[
                _LinhaResumo(
                  rotulo: 'Valor tabela',
                  valor: _reais(_precoOriginal),
                  riscado: true,
                ),
                const SizedBox(height: 6),
              ],
              _LinhaResumo(
                rotulo: 'Valor final',
                valor: '${_reais(_precoFinal)}'
                    '${_usarRecompensa ? ' (gratuito · 8 selos)' : ''}',
                destaque: true,
              ),
            ],
          ),
        ),
        const SizedBox(height: 18),
        BotaoPrimario(
          rotulo: _salvando
              ? 'Confirmando agendamento...'
              : (_usarRecompensa
                  ? 'Confirmar agendamento gratuito'
                  : 'Confirmar agendamento'),
          icone: Icons.check_circle_outline_rounded,
          carregando: _salvando,
          aoPressionar: pronto ? _confirmarAgendamento : null,
        ),
        if (!pronto) ...[
          const SizedBox(height: 8),
          Text(
            _horario == null
                ? 'Escolha um horário para continuar.'
                : 'Escolha o terapeuta para continuar.',
            textAlign: TextAlign.center,
            style: AppText.s(12, cor: AppColors.textoSuave),
          ),
        ],
      ],
    );
  }
}

/// Tela mostrada no lugar do formulário depois que o agendamento é gravado.
class _ConfirmacaoAgendamento extends StatelessWidget {
  const _ConfirmacaoAgendamento({
    super.key,
    required this.agendamento,
    required this.aoNovoAgendamento,
    this.aoVerHistorico,
  });

  final _AgendamentoFeito agendamento;
  final VoidCallback aoNovoAgendamento;
  final VoidCallback? aoVerHistorico;

  @override
  Widget build(BuildContext context) {
    final a = agendamento;
    final fim = a.inicio.add(Duration(minutes: a.duracao));
    return Container(
      padding: const EdgeInsets.fromLTRB(24, 32, 24, 24),
      decoration: BoxDecoration(
        color: AppColors.superficie,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: AppColors.borda),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Center(
            child: TweenAnimationBuilder<double>(
              tween: Tween(begin: 0.6, end: 1),
              duration: const Duration(milliseconds: 450),
              curve: Curves.easeOutBack,
              builder: (_, escala, filho) =>
                  Transform.scale(scale: escala, child: filho),
              child: Container(
                width: 84,
                height: 84,
                decoration: const BoxDecoration(
                  color: AppColors.primariaSuave,
                  shape: BoxShape.circle,
                ),
                alignment: Alignment.center,
                child: Container(
                  width: 60,
                  height: 60,
                  decoration: const BoxDecoration(
                    color: AppColors.primaria,
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(Icons.check_rounded,
                      size: 36, color: AppColors.sobrePrimaria),
                ),
              ),
            ),
          ),
          const SizedBox(height: 20),
          Text(
            'Agendamento Confirmado',
            textAlign: TextAlign.center,
            style: AppText.s(24,
                peso: FontWeight.w700, altura: 30, espacamento: -0.3),
          ),
          const SizedBox(height: 6),
          Text(
            'Sua sessão está marcada. Você pode acompanhar ou cancelar em '
            'Meu histórico.',
            textAlign: TextAlign.center,
            style: AppText.s(14, altura: 20, cor: AppColors.textoSuave),
          ),
          const SizedBox(height: 24),
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: AppColors.fundo,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: AppColors.borda),
            ),
            child: Column(
              children: [
                _LinhaResumo(rotulo: 'Serviço', valor: a.servico),
                const Divider(height: 18, color: AppColors.divisor),
                _LinhaResumo(
                  rotulo: 'Data',
                  valor: dataPorExtenso(a.inicio),
                ),
                const Divider(height: 18, color: AppColors.divisor),
                _LinhaResumo(
                  rotulo: 'Horário',
                  valor: '${hora(a.inicio)} – ${hora(fim)} · '
                      '${duracaoTexto(a.duracao)}',
                ),
                const Divider(height: 18, color: AppColors.divisor),
                _LinhaResumo(rotulo: 'Unidade', valor: a.unidade),
                const Divider(height: 18, color: AppColors.divisor),
                _LinhaResumo(rotulo: 'Terapeuta', valor: a.terapeuta),
                const Divider(height: 18, color: AppColors.divisor),
                _LinhaResumo(
                  rotulo: 'Valor',
                  valor: a.gratuito
                      ? 'Gratuito (Clube Rokuzen)'
                      : _reais(a.valor),
                  destaque: true,
                ),
              ],
            ),
          ),
          const SizedBox(height: 24),
          BotaoPrimario(
            rotulo: 'Realizar novo agendamento',
            icone: Icons.add_rounded,
            aoPressionar: aoNovoAgendamento,
          ),
          if (aoVerHistorico != null) ...[
            const SizedBox(height: 10),
            BotaoSecundario(
              rotulo: 'Ver meu histórico',
              aoPressionar: aoVerHistorico,
            ),
          ],
        ],
      ),
    );
  }
}

class _CartaoTerapeuta extends StatelessWidget {
  const _CartaoTerapeuta({
    required this.terapeuta,
    required this.selecionado,
    required this.aoTocar,
  });

  final AgendaTerapeuta terapeuta;
  final bool selecionado;
  final VoidCallback aoTocar;

  @override
  Widget build(BuildContext context) {
    final t = terapeuta;
    return Semantics(
      button: true,
      selected: selecionado,
      child: Material(
        color: selecionado ? AppColors.primariaSuave : AppColors.fundo,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(
            color: selecionado ? AppColors.primariaForte : AppColors.borda,
            width: selecionado ? 1.5 : 1,
          ),
        ),
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: aoTocar,
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Row(
              children: [
                AvatarIniciais(iniciais: iniciais(t.nome), tamanho: 40),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(t.nome,
                          style: AppText.s(15, peso: FontWeight.w700)),
                      if (t.inicio != null && t.fim != null)
                        Text(
                          'Atende das ${horaDeMinutos(t.inicio!)} às '
                          '${horaDeMinutos(t.fim!)}',
                          style: AppText.s(12, cor: AppColors.textoSuave),
                        ),
                    ],
                  ),
                ),
                Icon(
                  selecionado
                      ? Icons.radio_button_checked_rounded
                      : Icons.radio_button_off_rounded,
                  color:
                      selecionado ? AppColors.primariaForte : AppColors.contorno,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _Mensagem extends StatelessWidget {
  const _Mensagem({required this.icone, required this.texto});
  final IconData icone;
  final String texto;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.fundo,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.borda),
      ),
      child: Row(
        children: [
          Icon(icone, color: AppColors.textoSuave),
          const SizedBox(width: 12),
          Expanded(
            child: Text(texto,
                style: AppText.s(13, altura: 18, cor: AppColors.textoSuave)),
          ),
        ],
      ),
    );
  }
}

class _AvisoErro extends StatelessWidget {
  const _AvisoErro({required this.texto});
  final String texto;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.erroFundo,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        children: [
          const Icon(Icons.error_outline_rounded, color: AppColors.erro),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              texto,
              style: AppText.s(13,
                  peso: FontWeight.w600, cor: AppColors.erroTexto),
            ),
          ),
        ],
      ),
    );
  }
}

class _SecaoEtapa extends StatelessWidget {
  const _SecaoEtapa({
    required this.numero,
    required this.titulo,
    required this.filho,
  });

  final String numero;
  final String titulo;
  final Widget filho;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: AppColors.superficie,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: AppColors.borda),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                width: 26,
                height: 26,
                decoration: const BoxDecoration(
                  color: Color(0xFF365329),
                  shape: BoxShape.circle,
                ),
                alignment: Alignment.center,
                child: Text(
                  numero,
                  style: AppText.s(
                    13,
                    peso: FontWeight.w700,
                    cor: Colors.white,
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  titulo,
                  style: AppText.s(16, peso: FontWeight.w700),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          filho,
        ],
      ),
    );
  }
}

class _ChipOpcao extends StatelessWidget {
  const _ChipOpcao({
    required this.rotulo,
    this.icone,
    required this.selecionado,
    required this.aoTocar,
  });

  final String rotulo;
  final IconData? icone;
  final bool selecionado;
  final VoidCallback aoTocar;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: selecionado ? const Color(0xFF365329) : AppColors.fundo,
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        onTap: aoTocar,
        borderRadius: BorderRadius.circular(12),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color:
                  selecionado ? const Color(0xFF365329) : AppColors.borda,
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (icone != null) ...[
                Icon(
                  icone,
                  size: 16,
                  color: selecionado
                      ? const Color(0xFFCDE59A)
                      : AppColors.primariaForte,
                ),
                const SizedBox(width: 6),
              ],
              Text(
                rotulo,
                style: AppText.s(
                  13,
                  peso: selecionado ? FontWeight.w700 : FontWeight.w600,
                  cor: selecionado ? Colors.white : AppColors.texto,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _LinhaResumo extends StatelessWidget {
  const _LinhaResumo({
    required this.rotulo,
    required this.valor,
    this.destaque = false,
    this.riscado = false,
    this.apagado = false,
  });

  final String rotulo;
  final String valor;
  final bool destaque;
  final bool riscado;

  /// Valor ainda não escolhido (texto mais claro).
  final bool apagado;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: 120,
          child: Text(
            rotulo,
            style: AppText.s(
              13,
              altura: 20,
              peso: destaque ? FontWeight.w700 : FontWeight.w500,
              cor: AppColors.textoSuave,
            ),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Text(
            valor,
            textAlign: TextAlign.right,
            style: AppText.s(
              destaque ? 15 : 14,
              altura: 20,
              peso: apagado ? FontWeight.w500 : FontWeight.w700,
              cor: apagado
                  ? AppColors.placeholder
                  : destaque
                      ? AppColors.primariaEscura
                      : AppColors.texto,
              decoracao: riscado ? TextDecoration.lineThrough : null,
            ),
          ),
        ),
      ],
    );
  }
}
