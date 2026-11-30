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
/// Reutiliza o catálogo, durações, combo de Auriculoterapia e consulta real de
/// disponibilidade dos terapeutas (`agendaTerapeutas`), sem permitir escolher
/// outro paciente (sempre associa ao cliente autenticado) e permitindo aplicar
/// recompensa gratuita do Clube Rokuzen (valor final R$ 0,00).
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
  });

  final ClientePerfil perfil;
  final ResumoFidelidadeCliente? fidelidade;
  final String? servicoPreSelecionado;
  final bool usarRecompensaInicial;
  final VoidCallback aoAgendamentoConfirmado;
  final ValueChanged<ClientePerfil> aoAtualizarPerfil;
  final VoidCallback aoSair;

  @override
  State<AbaAgendarCliente> createState() => _AbaAgendarClienteState();
}

class _AbaAgendarClienteState extends State<AbaAgendarCliente> {
  final _api = ClienteApiService();

  List<UnidadeAdmin> _unidades = const [];
  UnidadeAdmin? _unidade;

  List<ServicoAdmin> _servicos = const [];
  ServicoAdmin? _servico;
  OpcaoServico? _opcao;
  bool _comCombo = false;

  late DateTime _data = soData(agora());

  List<AgendaTerapeuta>? _agenda;
  bool _carregandoAgenda = false;
  AgendaTerapeuta? _terapeuta;
  int? _horario;

  bool _usarRecompensa = false;
  bool _salvando = false;
  String? _erro;
  String? _mensagemSucesso;

  @override
  void initState() {
    super.initState();
    _usarRecompensa = widget.usarRecompensaInicial &&
        (widget.fidelidade?.podeResgatar ?? false);
    _carregarCatalogo();
  }

  @override
  void didUpdateWidget(covariant AbaAgendarCliente oldWidget) {
    super.didUpdateWidget(oldWidget);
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

  void _aplicarServicoPreSelecionado(String nomeOuId) {
    final alvo = nomeOuId.toLowerCase();
    for (final s in _servicos) {
      if (s.id.toLowerCase() == alvo ||
          alvo.contains(s.nome.toLowerCase()) ||
          s.nome.toLowerCase().contains(alvo)) {
        setState(() {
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

  Future<void> _buscarHorarios() async {
    final u = _unidade;
    final d = _duracaoTotal;
    if (u == null || d == null) return;

    setState(() {
      _carregandoAgenda = true;
      _terapeuta = null;
      _horario = null;
      _erro = null;
    });

    try {
      final lista = await _api.agendaTerapeutas(
        unidadeId: u.id,
        dia: _data,
        duracao: d,
        agora: agora(),
      );
      if (!mounted) return;
      AgendaTerapeuta? primeiroLivre;
      int? primeiroHorario;
      for (final t in lista) {
        final livres = t.horarios.where((h) => h.$2).toList();
        if (livres.isNotEmpty) {
          primeiroLivre = t;
          primeiroHorario = livres.first.$1;
          break;
        }
      }
      setState(() {
        _agenda = lista;
        _terapeuta = primeiroLivre;
        _horario = primeiroHorario;
        _carregandoAgenda = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _agenda = const [];
        _carregandoAgenda = false;
        _erro = 'Não foi possível consultar os horários disponíveis. $e';
      });
    }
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
    setState(() {
      _data = soData(escolhida);
      _mensagemSucesso = null;
    });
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
        _erro = 'Selecione unidade, serviço, data, terapeuta e horário livre.';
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
      _mensagemSucesso = null;
    });

    try {
      await _api.agendar(
        unidadeId: u.id,
        servicoId: s.id,
        duracao: o.duracao,
        comCombo: _comCombo,
        terapeutaId: t.id,
        inicio: inicio,
        agora: agora(),
        usarRecompensa: _usarRecompensa,
      );
      if (!mounted) return;
      setState(() {
        _salvando = false;
        _usarRecompensa = false;
        _mensagemSucesso =
            'Sessão agendada com sucesso para ${dataCurta(inicio)} às ${hora(inicio)} na unidade ${u.nome}!';
      });
      widget.aoAgendamentoConfirmado();
      _buscarHorarios();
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
    final podeResgatar = widget.fidelidade?.podeResgatar ?? false;
    final duracao = _duracaoTotal ?? 0;

    return Scaffold(
      backgroundColor: AppColors.fundo,
      body: SafeArea(
        bottom: false,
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
                                    'AGENDAMENTO ONLINE',
                                    style: AppText.sobretitulo(),
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    'Agendar Sessão',
                                    style: AppText.tituloTela(),
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    'Escolha a unidade, terapia e horário com disponibilidade em tempo real.',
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
                        const SizedBox(height: 20),

                        if (_mensagemSucesso != null) ...[
                          Container(
                            padding: const EdgeInsets.all(16),
                            decoration: BoxDecoration(
                              color: AppColors.primariaSuave,
                              borderRadius: BorderRadius.circular(16),
                              border: Border.all(color: AppColors.primaria),
                            ),
                            child: Row(
                              children: [
                                const Icon(
                                  Icons.check_circle_rounded,
                                  color: AppColors.primariaEscura,
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Text(
                                    _mensagemSucesso!,
                                    style: AppText.s(
                                      14,
                                      peso: FontWeight.w700,
                                      cor: AppColors.primariaEscura,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 16),
                        ],

                        if (_erro != null) ...[
                          Container(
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
                                    _erro!,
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
                                    setState(() {
                                      _unidade = u;
                                      _mensagemSucesso = null;
                                    });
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
                          filho: Column(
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
                                          _opcao = s.opcoes.isNotEmpty
                                              ? s.opcoes.first
                                              : null;
                                          _comCombo = false;
                                          _mensagemSucesso = null;
                                        });
                                        _buscarHorarios();
                                      },
                                    ),
                                ],
                              ),
                              if (_servico != null) ...[
                                const SizedBox(height: 14),
                                Text(
                                  'Duração e investimento:',
                                  style: AppText.s(
                                    13,
                                    peso: FontWeight.w600,
                                    cor: AppColors.textoSuave,
                                  ),
                                ),
                                const SizedBox(height: 8),
                                Wrap(
                                  spacing: 10,
                                  runSpacing: 10,
                                  children: [
                                    for (final o in _servico!.opcoes)
                                      _ChipOpcao(
                                        rotulo:
                                            '${o.duracao} min · R\$ ${(o.preco ?? 0).toStringAsFixed(0)}',
                                        selecionado:
                                            _opcao?.duracao == o.duracao,
                                        aoTocar: () {
                                          setState(() => _opcao = o);
                                          _buscarHorarios();
                                        },
                                      ),
                                  ],
                                ),
                                if (_servico!.combo != null) ...[
                                  const SizedBox(height: 14),
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 14,
                                      vertical: 10,
                                    ),
                                    decoration: BoxDecoration(
                                      color: AppColors.primariaSuave
                                          .withValues(alpha: 0.6),
                                      borderRadius: BorderRadius.circular(14),
                                      border: Border.all(
                                        color: _comCombo
                                            ? AppColors.primariaForte
                                            : AppColors.borda,
                                      ),
                                    ),
                                    child: Row(
                                      children: [
                                        const Icon(
                                          Icons.add_circle_outline_rounded,
                                          color: AppColors.primariaForte,
                                          size: 20,
                                        ),
                                        const SizedBox(width: 10),
                                        Expanded(
                                          child: Column(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            children: [
                                              Text(
                                                'Adicionar Combo Auriculoterapia (+${_servico!.combo!.duracao} min)',
                                                style: AppText.s(
                                                  13,
                                                  peso: FontWeight.w700,
                                                ),
                                              ),
                                              Text(
                                                '+ R\$ ${(_servico!.combo!.preco ?? 50).toStringAsFixed(2).replaceAll('.', ',')}',
                                                style: AppText.s(
                                                  12,
                                                  cor: AppColors.primariaEscura,
                                                ),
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
                          ),
                        ),
                        const SizedBox(height: 16),

                        // ETAPA 3 — DATA
                        _SecaoEtapa(
                          numero: '3',
                          titulo: 'Data da sessão',
                          filho: Column(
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
                                        final d = somarDias(soData(agora()), i);
                                        final sel = mesmoDia(d, _data);
                                        final rotulo = i == 0
                                            ? 'Hoje (${doisDigitos(d.day)}/${doisDigitos(d.month)})'
                                            : i == 1
                                                ? 'Amanhã (${doisDigitos(d.day)}/${doisDigitos(d.month)})'
                                                : '${diaSemanaCurto(d)} (${doisDigitos(d.day)}/${doisDigitos(d.month)})';
                                        return _ChipOpcao(
                                          rotulo: rotulo,
                                          selecionado: sel,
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
                          ),
                        ),
                        const SizedBox(height: 16),

                        // ETAPA 4 — TERAPEUTA E HORÁRIO
                        _SecaoEtapa(
                          numero: '4',
                          titulo: 'Terapeuta e horário disponível',
                          filho: _carregandoAgenda
                              ? const Padding(
                                  padding: EdgeInsets.symmetric(vertical: 20),
                                  child: Center(
                                    child: CircularProgressIndicator(),
                                  ),
                                )
                              : _construirListaTerapeutas(),
                        ),
                        const SizedBox(height: 16),

                        // ETAPA 5 — REVISÃO E RECOMPENSA DE FIDELIDADE
                        _SecaoEtapa(
                          numero: '5',
                          titulo: 'Revisão e Clube Rokuzen',
                          filho: Column(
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
                                      const Icon(
                                        Icons.card_giftcard_rounded,
                                        color: Color(0xFFCDE59A),
                                        size: 24,
                                      ),
                                      const SizedBox(width: 12),
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Text(
                                              'Usar recompensa Clube Rokuzen (8 selos)',
                                              style: AppText.s(
                                                14,
                                                peso: FontWeight.w700,
                                                cor: Colors.white,
                                              ),
                                            ),
                                            const SizedBox(height: 2),
                                            Text(
                                              'Você possui ${widget.fidelidade!.recompensasDisponiveis} sessão gratuita disponível.',
                                              style: AppText.s(
                                                12,
                                                cor: const Color(0xFFCDE59A),
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                      Switch(
                                        value: _usarRecompensa,
                                        activeThumbColor: Colors.white,
                                        activeTrackColor: AppColors.primaria,
                                        onChanged: (v) =>
                                            setState(() => _usarRecompensa = v),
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
                                    _LinhaResumo(
                                      rotulo: 'Cliente',
                                      valor: widget.perfil.nome,
                                    ),
                                    const Divider(
                                      height: 18,
                                      color: AppColors.divisor,
                                    ),
                                    _LinhaResumo(
                                      rotulo: 'Unidade',
                                      valor: _unidade?.nome ?? '—',
                                    ),
                                    const Divider(
                                      height: 18,
                                      color: AppColors.divisor,
                                    ),
                                    _LinhaResumo(
                                      rotulo: 'Serviço',
                                      valor: _servico == null
                                          ? '—'
                                          : '${_servico!.nome}${_comCombo ? " + Auriculoterapia" : ""} (${duracaoTexto(duracao)})',
                                    ),
                                    const Divider(
                                      height: 18,
                                      color: AppColors.divisor,
                                    ),
                                    _LinhaResumo(
                                      rotulo: 'Data e horário',
                                      valor: _horario == null
                                          ? 'Selecione um horário'
                                          : '${dataCurta(_data)} · ${horaDeMinutos(_horario!)}',
                                    ),
                                    const Divider(
                                      height: 18,
                                      color: AppColors.divisor,
                                    ),
                                    _LinhaResumo(
                                      rotulo: 'Terapeuta',
                                      valor: _terapeuta?.nome ?? '—',
                                    ),
                                    const Divider(
                                      height: 18,
                                      color: AppColors.divisor,
                                    ),
                                    if (_usarRecompensa) ...[
                                      _LinhaResumo(
                                        rotulo: 'Valor tabela',
                                        valor:
                                            'R\$ ${_precoOriginal.toStringAsFixed(2).replaceAll('.', ',')}',
                                        riscado: true,
                                      ),
                                      const SizedBox(height: 6),
                                    ],
                                    _LinhaResumo(
                                      rotulo: 'Valor final',
                                      valor:
                                          'R\$ ${_precoFinal.toStringAsFixed(2).replaceAll('.', ',')}${_usarRecompensa ? " (Gratuito · 8 selos)" : ""}',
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
                                        ? 'Confirmar agendamento gratuito (R\$ 0,00)'
                                        : 'Confirmar agendamento'),
                                icone: Icons.check_circle_outline_rounded,
                                carregando: _salvando,
                                aoPressionar: (_terapeuta != null && _horario != null) ? _confirmarAgendamento : null,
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
          ],
        ),
      ),
    );
  }

  Widget _construirListaTerapeutas() {
    final agenda = _agenda ?? const [];
    if (agenda.isEmpty) {
      return Text(
        'Nenhum terapeuta encontrado para esta unidade na data escolhida.',
        style: AppText.s(13, cor: AppColors.textoSuave),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final t in agenda) ...[
          Container(
            margin: const EdgeInsets.only(bottom: 12),
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: AppColors.fundo,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                color: _terapeuta?.id == t.id
                    ? AppColors.primariaForte
                    : AppColors.borda,
                width: _terapeuta?.id == t.id ? 1.5 : 1,
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    AvatarIniciais(
                      iniciais: iniciais(t.nome),
                      tamanho: 36,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            t.nome,
                            style: AppText.s(15, peso: FontWeight.w700),
                          ),
                          if (t.inicio != null && t.fim != null)
                            Text(
                              'Expediente ${horaDeMinutos(t.inicio!)} – ${horaDeMinutos(t.fim!)}',
                              style: AppText.s(12, cor: AppColors.textoSuave),
                            ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                if (t.horarios.where((h) => h.$2).isEmpty)
                  Text(
                    t.motivo ?? 'Sem horários livres nesta data.',
                    style: AppText.s(12, cor: AppColors.textoSuave),
                  )
                else
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final (min, livre) in t.horarios)
                        if (livre)
                          _ChipOpcao(
                            rotulo: horaDeMinutos(min),
                            selecionado:
                                _terapeuta?.id == t.id && _horario == min,
                            aoTocar: () {
                              setState(() {
                                _terapeuta = t;
                                _horario = min;
                                _erro = null;
                              });
                            },
                          ),
                    ],
                  ),
              ],
            ),
          ),
        ],
      ],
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
  });

  final String rotulo;
  final String valor;
  final bool destaque;
  final bool riscado;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Text(
          rotulo,
          style: AppText.s(
            13,
            peso: destaque ? FontWeight.w700 : FontWeight.w500,
            cor: AppColors.textoSuave,
          ),
        ),
        const Spacer(),
        Flexible(
          child: Text(
            valor,
            textAlign: TextAlign.right,
            style: AppText.s(
              destaque ? 15 : 14,
              peso: FontWeight.w700,
              cor: destaque ? AppColors.primariaEscura : AppColors.texto,
              decoracao: riscado ? TextDecoration.lineThrough : null,
            ),
          ),
        ),
      ],
    );
  }
}
