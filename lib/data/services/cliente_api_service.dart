import '../models/modelos.dart';
import '../repositorio.dart';
import '../repositorio_demonstracao.dart';
import 'admin_api_service.dart';
import 'api_cliente.dart';

// =====================================================================
// Modelos do perfil Cliente e Clube Rokuzen
// =====================================================================

class ClientePerfil {
  const ClientePerfil({
    required this.id,
    required this.nome,
    required this.telefone,
    this.login,
    this.email,
    this.nascimento,
    this.foto,
  });

  final String id;
  final String nome;
  final String telefone;
  final String? login;
  final String? email;
  final String? nascimento;
  final String? foto;

  String get primeiroNome {
    final partes = nome.trim().split(RegExp(r'\s+')).where((s) => s.isNotEmpty);
    return partes.isNotEmpty ? partes.first : 'Cliente';
  }
}

class SessaoCliente {
  const SessaoCliente({
    required this.id,
    required this.unidadeId,
    required this.unidade,
    required this.terapeutaId,
    required this.terapeuta,
    required this.servico,
    required this.duracao,
    required this.adicionalAuriculo,
    required this.inicio,
    required this.fim,
    required this.valor,
    required this.gratuita,
    required this.status,
    required this.gerouSelo,
  });

  final String id;
  final String unidadeId;
  final String unidade;
  final String terapeutaId;
  final String terapeuta;
  final String servico;
  final int duracao;
  final int adicionalAuriculo;
  final DateTime inicio;
  final DateTime fim;
  final double valor;
  final bool gratuita;
  final StatusAtendimento status;
  final bool gerouSelo;
}

class MovimentoFidelidadeCliente {
  const MovimentoFidelidadeCliente({
    required this.id,
    required this.atendimentoId,
    required this.tipo,
    required this.selos,
    required this.descricao,
    required this.data,
  });

  final int id;
  final String atendimentoId;
  /// `credito`, `resgate` ou `estorno`
  final String tipo;
  final int selos;
  final String descricao;
  final DateTime data;
}

class ResumoFidelidadeCliente {
  const ResumoFidelidadeCliente({
    required this.saldoTotal,
    required this.selosNoCartao,
    required this.selosExcedentes,
    required this.metaSelos,
    required this.faltamParaProxima,
    required this.recompensasDisponiveis,
    required this.progressoPercentual,
    required this.totalSelosConquistados,
    required this.totalRecompensasUsadas,
    required this.podeResgatar,
    required this.mensagem,
    required this.historico,
  });

  final int saldoTotal;
  final int selosNoCartao;
  final int selosExcedentes;
  final int metaSelos;
  final int faltamParaProxima;
  final int recompensasDisponiveis;
  final int progressoPercentual;
  final int totalSelosConquistados;
  final int totalRecompensasUsadas;
  final bool podeResgatar;
  final String mensagem;
  final List<MovimentoFidelidadeCliente> historico;
}

// =====================================================================
// Sessão autenticada do Cliente em memória
// =====================================================================

abstract final class SessaoClienteAtiva {
  static String? id;
  static String? login;
  static String? nome;
  static String? telefone;
  static String? email;
  static String? nascimento;
  static String? foto;

  static bool get ativa => ApiCliente.clienteToken != null && id != null;

  static void entrar({
    required String id,
    required String nome,
    required String token,
    String? login,
    String? telefone,
    String? email,
    String? nascimento,
    String? foto,
  }) {
    SessaoClienteAtiva.id = id;
    SessaoClienteAtiva.login = login;
    SessaoClienteAtiva.nome = nome;
    SessaoClienteAtiva.telefone = telefone;
    SessaoClienteAtiva.email = email;
    SessaoClienteAtiva.nascimento = nascimento;
    SessaoClienteAtiva.foto = foto;
    ApiCliente.clienteToken = token;
  }

  static void atualizarDados(ClientePerfil perfil) {
    nome = perfil.nome;
    telefone = perfil.telefone;
    email = perfil.email;
    nascimento = perfil.nascimento;
    foto = perfil.foto;
  }

  static void sair() {
    id = null;
    login = null;
    nome = null;
    telefone = null;
    email = null;
    nascimento = null;
    foto = null;
    ApiCliente.clienteToken = null;
  }
}

// =====================================================================
// Cliente HTTP das rotas /cliente/* (com integração offline compartilhada)
// =====================================================================

class ClienteApiService {
  RepositorioDemonstracao? get _demo =>
      repositorio is RepositorioDemonstracao
          ? repositorio as RepositorioDemonstracao
          : null;

  Future<ClientePerfil> buscarPerfil() async {
    final demo = _demo;
    if (demo != null) {
      final cliId = SessaoClienteAtiva.id ?? 'DEMOCLI01';
      final p = await demo.buscarPaciente(cliId);
      return ClientePerfil(
        id: cliId,
        login: SessaoClienteAtiva.login ?? 'mariana.costa',
        nome: p?.nome ?? SessaoClienteAtiva.nome ?? 'Mariana Costa',
        telefone: p?.telefone ?? SessaoClienteAtiva.telefone ?? '(11) 98765-4321',
        email: p?.email ?? SessaoClienteAtiva.email ?? 'mariana.costa@email.com',
        nascimento: '1992-05-14',
        foto: SessaoClienteAtiva.foto ?? 'avatar:lotus',
      );
    }

    final dados = await ApiCliente.get('/cliente/perfil');
    final c = dados['cliente'];
    if (c is! Map<String, dynamic>) {
      throw const ApiException('Resposta inválida do servidor.');
    }
    return _mapearPerfil(c);
  }

  Future<ClientePerfil> atualizarPerfil({
    required String nome,
    required String telefone,
    String? email,
    String? foto,
    bool atualizarFoto = false,
  }) async {
    final demo = _demo;
    if (demo != null) {
      final cliId = SessaoClienteAtiva.id ?? 'DEMOCLI01';
      final atual = await demo.buscarPaciente(cliId);
      if (atual != null) {
        await demo.editarPaciente(Paciente(
          id: atual.id,
          nome: nome.trim(),
          telefone: telefone.trim(),
          email: email?.trim(),
          nascimento: atual.nascimento,
        ));
      }
      if (atualizarFoto) {
        SessaoClienteAtiva.foto = foto;
      }
      final perfil = ClientePerfil(
        id: cliId,
        login: SessaoClienteAtiva.login ?? 'mariana.costa',
        nome: nome.trim(),
        telefone: telefone.trim(),
        email: email?.trim(),
        nascimento: '1992-05-14',
        foto: atualizarFoto ? foto : SessaoClienteAtiva.foto,
      );
      SessaoClienteAtiva.atualizarDados(perfil);
      return perfil;
    }

    final corpo = <String, Object?>{
      'nome': nome.trim(),
      'telefone': telefone.trim(),
      'email': email?.trim(),
      if (atualizarFoto) 'foto': foto,
    };
    final dados = await ApiCliente.put('/cliente/perfil', corpo);
    final c = dados['cliente'];
    if (c is! Map<String, dynamic>) {
      throw const ApiException('Resposta inválida do servidor.');
    }
    final perfil = _mapearPerfil(c);
    SessaoClienteAtiva.atualizarDados(perfil);
    return perfil;
  }

  Future<List<UnidadeAdmin>> unidades() async {
    if (_demo != null) {
      return AdminApiService().unidades();
    }
    final dados = await ApiCliente.get('/cliente/unidades');
    return [
      for (final u in _lista(dados['unidades']))
        UnidadeAdmin(id: '${u['id']}', nome: '${u['nome'] ?? 'Unidade'}'),
    ];
  }

  Future<List<ServicoAdmin>> servicos() async {
    if (_demo != null) {
      return AdminApiService().servicos();
    }
    final dados = await ApiCliente.get('/cliente/servicos');
    return [
      for (final s in _lista(dados['servicos']))
        ServicoAdmin(
          id: '${s['id']}',
          nome: '${s['nome'] ?? 'Serviço'}',
          opcoes: [
            for (final o in _lista(s['opcoes']))
              if (o['duracao'] is int)
                OpcaoServico(
                  duracao: o['duracao'] as int,
                  preco: (o['preco'] as num?)?.toDouble(),
                ),
          ],
          combo: s['combo'] is Map && (s['combo'] as Map)['duracao'] is int
              ? OpcaoServico(
                  duracao: (s['combo'] as Map)['duracao'] as int,
                  preco: ((s['combo'] as Map)['preco'] as num?)?.toDouble(),
                )
              : null,
          nomeCombo:
              s['combo'] is Map ? (s['combo'] as Map)['nome'] as String? : null,
        ),
    ];
  }

  Future<List<AgendaTerapeuta>> agendaTerapeutas({
    required String unidadeId,
    required DateTime dia,
    required int duracao,
    required DateTime agora,
  }) async {
    if (_demo != null) {
      return AdminApiService().agendaTerapeutas(
        unidadeId: unidadeId,
        dia: dia,
        duracao: duracao,
        agora: agora,
      );
    }
    final dados = await ApiCliente.get('/cliente/agenda-terapeutas', {
      'unidade': unidadeId,
      'data': _data(dia),
      'duracao': '$duracao',
      'agora': _dataHora(agora),
    });
    return [
      for (final t in _lista(dados['terapeutas']))
        AgendaTerapeuta(
          id: '${t['id']}',
          nome: '${t['nome'] ?? 'Terapeuta'}',
          inicio: t['inicio'] as int?,
          fim: t['fim'] as int?,
          motivo: t['motivo'] as String?,
          horarios: [
            for (final h in _lista(t['horarios']))
              if (h['minutos'] is int)
                (h['minutos'] as int, h['livre'] == true),
          ],
        ),
    ];
  }

  Future<List<SessaoCliente>> sessoes({required DateTime agora}) async {
    final demo = _demo;
    if (demo != null) {
      final cliId = SessaoClienteAtiva.id ?? 'DEMOCLI01';
      final atds = await demo.buscarAtendimentosDoPaciente(cliId);
      return [
        for (final a in atds)
          SessaoCliente(
            id: a.id,
            unidadeId: '1',
            unidade: a.unidade,
            terapeutaId: 'MAUATESTE',
            terapeuta: 'Terapeuta Teste Maua',
            servico: a.adicionalAuriculo > 0
                ? '${a.servico.nome} + Auriculoterapia'
                : a.servico.nome,
            duracao: a.duracaoTotal,
            adicionalAuriculo: a.adicionalAuriculo,
            inicio: a.inicio,
            fim: a.fim,
            valor: demo.ehAtendimentoGratuito(a.id)
                ? 0.0
                : _precoPadrao(a.servico, a.duracao, a.adicionalAuriculo),
            gratuita: demo.ehAtendimentoGratuito(a.id),
            status: a.status,
            gerouSelo: !demo.ehAtendimentoGratuito(a.id) &&
                a.status == StatusAtendimento.concluido,
          ),
      ];
    }

    final dados = await ApiCliente.get('/cliente/sessoes', {
      'agora': _dataHora(agora),
    });
    return [
      for (final s in _lista(dados['sessoes'])) _mapearSessao(s),
    ];
  }

  Future<ResumoFidelidadeCliente> fidelidade({required DateTime agora}) async {
    final demo = _demo;
    if (demo != null) {
      final cliId = SessaoClienteAtiva.id ?? 'DEMOCLI01';
      final atds = (await demo.buscarAtendimentosDoPaciente(cliId))
          .reversed
          .toList();
      final historico = <MovimentoFidelidadeCliente>[];
      var idMov = 0;
      var saldo = 0;
      var conquistados = 0;
      var usados = 0;

      for (final a in atds) {
        final gratuita = demo.ehAtendimentoGratuito(a.id);
        if (!gratuita && a.status == StatusAtendimento.concluido) {
          saldo += 1;
          conquistados += 1;
          historico.add(MovimentoFidelidadeCliente(
            id: ++idMov,
            atendimentoId: a.id,
            tipo: 'credito',
            selos: 1,
            descricao: 'Selo conquistado · ${a.servico.nome} (${a.unidade})',
            data: a.inicio,
          ));
        }
      }

      for (final m in demo.movimentosRecompensa) {
        if (m.tipo == 'resgate' && saldo >= 8) {
          saldo -= 8;
          usados += 1;
          historico.add(MovimentoFidelidadeCliente(
            id: m.id,
            atendimentoId: m.atendimentoId,
            tipo: m.tipo,
            selos: m.selos,
            descricao: m.descricao,
            data: m.data,
          ));
        } else if (m.tipo == 'estorno') {
          saldo += 8;
          if (usados > 0) usados -= 1;
          historico.add(MovimentoFidelidadeCliente(
            id: m.id,
            atendimentoId: m.atendimentoId,
            tipo: m.tipo,
            selos: m.selos,
            descricao: m.descricao,
            data: m.data,
          ));
        }
      }

      const meta = 8;
      final recompensas = saldo ~/ meta;
      final excedentes = saldo % meta;
      final noCartao = (recompensas > 0 && excedentes == 0) ? meta : excedentes;
      final faltam = noCartao == meta ? 0 : (meta - noCartao);
      final pct = ((noCartao / meta) * 100).round();

      final String msg;
      if (recompensas > 0) {
        msg = recompensas == 1
            ? (excedentes > 0
                ? 'Parabéns! Você tem 1 sessão gratuita disponível e +$excedentes selo${excedentes == 1 ? '' : 's'} no novo cartão.'
                : 'Parabéns! Você conquistou uma sessão gratuita.')
            : 'Parabéns! Você possui $recompensas sessões gratuitas disponíveis para resgate.';
      } else if (noCartao == 0) {
        msg = 'Comece sua jornada de bem-estar.';
      } else if (noCartao == 7) {
        msg = 'Você está a uma sessão da sua recompensa!';
      } else {
        msg = 'Faltam apenas $faltam selos para sua sessão gratuita!';
      }

      return ResumoFidelidadeCliente(
        saldoTotal: saldo,
        selosNoCartao: noCartao,
        selosExcedentes: excedentes,
        metaSelos: meta,
        faltamParaProxima: faltam,
        recompensasDisponiveis: recompensas,
        progressoPercentual: pct,
        totalSelosConquistados: conquistados,
        totalRecompensasUsadas: usados,
        podeResgatar: recompensas > 0,
        mensagem: msg,
        historico: historico.reversed.toList(),
      );
    }

    final dados = await ApiCliente.get('/cliente/fidelidade', {
      'agora': _dataHora(agora),
    });
    final f = dados['fidelidade'];
    if (f is! Map<String, dynamic>) {
      throw const ApiException('Resposta inválida do servidor.');
    }
    return _mapearFidelidade(f);
  }

  Future<void> agendar({
    required String unidadeId,
    required String servicoId,
    required int duracao,
    required bool comCombo,
    required String terapeutaId,
    required DateTime inicio,
    required DateTime agora,
    required bool usarRecompensa,
  }) async {
    final demo = _demo;
    if (demo != null) {
      if (usarRecompensa) {
        final fid = await fidelidade(agora: agora);
        if (!fid.podeResgatar) {
          throw const ApiException(
            'Saldo de selos insuficiente para resgatar uma sessão gratuita.',
          );
        }
      }
      final cliId = SessaoClienteAtiva.id ?? 'DEMOCLI01';
      final p = await demo.buscarPaciente(cliId);
      final servicoEnum = switch (servicoId) {
        'quick' => Servico.quickMassage,
        'reflexologia' => Servico.reflexologiaPodal,
        'auriculoterapia' => Servico.auriculoterapia,
        _ => Servico.maca,
      };
      final nomeUnidade = switch (unidadeId) {
        '2' => Unidades.grandPlaza,
        '3' => Unidades.moocaPlaza,
        '4' => Unidades.westPlaza,
        _ => Unidades.goldenSquare,
      };
      final novo = Atendimento(
        id: 'DEMOATD_NEW_${demo.novoId()}',
        pacienteId: cliId,
        pacienteNome: p?.nome ?? SessaoClienteAtiva.nome ?? 'Mariana Costa',
        inicio: inicio,
        servico: servicoEnum,
        duracao: duracao,
        adicionalAuriculo: comCombo ? 10 : 0,
        unidade: nomeUnidade,
        sala: 'Sala 1',
        status: StatusAtendimento.confirmado,
      );
      demo.registrarAtendimentoDemonstracao(novo, gratuito: usarRecompensa);
      return;
    }

    await ApiCliente.post('/cliente/agendamentos', {
      'unidade': unidadeId,
      'servico': servicoId,
      'duracao': duracao,
      'combo': comCombo,
      'terapeuta': terapeutaId,
      'inicio': _dataHora(inicio),
      'agora': _dataHora(agora),
      'usarRecompensa': usarRecompensa,
    });
  }

  Future<void> cancelarSessao({
    required String atendimentoId,
    required DateTime agora,
  }) async {
    final demo = _demo;
    if (demo != null) {
      demo.cancelarAtendimentoDemonstracao(atendimentoId);
      return;
    }

    await ApiCliente.put(
      '/cliente/agendamentos/${Uri.encodeComponent(atendimentoId)}/cancelar',
      {'agora': _dataHora(agora)},
    );
  }

  // ------------------------------------------------------------ mapeamento

  static ClientePerfil _mapearPerfil(Map<String, dynamic> c) => ClientePerfil(
        id: '${c['id'] ?? ''}',
        login: c['login'] as String?,
        nome: '${c['nome'] ?? 'Cliente Rokuzen'}',
        telefone: '${c['telefone'] ?? ''}',
        email: c['email'] as String?,
        nascimento: c['nascimento'] as String?,
        foto: c['foto'] as String?,
      );

  static SessaoCliente _mapearSessao(Map<String, dynamic> s) {
    final ini = DateTime.tryParse('${s['inicio']}') ?? DateTime.now();
    final duracao = s['duracao'] is int ? s['duracao'] as int : 30;
    final fim =
        DateTime.tryParse('${s['fim']}') ?? ini.add(Duration(minutes: duracao));
    return SessaoCliente(
      id: '${s['id']}',
      unidadeId: '${s['unidadeId'] ?? '1'}',
      unidade: '${s['unidade'] ?? 'Golden Square'}',
      terapeutaId: '${s['terapeutaId'] ?? ''}',
      terapeuta: '${s['terapeuta'] ?? 'Terapeuta Rokuzen'}',
      servico: '${s['servico'] ?? 'Serviço'}',
      duracao: duracao,
      adicionalAuriculo:
          s['adicionalAuriculo'] is int ? s['adicionalAuriculo'] as int : 0,
      inicio: ini,
      fim: fim,
      valor: (s['valor'] as num?)?.toDouble() ?? 0.0,
      gratuita: s['gratuita'] == true,
      status: StatusAtendimento.values.firstWhere(
        (st) => st.name == s['status'],
        orElse: () => StatusAtendimento.confirmado,
      ),
      gerouSelo: s['gerouSelo'] == true,
    );
  }

  static ResumoFidelidadeCliente _mapearFidelidade(Map<String, dynamic> f) =>
      ResumoFidelidadeCliente(
        saldoTotal: f['saldoTotal'] is int ? f['saldoTotal'] as int : 0,
        selosNoCartao:
            f['selosNoCartao'] is int ? f['selosNoCartao'] as int : 0,
        selosExcedentes:
            f['selosExcedentes'] is int ? f['selosExcedentes'] as int : 0,
        metaSelos: f['metaSelos'] is int ? f['metaSelos'] as int : 8,
        faltamParaProxima:
            f['faltamParaProxima'] is int ? f['faltamParaProxima'] as int : 8,
        recompensasDisponiveis: f['recompensasDisponiveis'] is int
            ? f['recompensasDisponiveis'] as int
            : 0,
        progressoPercentual: f['progressoPercentual'] is int
            ? f['progressoPercentual'] as int
            : 0,
        totalSelosConquistados: f['totalSelosConquistados'] is int
            ? f['totalSelosConquistados'] as int
            : 0,
        totalRecompensasUsadas: f['totalRecompensasUsadas'] is int
            ? f['totalRecompensasUsadas'] as int
            : 0,
        podeResgatar: f['podeResgatar'] == true,
        mensagem: '${f['mensagem'] ?? 'Comece sua jornada de bem-estar.'}',
        historico: [
          for (final h in _lista(f['historico']))
            MovimentoFidelidadeCliente(
              id: h['id'] is int ? h['id'] as int : 0,
              atendimentoId: '${h['atendimentoId'] ?? ''}',
              tipo: '${h['tipo'] ?? 'credito'}',
              selos: h['selos'] is int ? h['selos'] as int : 1,
              descricao: '${h['descricao'] ?? ''}',
              data: DateTime.tryParse('${h['data']}') ?? DateTime.now(),
            ),
        ],
      );

  static double _precoPadrao(Servico s, int duracao, int adicional) {
    final base = switch (s) {
      Servico.quickMassage => duracao <= 15 ? 55.0 : 88.0,
      Servico.maca => switch (duracao) {
          30 => 120.0,
          45 => 170.0,
          90 => 308.0,
          120 => 400.0,
          _ => 208.0,
        },
      Servico.reflexologiaPodal => switch (duracao) {
          20 => 88.0,
          30 => 105.0,
          60 => 169.0,
          _ => 125.0,
        },
      Servico.auriculoterapia => 72.0,
    };
    return base + (adicional > 0 ? 50.0 : 0.0);
  }

  static List<Map<String, dynamic>> _lista(Object? valor) {
    if (valor is! List) return const [];
    return [
      for (final item in valor)
        if (item is Map<String, dynamic>) item,
    ];
  }

  static String _dois(int n) => n.toString().padLeft(2, '0');

  static String _data(DateTime d) =>
      '${d.year}-${_dois(d.month)}-${_dois(d.day)}';

  static String _dataHora(DateTime d) =>
      '${_data(d)}T${_dois(d.hour)}:${_dois(d.minute)}:00';
}
