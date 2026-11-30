import '../core/app_config.dart';
import '../core/formatadores.dart';
import 'models/modelos.dart';
import 'repositorio.dart';

/// Dados fictícios de demonstração offline (100% em memória), sincronizados
/// com a data e horário da apresentação (`AppConfig.agoraDemonstracao`).
///
/// Contempla o cenário completo dos 3 perfis:
/// - **Cliente**: Mariana Costa (`DEMOCLI01`) com 7 sessões pagas concluídas
///   e uma 8ª sessão no dia da apresentação pronta para finalizar (fidelidade 7/8 -> 8/8).
/// - **Terapeuta**: `Terapeuta Teste Maua` (`MAUATESTE`) com agenda diária rica
///   (concluídos, em andamento, confirmados, cancelado), agenda semanal preenchida,
///   7 pacientes com histórico e disponibilidades particulares.
/// - **Administrador**: sessões e terapeutas distribuídos em múltiplas unidades
///   (Golden Square, Grand Plaza, Mooca Plaza, West Plaza).
class RepositorioDemonstracao extends RokuzenRepository {
  RepositorioDemonstracao() {
    _reconstruirCenario();
  }

  final List<Paciente> _pacientes = [];
  final List<Atendimento> _atendimentos = [];
  final List<Disponibilidade> _disponibilidades = [];
  final Set<String> _atendimentosGratuitos = {};
  final List<({int id, String atendimentoId, String tipo, int selos, String descricao, DateTime data})>
      _movimentosRecompensa = [];
  int _ultimoId = 1000;

  List<Atendimento> get todosAtendimentos => List.unmodifiable(_atendimentos);
  List<Paciente> get todosPacientes => List.unmodifiable(_pacientes);
  bool ehAtendimentoGratuito(String atendimentoId) =>
      _atendimentosGratuitos.contains(atendimentoId);
  List<({int id, String atendimentoId, String tipo, int selos, String descricao, DateTime data})>
      get movimentosRecompensa => List.unmodifiable(_movimentosRecompensa);

  void registrarAtendimentoDemonstracao(
    Atendimento novo, {
    bool gratuito = false,
  }) {
    _atendimentos.add(novo);
    if (gratuito) {
      _atendimentosGratuitos.add(novo.id);
      _movimentosRecompensa.add((
        id: novoId(),
        atendimentoId: novo.id,
        tipo: 'resgate',
        selos: -8,
        descricao: 'Resgate de sessão gratuita · ${novo.servico.nome}',
        data: agora(),
      ));
    }
    notifyListeners();
  }

  void cancelarAtendimentoDemonstracao(String atendimentoId) {
    final i = _atendimentos.indexWhere((a) => a.id == atendimentoId);
    if (i < 0) return;
    final atual = _atendimentos[i];
    _atendimentos[i] = atual.comStatus(StatusAtendimento.cancelado);
    final teveResgate = _movimentosRecompensa
        .any((m) => m.atendimentoId == atendimentoId && m.tipo == 'resgate');
    final jaEstornou = _movimentosRecompensa
        .any((m) => m.atendimentoId == atendimentoId && m.tipo == 'estorno');
    if (teveResgate && !jaEstornou) {
      _movimentosRecompensa.add((
        id: novoId(),
        atendimentoId: atendimentoId,
        tipo: 'estorno',
        selos: 8,
        descricao: 'Estorno de 8 selos (cancelamento · ${atual.servico.nome})',
        data: agora(),
      ));
    }
    notifyListeners();
  }

  Terapeuta _terapeuta = const Terapeuta(
    id: 'MAUATESTE',
    nome: 'Terapeuta Teste Maua',
    unidade: Unidades.goldenSquare,
    inicioTurno: 8 * 60,
    fimTurno: 18 * 60,
  );

  void _reconstruirCenario() {
    _pacientes
      ..clear()
      ..addAll(_pacientesIniciais());
    _atendimentos
      ..clear()
      ..addAll(_atendimentosIniciais());
    _disponibilidades
      ..clear()
      ..addAll(_disponibilidadesIniciais());
  }

  @override
  Terapeuta? get terapeutaAtual => _terapeuta;

  @override
  void definirTerapeutaLogado(Terapeuta terapeuta) {
    _terapeuta = terapeuta;
    notifyListeners();
  }

  Future<void> _atraso() => Future.delayed(AppConfig.atrasoSimulado);

  // ---------------------------------------------------------------- leitura

  @override
  Future<Terapeuta> buscarTerapeuta() async => _terapeuta;

  @override
  Future<List<Atendimento>> buscarAtendimentos(
    DateTime inicio,
    DateTime fim,
  ) async {
    await _atraso();
    return _ordenados(_atendimentos.where(
      (a) => !a.inicio.isBefore(inicio) && a.inicio.isBefore(fim),
    ));
  }

  @override
  Future<Atendimento?> buscarProximoAtendimento(DateTime aPartirDe) async {
    final futuros = _ordenados(_atendimentos.where(
      (a) => a.status.emAberto && !a.inicio.isBefore(aPartirDe),
    ));
    return futuros.isEmpty ? null : futuros.first;
  }

  @override
  Future<List<PacienteResumo>> buscarPacientes(DateTime agora) async {
    await _atraso();
    final hoje = soData(agora);
    return _pacientes.map((p) {
      final doPaciente = _atendimentos.where((a) => a.pacienteId == p.id);
      DateTime? ultima;
      for (final a in doPaciente) {
        if (a.status == StatusAtendimento.concluido &&
            (ultima == null || a.inicio.isAfter(ultima))) {
          ultima = a.inicio;
        }
      }
      final hojeEmAberto = _ordenados(doPaciente.where(
        (a) => mesmoDia(a.inicio, hoje) && a.status.emAberto,
      ));
      return PacienteResumo(
        paciente: p,
        ultimaSessao: ultima,
        atendimentoHoje: hojeEmAberto.isEmpty ? null : hojeEmAberto.first,
      );
    }).toList();
  }

  @override
  Future<Paciente?> buscarPaciente(String id) async {
    for (final p in _pacientes) {
      if (p.id == id) return p;
    }
    return null;
  }

  @override
  Future<List<Atendimento>> buscarAtendimentosDoPaciente(
    String pacienteId,
  ) async {
    await _atraso();
    return _ordenados(_atendimentos.where((a) => a.pacienteId == pacienteId))
        .reversed
        .toList();
  }

  @override
  Future<List<Disponibilidade>> buscarDisponibilidades() async {
    await _atraso();
    return List.of(_disponibilidades);
  }

  final Map<(int, int), EscalaMensal> _escalasMensais = {};

  @override
  Future<({EscalaMensal? definida, EscalaMensal? sugestao})> buscarEscalaMensal(
      int ano, int mes) async {
    final anterior = DateTime(ano, mes - 1, 1);
    final base = _escalasMensais[(anterior.year, anterior.month)];
    return (
      definida: _escalasMensais[(ano, mes)],
      sugestao: base == null
          ? null
          : EscalaMensal(
              ano: ano,
              mes: mes,
              turno: base.turno,
              diasSemana: base.diasSemana,
              dias: EscalaMensal.diasDaSemana(ano, mes, base.diasSemana),
            ),
    );
  }

  // ------------------------------------------- ações locais (só em memória)

  @override
  Future<EscalaMensal> salvarEscalaMensal(EscalaMensal escala) async {
    _escalasMensais[(escala.ano, escala.mes)] = escala;
    final turnos = Map.of(_terapeuta.escala);
    final folgas = Set.of(_terapeuta.folgas);
    for (var d = 1; d <= escala.diasNoMes; d++) {
      final dia = DateTime(escala.ano, escala.mes, d);
      final turno = escala.turnoDoDia(d);
      if (turno == null) {
        folgas.add(dia);
        turnos.remove(dia);
      } else {
        folgas.remove(dia);
        turnos[dia] = turno;
      }
    }
    _terapeuta = _terapeuta.comEscala(turnos, folgas);
    notifyListeners();
    return escala;
  }

  @override
  int novoId() => ++_ultimoId;

  @override
  Future<void> alterarStatus(
    String atendimentoId,
    StatusAtendimento status,
  ) async {
    final i = _atendimentos.indexWhere((a) => a.id == atendimentoId);
    if (i < 0) return;
    _atendimentos[i] = _atendimentos[i].comStatus(status);
    notifyListeners();
  }

  @override
  Future<Paciente> cadastrarPaciente({
    required String nome,
    required String telefone,
    String? email,
    DateTime? nascimento,
  }) async {
    final paciente = Paciente(
      id: 'local-${novoId()}',
      nome: nome,
      telefone: telefone,
      email: email,
      nascimento: nascimento,
      novo: true,
    );
    _pacientes.insert(0, paciente);
    notifyListeners();
    return paciente;
  }

  @override
  Future<Paciente> editarPaciente(Paciente paciente) async {
    final i = _pacientes.indexWhere((p) => p.id == paciente.id);
    if (i >= 0) _pacientes[i] = paciente;
    for (var k = 0; k < _atendimentos.length; k++) {
      final a = _atendimentos[k];
      if (a.pacienteId == paciente.id) {
        _atendimentos[k] = Atendimento(
          id: a.id,
          pacienteId: a.pacienteId,
          pacienteNome: paciente.nome,
          inicio: a.inicio,
          servico: a.servico,
          duracao: a.duracao,
          adicionalAuriculo: a.adicionalAuriculo,
          unidade: a.unidade,
          sala: a.sala,
          status: a.status,
          iniciadoEm: a.iniciadoEm,
        );
      }
    }
    notifyListeners();
    return paciente;
  }

  @override
  Future<void> adicionarDisponibilidades(List<Disponibilidade> novas) async {
    _disponibilidades.addAll(novas);
    notifyListeners();
  }

  @override
  Future<void> atualizarDisponibilidade(Disponibilidade d) async {
    final i = _disponibilidades.indexWhere((x) => x.id == d.id);
    if (i >= 0) {
      _disponibilidades[i] = d;
    } else {
      _disponibilidades.add(d);
    }
    notifyListeners();
  }

  @override
  Future<void> removerDisponibilidade(int id) async {
    _disponibilidades.removeWhere((x) => x.id == id);
    notifyListeners();
  }

  @override
  Future<void> restaurarDisponibilidade(Disponibilidade d) async {
    if (!_disponibilidades.any((x) => x.id == d.id)) _disponibilidades.add(d);
    notifyListeners();
  }

  List<Atendimento> _ordenados(Iterable<Atendimento> lista) =>
      lista.toList()..sort((a, b) => a.inicio.compareTo(b.inicio));

  // ------------------------------------------------------- dados de exemplo

  static List<Paciente> _pacientesIniciais() => [
        // Paciente principal do Perfil Cliente (7 sessões pagas concluídas + 8ª pronta para finalizar)
        Paciente(
          id: 'DEMOCLI01',
          nome: 'Mariana Costa',
          telefone: '(11) 98765-4321',
          email: 'mariana.costa@email.com',
          nascimento: DateTime(1992, 5, 14),
        ),
        Paciente(
          id: 'DEMOCLI02',
          nome: 'Carlos Eduardo Silva',
          telefone: '(11) 97654-3210',
          email: 'carlos.silva@email.com',
          nascimento: DateTime(1986, 9, 22),
        ),
        Paciente(
          id: 'DEMOCLI03',
          nome: 'Fernanda Oliveira',
          telefone: '(11) 96543-2109',
          email: 'fernanda.oli@email.com',
          nascimento: DateTime(1995, 2, 18),
        ),
        Paciente(
          id: 'DEMOCLI04',
          nome: 'Roberto Almeida',
          telefone: '(11) 95432-1098',
          email: 'roberto.almeida@email.com',
          nascimento: DateTime(1981, 11, 3),
        ),
        Paciente(
          id: 'DEMOCLI05',
          nome: 'Juliana Mendes',
          telefone: '(11) 94321-0987',
          email: 'juliana.mendes@email.com',
          nascimento: DateTime(1998, 7, 29),
        ),
        Paciente(
          id: 'DEMOCLI06',
          nome: 'Lucas Ferreira',
          telefone: '(11) 93210-9876',
          email: 'lucas.ferreira@email.com',
          nascimento: DateTime(1990, 3, 10),
        ),
        Paciente(
          id: 'DEMOCLI07',
          nome: 'Patrícia Santos',
          telefone: '(11) 92109-8765',
          email: 'patricia.santos@email.com',
          nascimento: DateTime(1988, 12, 5),
        ),
        // Pacientes do cenário dos testes legados (protótipo original de 02/10/2026)
        const Paciente(
          id: '1',
          nome: 'Ana Paula Martins',
          telefone: '(11) 99999-1234',
          email: 'ana@email.com',
        ),
        const Paciente(
          id: '2',
          nome: 'Ricardo Mendes',
          telefone: '(11) 98765-4321',
        ),
        const Paciente(
          id: '3',
          nome: 'Juliana Costa',
          telefone: '(11) 97654-3210',
        ),
        const Paciente(
          id: '4',
          nome: 'Carlos Eduardo Rocha',
          telefone: '(11) 98888-4321',
        ),
        const Paciente(
          id: '12',
          nome: 'Marcos Vinícius',
          telefone: '(11) 98123-0606',
        ),
      ];

  static List<Atendimento> _atendimentosIniciais() {
    final momento = agora();
    final diaRef = DateTime(momento.year, momento.month, momento.day);
    final segSemana = diaRef.subtract(Duration(days: diaRef.weekday - 1));
    final nomes = {for (final p in _pacientesIniciais()) p.id: p.nome};

    DateTime dt(DateTime d, int h, int m) =>
        DateTime(d.year, d.month, d.day, h, m);

    Atendimento criar({
      required String id,
      required String pacienteId,
      required DateTime inicio,
      required Servico servico,
      required int duracao,
      required String sala,
      String unidade = Unidades.goldenSquare,
      int adicional = 0,
      StatusAtendimento status = StatusAtendimento.concluido,
      DateTime? iniciadoEm,
    }) {
      return Atendimento(
        id: id,
        pacienteId: pacienteId,
        pacienteNome: nomes[pacienteId] ?? 'Paciente',
        inicio: inicio,
        servico: servico,
        duracao: duracao,
        adicionalAuriculo: adicional,
        unidade: unidade,
        sala: sala,
        status: status,
        iniciadoEm: iniciadoEm,
      );
    }

    final inicioOitavaMariana = DateTime(
      diaRef.year,
      diaRef.month,
      diaRef.day,
      momento.hour,
      momento.minute,
    );
    final iniciadoEmMariana =
        inicioOitavaMariana.subtract(const Duration(minutes: 15));

    return [
      // =====================================================================
      // HISTÓRICO DE FIDELIDADE DA MARIANA COSTA (DEMOCLI01):
      // 7 sessões pagas concluídas + 8ª sessão EM ANDAMENTO às 09:00 de 01/12/2026
      // =====================================================================
      criar(
        id: 'DEMOATD_MC01',
        pacienteId: 'DEMOCLI01',
        inicio: dt(diaRef.subtract(const Duration(days: 42)), 10, 0),
        servico: Servico.quickMassage,
        duracao: 30,
        sala: 'Cadeira 1',
      ),
      criar(
        id: 'DEMOATD_MC02',
        pacienteId: 'DEMOCLI01',
        inicio: dt(diaRef.subtract(const Duration(days: 35)), 11, 0),
        servico: Servico.maca,
        duracao: 60,
        sala: 'Maca 1',
      ),
      criar(
        id: 'DEMOATD_MC03',
        pacienteId: 'DEMOCLI01',
        inicio: dt(diaRef.subtract(const Duration(days: 28)), 15, 0),
        servico: Servico.reflexologiaPodal,
        duracao: 40,
        adicional: 10,
        unidade: Unidades.grandPlaza,
        sala: 'Poltrona 2',
      ),
      criar(
        id: 'DEMOATD_MC04',
        pacienteId: 'DEMOCLI01',
        inicio: dt(diaRef.subtract(const Duration(days: 21)), 14, 0),
        servico: Servico.maca,
        duracao: 45,
        sala: 'Maca 2',
      ),
      criar(
        id: 'DEMOATD_MC05',
        pacienteId: 'DEMOCLI01',
        inicio: dt(diaRef.subtract(const Duration(days: 14)), 10, 30),
        servico: Servico.quickMassage,
        duracao: 30,
        sala: 'Cadeira 2',
      ),
      criar(
        id: 'DEMOATD_MC06',
        pacienteId: 'DEMOCLI01',
        inicio: dt(diaRef.subtract(const Duration(days: 7)), 16, 0),
        servico: Servico.reflexologiaPodal,
        duracao: 40,
        unidade: Unidades.moocaPlaza,
        sala: 'Poltrona 1',
      ),
      // 7ª sessão concluída da Mariana Costa (3 dias antes da apresentação)
      criar(
        id: 'DEMOATD_MC07',
        pacienteId: 'DEMOCLI01',
        inicio: dt(diaRef.subtract(const Duration(days: 3)), 11, 0),
        servico: Servico.quickMassage,
        duracao: 30,
        sala: 'Cadeira 2',
        status: StatusAtendimento.concluido,
      ),
      // 8ª sessão da Mariana Costa EM ANDAMENTO às 09:00 de 01/12/2026
      // (pronta para finalizar ao vivo e conquistar o 8º selo!)
      criar(
        id: 'DEMOATD_MC08',
        pacienteId: 'DEMOCLI01',
        inicio: inicioOitavaMariana,
        servico: Servico.reflexologiaPodal,
        duracao: 40,
        adicional: 10,
        sala: 'Poltrona 2',
        status: StatusAtendimento.andamento,
        iniciadoEm: iniciadoEmMariana,
      ),

      // =====================================================================
      // HISTÓRICOS ANTERIORES DOS DEMAIS PACIENTES
      // =====================================================================
      criar(
        id: 'DEMOATD_H01',
        pacienteId: 'DEMOCLI02',
        inicio: dt(diaRef.subtract(const Duration(days: 12)), 11, 0),
        servico: Servico.maca,
        duracao: 45,
        sala: 'Maca 1',
      ),
      criar(
        id: 'DEMOATD_H02',
        pacienteId: 'DEMOCLI03',
        inicio: dt(diaRef.subtract(const Duration(days: 10)), 14, 0),
        servico: Servico.reflexologiaPodal,
        duracao: 40,
        sala: 'Poltrona 2',
      ),
      criar(
        id: 'DEMOATD_H03',
        pacienteId: 'DEMOCLI04',
        inicio: dt(diaRef.subtract(const Duration(days: 6)), 15, 0),
        servico: Servico.maca,
        duracao: 60,
        sala: 'Maca 2',
      ),

      // =====================================================================
      // AGENDA DO DIA DA APRESENTAÇÃO (01/12/2026) — SEM CONFLITOS DE HORÁRIO
      // =====================================================================
      criar(
        id: 'DEMOATD_D01',
        pacienteId: 'DEMOCLI02',
        inicio: dt(diaRef, 8, 0),
        servico: Servico.quickMassage,
        duracao: 30,
        sala: 'Cadeira 1',
        status: StatusAtendimento.concluido,
      ),
      criar(
        id: 'DEMOATD_D02',
        pacienteId: 'DEMOCLI03',
        inicio: dt(diaRef, 10, 15),
        servico: Servico.maca,
        duracao: 45,
        sala: 'Maca 1',
        status: StatusAtendimento.confirmado,
      ),
      criar(
        id: 'DEMOATD_D03',
        pacienteId: 'DEMOCLI04',
        inicio: dt(diaRef, 11, 30),
        servico: Servico.maca,
        duracao: 60,
        sala: 'Maca 2',
        status: StatusAtendimento.confirmado,
      ),
      criar(
        id: 'DEMOATD_D04',
        pacienteId: 'DEMOCLI05',
        inicio: dt(diaRef, 14, 0),
        servico: Servico.reflexologiaPodal,
        duracao: 40,
        sala: 'Poltrona 1',
        status: StatusAtendimento.confirmado,
      ),
      criar(
        id: 'DEMOATD_D05',
        pacienteId: 'DEMOCLI06',
        inicio: dt(diaRef, 15, 30),
        servico: Servico.maca,
        duracao: 60,
        sala: 'Maca 1',
        status: StatusAtendimento.confirmado,
      ),
      criar(
        id: 'DEMOATD_D06',
        pacienteId: 'DEMOCLI07',
        inicio: dt(diaRef, 17, 0),
        servico: Servico.quickMassage,
        duracao: 30,
        sala: 'Cadeira 1',
        status: StatusAtendimento.cancelado,
      ),

      // =====================================================================
      // DEMAIS DIAS DA SEMANA (SEGUNDA A SÁBADO)
      // =====================================================================
      for (int offset = 0; offset < 6; offset++)
        if (!mesmoDia(segSemana.add(Duration(days: offset)), diaRef)) ...[
          criar(
            id: 'DEMOATD_W${offset}_1',
            pacienteId: 'DEMOCLI02',
            inicio: dt(segSemana.add(Duration(days: offset)), 10, 0),
            servico: Servico.quickMassage,
            duracao: 30,
            sala: 'Cadeira 1',
            status: segSemana.add(Duration(days: offset)).isBefore(diaRef)
                ? StatusAtendimento.concluido
                : StatusAtendimento.confirmado,
          ),
          criar(
            id: 'DEMOATD_W${offset}_2',
            pacienteId: 'DEMOCLI03',
            inicio: dt(segSemana.add(Duration(days: offset)), 14, 0),
            servico: Servico.maca,
            duracao: 60,
            sala: 'Maca 1',
            status: segSemana.add(Duration(days: offset)).isBefore(diaRef)
                ? StatusAtendimento.faltou
                : StatusAtendimento.confirmado,
          ),
        ],

      // =====================================================================
      // DADOS DE OUTUBRO/2026 PRESERVADOS PARA OS TESTES UNITÁRIOS (widget_test.dart)
      // =====================================================================
      criar(
        id: 'LEG_1',
        pacienteId: '1',
        inicio: DateTime(2026, 6, 12, 15, 0),
        servico: Servico.auriculoterapia,
        duracao: 10,
        sala: 'Sala 1',
      ),
      criar(
        id: 'LEG_2',
        pacienteId: '1',
        inicio: DateTime(2026, 6, 27, 13, 0),
        servico: Servico.reflexologiaPodal,
        duracao: 40,
        sala: 'Sala 2',
      ),
      criar(
        id: 'LEG_3',
        pacienteId: '1',
        inicio: DateTime(2026, 7, 10, 10, 0),
        servico: Servico.maca,
        duracao: 90,
        sala: 'Sala 3',
      ),
      criar(
        id: 'LEG_4',
        pacienteId: '1',
        inicio: DateTime(2026, 7, 24, 14, 0),
        servico: Servico.quickMassage,
        duracao: 30,
        sala: 'Cadeira 2',
      ),
      criar(
        id: 'LEG_5',
        pacienteId: '1',
        inicio: DateTime(2026, 8, 7, 11, 0),
        servico: Servico.maca,
        duracao: 60,
        sala: 'Sala 1',
      ),
      criar(
        id: 'LEG_6',
        pacienteId: '1',
        inicio: DateTime(2026, 8, 21, 15, 0),
        servico: Servico.quickMassage,
        duracao: 30,
        sala: 'Cadeira 1',
      ),
      criar(
        id: 'LEG_7',
        pacienteId: '1',
        inicio: DateTime(2026, 9, 4, 10, 0),
        servico: Servico.reflexologiaPodal,
        duracao: 30,
        adicional: 10,
        sala: 'Sala 2',
      ),
      criar(
        id: 'LEG_8',
        pacienteId: '1',
        inicio: DateTime(2026, 9, 25, 14, 0),
        servico: Servico.maca,
        duracao: 60,
        sala: 'Sala 3',
      ),
      criar(
        id: 'LEG_OCT1',
        pacienteId: '3',
        inicio: DateTime(2026, 10, 2, 10, 0),
        servico: Servico.maca,
        duracao: 60,
        sala: 'Sala 2',
      ),
      criar(
        id: 'LEG_OCT2',
        pacienteId: '4',
        inicio: DateTime(2026, 10, 2, 11, 0),
        servico: Servico.maca,
        duracao: 45,
        sala: 'Sala 1',
      ),
      criar(
        id: 'LEG_OCT3',
        pacienteId: '12',
        inicio: DateTime(2026, 10, 2, 12, 0),
        servico: Servico.quickMassage,
        duracao: 30,
        sala: 'Cadeira 1',
        status: StatusAtendimento.cancelado,
      ),
      criar(
        id: 'LEG_OCT4',
        pacienteId: '1',
        inicio: DateTime(2026, 10, 2, 14, 0),
        servico: Servico.maca,
        duracao: 60,
        sala: 'Sala 3',
        status: StatusAtendimento.confirmado,
      ),
      criar(
        id: 'LEG_OCT5',
        pacienteId: '2',
        inicio: DateTime(2026, 10, 2, 15, 0),
        servico: Servico.reflexologiaPodal,
        duracao: 30,
        adicional: 10,
        sala: 'Sala 2',
        status: StatusAtendimento.confirmado,
      ),
    ];
  }

  static List<Disponibilidade> _disponibilidadesIniciais() {
    final momento = agora();
    final diaRef = DateTime(momento.year, momento.month, momento.day);
    var id = 0;
    Disponibilidade d(DateTime data, String ini, String fim, {String? cliente}) =>
        Disponibilidade(
          id: ++id,
          data: DateTime(data.year, data.month, data.day),
          inicio: minutosDeHora(ini),
          fim: minutosDeHora(fim),
          clienteReservado: cliente,
        );
    return [
      d(diaRef, '18:30', '19:30', cliente: 'Mariana Costa'),
      d(diaRef, '19:30', '21:00'),
      d(diaRef.add(const Duration(days: 2)), '18:30', '20:30'),
      d(
        diaRef.add(const Duration(days: 4)),
        '16:30',
        '18:00',
        cliente: 'Carlos Eduardo Silva',
      ),
    ];
  }
}
