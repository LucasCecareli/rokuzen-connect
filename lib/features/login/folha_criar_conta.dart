import 'package:flutter/material.dart';

import '../../core/app_colors.dart';
import '../../core/app_text.dart';
import '../../core/formatadores.dart';
import '../../data/services/cadastro_cliente_api_service.dart';
import '../../widgets/campos.dart';
import '../../widgets/componentes.dart';
import '../../widgets/folhas.dart';

/// Abre o card "Criar conta" (só para clientes). Devolve o usuário e a
/// senha da conta criada, para a tela de login entrar em seguida, ou null
/// se o card foi fechado.
Future<({String login, String senha})?> abrirCriarConta(BuildContext context) {
  return abrirFolha<({String login, String senha})>(
    context,
    builder: (_) => const _FolhaCriarConta(),
  );
}

class _FolhaCriarConta extends StatefulWidget {
  const _FolhaCriarConta();

  @override
  State<_FolhaCriarConta> createState() => _FolhaCriarContaState();
}

class _FolhaCriarContaState extends State<_FolhaCriarConta> {
  final _api = CadastroClienteApiService();
  final _nome = TextEditingController();
  final _telefone = TextEditingController();
  final _email = TextEditingController();
  final _login = TextEditingController();
  final _senha = TextEditingController();
  final _confirmacao = TextEditingController();

  bool _ocupado = false;
  bool _mostrarSenha = false;
  final Map<String, String?> _erros = {};
  String? _erroGeral;

  @override
  void dispose() {
    for (final c in [_nome, _telefone, _email, _login, _senha, _confirmacao]) {
      c.dispose();
    }
    super.dispose();
  }

  void _limpar(String campo) {
    if (_erros[campo] != null || _erroGeral != null) {
      setState(() {
        _erros[campo] = null;
        _erroGeral = null;
      });
    }
  }

  bool _validar() {
    final nome = _nome.text.trim();
    final tel = _telefone.text.replaceAll(RegExp(r'\D'), '');
    final email = _email.text.trim();
    final login = _login.text.trim().toLowerCase();
    final senha = _senha.text;
    final erros = <String, String?>{
      'nome': nome.length < 3 ? 'Informe seu nome completo' : null,
      'telefone': tel.length < 10 || tel.length > 11
          ? 'Informe o telefone com DDD'
          : null,
      'email': RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(email)
          ? null
          : 'Digite um e-mail válido',
      'login': RegExp(r'^[a-z0-9._-]{3,30}$').hasMatch(login)
          ? null
          : 'Use de 3 a 30 letras, números, ponto ou hífen (sem espaços)',
      'senha': senha.length < 6
          ? 'A senha precisa ter pelo menos 6 caracteres'
          : senha.length > 50
              ? 'Use no máximo 50 caracteres'
              : null,
    };
    erros['confirmacao'] = erros['senha'] == null && _confirmacao.text != senha
        ? 'As senhas não são iguais'
        : null;
    setState(() {
      _erros
        ..clear()
        ..addAll(erros);
    });
    return erros.values.every((e) => e == null);
  }

  Future<void> _criar() async {
    if (_ocupado || !_validar()) return;
    setState(() {
      _ocupado = true;
      _erroGeral = null;
    });
    final login = _login.text.trim().toLowerCase();
    try {
      await _api.criarConta(
        nome: _nome.text,
        telefone: _telefone.text,
        email: _email.text,
        login: login,
        senha: _senha.text,
      );
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _ocupado = false;
        _erroGeral = '$e';
      });
      return;
    }
    if (mounted) {
      Navigator.of(context).pop((login: login, senha: _senha.text));
    }
  }

  Widget _botaoVerSenha() => BotaoIcone(
        icone: _mostrarSenha
            ? Icons.visibility_off_outlined
            : Icons.visibility_outlined,
        dica: _mostrarSenha ? 'Ocultar senha' : 'Mostrar senha',
        cor: AppColors.textoSuave,
        tamanhoIcone: 22,
        aoPressionar: () => setState(() => _mostrarSenha = !_mostrarSenha),
      );

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: !_ocupado,
      child: FolhaFormulario(
        titulo: 'Criar conta',
        subtitulo: 'Crie seu acesso de cliente para agendar sessões e '
            'acompanhar seus selos do Clube Rokuzen.',
        aoFechar: _ocupado ? null : () => Navigator.of(context).pop(),
        children: [
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: AppColors.primariaSuave,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Icon(Icons.info_outline_rounded,
                    size: 18, color: AppColors.primariaForte),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Somente para clientes. Terapeutas recebem o acesso pela '
                    'administração da Rokuzen.',
                    style: AppText.s(13,
                        altura: 18, cor: AppColors.primariaEscura),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),
          CampoTexto(
            rotulo: 'Nome completo',
            controller: _nome,
            icone: Icons.person_outline_rounded,
            dica: 'Seu nome e sobrenome',
            erro: _erros['nome'],
            habilitado: !_ocupado,
            teclado: TextInputType.name,
            acaoTeclado: TextInputAction.next,
            autofill: const [AutofillHints.name],
            aoMudar: (_) => _limpar('nome'),
          ),
          const SizedBox(height: 16),
          CampoTexto(
            rotulo: 'Telefone / WhatsApp',
            controller: _telefone,
            icone: Icons.phone_outlined,
            dica: '(11) 91234-5678',
            erro: _erros['telefone'],
            habilitado: !_ocupado,
            teclado: TextInputType.phone,
            formatadores: [MascaraTelefoneFormatter()],
            acaoTeclado: TextInputAction.next,
            autofill: const [AutofillHints.telephoneNumber],
            aoMudar: (_) => _limpar('telefone'),
          ),
          const SizedBox(height: 16),
          CampoTexto(
            rotulo: 'E-mail',
            controller: _email,
            icone: Icons.mail_outline_rounded,
            dica: 'email@exemplo.com',
            erro: _erros['email'],
            habilitado: !_ocupado,
            teclado: TextInputType.emailAddress,
            acaoTeclado: TextInputAction.next,
            autofill: const [AutofillHints.email],
            aoMudar: (_) => _limpar('email'),
          ),
          const SizedBox(height: 16),
          CampoTexto(
            rotulo: 'Usuário',
            controller: _login,
            icone: Icons.alternate_email_rounded,
            dica: 'Ex.: ana.souza',
            indicacao: 'Você também pode entrar com o e-mail',
            erro: _erros['login'],
            habilitado: !_ocupado,
            acaoTeclado: TextInputAction.next,
            autofill: const [AutofillHints.newUsername],
            aoMudar: (_) => _limpar('login'),
          ),
          const SizedBox(height: 16),
          CampoTexto(
            rotulo: 'Senha',
            controller: _senha,
            icone: Icons.lock_outline_rounded,
            dica: 'Mínimo de 6 caracteres',
            erro: _erros['senha'],
            ocultar: !_mostrarSenha,
            habilitado: !_ocupado,
            acaoTeclado: TextInputAction.next,
            autofill: const [AutofillHints.newPassword],
            aoMudar: (_) => _limpar('senha'),
            sufixo: _botaoVerSenha(),
          ),
          const SizedBox(height: 16),
          CampoTexto(
            rotulo: 'Confirmar senha',
            controller: _confirmacao,
            icone: Icons.lock_outline_rounded,
            dica: 'Digite a senha de novo',
            erro: _erros['confirmacao'],
            ocultar: !_mostrarSenha,
            habilitado: !_ocupado,
            acaoTeclado: TextInputAction.done,
            aoMudar: (_) => _limpar('confirmacao'),
            aoEnviar: (_) => _criar(),
          ),
          if (_erroGeral != null) ...[
            const SizedBox(height: 16),
            Semantics(liveRegion: true, child: ErroCampo(_erroGeral!)),
          ],
          const SizedBox(height: 24),
          BotaoPrimario(
            rotulo: _ocupado ? 'Criando conta…' : 'Criar conta e entrar',
            icone: Icons.person_add_alt_1_rounded,
            carregando: _ocupado,
            aoPressionar: _criar,
          ),
        ],
      ),
    );
  }
}
