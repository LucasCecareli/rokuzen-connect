import 'package:flutter_test/flutter_test.dart';
import 'package:rokuzen_connect/core/app_config.dart';
import 'package:rokuzen_connect/data/models/modelos.dart';
import 'package:rokuzen_connect/data/repositorio.dart';
import 'package:rokuzen_connect/data/repositorio_demonstracao.dart';
import 'package:rokuzen_connect/data/services/admin_api_service.dart';
import 'package:rokuzen_connect/data/services/api_cliente.dart';
import 'package:rokuzen_connect/data/services/cliente_api_service.dart';

/// Fluxo integrado dos 3 perfis no ambiente offline (100% em memória).
void main() {
  late RepositorioDemonstracao demo;
  final api = ClienteApiService();

  setUp(() {
    agoraSobrescrito = DateTime(2026, 12, 1, 9, 0); // apresentação
    demo = RepositorioDemonstracao();
    repositorio = demo;
    SessaoClienteAtiva.entrar(
        id: 'DEMOCLI01', nome: 'Mariana Costa', token: 'demo');
  });

  tearDown(() {
    agoraSobrescrito = null;
    SessaoClienteAtiva.sair();
  });

  test('sessão do cliente guarda token e é limpa ao sair', () {
    expect(ApiCliente.clienteToken, 'demo');
    SessaoClienteAtiva.sair();
    expect(ApiCliente.clienteToken, isNull);
    expect(SessaoClienteAtiva.ativa, isFalse);
  });

  test('Mariana começa com 7 selos e a 8ª sessão em andamento', () async {
    final f = await api.fidelidade(agora: agora());
    expect(f.saldoTotal, 7);
    expect(f.podeResgatar, isFalse);
    final s = await api.sessoes(agora: agora());
    expect(s.where((x) => x.status == StatusAtendimento.andamento).length, 1);
  });

  test('Terapeuta finaliza a 8ª sessão → Cliente recebe o 8º selo', () async {
    await demo.alterarStatus('DEMOATD_MC08', StatusAtendimento.concluido);
    final f = await api.fidelidade(agora: agora());
    expect(f.saldoTotal, 8);
    expect(f.recompensasDisponiveis, 1);
    expect(f.mensagem, 'Parabéns! Você conquistou uma sessão gratuita.');
  });

  test('resgate sem saldo é recusado', () async {
    expect(
      () => api.agendar(
        unidadeId: '1',
        servicoId: 'maca',
        duracao: 60,
        comCombo: false,
        terapeutaId: 'MAUATESTE',
        inicio: agora().add(const Duration(days: 1)),
        agora: agora(),
        usarRecompensa: true,
      ),
      throwsA(isA<ApiException>()),
    );
  });

  test('agendamento gratuito consome 8 selos e aparece no Admin', () async {
    await demo.alterarStatus('DEMOATD_MC08', StatusAtendimento.concluido);
    final inicio = DateTime(agora().year, agora().month, agora().day + 1, 15);
    await api.agendar(
      unidadeId: '1',
      servicoId: 'maca',
      duracao: 60,
      comCombo: false,
      terapeutaId: 'MAUATESTE',
      inicio: inicio,
      agora: agora(),
      usarRecompensa: true,
    );
    final f = await api.fidelidade(agora: agora());
    expect(f.saldoTotal, 0);
    expect(f.totalRecompensasUsadas, 1);

    final admin = await AdminApiService()
        .agendamentos(dia: inicio, agora: agora());
    expect(admin.any((a) => a.paciente == 'Mariana Costa'), isTrue);
    final noTerapeuta =
        await demo.buscarAtendimentos(DateTime(inicio.year, inicio.month, inicio.day),
            DateTime(inicio.year, inicio.month, inicio.day + 1));
    expect(noTerapeuta.any((a) => a.pacienteId == 'DEMOCLI01'), isTrue);
  });

  test('sessão gratuita não gera selo e cancelamento devolve 8 selos uma vez',
      () async {
    await demo.alterarStatus('DEMOATD_MC08', StatusAtendimento.concluido);
    final inicio = DateTime(agora().year, agora().month, agora().day + 1, 15);
    await api.agendar(
      unidadeId: '1',
      servicoId: 'maca',
      duracao: 60,
      comCombo: false,
      terapeutaId: 'MAUATESTE',
      inicio: inicio,
      agora: agora(),
      usarRecompensa: true,
    );
    final nova = (await api.sessoes(agora: agora()))
        .firstWhere((s) => s.gratuita);
    await demo.alterarStatus(nova.id, StatusAtendimento.concluido);
    expect((await api.fidelidade(agora: agora())).saldoTotal, 0);

    await demo.alterarStatus(nova.id, StatusAtendimento.confirmado);
    await api.cancelarSessao(atendimentoId: nova.id, agora: agora());
    await api.cancelarSessao(atendimentoId: nova.id, agora: agora());
    final f = await api.fidelidade(agora: agora());
    expect(f.saldoTotal, 8);
    expect(f.recompensasDisponiveis, 1);
  });

  test('cenário sem conflitos de horário para o terapeuta no dia', () async {
    final d = soDia(agora());
    final lista = (await demo.buscarAtendimentos(d, d.add(const Duration(days: 1))))
        .where((a) => !a.status.inativo)
        .toList()
      ..sort((a, b) => a.inicio.compareTo(b.inicio));
    for (var i = 1; i < lista.length; i++) {
      expect(lista[i].inicio.isBefore(lista[i - 1].fim), isFalse,
          reason: '${lista[i - 1].pacienteNome} x ${lista[i].pacienteNome}');
    }
  });
}

DateTime soDia(DateTime d) => DateTime(d.year, d.month, d.day);
