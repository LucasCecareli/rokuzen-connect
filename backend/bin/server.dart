import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:backend/config/migracoes.dart';
import 'package:backend/repositories/admin_repository.dart';
import 'package:backend/repositories/atendimento_repository.dart';
import 'package:backend/repositories/cliente_repository.dart';
import 'package:backend/repositories/disponibilidade_repository.dart';
import 'package:backend/repositories/escala_mensal_repository.dart';
import 'package:backend/repositories/paciente_repository.dart';
import 'package:backend/services/auth_service.dart';
import 'package:backend/services/fidelidade_service.dart';
import 'package:dotenv/dotenv.dart';
import 'package:shelf/shelf.dart';
import 'package:shelf/shelf_io.dart' as shelf_io;
import 'package:shelf_router/shelf_router.dart';

const _jsonHeaders = {
  'Content-Type': 'application/json; charset=utf-8',
  'Cache-Control': 'no-store',
};

Middleware corsMiddleware({List<String> allowedOrigins = const []}) {
  return (Handler innerHandler) {
    return (Request request) async {
      final origin = request.headers['origin'];
      String allowOrigin = '*';
      if (allowedOrigins.isNotEmpty) {
        if (origin != null && allowedOrigins.contains(origin)) {
          allowOrigin = origin;
        } else {
          allowOrigin = allowedOrigins.first;
        }
      } else if (origin != null && origin.isNotEmpty) {
        allowOrigin = origin;
      }

      final headers = {
        'Access-Control-Allow-Origin': allowOrigin,
        'Vary': 'Origin',
        'Access-Control-Allow-Methods': 'GET, POST, PUT, DELETE, OPTIONS',
        'Access-Control-Allow-Headers':
            'Content-Type, Authorization, X-Admin-Id, X-Cliente-Token',
        'Access-Control-Allow-Private-Network': 'true',
        'Access-Control-Max-Age': '86400',
      };

      if (request.method == 'OPTIONS') {
        return Response(204, headers: headers);
      }

      final response = await innerHandler(request);

      return response.change(headers: {...response.headers, ...headers});
    };
  };
}

Response _ok(Map<String, Object?> corpo) =>
    Response.ok(jsonEncode({'success': true, ...corpo}), headers: _jsonHeaders);

Response _erro(int codigo, String mensagem) => Response(
      codigo,
      body: jsonEncode({'success': false, 'message': mensagem}),
      headers: _jsonHeaders,
    );

/// Executa a rota e, em caso de exceção, registra no terminal e devolve 500
/// sem revelar detalhes do banco ao aplicativo.
Future<Response> _protegido(
  String descricao,
  Future<Response> Function() acao,
) async {
  try {
    return await acao();
  } on AdminRecusa catch (e) {
    return _erro(e.codigo, e.mensagem);
  } on FormatException {
    return _erro(400, 'JSON inválido.');
  } catch (e) {
    print('Erro interno ao $descricao: $e');
    return _erro(500, 'Erro interno do servidor.');
  }
}

/// Lê o corpo JSON da requisição como mapa (ou null se não for um objeto).
Future<Map<String, dynamic>?> _corpo(Request request) async {
  final dados = jsonDecode(await request.readAsString());
  return dados is Map<String, dynamic> ? dados : null;
}

/// Rotas /admin/* só respondem ao administrador (cabeçalho X-Admin-Id).
Middleware adminMiddleware(AdminRepository admin) {
  return (Handler innerHandler) {
    return (Request request) async {
      if (!request.url.path.startsWith('admin/')) {
        return innerHandler(request);
      }
      final id = request.headers['x-admin-id'];
      try {
        if (id == null || id.isEmpty || !await admin.ehAdmin(id)) {
          return _erro(403, 'Acesso restrito ao administrador.');
        }
      } catch (e) {
        print('Erro interno ao validar administrador: $e');
        return _erro(500, 'Erro interno do servidor.');
      }
      return innerHandler(request);
    };
  };
}

/// Rotas /cliente/* exigem token de cliente assinado (Authorization: Bearer
/// ou X-Cliente-Token). O ID do cliente vem exclusivamente da assinatura do
/// token, nunca de parâmetros enviados pelo frontend.
Middleware clienteMiddleware() {
  return (Handler innerHandler) {
    return (Request request) async {
      if (!request.url.path.startsWith('cliente/')) {
        return innerHandler(request);
      }
      final header = request.headers['authorization'] ??
          request.headers['x-cliente-token'];
      final clienteId = FidelidadeService.validarTokenCliente(header);
      if (clienteId == null || clienteId.isEmpty) {
        return _erro(
          401,
          'Sessão de cliente inválida ou expirada. Faça login novamente.',
        );
      }
      final autenticado = request.change(
        context: {...request.context, 'clienteId': clienteId},
      );
      return innerHandler(autenticado);
    };
  };
}

String _clienteAutenticado(Request request) =>
    (request.context['clienteId'] as String?) ?? '';

/// "2026-11-20T14:30" -> DateTime (horário local).
DateTime? _dataHora(Object? valor) =>
    valor is String ? DateTime.tryParse(valor) : null;

String? _texto(Object? valor) =>
    valor is String && valor.trim().isNotEmpty ? valor.trim() : null;

/// Liga o servidor. Erros de rede que acontecem fora de uma requisição
/// (por exemplo, uma conexão parada com o banco que cai) são só registrados:
/// não derrubam o servidor.
void main() {
  runZonedGuarded(_iniciar, (erro, _) {
    print('Aviso: erro de conexão ignorado: $erro');
  });
}

Future<void> _iniciar() async {
  final router = Router();
  final authService = AuthService();
  final pacienteRepository = PacienteRepository();
  final atendimentoRepository = AtendimentoRepository();
  final disponibilidadeRepository = DisponibilidadeRepository();
  final adminRepository = AdminRepository();
  final clienteRepository = ClienteRepository(adminRepo: adminRepository);
  final escalaMensalRepository = EscalaMensalRepository();

  // Tabelas próprias do app (disponibilidade e status dos atendimentos).
  try {
    await Migracoes.garantirTabelas();
  } catch (e) {
    print('Aviso: não foi possível criar as tabelas do app: $e');
  }

  router.get('/status', (Request request) {
    return _ok({'message': 'API Rokuzen funcionando'});
  });

  router.get('/health', (Request request) {
    return _ok({'status': 'ok', 'service': 'rokuzen-connect-api'});
  });

  // ------------------------------------------------------------ login

  router.post('/auth/login', (Request request) {
    return _protegido('validar login', () async {
      final body = await _corpo(request);
      if (body == null) return _erro(400, 'Dados inválidos.');

      final login = body['login'];
      final senha = body['senha'];

      if (login is! String ||
          senha is! String ||
          login.trim().isEmpty ||
          senha.isEmpty) {
        return _erro(400, 'Informe login e senha.');
      }

      // 1. Administrador (admrokuzen)
      final admin = await adminRepository.autenticar(login, senha);
      if (admin != null) {
        return _ok({'message': 'Credenciais validadas.', 'usuario': admin});
      }

      // 2. Terapeuta (usr_010_c = '3')
      final usuario = await authService.autenticar(login: login, senha: senha);
      if (usuario != null) {
        return _ok({'message': 'Credenciais validadas.', 'usuario': usuario});
      }

      // 3. Cliente (app_cliente_conta + cli)
      final cliente = await clienteRepository.autenticar(login, senha);
      if (cliente != null) {
        return _ok({'message': 'Credenciais validadas.', 'usuario': cliente});
      }

      return _erro(401, 'Credenciais inválidas ou acesso não autorizado.');
    });
  });

  /// Criação de conta de CLIENTE pela tela de login (terapeutas recebem o
  /// acesso pela administração).
  /// POST /auth/cadastro-cliente
  /// {"nome", "telefone", "email", "login", "senha"}
  router.post('/auth/cadastro-cliente', (Request request) {
    return _protegido('criar conta de cliente', () async {
      final body = await _corpo(request);
      if (body == null) return _erro(400, 'Dados inválidos.');
      String campo(String nome) {
        final v = body[nome];
        return v is String ? v : '';
      }

      final usuario = await clienteRepository.criarConta(
        nome: campo('nome'),
        telefone: campo('telefone'),
        email: campo('email'),
        login: campo('login'),
        senha: campo('senha'),
      );
      return _ok({'message': 'Conta criada.', 'usuario': usuario});
    });
  });

  /// "Esqueci minha senha", passo 1: confere se o e-mail existe.
  /// POST /auth/verificar-email  {"email": "..."}
  router.post('/auth/verificar-email', (Request request) {
    return _protegido('verificar e-mail', () async {
      final email = _texto((await _corpo(request))?['email']);
      if (email == null) return _erro(400, 'Informe o e-mail.');
      final existe = await authService.emailCadastrado(email);
      return _ok({'encontrado': existe});
    });
  });

  /// "Esqueci minha senha", passo 2: grava a nova senha.
  /// POST /auth/redefinir-senha  {"email": "...", "novaSenha": "..."}
  router.post('/auth/redefinir-senha', (Request request) {
    return _protegido('redefinir senha', () async {
      final body = await _corpo(request);
      final email = _texto(body?['email']);
      final novaSenha = body?['novaSenha'];
      if (email == null ||
          novaSenha is! String ||
          novaSenha.length < 4 ||
          novaSenha.length > 50) {
        return _erro(400, 'Informe o e-mail e uma senha de 4 a 50 caracteres.');
      }
      final ok = await authService.redefinirSenha(email, novaSenha);
      if (!ok) return _erro(404, 'E-mail não encontrado.');
      return _ok({'message': 'Senha alterada.'});
    });
  });

  // -------------------------------------------------------- terapeutas

  router.get('/terapeutas/<id>', (Request request, String id) {
    return _protegido('buscar terapeuta $id', () async {
      final terapeuta = await authService.buscarPorId(id);
      if (terapeuta == null) return _erro(404, 'Terapeuta não encontrado.');
      return _ok({'terapeuta': terapeuta});
    });
  });

  /// Foto de perfil (tabela app_perfil).
  router.get('/terapeutas/<id>/foto', (Request request, String id) {
    return _protegido('buscar foto de $id', () async {
      return _ok({'foto': await authService.buscarFoto(id)});
    });
  });

  /// PUT /terapeutas/<id>/foto  {"foto": "data:image/jpeg;base64,..." | "preset_lotus" | null}
  router.put('/terapeutas/<id>/foto', (Request request, String id) {
    return _protegido('salvar foto de $id', () async {
      final body = await _corpo(request);
      if (body == null) return _erro(400, 'Dados inválidos.');
      final foto = body['foto'];
      if (foto != null && (foto is! String || foto.length > 3000000)) {
        return _erro(400, 'Foto inválida ou grande demais.');
      }
      await authService.salvarFoto(id, _texto(foto));
      return _ok({'message': 'Foto salva.'});
    });
  });

  /// Expediente de cada dia (escala oficial da Rokuzen, tabela events).
  /// GET /terapeutas/<id>/escala?inicio=AAAA-MM-DD&fim=AAAA-MM-DD
  router.get('/terapeutas/<id>/escala', (Request request, String id) {
    return _protegido('buscar escala de $id', () async {
      final q = request.url.queryParameters;
      final inicio = _texto(q['inicio']);
      final fim = _texto(q['fim']);
      if (inicio == null || fim == null) {
        return _erro(400, 'Informe os parâmetros inicio e fim.');
      }
      final dias = await atendimentoRepository.buscarEscala(
        terapeutaId: id,
        inicio: inicio,
        fim: fim,
      );
      return _ok({'escala': dias});
    });
  });

  /// Escala que o terapeuta escolheu para um mês (turno e dias).
  /// GET /terapeutas/<id>/escala-mensal?ano=2026&mes=12
  router.get('/terapeutas/<id>/escala-mensal', (Request request, String id) {
    return _protegido('buscar escala mensal de $id', () async {
      final q = request.url.queryParameters;
      final ano = int.tryParse(q['ano'] ?? '');
      final mes = int.tryParse(q['mes'] ?? '');
      if (ano == null || mes == null || mes < 1 || mes > 12) {
        return _erro(400, 'Informe os parâmetros ano e mes.');
      }
      return _ok(await escalaMensalRepository.buscar(id, ano, mes));
    });
  });

  /// PUT /terapeutas/<id>/escala-mensal
  /// {"ano": 2026, "mes": 12, "inicio": 780, "fim": 1140,
  ///  "diasSemana": [1,2,3,4,5], "dias": [1,2,3,...], "hoje": "2026-11-30"}
  router.put('/terapeutas/<id>/escala-mensal', (Request request, String id) {
    return _protegido('salvar escala mensal de $id', () async {
      final body = await _corpo(request);
      final escala = EscalaMensal.deJson(body);
      if (escala == null) {
        return _erro(400,
            'Escala inválida. Escolha um dos turnos da Rokuzen e os dias.');
      }
      final salva = await escalaMensalRepository.salvar(
        id,
        escala,
        _dataHora(body?['hoje']) ?? DateTime.now(),
      );
      return _ok({'escala': salva.paraJson()});
    });
  });

  // ------------------------------------------------------ atendimentos

  router.get('/atendimentos/proximo', (Request request) {
    return _protegido('buscar próximo atendimento', () async {
      final q = request.url.queryParameters;
      final terapeutaId = _texto(q['terapeuta']);
      final apartir = q['apartir'] ?? DateTime.now().toIso8601String();

      if (terapeutaId == null) {
        return _erro(400, 'Informe o parâmetro terapeuta.');
      }

      final atendimento = await atendimentoRepository.buscarProximoAtendimento(
        terapeutaId: terapeutaId,
        aPartirDe: apartir,
      );
      return _ok({'atendimento': atendimento});
    });
  });

  router.get('/atendimentos', (Request request) {
    return _protegido('listar atendimentos', () async {
      final q = request.url.queryParameters;
      final terapeutaId = _texto(q['terapeuta']);
      if (terapeutaId == null) {
        return _erro(400, 'Informe o parâmetro terapeuta.');
      }

      final atendimentos = await atendimentoRepository.listarAtendimentos(
        terapeutaId: terapeutaId,
        pacienteId: q['paciente'],
        inicio: q['inicio'],
        fim: q['fim'],
      );
      return _ok({'atendimentos': atendimentos});
    });
  });

  /// Grava o status de um atendimento (iniciado, concluído...).
  /// PUT /atendimentos/<id>/status  {"terapeuta": "...", "status": "andamento"}
  router.put('/atendimentos/<id>/status', (Request request, String id) {
    return _protegido('salvar status do atendimento $id', () async {
      final body = await _corpo(request);
      final terapeutaId = _texto(body?['terapeuta']);
      final status = _texto(body?['status']);

      if (terapeutaId == null ||
          status == null ||
          !AtendimentoRepository.statusValidos.contains(status)) {
        return _erro(400, 'Informe terapeuta e um status válido.');
      }

      final salvo = await atendimentoRepository.salvarStatus(
        atendimentoId: id,
        terapeutaId: terapeutaId,
        status: status,
        iniciadoEm: _texto(body?['iniciadoEm']),
      );
      if (!salvo) return _erro(404, 'Atendimento não encontrado.');
      return _ok({'status': status});
    });
  });

  // --------------------------------------------------------- pacientes

  /// Pacientes da terapeuta.
  /// GET /pacientes?terapeuta=<id>&agora=<data e hora do app>
  router.get('/pacientes', (Request request) {
    return _protegido('listar pacientes', () async {
      final q = request.url.queryParameters;
      final terapeutaId = _texto(q['terapeuta']);
      if (terapeutaId == null) {
        return _erro(400, 'Informe o parâmetro terapeuta.');
      }
      final pacientes = await pacienteRepository.listarPacientes(
        terapeutaId: terapeutaId,
        agora: q['agora'],
      );
      return _ok({'pacientes': pacientes});
    });
  });

  router.post('/pacientes', (Request request) {
    return _protegido('cadastrar paciente', () async {
      final body = await _corpo(request);
      final terapeutaId = _texto(body?['terapeuta']);
      final dados = DadosPaciente.deJson(body);
      if (dados == null || terapeutaId == null) {
        return _erro(400, 'Dados do paciente inválidos.');
      }

      final paciente =
          await pacienteRepository.cadastrar(dados, terapeutaId: terapeutaId);
      return _ok({'paciente': paciente});
    });
  });

  router.put('/pacientes/<id>', (Request request, String id) {
    return _protegido('editar paciente $id', () async {
      final dados = DadosPaciente.deJson(await _corpo(request));
      if (dados == null) return _erro(400, 'Dados do paciente inválidos.');

      final ok = await pacienteRepository.atualizar(id, dados);
      if (!ok) return _erro(404, 'Paciente não encontrado.');
      return _ok({'message': 'Paciente atualizado.'});
    });
  });

  /// Histórico do paciente com a terapeuta logada.
  /// GET /pacientes/<id>/atendimentos?terapeuta=<id>
  router.get('/pacientes/<id>/atendimentos', (Request request, String id) {
    return _protegido('buscar atendimentos do paciente $id', () async {
      final terapeutaId = _texto(request.url.queryParameters['terapeuta']);
      if (terapeutaId == null) {
        return _erro(400, 'Informe o parâmetro terapeuta.');
      }
      final atendimentos = await atendimentoRepository.listarAtendimentos(
        terapeutaId: terapeutaId,
        pacienteId: id,
      );
      return _ok({'atendimentos': atendimentos});
    });
  });

  // -------------------------------------------------- disponibilidade

  /// GET /disponibilidades?terapeuta=<id>
  router.get('/disponibilidades', (Request request) {
    return _protegido('listar disponibilidades', () async {
      final terapeutaId = _texto(request.url.queryParameters['terapeuta']);
      if (terapeutaId == null) {
        return _erro(400, 'Informe o parâmetro terapeuta.');
      }
      final itens = await disponibilidadeRepository.listar(terapeutaId);
      return _ok({'disponibilidades': itens});
    });
  });

  /// POST /disponibilidades
  /// {"terapeuta": "...", "horarios": [{"data": "2026-11-12", "inicio": 1140, "fim": 1260}]}
  router.post('/disponibilidades', (Request request) {
    return _protegido('adicionar disponibilidades', () async {
      final body = await _corpo(request);
      final terapeutaId = _texto(body?['terapeuta']);
      final lista = body?['horarios'];

      if (terapeutaId == null || lista is! List || lista.isEmpty) {
        return _erro(400, 'Informe terapeuta e horarios.');
      }
      if (lista.length > 120) {
        return _erro(400, 'Muitos horários de uma vez.');
      }

      final horarios = <HorarioDisponivel>[];
      for (final item in lista) {
        final h = HorarioDisponivel.deJson(item);
        if (h == null) return _erro(400, 'Horário inválido.');
        horarios.add(h);
      }

      final criados =
          await disponibilidadeRepository.adicionar(terapeutaId, horarios);
      return _ok({'disponibilidades': criados});
    });
  });

  /// PUT /disponibilidades/<id>
  /// {"terapeuta": "...", "data": "2026-11-12", "inicio": 1140, "fim": 1260}
  router.put('/disponibilidades/<id>', (Request request, String id) {
    return _protegido('editar disponibilidade $id', () async {
      final numero = int.tryParse(id);
      final body = await _corpo(request);
      final terapeutaId = _texto(body?['terapeuta']);
      final h = HorarioDisponivel.deJson(body);

      if (numero == null || terapeutaId == null || h == null) {
        return _erro(400, 'Dados do horário inválidos.');
      }

      final ok =
          await disponibilidadeRepository.atualizar(numero, terapeutaId, h);
      if (!ok) return _erro(404, 'Horário não encontrado.');
      return _ok({'message': 'Horário atualizado.'});
    });
  });

  /// DELETE /disponibilidades/<id>?terapeuta=<id>
  router.delete('/disponibilidades/<id>', (Request request, String id) {
    return _protegido('remover disponibilidade $id', () async {
      final numero = int.tryParse(id);
      final terapeutaId = _texto(request.url.queryParameters['terapeuta']);
      if (numero == null || terapeutaId == null) {
        return _erro(400, 'Informe o horário e o terapeuta.');
      }
      await disponibilidadeRepository.remover(numero, terapeutaId);
      return _ok({'message': 'Horário removido.'});
    });
  });

  // ----------------------------------------------------- administrador

  router.get('/admin/unidades', (Request request) {
    return _protegido('listar unidades', () async {
      final todas = request.url.queryParameters['todas'] == '1';
      return _ok({
        'unidades': await adminRepository.unidades(soComServicos: !todas),
      });
    });
  });

  /// Serviços, durações e preços (iguais ao agendamento do site).
  router.get('/admin/servicos', (Request request) {
    return _protegido('listar serviços', () async {
      return _ok({'servicos': adminRepository.servicos()});
    });
  });

  /// Terapeutas da unidade no dia, com período e horários livres.
  /// GET /admin/agenda-terapeutas?unidade=..&data=2026-11-20&duracao=60&agora=..
  router.get('/admin/agenda-terapeutas', (Request request) {
    return _protegido('montar agenda dos terapeutas', () async {
      final q = request.url.queryParameters;
      final unidade = _texto(q['unidade']);
      final dia = _dataHora(q['data']);
      final duracao = int.tryParse(q['duracao'] ?? '');
      if (unidade == null || dia == null || duracao == null || duracao <= 0) {
        return _erro(400, 'Informe unidade, data e duração.');
      }
      return _ok({
        'terapeutas': await adminRepository.agendaTerapeutas(
          unidadeId: unidade,
          dia: dia,
          duracao: duracao,
          agora: _dataHora(q['agora']) ?? DateTime.now(),
        ),
      });
    });
  });

  /// GET /admin/agendamentos?data=2026-11-20&unidade=..&agora=..
  router.get('/admin/agendamentos', (Request request) {
    return _protegido('listar agendamentos', () async {
      final q = request.url.queryParameters;
      final dia = _dataHora(q['data']);
      if (dia == null) return _erro(400, 'Informe a data.');
      return _ok({
        'agendamentos': await adminRepository.agendamentosDoDia(
          dia: dia,
          unidadeId: _texto(q['unidade']),
          agora: _dataHora(q['agora']) ?? DateTime.now(),
        ),
      });
    });
  });

  /// POST /admin/agendamentos
  /// {"unidade","servico","duracao","combo","terapeuta","paciente",
  ///  "inicio": "2026-11-20T14:00","agora": "..."}
  router.post('/admin/agendamentos', (Request request) {
    return _protegido('criar agendamento', () async {
      final body = await _corpo(request);
      final unidade = _texto(body?['unidade']);
      final servico = _texto(body?['servico']);
      final duracao = body?['duracao'];
      final terapeuta = _texto(body?['terapeuta']);
      final paciente = _texto(body?['paciente']);
      final inicio = _dataHora(body?['inicio']);
      if (unidade == null ||
          servico == null ||
          duracao is! int ||
          terapeuta == null ||
          paciente == null ||
          inicio == null) {
        return _erro(400, 'Dados do agendamento incompletos.');
      }
      final id = await adminRepository.agendar(
        unidadeId: unidade,
        servicoId: servico,
        duracao: duracao,
        comCombo: body?['combo'] == true,
        terapeutaId: terapeuta,
        pacienteId: paciente,
        inicio: inicio,
        agora: _dataHora(body?['agora']) ?? DateTime.now(),
      );
      return _ok({'id': id});
    });
  });

  router.put('/admin/agendamentos/<id>/cancelar', (Request request, String id) {
    return _protegido('cancelar agendamento $id', () async {
      await adminRepository.cancelar(id);
      return _ok({'message': 'Agendamento cancelado.'});
    });
  });

  router.get('/admin/terapeutas', (Request request) {
    return _protegido('listar terapeutas', () async {
      return _ok({'terapeutas': await adminRepository.terapeutas()});
    });
  });

  router.post('/admin/terapeutas', (Request request) {
    return _protegido('cadastrar terapeuta', () async {
      final dados = DadosTerapeuta.deJson(await _corpo(request));
      if (dados == null) return _erro(400, 'Dados do terapeuta inválidos.');
      final id = await adminRepository.criarTerapeuta(dados);
      return _ok({'id': id});
    });
  });

  router.put('/admin/terapeutas/<id>', (Request request, String id) {
    return _protegido('editar terapeuta $id', () async {
      final dados = DadosTerapeuta.deJson(await _corpo(request));
      if (dados == null) return _erro(400, 'Dados do terapeuta inválidos.');
      await adminRepository.editarTerapeuta(id, dados);
      return _ok({'message': 'Terapeuta atualizado.'});
    });
  });

  router.delete('/admin/terapeutas/<id>', (Request request, String id) {
    return _protegido('excluir terapeuta $id', () async {
      await adminRepository.excluirTerapeuta(
        id,
        _dataHora(request.url.queryParameters['agora']) ?? DateTime.now(),
      );
      return _ok({'message': 'Terapeuta excluído.'});
    });
  });

  /// GET /admin/pacientes?busca=maria
  router.get('/admin/pacientes', (Request request) {
    return _protegido('listar pacientes (admin)', () async {
      return _ok(await adminRepository.pacientes(
        busca: request.url.queryParameters['busca'],
      ));
    });
  });

  router.post('/admin/pacientes', (Request request) {
    return _protegido('cadastrar paciente (admin)', () async {
      final dados = DadosPaciente.deJson(await _corpo(request));
      if (dados == null) return _erro(400, 'Dados do paciente inválidos.');
      return _ok({'paciente': await pacienteRepository.cadastrar(dados)});
    });
  });

  router.put('/admin/pacientes/<id>', (Request request, String id) {
    return _protegido('editar paciente (admin) $id', () async {
      final dados = DadosPaciente.deJson(await _corpo(request));
      if (dados == null) return _erro(400, 'Dados do paciente inválidos.');
      final ok = await pacienteRepository.atualizar(id, dados);
      if (!ok) return _erro(404, 'Paciente não encontrado.');
      return _ok({'message': 'Paciente atualizado.'});
    });
  });

  router.delete('/admin/pacientes/<id>', (Request request, String id) {
    return _protegido('excluir paciente $id', () async {
      await adminRepository.excluirPaciente(
        id,
        _dataHora(request.url.queryParameters['agora']) ?? DateTime.now(),
      );
      return _ok({'message': 'Paciente excluído.'});
    });
  });

  // --------------------------------------------------------- cliente

  router.get('/cliente/perfil', (Request request) {
    return _protegido('buscar perfil do cliente', () async {
      final clienteId = _clienteAutenticado(request);
      final perfil = await clienteRepository.buscarPerfil(clienteId);
      if (perfil == null) return _erro(404, 'Cliente não encontrado.');
      return _ok({'cliente': perfil});
    });
  });

  router.put('/cliente/perfil', (Request request) {
    return _protegido('atualizar perfil do cliente', () async {
      final clienteId = _clienteAutenticado(request);
      final body = await _corpo(request);
      final nome = _texto(body?['nome']);
      final telefone = _texto(body?['telefone']);
      if (nome == null || telefone == null) {
        return _erro(400, 'Informe nome e telefone.');
      }
      final temCampoFoto = body != null && body.containsKey('foto');
      final foto = body?['foto'];
      if (foto != null && (foto is! String || foto.length > 3000000)) {
        return _erro(400, 'Foto inválida ou grande demais.');
      }
      final atualizado = await clienteRepository.atualizarPerfil(
        clienteId: clienteId,
        nome: nome,
        telefone: telefone,
        email: _texto(body?['email']),
        foto: _texto(foto),
        atualizarFoto: temCampoFoto,
      );
      return _ok({'cliente': atualizado});
    });
  });

  router.get('/cliente/unidades', (Request request) {
    return _protegido('listar unidades para o cliente', () async {
      return _ok({
        'unidades': await adminRepository.unidades(soComServicos: true),
      });
    });
  });

  router.get('/cliente/servicos', (Request request) {
    return _protegido('listar serviços para o cliente', () async {
      return _ok({'servicos': adminRepository.servicos()});
    });
  });

  router.get('/cliente/agenda-terapeutas', (Request request) {
    return _protegido('consultar disponibilidade para o cliente', () async {
      final q = request.url.queryParameters;
      final unidade = _texto(q['unidade']);
      final dia = _dataHora(q['data']);
      final duracao = int.tryParse(q['duracao'] ?? '');
      if (unidade == null || dia == null || duracao == null || duracao <= 0) {
        return _erro(400, 'Informe unidade, data e duração.');
      }
      return _ok({
        'terapeutas': await adminRepository.agendaTerapeutas(
          unidadeId: unidade,
          dia: dia,
          duracao: duracao,
          agora: _dataHora(q['agora']) ?? DateTime.now(),
        ),
      });
    });
  });

  router.get('/cliente/sessoes', (Request request) {
    return _protegido('listar histórico de sessões do cliente', () async {
      final clienteId = _clienteAutenticado(request);
      final agora =
          _dataHora(request.url.queryParameters['agora']) ?? DateTime.now();
      return _ok({
        'sessoes': await clienteRepository.listarSessoes(
          clienteId: clienteId,
          agora: agora,
        ),
      });
    });
  });

  router.get('/cliente/fidelidade', (Request request) {
    return _protegido('consultar Clube Rokuzen do cliente', () async {
      final clienteId = _clienteAutenticado(request);
      final agora =
          _dataHora(request.url.queryParameters['agora']) ?? DateTime.now();
      final resumo = await clienteRepository.buscarFidelidade(
        clienteId: clienteId,
        agora: agora,
      );
      return _ok({'fidelidade': resumo.paraJson()});
    });
  });

  router.post('/cliente/agendamentos', (Request request) {
    return _protegido('criar agendamento pelo cliente', () async {
      final clienteId = _clienteAutenticado(request);
      final body = await _corpo(request);
      final unidade = _texto(body?['unidade']);
      final servico = _texto(body?['servico']);
      final duracao = body?['duracao'];
      final terapeuta = _texto(body?['terapeuta']);
      final inicio = _dataHora(body?['inicio']);
      if (unidade == null ||
          servico == null ||
          duracao is! int ||
          terapeuta == null ||
          inicio == null) {
        return _erro(400, 'Dados do agendamento incompletos.');
      }
      final criado = await clienteRepository.agendar(
        clienteId: clienteId,
        unidadeId: unidade,
        servicoId: servico,
        duracao: duracao,
        comCombo: body?['combo'] == true,
        terapeutaId: terapeuta,
        inicio: inicio,
        agora: _dataHora(body?['agora']) ?? DateTime.now(),
        usarRecompensa: body?['usarRecompensa'] == true,
      );
      return _ok({'agendamento': criado});
    });
  });

  router.put('/cliente/agendamentos/<id>/cancelar',
      (Request request, String id) {
    return _protegido('cancelar agendamento do cliente $id', () async {
      final clienteId = _clienteAutenticado(request);
      final body = await _corpo(request);
      final agora = _dataHora(body?['agora']) ??
          _dataHora(request.url.queryParameters['agora']) ??
          DateTime.now();
      await clienteRepository.cancelarSessao(
        clienteId: clienteId,
        atendimentoId: id,
        agora: agora,
      );
      return _ok({'message': 'Agendamento cancelado com sucesso.'});
    });
  });

  // Carrega .env se existir localmente e aceita variáveis de ambiente da nuvem
  // (Render, Railway, Docker: PORT, CORS_ORIGINS, SERVER_HOST, etc.).
  final env = DotEnv(includePlatformEnvironment: true, quiet: true)..load();
  final corsRaw = (Platform.environment['CORS_ORIGINS'] ?? env['CORS_ORIGINS'] ?? '').trim();
  final allowedOrigins = corsRaw.isEmpty
      ? const <String>[]
      : corsRaw
          .split(',')
          .map((o) => o.trim())
          .where((o) => o.isNotEmpty)
          .toList();

  final handler = Pipeline()
      .addMiddleware(logRequests())
      .addMiddleware(corsMiddleware(allowedOrigins: allowedOrigins))
      .addMiddleware(adminMiddleware(adminRepository))
      .addMiddleware(clienteMiddleware())
      .addHandler(router.call);

  final host = Platform.environment['SERVER_HOST'] ??
      env['SERVER_HOST'] ??
      (Platform.environment.containsKey('PORT') ? '0.0.0.0' : '127.0.0.1');
  final port = int.tryParse(
        Platform.environment['PORT'] ??
            Platform.environment['SERVER_PORT'] ??
            env['PORT'] ??
            env['SERVER_PORT'] ??
            '',
      ) ??
      8081;

  final server = await shelf_io.serve(handler, host, port);

  print(
    'Servidor rodando em '
    'http://${server.address.host}:${server.port}',
  );
}
