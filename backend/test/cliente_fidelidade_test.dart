import 'package:backend/services/fidelidade_service.dart';
import 'package:test/test.dart';

MovimentoFidelidade _m(String atd, String tipo, {int? selos}) =>
    MovimentoFidelidade(
      id: 0,
      clienteId: 'C1',
      atendimentoId: atd,
      tipo: tipo,
      selos: selos ?? (tipo == 'credito' ? 1 : (tipo == 'resgate' ? -8 : 8)),
      descricao: tipo,
      data: DateTime(2026, 12, 1),
    );

List<MovimentoFidelidade> _creditos(int n) =>
    [for (var i = 1; i <= n; i++) _m('A$i', 'credito')];

void main() {
  group('Autenticação do Cliente (hash e token)', () {
    test('hash PBKDF2 valida senha correta e rejeita incorreta', () {
      final h = FidelidadeService.gerarHashSenha('segredo123');
      expect(h.startsWith('pbkdf2_sha256\$'), isTrue);
      expect(h.contains('segredo123'), isFalse);
      expect(FidelidadeService.verificarSenha('segredo123', h), isTrue);
      expect(FidelidadeService.verificarSenha('outra', h), isFalse);
      expect(FidelidadeService.verificarSenha('', h), isFalse);
      expect(FidelidadeService.verificarSenha('segredo123', 'texto-puro'),
          isFalse);
    });

    test('hashes da mesma senha usam sal diferente', () {
      expect(FidelidadeService.gerarHashSenha('x1y2'),
          isNot(FidelidadeService.gerarHashSenha('x1y2')));
    });

    test('token válido devolve apenas o id do dono (assinado)', () {
      final t = FidelidadeService.emitirTokenCliente(
          clienteId: 'CLI_A', login: 'a');
      expect(FidelidadeService.validarTokenCliente('Bearer $t'), 'CLI_A');
      expect(FidelidadeService.validarTokenCliente(t), 'CLI_A');
    });

    test('token adulterado para outro cliente é recusado', () {
      final a = FidelidadeService.emitirTokenCliente(
          clienteId: 'CLI_A', login: 'a');
      final b = FidelidadeService.emitirTokenCliente(
          clienteId: 'CLI_B', login: 'b');
      // Payload de B com assinatura de A (tentativa de acessar dados de B).
      final forjado = '${b.split('.').first}.${a.split('.').last}';
      expect(FidelidadeService.validarTokenCliente(forjado), isNull);
      expect(FidelidadeService.validarTokenCliente('CLI_B'), isNull);
      expect(FidelidadeService.validarTokenCliente(null), isNull);
      expect(FidelidadeService.validarTokenCliente(''), isNull);
    });

    test('token expirado e segredo diferente são recusados', () {
      final antigo = FidelidadeService.emitirTokenCliente(
        clienteId: 'CLI_A',
        login: 'a',
        agora: DateTime.now().subtract(const Duration(days: 3)),
      );
      expect(FidelidadeService.validarTokenCliente(antigo), isNull);
      final outro = FidelidadeService.emitirTokenCliente(
          clienteId: 'CLI_A', login: 'a', segredo: 'outro-segredo');
      expect(FidelidadeService.validarTokenCliente(outro), isNull);
    });
  });

  group('Elegibilidade de selos', () {
    test('somente sessão paga concluída gera selo', () {
      bool e(String s, double v, bool g) => FidelidadeService
          .sessaoElegivelParaSelo(status: s, valor: v, ehGratuita: g);
      expect(e('concluido', 88, false), isTrue);
      expect(e('confirmado', 88, false), isFalse);
      expect(e('andamento', 88, false), isFalse);
      expect(e('cancelado', 88, false), isFalse);
      expect(e('faltou', 88, false), isFalse);
      expect(e('concluido', 0, true), isFalse); // gratuita não gera selo
      expect(e('concluido', 0, false), isFalse);
    });
  });

  group('Saldo, recompensas e resgate', () {
    test('7 selos: nenhuma recompensa', () {
      final r = FidelidadeService.calcularResumo(_creditos(7));
      expect(r.saldoTotal, 7);
      expect(r.recompensasDisponiveis, 0);
      expect(r.podeResgatar, isFalse);
      expect(r.mensagem, 'Você está a uma sessão da sua recompensa!');
    });

    test('0 e 5 selos exibem as mensagens definidas', () {
      expect(FidelidadeService.calcularResumo([]).mensagem,
          'Comece sua jornada de bem-estar.');
      expect(FidelidadeService.calcularResumo(_creditos(5)).mensagem,
          'Faltam apenas 3 selos para sua sessão gratuita!');
    });

    test('8 selos: uma recompensa e cartão completo', () {
      final r = FidelidadeService.calcularResumo(_creditos(8));
      expect(r.recompensasDisponiveis, 1);
      expect(r.selosNoCartao, 8);
      expect(r.progressoPercentual, 100);
      expect(r.mensagem, 'Parabéns! Você conquistou uma sessão gratuita.');
    });

    test('10 selos: 1 recompensa e 2 excedentes preservados', () {
      final r = FidelidadeService.calcularResumo(_creditos(10));
      expect(r.recompensasDisponiveis, 1);
      expect(r.selosExcedentes, 2);
      expect(r.saldoTotal, 10);
    });

    test('16 selos: duas recompensas', () {
      expect(
          FidelidadeService.calcularResumo(_creditos(16))
              .recompensasDisponiveis,
          2);
    });

    test('mesma sessão não gera selo duplicado', () {
      final r = FidelidadeService.calcularResumo([
        _m('A1', 'credito'),
        _m('A1', 'credito'),
        _m('A1', 'credito'),
      ]);
      expect(r.saldoTotal, 1);
    });

    test('resgate consome 8 selos e preserva excedentes', () {
      final r = FidelidadeService.calcularResumo(
          [..._creditos(10), _m('G1', 'resgate')]);
      expect(r.saldoTotal, 2);
      expect(r.recompensasDisponiveis, 0);
      expect(r.totalRecompensasUsadas, 1);
    });

    test('resgate com saldo insuficiente é ignorado', () {
      final r = FidelidadeService.calcularResumo(
          [..._creditos(7), _m('G1', 'resgate')]);
      expect(r.saldoTotal, 7);
      expect(r.totalRecompensasUsadas, 0);
    });

    test('resgate duplicado do mesmo atendimento consome só uma vez', () {
      final r = FidelidadeService.calcularResumo(
          [..._creditos(16), _m('G1', 'resgate'), _m('G1', 'resgate')]);
      expect(r.saldoTotal, 8);
    });

    test('cancelamento devolve 8 selos uma única vez', () {
      final r = FidelidadeService.calcularResumo([
        ..._creditos(8),
        _m('G1', 'resgate'),
        _m('G1', 'estorno'),
        _m('G1', 'estorno'),
      ]);
      expect(r.saldoTotal, 8);
      expect(r.recompensasDisponiveis, 1);
      expect(r.totalRecompensasUsadas, 0);
    });

    test('estorno sem resgate prévio não cria selos', () {
      final r = FidelidadeService.calcularResumo(
          [..._creditos(3), _m('X', 'estorno')]);
      expect(r.saldoTotal, 3);
    });
  });
}
