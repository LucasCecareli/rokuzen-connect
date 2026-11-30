import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../../core/app_colors.dart';
import '../../core/app_text.dart';
import '../../core/formatadores.dart';
import '../../data/services/cliente_api_service.dart';
import '../../widgets/campos.dart';
import '../../widgets/componentes.dart';
import '../../widgets/folhas.dart';

/// Abre a folha de perfil pessoal do Cliente (com edição de nome, telefone,
/// e-mail, foto/avatar e botão para sair da conta).
Future<void> abrirPerfilCliente(
  BuildContext context, {
  required ClientePerfil perfilInicial,
  required ValueChanged<ClientePerfil> aoAtualizar,
  required VoidCallback aoSair,
}) {
  return abrirFolha<void>(
    context,
    builder: (_) => _FolhaPerfilCliente(
      perfilInicial: perfilInicial,
      aoAtualizar: aoAtualizar,
      aoSair: aoSair,
    ),
  );
}

class _FolhaPerfilCliente extends StatefulWidget {
  const _FolhaPerfilCliente({
    required this.perfilInicial,
    required this.aoAtualizar,
    required this.aoSair,
  });

  final ClientePerfil perfilInicial;
  final ValueChanged<ClientePerfil> aoAtualizar;
  final VoidCallback aoSair;

  @override
  State<_FolhaPerfilCliente> createState() => _FolhaPerfilClienteState();
}

class _FolhaPerfilClienteState extends State<_FolhaPerfilCliente> {
  final _api = ClienteApiService();
  late final TextEditingController _nome;
  late final TextEditingController _telefone;
  late final TextEditingController _email;

  String? _foto;
  bool _editandoFoto = false;
  bool _salvando = false;
  String? _erro;
  String? _sucesso;

  static const _avatares = [
    ('avatar:lotus', 'Lótus', Icons.spa_rounded, Color(0xFF6B8E23)),
    ('avatar:leaf', 'Folha', Icons.eco_rounded, Color(0xFF2E8B57)),
    ('avatar:zen', 'Zen', Icons.self_improvement_rounded, Color(0xFF4A7043)),
    ('avatar:sun', 'Energia', Icons.wb_sunny_rounded, Color(0xFFD97706)),
    ('avatar:care', 'Cuidado', Icons.favorite_rounded, Color(0xFFBE185D)),
    ('avatar:spark', 'Brilho', Icons.auto_awesome_rounded, Color(0xFF4338CA)),
  ];

  @override
  void initState() {
    super.initState();
    _nome = TextEditingController(text: widget.perfilInicial.nome);
    _telefone = TextEditingController(text: widget.perfilInicial.telefone);
    _email = TextEditingController(text: widget.perfilInicial.email ?? '');
    _foto = widget.perfilInicial.foto;
  }

  @override
  void dispose() {
    _nome.dispose();
    _telefone.dispose();
    _email.dispose();
    super.dispose();
  }

  Future<void> _escolherDaGaleria() async {
    try {
      final picker = ImagePicker();
      final img = await picker.pickImage(
        source: ImageSource.gallery,
        maxWidth: 400,
        maxHeight: 400,
        imageQuality: 80,
      );
      if (img == null) return;
      final bytes = await img.readAsBytes();
      if (!mounted) return;
      setState(() {
        _foto = 'data:image/jpeg;base64,${base64Encode(bytes)}';
        _editandoFoto = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _erro =
            'Não foi possível abrir a galeria neste dispositivo. Você pode escolher um avatar ilustrado.';
      });
    }
  }

  Future<void> _salvar() async {
    if (_salvando) return;
    final nome = _nome.text.trim();
    final telefone = _telefone.text.trim();
    if (nome.isEmpty) {
      setState(() => _erro = 'Informe seu nome.');
      return;
    }
    if (telefone.isEmpty) {
      setState(() => _erro = 'Informe seu telefone.');
      return;
    }

    setState(() {
      _salvando = true;
      _erro = null;
      _sucesso = null;
    });

    try {
      final atualizado = await _api.atualizarPerfil(
        nome: nome,
        telefone: telefone,
        email: _email.text.trim().isEmpty ? null : _email.text.trim(),
        foto: _foto,
        atualizarFoto: true,
      );
      if (!mounted) return;
      widget.aoAtualizar(atualizado);
      setState(() {
        _salvando = false;
        _sucesso = 'Seus dados foram atualizados com sucesso!';
      });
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
    final p = widget.perfilInicial;
    return FolhaFormulario(
      titulo: 'Meu Perfil',
      subtitulo: 'Gerencie seus dados pessoais e preferências no Clube Rokuzen.',
      aoFechar: () => Navigator.of(context).pop(),
      children: [
        Center(
          child: Column(
            children: [
              GestureDetector(
                onTap: () => setState(() => _editandoFoto = !_editandoFoto),
                child: Stack(
                  children: [
                    AvatarClienteWidget(
                      nome: _nome.text.isEmpty ? p.nome : _nome.text,
                      foto: _foto,
                      tamanho: 80,
                    ),
                    Positioned(
                      right: 0,
                      bottom: 0,
                      child: Container(
                        width: 28,
                        height: 28,
                        decoration: BoxDecoration(
                          color: const Color(0xFF365329),
                          shape: BoxShape.circle,
                          border: Border.all(color: Colors.white, width: 2),
                        ),
                        child: const Icon(
                          Icons.camera_alt_rounded,
                          size: 14,
                          color: Colors.white,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 8),
              TextButton.icon(
                onPressed: () => setState(() => _editandoFoto = !_editandoFoto),
                icon: Icon(
                  _editandoFoto
                      ? Icons.keyboard_arrow_up_rounded
                      : Icons.edit_rounded,
                  size: 16,
                  color: AppColors.primariaForte,
                ),
                label: Text(
                  _editandoFoto ? 'Fechar opções de foto' : 'Alterar foto ou avatar',
                  style: AppText.s(
                    13,
                    peso: FontWeight.w700,
                    cor: AppColors.primariaForte,
                  ),
                ),
              ),
            ],
          ),
        ),
        if (_editandoFoto) ...[
          const SizedBox(height: 8),
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: AppColors.primariaSuave.withValues(alpha: 0.55),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: AppColors.borda),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                OutlinedButton.icon(
                  onPressed: _escolherDaGaleria,
                  icon: const Icon(Icons.photo_library_rounded, size: 18),
                  label: const Text('Escolher foto da galeria / arquivo'),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: AppColors.primariaEscura,
                    side: const BorderSide(color: AppColors.primariaForte),
                    padding: const EdgeInsets.symmetric(vertical: 12),
                  ),
                ),
                const SizedBox(height: 12),
                Text(
                  'Ou escolha um avatar ilustrado:',
                  style: AppText.s(12, peso: FontWeight.w600, cor: AppColors.textoSuave),
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 12,
                  runSpacing: 10,
                  alignment: WrapAlignment.center,
                  children: [
                    for (final (chave, rotulo, icone, cor) in _avatares)
                      InkWell(
                        onTap: () => setState(() => _foto = chave),
                        borderRadius: BorderRadius.circular(12),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Container(
                              width: 44,
                              height: 44,
                              decoration: BoxDecoration(
                                color: cor,
                                shape: BoxShape.circle,
                                border: Border.all(
                                  color: _foto == chave
                                      ? AppColors.texto
                                      : Colors.white,
                                  width: _foto == chave ? 3 : 1.5,
                                ),
                              ),
                              child: Icon(icone, color: Colors.white, size: 22),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              rotulo,
                              style: AppText.s(
                                11,
                                peso: _foto == chave
                                    ? FontWeight.w700
                                    : FontWeight.w500,
                                cor: AppColors.textoSecundario,
                              ),
                            ),
                          ],
                        ),
                      ),
                  ],
                ),
                if (_foto != null && _foto!.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Align(
                    alignment: Alignment.centerRight,
                    child: TextButton.icon(
                      onPressed: () => setState(() => _foto = null),
                      icon: const Icon(
                        Icons.delete_outline_rounded,
                        size: 16,
                        color: AppColors.erro,
                      ),
                      label: Text(
                        'Remover foto (usar iniciais)',
                        style: AppText.s(12, peso: FontWeight.w600, cor: AppColors.erro),
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
        const SizedBox(height: 16),
        CampoTexto(
          rotulo: 'Nome completo',
          controller: _nome,
          icone: Icons.person_outline_rounded,
          dica: 'Seu nome completo',
        ),
        const SizedBox(height: 14),
        CampoTexto(
          rotulo: 'Telefone / WhatsApp',
          controller: _telefone,
          icone: Icons.phone_outlined,
          dica: '(11) 99999-9999',
          teclado: TextInputType.phone,
          formatadores: [MascaraTelefoneFormatter()],
        ),
        const SizedBox(height: 14),
        CampoTexto(
          rotulo: 'E-mail',
          controller: _email,
          icone: Icons.mail_outline_rounded,
          dica: 'seu.email@exemplo.com',
          teclado: TextInputType.emailAddress,
        ),
        if (_erro != null) ...[
          const SizedBox(height: 14),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: AppColors.erroFundo,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Text(
              _erro!,
              style: AppText.s(13, peso: FontWeight.w600, cor: AppColors.erroTexto),
            ),
          ),
        ],
        if (_sucesso != null) ...[
          const SizedBox(height: 14),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: AppColors.primariaSuave,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Row(
              children: [
                const Icon(
                  Icons.check_circle_rounded,
                  size: 18,
                  color: AppColors.primariaEscura,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    _sucesso!,
                    style: AppText.s(
                      13,
                      peso: FontWeight.w600,
                      cor: AppColors.primariaEscura,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
        const SizedBox(height: 20),
        BotaoPrimario(
          rotulo: _salvando ? 'Salvando...' : 'Salvar alterações',
          icone: Icons.check_rounded,
          carregando: _salvando,
          aoPressionar: _salvar,
        ),
        const SizedBox(height: 12),
        OutlinedButton.icon(
          onPressed: () {
            Navigator.of(context).pop();
            widget.aoSair();
          },
          icon: const Icon(Icons.logout_rounded, size: 18, color: AppColors.erro),
          label: Text(
            'Sair da conta',
            style: AppText.s(14, peso: FontWeight.w700, cor: AppColors.erro),
          ),
          style: OutlinedButton.styleFrom(
            side: const BorderSide(color: AppColors.borda),
            padding: const EdgeInsets.symmetric(vertical: 14),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(14),
            ),
          ),
        ),
      ],
    );
  }
}

/// Avatar circular do Cliente (suporta iniciais, presets `avatar:*` / `preset_*` e Base64).
class AvatarClienteWidget extends StatelessWidget {
  const AvatarClienteWidget({
    super.key,
    required this.nome,
    this.foto,
    this.tamanho = 44,
  });

  final String nome;
  final String? foto;
  final double tamanho;

  @override
  Widget build(BuildContext context) {
    final f = foto?.trim();
    if (f != null && f.isNotEmpty) {
      if (f.startsWith('data:image')) {
        try {
          final bytes = base64Decode(f.split(',').last);
          return ClipOval(
            child: Image.memory(
              bytes,
              width: tamanho,
              height: tamanho,
              fit: BoxFit.cover,
              errorBuilder: (_, _, _) => _circuloIniciais(),
            ),
          );
        } catch (_) {
          return _circuloIniciais();
        }
      }

      final preset = switch (f) {
        'avatar:lotus' || 'preset_lotus' => (Icons.spa_rounded, const Color(0xFF6B8E23)),
        'avatar:leaf' || 'preset_folha' => (Icons.eco_rounded, const Color(0xFF2E8B57)),
        'avatar:zen' || 'preset_zen' =>
          (Icons.self_improvement_rounded, const Color(0xFF4A7043)),
        'avatar:sun' || 'preset_sol' =>
          (Icons.wb_sunny_rounded, const Color(0xFFD97706)),
        'avatar:care' || 'preset_massagem' =>
          (Icons.favorite_rounded, const Color(0xFFBE185D)),
        'avatar:spark' || 'preset_estrela' =>
          (Icons.auto_awesome_rounded, const Color(0xFF4338CA)),
        _ => null,
      };
      if (preset != null) {
        return Container(
          width: tamanho,
          height: tamanho,
          decoration: BoxDecoration(
            color: preset.$2,
            shape: BoxShape.circle,
            border: Border.all(color: Colors.white, width: 2),
          ),
          child: Icon(preset.$1, color: Colors.white, size: tamanho * 0.5),
        );
      }
    }
    return _circuloIniciais();
  }

  Widget _circuloIniciais() {
    return Container(
      width: tamanho,
      height: tamanho,
      decoration: BoxDecoration(
        color: AppColors.primaria,
        shape: BoxShape.circle,
        border: Border.all(color: Colors.white, width: 2),
      ),
      alignment: Alignment.center,
      child: Text(
        iniciais(nome.isEmpty ? 'Cliente' : nome),
        style: AppText.s(
          tamanho * 0.34,
          peso: FontWeight.w700,
          cor: AppColors.sobrePrimaria,
        ),
      ),
    );
  }
}
