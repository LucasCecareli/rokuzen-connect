import 'package:flutter/material.dart';

import '../../core/app_colors.dart';
import '../../core/app_config.dart';
import '../../core/app_text.dart';
import '../../data/repositorio.dart';
import '../../data/services/cliente_api_service.dart';
import '../../widgets/responsivo.dart';
import 'aba_agendar_cliente.dart';
import 'aba_fidelidade_cliente.dart';
import 'aba_historico_cliente.dart';
import 'aba_inicio_cliente.dart';
import 'folha_perfil_cliente.dart';

/// Área exclusiva do perfil Cliente:
/// - 4 abas: Início, Agendar sessão, Meu histórico e Selos de fidelidade;
/// - Desktop/Web (`>= 720px`): barra lateral verde escura (`#365329`) com
///   textos claros, item selecionado em verde mais claro e perfil/logout no rodapé;
/// - Mobile (`< 720px`): barra de navegação inferior responsiva com as 4 abas.
class TelaCliente extends StatefulWidget {
  const TelaCliente({super.key, required this.aoSair});
  final VoidCallback aoSair;

  @override
  State<TelaCliente> createState() => _TelaClienteState();
}

const _itensCliente = [
  (Icons.home_rounded, Icons.home_outlined, 'Início'),
  (Icons.calendar_month_rounded, Icons.calendar_month_outlined, 'Agendar sessão'),
  (Icons.history_rounded, Icons.history_outlined, 'Meu histórico'),
  (Icons.workspace_premium_rounded, Icons.workspace_premium_outlined, 'Selos de fidelidade'),
];

class _TelaClienteState extends State<TelaCliente> {
  final _api = ClienteApiService();

  int _aba = 0;
  late ClientePerfil _perfil = ClientePerfil(
    id: SessaoClienteAtiva.id ?? 'DEMOCLI01',
    login: SessaoClienteAtiva.login ?? 'mariana.costa',
    nome: SessaoClienteAtiva.nome ?? 'Mariana Costa',
    telefone: SessaoClienteAtiva.telefone ?? '(11) 98765-4321',
    email: SessaoClienteAtiva.email ?? 'mariana.costa@email.com',
    nascimento: SessaoClienteAtiva.nascimento ?? '1992-05-14',
    foto: SessaoClienteAtiva.foto ?? 'avatar:lotus',
  );

  List<SessaoCliente>? _sessoes;
  ResumoFidelidadeCliente? _fidelidade;
  bool _carregando = false;
  String? _erro;

  String? _servicoPreSelecionado;
  bool _usarRecompensaNoAgendamento = false;

  @override
  void initState() {
    super.initState();
    repositorio.addListener(_recarregarTudo);
    _recarregarTudo();
  }

  @override
  void dispose() {
    repositorio.removeListener(_recarregarTudo);
    super.dispose();
  }

  Future<void> _recarregarTudo() async {
    if (!mounted) return;
    setState(() {
      _carregando = true;
      _erro = null;
    });
    try {
      final ref = agora();
      final results = await Future.wait([
        _api.buscarPerfil(),
        _api.sessoes(agora: ref),
        _api.fidelidade(agora: ref),
      ]);
      if (!mounted) return;
      setState(() {
        _perfil = results[0] as ClientePerfil;
        _sessoes = results[1] as List<SessaoCliente>;
        _fidelidade = results[2] as ResumoFidelidadeCliente;
        _carregando = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _carregando = false;
        _erro = '$e';
      });
    }
  }

  void _selecionarAba(int i) {
    setState(() {
      _aba = i;
      if (i != 1) {
        _usarRecompensaNoAgendamento = false;
        _servicoPreSelecionado = null;
      }
    });
    _recarregarTudo();
  }

  void _irParaAgendar({String? servico, bool usarRecompensa = false}) {
    setState(() {
      _servicoPreSelecionado = servico;
      _usarRecompensaNoAgendamento = usarRecompensa;
      _aba = 1;
    });
  }

  void _atualizarPerfilLocal(ClientePerfil novo) {
    setState(() => _perfil = novo);
  }

  @override
  Widget build(BuildContext context) {
    final largo = ehTelaLarga(context);
    final abas = [
      AbaInicioCliente(
        perfil: _perfil,
        sessoes: _sessoes,
        fidelidade: _fidelidade,
        carregando: _carregando,
        erro: _erro,
        aoRecarregar: _recarregarTudo,
        aoIrParaAgendar: () => _irParaAgendar(),
        aoIrParaFidelidade: () => _selecionarAba(3),
        aoIrParaHistorico: () => _selecionarAba(2),
        aoAtualizarPerfil: _atualizarPerfilLocal,
        aoSair: widget.aoSair,
      ),
      AbaAgendarCliente(
        perfil: _perfil,
        fidelidade: _fidelidade,
        servicoPreSelecionado: _servicoPreSelecionado,
        usarRecompensaInicial: _usarRecompensaNoAgendamento,
        aoAgendamentoConfirmado: () {
          _recarregarTudo();
        },
        aoVerHistorico: () => _selecionarAba(2),
        ativa: _aba == 1,
        aoAtualizarPerfil: _atualizarPerfilLocal,
        aoSair: widget.aoSair,
      ),
      AbaHistoricoCliente(
        perfil: _perfil,
        sessoes: _sessoes,
        aoRecarregar: _recarregarTudo,
        aoAgendarNovamente: (servico) => _irParaAgendar(servico: servico),
        aoAtualizarPerfil: _atualizarPerfilLocal,
        aoSair: widget.aoSair,
      ),
      AbaFidelidadeCliente(
        perfil: _perfil,
        fidelidade: _fidelidade,
        aoRecarregar: _recarregarTudo,
        aoResgatarSessaoGratuita: () => _irParaAgendar(usarRecompensa: true),
        aoAtualizarPerfil: _atualizarPerfilLocal,
        aoSair: widget.aoSair,
      ),
    ];

    return Scaffold(
      backgroundColor: AppColors.fundo,
      body: Row(
        children: [
          if (largo)
            _BarraLateralCliente(
              atual: _aba,
              perfil: _perfil,
              aoSelecionar: _selecionarAba,
              aoAtualizarPerfil: _atualizarPerfilLocal,
              aoSair: widget.aoSair,
            ),
          Expanded(
            key: const ValueKey('conteudo-cliente'),
            child: IndexedStack(index: _aba, children: abas),
          ),
        ],
      ),
      bottomNavigationBar: largo
          ? null
          : _BarraInferiorCliente(
              atual: _aba,
              aoSelecionar: _selecionarAba,
            ),
    );
  }
}

/// Barra lateral verde escura (`#365329`) exclusiva do perfil Cliente (Desktop/Web).
class _BarraLateralCliente extends StatelessWidget {
  const _BarraLateralCliente({
    required this.atual,
    required this.perfil,
    required this.aoSelecionar,
    required this.aoAtualizarPerfil,
    required this.aoSair,
  });

  final int atual;
  final ClientePerfil perfil;
  final ValueChanged<int> aoSelecionar;
  final ValueChanged<ClientePerfil> aoAtualizarPerfil;
  final VoidCallback aoSair;

  static const Color _verdeLateral = Color(0xFF365329);
  static const Color _verdeSelecionado = Color(0xFF4A6E38);

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 260,
      color: _verdeLateral,
      child: SafeArea(
        right: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 24, 16, 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                decoration: BoxDecoration(
                  color: AppColors.superficie,
                  borderRadius: BorderRadius.circular(16),
                ),
                alignment: Alignment.centerLeft,
                child: Image.asset(
                  'assets/images/rokuzen_logo.png',
                  height: 36,
                  fit: BoxFit.contain,
                  filterQuality: FilterQuality.medium,
                ),
              ),
              const SizedBox(height: 12),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8),
                child: Text(
                  'ESPAÇO DO CLIENTE',
                  style: AppText.sobretitulo(const Color(0xFFCDE59A)),
                ),
              ),
              const SizedBox(height: 16),
              for (var i = 0; i < _itensCliente.length; i++) ...[
                _ItemLateralCliente(
                  icone: i == atual ? _itensCliente[i].$1 : _itensCliente[i].$2,
                  rotulo: _itensCliente[i].$3,
                  selecionado: i == atual,
                  corSelecionado: _verdeSelecionado,
                  aoTocar: () => aoSelecionar(i),
                ),
                const SizedBox(height: 6),
              ],
              const Spacer(),
              Divider(
                height: 24,
                thickness: 1,
                color: Colors.white.withValues(alpha: 0.14),
              ),
              Material(
                color: Colors.transparent,
                borderRadius: BorderRadius.circular(14),
                child: InkWell(
                  onTap: () => abrirPerfilCliente(
                    context,
                    perfilInicial: perfil,
                    aoAtualizar: aoAtualizarPerfil,
                    aoSair: aoSair,
                  ),
                  borderRadius: BorderRadius.circular(14),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 8,
                    ),
                    child: Row(
                      children: [
                        AvatarClienteWidget(
                          nome: perfil.nome,
                          foto: perfil.foto,
                          tamanho: 40,
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                perfil.nome,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: AppText.s(
                                  14,
                                  peso: FontWeight.w700,
                                  altura: 18,
                                  cor: Colors.white,
                                ),
                              ),
                              Text(
                                'Cliente · Clube Rokuzen',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: AppText.s(
                                  12,
                                  altura: 16,
                                  cor: const Color(0xFFCDE59A),
                                ),
                              ),
                            ],
                          ),
                        ),
                        Icon(
                          Icons.chevron_right_rounded,
                          size: 18,
                          color: Colors.white.withValues(alpha: 0.7),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 10),
              OutlinedButton.icon(
                onPressed: aoSair,
                style: OutlinedButton.styleFrom(
                  foregroundColor: Colors.white,
                  side: BorderSide(color: Colors.white.withValues(alpha: 0.25)),
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
                icon: const Icon(Icons.logout_rounded, size: 18),
                label: Text(
                  'Sair',
                  style: AppText.s(13, peso: FontWeight.w700, cor: Colors.white),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ItemLateralCliente extends StatelessWidget {
  const _ItemLateralCliente({
    required this.icone,
    required this.rotulo,
    required this.selecionado,
    required this.corSelecionado,
    required this.aoTocar,
  });

  final IconData icone;
  final String rotulo;
  final bool selecionado;
  final Color corSelecionado;
  final VoidCallback aoTocar;

  @override
  Widget build(BuildContext context) {
    final corTexto =
        selecionado ? Colors.white : Colors.white.withValues(alpha: 0.78);
    final corIcone =
        selecionado ? const Color(0xFFCDE59A) : Colors.white.withValues(alpha: 0.78);

    return Material(
      color: selecionado ? corSelecionado : Colors.transparent,
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        onTap: aoTocar,
        borderRadius: BorderRadius.circular(16),
        child: Container(
          height: 50,
          padding: const EdgeInsets.symmetric(horizontal: 14),
          child: Row(
            children: [
              Icon(icone, size: 22, color: corIcone),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  rotulo,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppText.s(
                    14,
                    peso: selecionado ? FontWeight.w700 : FontWeight.w500,
                    cor: corTexto,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _BarraInferiorCliente extends StatelessWidget {
  const _BarraInferiorCliente({
    required this.atual,
    required this.aoSelecionar,
  });

  final int atual;
  final ValueChanged<int> aoSelecionar;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(
        color: AppColors.superficie,
        border: Border(top: BorderSide(color: AppColors.borda)),
      ),
      child: SafeArea(
        top: false,
        child: SizedBox(
          height: 68,
          child: Row(
            children: [
              for (var i = 0; i < _itensCliente.length; i++)
                Expanded(
                  child: InkWell(
                    onTap: () => aoSelecionar(i),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Container(
                          width: 56,
                          height: 30,
                          decoration: BoxDecoration(
                            color: i == atual
                                ? AppColors.primariaSuave
                                : Colors.transparent,
                            borderRadius: BorderRadius.circular(15),
                          ),
                          child: Icon(
                            i == atual
                                ? _itensCliente[i].$1
                                : _itensCliente[i].$2,
                            size: 22,
                            color: i == atual
                                ? const Color(0xFF365329)
                                : AppColors.textoSuave,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          i == 1
                              ? 'Agendar'
                              : (i == 2
                                  ? 'Histórico'
                                  : (i == 3 ? 'Fidelidade' : _itensCliente[i].$3)),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppText.s(
                            11,
                            peso: i == atual ? FontWeight.w700 : FontWeight.w500,
                            cor: i == atual
                                ? const Color(0xFF365329)
                                : AppColors.textoSuave,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
