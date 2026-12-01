import 'dart:io';

import 'package:dotenv/dotenv.dart';
import 'package:mysql_client/mysql_client.dart';

/// Cria um schema isolado (`rokuzen_demo` por padrão) no mesmo cluster TiDB
/// Cloud acadêmico, copiando APENAS o catálogo estrutural (`und` e `tpr`) e
/// criando as tabelas vazias (`usr`, `usrXund`, `cli`, `atd`, `events`) SEM
/// copiar nenhum cliente, atendimento ou usuário real da base original.
///
/// Uso:
///   dart run bin/criar_schema_demo.dart [--schema=rokuzen_demo]
///
/// Depois execute o seed de demonstração apontando para esse schema:
///   $env:DB_NAME='rokuzen_demo'; $env:ALLOW_DEMO_SEED='true'; dart run bin/preparar_apresentacao.dart --data=2026-12-01 --hora=09:00 --confirmar-demo
Future<void> main(List<String> args) async {
  var schemaDemo = 'rokuzen_demo';
  for (final arg in args) {
    if (arg.startsWith('--schema=')) {
      schemaDemo = arg.substring('--schema='.length).trim();
    }
  }

  if (!RegExp(r'^[a-zA-Z0-9_]+$').hasMatch(schemaDemo) ||
      schemaDemo.toLowerCase() == 'rokuzen') {
    stderr.writeln(
      'Erro: informe um nome de schema isolado válido (diferente de "rokuzen").',
    );
    exit(1);
  }

  final env = DotEnv(includePlatformEnvironment: true, quiet: true)..load();
  String? ler(String k) => Platform.environment[k] ?? env[k];

  final host = ler('DB_HOST');
  final port = int.parse(ler('DB_PORT') ?? '4000');
  final dbOrigem = ler('DB_NAME') ?? 'rokuzen';
  final user = ler('DB_USER');
  final password = ler('DB_PASSWORD');
  final secure = (ler('DB_SECURE') ?? 'true').toLowerCase() == 'true';

  if (host == null || user == null || password == null) {
    stderr.writeln('Erro: configure DB_HOST, DB_USER e DB_PASSWORD no .env.');
    exit(1);
  }

  final conn = await MySQLConnection.createConnection(
    host: host,
    port: port,
    userName: user,
    password: password,
    databaseName: dbOrigem,
    secure: secure,
  );
  await conn.connect();

  try {
    stdout.writeln('1) Criando schema isolado `$schemaDemo` (se não existir)...');
    await conn.execute('CREATE DATABASE IF NOT EXISTS `$schemaDemo`');

    // Tabelas legadas necessárias para o backend funcionar com 100% das features
    const tabelasEstrutura = [
      'usr',
      'und',
      'usrXund',
      'cli',
      'tpr',
      'atd',
      'events',
    ];

    for (final tabela in tabelasEstrutura) {
      stdout.writeln(
        '2) Garantindo estrutura de `$schemaDemo`.`$tabela` a partir de `$dbOrigem`.`$tabela` (sem dados pessoais)...',
      );
      await conn.execute(
        'CREATE TABLE IF NOT EXISTS `$schemaDemo`.`$tabela` LIKE `$dbOrigem`.`$tabela`',
      );
    }

    // Copia APENAS catálogo não-pessoal (unidades e tabela de preços/serviços)
    for (final catalogo in ['und', 'tpr']) {
      final countRes = await conn.execute(
        'SELECT COUNT(*) AS n FROM `$schemaDemo`.`$catalogo`',
      );
      final atual =
          int.tryParse(countRes.rows.first.colByName('n') ?? '0') ?? 0;
      if (atual == 0) {
        stdout.writeln(
          '3) Copiando catálogo estrutural (`$catalogo`) para `$schemaDemo`...',
        );
        await conn.execute(
          'INSERT IGNORE INTO `$schemaDemo`.`$catalogo` SELECT * FROM `$dbOrigem`.`$catalogo`',
        );
      } else {
        stdout.writeln(
          '3) Catálogo `$schemaDemo`.`$catalogo` já possui $atual registros (preservado).',
        );
      }
    }

    // Garante o usuário terapeuta de demonstração `mauateste` com senha `teste123`
    final existeMaua = await conn.execute(
      "SELECT usr_ukey FROM `$schemaDemo`.usr WHERE usr_001_c = 'mauateste' LIMIT 1",
    );
    if (existeMaua.rows.isEmpty) {
      await conn.execute(
        '''
        INSERT INTO `$schemaDemo`.usr
          (usr_ukey, usr_001_c, usr_002_c, usr_003_c, usr_010_c, usr_019_c, usr_038_c)
        VALUES
          ('MAUATESTE', 'mauateste', 'Terapeuta Teste Maua', 'teste123', '3', 'maua.teste@rokuzen.com.br', 'Mauá')
        ''',
      );
      stdout.writeln('4) Terapeuta fictício `mauateste` criado em `$schemaDemo`.');
    }

    stdout.writeln(
      '\n[OK] Schema isolado `$schemaDemo` pronto (0 registros reais de clientes copiados).',
    );
  } finally {
    await conn.close();
  }
  exit(0);
}
