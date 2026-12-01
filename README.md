<div align="center">
  <img src="assets/images/rokuzen_logo.png" alt="Rokuzen Connect" width="240" />

  # Rokuzen Connect

  **Plataforma Multiplataforma de Gestão de Atendimentos, Agenda, Pacientes e Escalas para Terapeutas e Administração da Rede Rokuzen**

  *Projeto Integrador Interdisciplinar (TTI206) — Instituto Mauá de Tecnologia (IMT)*

  ![Flutter](https://img.shields.io/badge/Flutter-3.x-02569B?logo=flutter&logoColor=white)
  ![Dart](https://img.shields.io/badge/Dart-3.11+-0175C2?logo=dart&logoColor=white)
  ![Shelf](https://img.shields.io/badge/Backend-Dart%20Shelf-00B4AB?logo=dart&logoColor=white)
  ![TiDB / MySQL](https://img.shields.io/badge/Database-TiDB%20Cloud%20%2F%20MySQL-4479A1?logo=mysql&logoColor=white)
  ![Tests](https://img.shields.io/badge/Testes-64%2F64%20Aprovados-4A6B16)
</div>

---

## Sumário

1. [Contextualização, Problema e Objetivos](#1-contextualização-problema-e-objetivos)
2. [Perfis e Funcionalidades](#2-perfis-e-funcionalidades)
3. [Screenshots Reais da Aplicação](#3-screenshots-reais-da-aplicação)
4. [Tecnologias Utilizadas](#4-tecnologias-utilizadas)
5. [Arquitetura do Sistema](#5-arquitetura-do-sistema)
6. [Integração com o Banco de Dados](#6-integração-com-o-banco-de-dados)
7. [Estrutura do Projeto](#7-estrutura-do-projeto)
8. [Configuração das Variáveis de Ambiente](#8-configuração-das-variáveis-de-ambiente)
9. [Instalação e Execução](#9-instalação-e-execução)
10. [Compatibilidade Multiplataforma (Android, iOS, Web/PWA e Desktop)](#10-compatibilidade-multiplataforma-android-ios-webpwa-e-desktop)
11. [Resultados dos Testes Automatizados](#11-resultados-dos-testes-automatizados)
12. [Limitações Conhecidas e Melhorias Futuras](#12-limitações-conhecidas-e-melhorias-futuras)
13. [Equipe de Desenvolvimento](#13-equipe-de-desenvolvimento)

---

## 1. Contextualização, Problema e Objetivos

### Contextualização
A **Rokuzen** é uma rede especializada em massoterapia e terapias orientais (*Quick Massage*, *Maca*, *Reflexologia Podal* e *Auriculoterapia*) com unidades distribuídas em shoppings centers (como *Golden Square*, *Grand Plaza*, *Mooca Plaza* e *West Plaza*).

### O Problema
O ecossistema legado de banco de dados da rede armazena o cadastro de clientes, serviços, tabelas de preços, escalas e atendimentos, porém os terapeutas e gestores careciam de uma interface móvel e multiplataforma moderna, responsiva e integrada em tempo real para:
- Acompanhar a fila de sessões do dia com progresso cronometrado em tempo real;
- Visualizar a agenda diária e semanal sincronizada com a escala oficial de cada unidade;
- Consultar o histórico de sessões e entrar em contato rápido com pacientes;
- Gerenciar horários disponíveis para atendimentos particulares sem conflitar com o expediente oficial na Rokuzen;
- Permitir à administração agendar sessões respeitando automaticamente a disponibilidade e escala dos terapeutas por unidade.

### Objetivos
Desenvolver o **Rokuzen Connect**, uma solução composta por um aplicativo multiplataforma em **Flutter** (Mobile, Web/PWA e Desktop) e uma **API REST em Dart (Shelf)** conectada via SSL/TLS ao banco de dados **MySQL / TiDB Cloud**, preservando 100% da integridade das tabelas legadas por meio de tabelas satélite dedicadas (`app_*`).

---

## 2. Perfis e Funcionalidades

### 2.1. Perfil Terapeuta
- **Autenticação e Recuperação de Acesso:**
  - Login integrado ao banco (`usr_010_c = '3'` com validação de vínculo em `usrXund` ou escala `events`);
  - Opção *"Lembrar de mim"* (armazena apenas o login localmente, nunca a senha);
  - Fluxo *"Esqueci minha senha"* com verificação de e-mail cadastrado e redefinição de senha.
- **Início (Resumo Operacional do Dia):**
  - Anel de progresso diário (`concluídos / total ativo`) e exibição do expediente e unidade do dia;
  - Card de **Próximo Atendimento** com contagem regressiva dinâmica e botão *"Iniciar atendimento"*;
  - Card escuro **Em Andamento** com indicador pulsante e barra de progresso calculada a partir do horário real de início (`iniciado_em`), com atualização automática;
  - **Linha do Dia** interativa com marcador *"AGORA"* e folha de detalhes com opção de baixa por **"Cliente ausente"** (`faltou`).
- **Minha Agenda (Visões Dia e Semana):**
  - Alternância fluida entre **Dia** (linha do tempo detalhada) e **Semana** (agrupamento dos 7 dias com resumo inteligente de turnos);
  - Navegação entre semanas e atalho rápido *"Hoje"*.
- **Meus Pacientes e Histórico:**
  - Listagem paginada dos pacientes vinculados à terapeuta (atendidos por ela ou cadastrados via app);
  - Busca instantânea insensível a acentos por nome ou telefone e ordenação por *Recentes* ou *A–Z*;
  - Cadastro e edição de pacientes com máscara de telefone e seletor de data de nascimento;
  - **Perfil do Paciente** com atalhos diretos para **Ligar** (`tel:`) e **WhatsApp** (`https://wa.me/`), métricas de sessões realizadas e **Histórico Completo** agrupado por mês.
- **Minha Disponibilidade (Atendimentos Particulares):**
  - Calendário mensal e semanal expansível;
  - Bloqueio visual listrado automático do **Expediente Rokuzen** na linha do tempo;
  - Adição de horários particulares com opção de repetição semanal, detecção automática de conflitos/sobreposições, edição, exclusão e ação *"Desfazer"*.
- **Perfil do Terapeuta:**
  - Exibição de dados reais (nome, unidade, turno do dia, ID e status da conexão TiDB Cloud);
  - Personalização de foto de perfil via galeria/arquivos do dispositivo (`image_picker`) ou avatares ilustrados temáticos, com persistência no banco (`app_perfil`) e cache local instantâneo.

### 2.2. Perfil Administrador
- **Gestão de Agendamentos:**
  - Visualização diária de agendamentos com filtro por unidade (*Todas as unidades*, *Golden Square*, *Grand Plaza*, *Mooca Plaza*, *West Plaza*, etc.);
  - **Novo Agendamento em 6 etapas** (espelhando o fluxo de agendamento da Rokuzen):
    1. Seleção da Unidade;
    2. Seleção do Serviço (*Quick Massage*, *Maca*, *Reflexologia Podal*, *Auriculoterapia*);
    3. Seleção da Duração e preço (com oferta automática do **Combo de Auriculoterapia +10 min** na Reflexologia Podal);
    4. Escolha da Data;
    5. Seleção de Terapeuta e Horário Livre (calculado cruzando escala `events`, `app_escala` e atendimentos ativos do dia);
    6. Busca ou cadastro rápido do Paciente e confirmação com resumo completo.
  - Cancelamento de agendamentos com liberação imediata do horário.
- **Gestão de Terapeutas:**
  - Listagem, busca, cadastro e edição de terapeutas (nome, apelido, login, senha, e-mail, unidades vinculadas em `usrXund` e escala de trabalho em `app_escala`);
  - Exclusão segura (bloqueia exclusão caso o terapeuta possua agendamentos futuros ativos).
- **Gestão Geral de Pacientes:**
  - Busca global na base `cli`, cadastro, edição e exclusão protegida contra agendamentos futuros.

### 2.3. Perfil Cliente e Programa Clube Rokuzen
- **Autenticação e Segurança:**
  - Login integrado na tela unificada do app via tabela satélite `app_cliente_conta` (senhas armazenadas com hash `PBKDF2-HMAC-SHA256` de 10.000 iterações e sal aleatório);
  - Autorização de todas as rotas `/cliente/*` protegida por **token assinado (`HMAC-SHA256`)** via `clienteMiddleware` (o backend extrai o `cli_ukey` exclusivamente da assinatura do token, impedindo acesso a dados de outros clientes).
- **Início (Espaço do Cliente):**
  - Saudação personalizada com data por extenso e mensagem de bem-estar;
  - Card de resumo do **Clube Rokuzen** (`7 de 8 selos`, barra de progresso e atalho rápido);
  - Card de **Próxima Sessão** (ou **Sessão em Andamento**) com serviço, horário, unidade, terapeuta e folha de detalhes;
  - Botão de destaque *"Agendar nova sessão"*.
- **Agendar Sessão (Autoagendamento Integrado):**
  - Fluxo em 5 etapas reutilizando o catálogo oficial e a disponibilidade real dos terapeutas:
    1. Unidade Rokuzen;
    2. Serviço, duração e opção de **Combo Auriculoterapia (+10 min)** na Reflexologia Podal;
    3. Seleção de data futura;
    4. Escolha de terapeuta e horário livre em tempo real;
    5. Revisão com opção de aplicar **Recompensa Clube Rokuzen (8 selos → R\$ 0,00)** e confirmação sincronizada com a agenda do Terapeuta e painel do Administrador.
- **Meu Histórico:**
  - Filtros rápidos (*Todas*, *Próximas*, *Concluídas* e *Canceladas*);
  - Indicação de sessões gratuitas e selos conquistados (`+1 selo Clube Rokuzen`);
  - Botão *"Agendar novamente"* (pré-seleciona o serviço) e cancelamento de sessões futuras com confirmação e **devolução automática única dos 8 selos** caso tenha utilizado recompensa.
- **Selos de Fidelidade — Clube Rokuzen:**
  - Cartão digital verde escuro (`#365329`) com **8 espaços circulares** em duas linhas de quatro;
  - Regras auditáveis no backend (`app_fidelidade_movimento` com constraint única `(atd_ukey, tipo)`): cada sessão paga concluída gera 1 selo; a cada 8 selos, libera 1 sessão gratuita em qualquer serviço; preserva selos excedentes; sessões gratuitas, futuras, canceladas ou com falta não geram selos;
  - Histórico auditável de créditos (`+1`), resgates (`-8`) e estornos (`+8`).
- **Meu Perfil:**
  - Edição de nome, telefone, e-mail e foto/avatar ilustrado, além de logout seguro.

---

## 3. Screenshots Reais da Aplicação

### Visão Mobile (`390x844`)

| Tela de Login | Início (Em Andamento) | Agenda Diária |
| :---: | :---: | :---: |
| <img src="docs/screenshots/login_mobile.png" width="250" alt="Login Mobile" /> | <img src="docs/screenshots/inicio_mobile.png" width="250" alt="Início Mobile" /> | <img src="docs/screenshots/agenda_dia_mobile.png" width="250" alt="Agenda Dia Mobile" /> |

| Lista de Pacientes | Perfil do Paciente | Disponibilidade Particular |
| :---: | :---: | :---: |
| <img src="docs/screenshots/pacientes_mobile.png" width="250" alt="Pacientes Mobile" /> | <img src="docs/screenshots/perfil_paciente_mobile.png" width="250" alt="Perfil Paciente Mobile" /> | <img src="docs/screenshots/disponibilidade_mobile.png" width="250" alt="Disponibilidade Mobile" /> |

### Visão Desktop / Tablet (`1280x800`)

| Login Desktop | Início do Terapeuta (Desktop) |
| :---: | :---: |
| <img src="docs/screenshots/login_desktop.png" width="440" alt="Login Desktop" /> | <img src="docs/screenshots/inicio_desktop.png" width="440" alt="Início Desktop" /> |

| Agenda Semanal (Desktop) | Painel do Administrador — Agendamentos |
| :---: | :---: |
| <img src="docs/screenshots/agenda_semana_desktop.png" width="440" alt="Agenda Semana Desktop" /> | <img src="docs/screenshots/admin_agendamentos_desktop.png" width="440" alt="Admin Agendamentos Desktop" /> |

### Visão do Perfil Cliente e Clube Rokuzen

| Início do Cliente (Mobile) | Agendar Sessão (Mobile) | Histórico do Cliente (Mobile) | Cartão Clube Rokuzen (Mobile) |
| :---: | :---: | :---: | :---: |
| <img src="docs/screenshots/cliente_inicio_mobile.png" width="210" alt="Início Cliente Mobile" /> | <img src="docs/screenshots/cliente_agendar_mobile.png" width="210" alt="Agendar Cliente Mobile" /> | <img src="docs/screenshots/cliente_historico_mobile.png" width="210" alt="Histórico Cliente Mobile" /> | <img src="docs/screenshots/cliente_fidelidade_mobile.png" width="210" alt="Clube Rokuzen Mobile" /> |

| Espaço do Cliente — Visão Desktop |
| :---: |
| <img src="docs/screenshots/cliente_inicio_desktop.png" width="720" alt="Início Cliente Desktop" /> |

---

## 4. Tecnologias Utilizadas

| Camada | Tecnologia / Pacote | Finalidade |
| :--- | :--- | :--- |
| **Frontend** | Flutter 3.x / Dart `^3.11.5` | UI multiplataforma (Android, iOS, Web/PWA, Windows, macOS, Linux) |
| **Design System** | Material 3 + `google_fonts` | Tipografia *Plus Jakarta Sans*, paleta customizada `AppColors` e componentes próprios (`AnelEnso`, `LinhaDoDia`) |
| **Comunicação HTTP** | `http: ^1.6.0` | Cliente REST JSON com timeout e tratamento centralizado (`ApiCliente`) |
| **Persistência Local** | `shared_preferences: ^2.5.6` | Preferência *"Lembrar de mim"* e cache local instantâneo da foto de perfil |
| **Mídia e Contatos** | `image_picker: ^1.2.4` / `url_launcher: ^6.3.1` | Upload de foto de perfil da galeria/arquivos e acionamento de telefone/WhatsApp |
| **Backend** | Dart `shelf: ^1.4.2` + `shelf_router: ^1.1.4` | Servidor HTTP REST, roteamento, middleware CORS e autenticação administrativa |
| **Banco de Dados** | `mysql_client: ^0.0.27` + `dotenv: ^4.2.0` | Conexão MySQL com suporte a SSL/TLS para o **TiDB Cloud** e pool de conexões reaproveitadas |
| **Qualidade e Testes** | `flutter_test`, `test`, `flutter_lints` | Testes unitários de regras de negócio, formatadores, modelos e análise estática |

---

## 5. Arquitetura do Sistema

O projeto adota uma arquitetura em camadas com separação estrita entre interface, contrato de dados (`RokuzenRepository`), serviços de rede (`ApiCliente`) e persistência no banco de dados via API REST.

```mermaid
flowchart LR
    subgraph Frontend["Frontend Flutter (Mobile / Web PWA / Desktop)"]
        UI_T["Telas do Terapeuta\n(Início, Agenda, Pacientes,\nDisponibilidade, Perfil)"]
        UI_A["Telas do Administrador\n(Agendamentos, Terapeutas,\nPacientes)"]
        REPO["RokuzenRepository\n(RepositorioApi / ChangeNotifier)"]
        SERVICES["Services HTTP\n(Auth, Atendimento, Paciente,\nDisponibilidade, Senha, Admin)"]
        CLIENT["ApiCliente\n(HTTP JSON + Timeout + X-Admin-Id)"]
    end

    subgraph Backend["Backend Dart (Shelf - Porta 8081)"]
        MW["Middlewares\n(CORS, Log, Tratamento de Erros,\nadminMiddleware)"]
        ROUTER["Shelf Router\n(/auth, /terapeutas, /atendimentos,\n/pacientes, /disponibilidades, /admin)"]
        REPOS_B["Repositories & Services\n(Auth, Atendimento, Paciente,\nDisponibilidade, Admin)"]
        POOL["Database / ConexaoBanco\n(Pool SSL/TLS com Auto-Retry)"]
    end

    subgraph TiDB["TiDB Cloud (MySQL over SSL)"]
        LEGACY[("Tabelas Legadas Rokuzen\nusr, und, usrXund, cli,\ntpr, atd, events")]
        APP_TBL[("Tabelas Satélite do App\napp_disponibilidade, app_status_atendimento,\napp_perfil, app_paciente_terapeuta,\napp_escala, app_admin")]
    end

    UI_T --> REPO --> SERVICES --> CLIENT
    UI_A --> SERVICES
    CLIENT -- "HTTP / JSON" --> MW --> ROUTER --> REPOS_B --> POOL
    POOL -- "TCP / SSL (Porta 4000)" --> LEGACY
    POOL -- "TCP / SSL (Porta 4000)" --> APP_TBL
```

---

## 6. Integração com o Banco de Dados

Para preservar integralmente o sistema legado da Rokuzen, o backend consulta as tabelas originais e utiliza **tabelas satélite com prefixo `app_`** (criadas automaticamente na inicialização do servidor por `Migracoes.garantirTabelas()`):

### Tabelas Legadas Utilizadas (`usr`, `und`, `usrXund`, `cli`, `tpr`, `atd`, `events`)
- `usr`: Cadastro de usuários do sistema (`usr_ukey`, `usr_001_c` login, `usr_002_c` nome, `usr_003_c` senha, `usr_010_c = '3'` terapeuta / `'A'` administrador, `usr_019_c` e-mail, `usr_038_c` apelido).
- `und` e `usrXund`: Cadastro de unidades da rede Rokuzen (`und_ukey`, `und_001_c`) e vínculo N:N de terapeutas por unidade.
- `cli`: Cadastro de clientes/pacientes (`cli_ukey`, `cli_004_c` nome, `cli_012_c` telefone, `cli_001_c` e-mail, `cli_017_c` data de nascimento).
- `tpr`: Tabela de preços e serviços por unidade (`tpr_ukey`, `und_ukey`, `srv_ukey`, `tpr_001_c` nome do serviço, `tpr_002_c` duração: *Quick Massage*, *Maca*, *Reflexologia Podal* e *Auriculoterapia*).
- `atd`: Registros de atendimentos agendados/realizados (`atd_ukey`, `und_ukey`, `cli_ukey`, `tpr_ukey`, `usr_ukey`, `atd_001_c` duração em minutos, `atd_002_c` início, `atd_003_c` fim, `atd_004_c` valor, `atd_022_c` observações/combo, `atd_030_c`).
- `events`: Escala oficial de expedientes dos terapeutas por dia e unidade (`title`, `start`, `end`, `und_ukey`).

### Tabelas Satélite do Aplicativo (`app_*`)
Definidas em `backend/lib/config/migracoes.dart`:
- `app_disponibilidade`: Horários livres cadastrados pelo terapeuta para atendimentos particulares (`id`, `usr_ukey`, `data`, `inicio`, `fim`, `cliente_reservado`, `criado_em`).
- `app_status_atendimento`: Status operacional controlado pelo app (`atd_ukey`, `usr_ukey`, `status` em `confirmado | pendente | andamento | concluido | cancelado | faltou`, `iniciado_em`, `atualizado_em`).
- `app_perfil`: Foto de perfil do terapeuta em Base64 (`MEDIUMTEXT`) ou identificador de avatar ilustrado (`usr_ukey`, `foto`, `atualizado_em`).
- `app_paciente_terapeuta`: Vínculo entre pacientes recém-cadastrados pelo app e a terapeuta responsável (`cli_ukey`, `usr_ukey`, `criado_em`).
- `app_escala`: Escala semanal padrão definida pelo administrador no cadastro do terapeuta (`usr_ukey`, `dias`, `inicio`, `fim`).
- `app_admin`: Identificadores de usuários com permissão administrativa (`usr_ukey`).
- `app_cliente_conta`: Credenciais de acesso do perfil Cliente (`cli_ukey`, `login` único, `senha_hash` em `PBKDF2-HMAC-SHA256`, `foto`, timestamps).
- `app_fidelidade_movimento`: Razão auditável e idempotente de selos do **Clube Rokuzen** (`id`, `cli_ukey`, `atd_ukey`, `tipo` em `credito | resgate | estorno`, `selos`, `descricao`, `criado_em`, com chave única `(atd_ukey, tipo)`).

---

## 7. Estrutura do Projeto

```text
rokuzen/
├── assets/
│   └── images/
│       └── rokuzen_logo.png             # Logo oficial da Rokuzen
├── backend/                             # Servidor API REST em Dart (Shelf)
│   ├── bin/
│   │   ├── preparar_apresentacao.dart   # Script parametrizado de preparação/restauração da demo
│   │   ├── server.dart                  # Ponto de entrada, rotas e middlewares
│   │   └── test_database.dart           # Script de diagnóstico de conexão MySQL/TiDB
│   ├── lib/
│   │   ├── config/
│   │   │   ├── database.dart            # Pool de conexões MySQL SSL (ConexaoBanco)
│   │   │   └── migracoes.dart           # Criação automática das tabelas app_*
│   │   ├── repositories/
│   │   │   ├── admin_repository.dart    # Regras e queries do módulo Administrador
│   │   │   ├── atendimento_repository.dart
│   │   │   ├── auth_repository.dart
│   │   │   ├── disponibilidade_repository.dart
│   │   │   └── paciente_repository.dart
│   │   └── services/
│   │       └── auth_service.dart        # Autenticação e redefinição de senha
│   ├── test/
│   │   └── backend_test.dart            # Testes unitários das regras de negócio (US01-US09)
│   ├── .env.example                     # Modelo de variáveis de ambiente do backend
│   └── pubspec.yaml
├── docs/
│   ├── INTEGRACAO_BANCO.md              # Documentação complementar de integração
│   └── screenshots/                     # Capturas reais em resolução Mobile e Desktop
├── lib/                                 # Código-fonte do aplicativo Flutter
│   ├── core/
│   │   ├── app_colors.dart              # Paleta oficial do protótipo
│   │   ├── app_config.dart              # Resolução multiplataforma de API_URL e relógio
│   │   ├── app_text.dart                # Tipografia Plus Jakarta Sans
│   │   ├── app_theme.dart               # Tema Material 3 customizado
│   │   └── formatadores.dart            # Formatação pt-BR, máscaras e datas
│   ├── data/
│   │   ├── models/modelos.dart          # Entidades: Terapeuta, Atendimento, Paciente, Disponibilidade
│   │   ├── services/                    # Clientes HTTP (ApiCliente, Auth, Atendimento, Admin, etc.)
│   │   ├── repositorio.dart             # Contrato abstrato RokuzenRepository
│   │   ├── repositorio_api.dart         # Implementação integrada ao backend real
│   │   └── repositorio_demonstracao.dart# Implementação isolada em memória para demonstração/testes
│   ├── features/
│   │   ├── admin/                       # Painel administrativo (Agendamentos, Terapeutas, Pacientes)
│   │   ├── agenda/                      # Tela de Agenda (Visões Dia e Semana)
│   │   ├── disponibilidade/             # Calendário e formulário de horários particulares
│   │   ├── inicio/                      # Tela de Início, progresso em tempo real e Linha do Dia
│   │   ├── login/                       # Login unificado e folha "Esqueci minha senha"
│   │   ├── pacientes/                   # Lista, busca, perfil, histórico e formulário de pacientes
│   │   ├── perfil/                      # Folha de perfil do terapeuta e seletor de foto/avatar
│   │   └── principal/                   # Shell de navegação responsiva (Barra inferior / Barra lateral)
│   ├── widgets/                         # Design system (campos, botões, linha do tempo, folhas, ensō)
│   └── main.dart                        # Inicialização e roteamento de áreas (Login, Terapeuta, Admin)
├── test/
│   ├── regras_sprint_test.dart          # Suíte unificada de testes de regras (Sprint 1 e Sprint 2)
│   └── widget_test.dart                 # Testes de formatadores, turnos, combos e repositório demo
└── pubspec.yaml
```

---

## 8. Configuração das Variáveis de Ambiente

Na pasta `backend/`, copie o arquivo `.env.example` para `.env` e preencha os dados de conexão com o cluster **TiDB Cloud / MySQL**:

```dotenv
DB_HOST=seu-cluster.tidbcloud.com
DB_PORT=4000
DB_NAME=rokuzen
DB_USER=seu_usuario
DB_PASSWORD=sua_senha
DB_SECURE=true

# Endereço de escuta do servidor HTTP:
# - Use 127.0.0.1 (padrão) para restringir o acesso apenas à máquina local.
# - Use 0.0.0.0 apenas em rede Wi-Fi local controlada para testar em celulares (Android/iPhone).
SERVER_HOST=127.0.0.1
SERVER_PORT=8081
```

> **Segurança:** O arquivo `backend/.env` está listado no `.gitignore` e nunca deve ser versionado.

---

## 9. Instalação e Execução

### Pré-requisitos
- **Flutter SDK** `^3.11.5` (com suporte a Dart `^3.11.5`)
- Acesso de rede ao banco MySQL / TiDB Cloud configurado em `backend/.env`

### 9.1. Iniciando o Backend (API REST)

```bash
cd backend
dart pub get

# (Opcional) Testar a conexão com o banco antes de subir o servidor:
dart run bin/test_database.dart

# Iniciar o servidor na porta 8081:
dart run bin/server.dart
```

### 9.2. Iniciando o Frontend (Flutter)

Em outro terminal, na raiz do projeto:

```bash
flutter pub get

# Executar no Windows Desktop:
flutter run -d windows

# Executar no Navegador (Chrome / Edge):
flutter run -d chrome

# Executar no Emulador Android (conecta automaticamente em http://10.0.2.2:8081):
flutter run -d android
```

### 9.3. Executando em Celulares Físicos na Mesma Rede Wi-Fi

1. No `backend/.env`, defina `SERVER_HOST=0.0.0.0` e reinicie o backend.
2. Descubra o IPv4 local do computador (ex.: `192.168.0.15`).
3. **Para testar via PWA no Safari (iPhone) ou Chrome (Android) sem instalar APK:**
   ```bash
   flutter run -d web-server --web-hostname=0.0.0.0 --web-port=8080
   ```
   Abra `http://192.168.0.15:8080` no navegador do celular (o app Web detecta automaticamente o IP do host e consome a API em `http://192.168.0.15:8081`).
4. **Para rodar o app nativo em um celular físico via USB/Wi-Fi apontando para o IP do computador:**
   ```bash
   flutter run --dart-define=API_HOST=192.168.0.15
   # ou informando a URL completa:
   flutter run --dart-define=API_URL=http://192.168.0.15:8081
   ```

### 9.4. Ambiente de Demonstração (Online Isolado e Fallback Offline)

- **Script parametrizado de preparação/restauração do banco de demonstração (`backend/bin/preparar_apresentacao.dart`):**
  ```bash
  cd backend
  # Simular o plano de dados sem alterar o banco (--dry-run):
  dart run bin/preparar_apresentacao.dart --data=2026-12-01 --hora=09:00 --dry-run

  # Aplicar ou restaurar os dados fictícios no banco de demonstração isolado (exige ALLOW_DEMO_SEED=true no .env):
  dart run bin/preparar_apresentacao.dart --data=2026-12-01 --hora=09:00 --confirmar-demo

  # Remover apenas os registros fictícios de demonstração ([DEMO_IMT_2026]):
  dart run bin/preparar_apresentacao.dart --reset --confirmar-demo
  ```
- **Modo de demonstração 100% offline (sem depender de internet ou banco em nuvem):**
  ```bash
  flutter run -d chrome \
    --dart-define=DEMO_MODE=true \
    --dart-define=DEMO_DATE=2026-12-01 \
    --dart-define=DEMO_TIME=09:00
  ```

---

## 10. Compatibilidade Multiplataforma (Android, iOS, Web/PWA e Desktop)

- **Android:**
  - Nome padronizado como **Rokuzen Connect**;
  - Ícones clássicos (`mipmap-mdpi` a `xxxhdpi`), ícones redondos (`ic_launcher_round`) e **Ícones Adaptativos** (`mipmap-anydpi-v26`) configurados com a logo oficial sobre o fundo `#FAF8F4`;
  - **Splash Screen** configurada tanto para Android legado (`drawable/launch_background.xml`) quanto para a API nativa do **Android 12+** (`values-v31/styles.xml` com `windowSplashScreenBackground` e `windowSplashScreenAnimatedIcon`);
  - Tráfego HTTP em texto plano (`usesCleartextTraffic`) restrito aos manifests de `debug` e `profile` (desenvolvimento e demonstração).
- **iOS:**
  - `CFBundleDisplayName` e `CFBundleName` padronizados como **Rokuzen Connect**;
  - Catálogo completo de 15 ícones em `AppIcon.appiconset` (24-bit RGB opaco, sem canal alfa);
  - `LaunchScreen.storyboard` e `LaunchImage.imageset` (`1x`, `2x`, `3x`) com fundo `#FAF8F4` e logo oficial;
  - `NSAppTransportSecurity` configurado com `NSAllowsLocalNetworking = true`, permitindo HTTP apenas na rede local durante testes/demonstração e exigindo HTTPS para domínios externos.
- **Web / PWA (Android, iPhone e Computador):**
  - Manifesto PWA (`web/manifest.json`) configurado com `display: standalone`, `orientation: any`, cores do tema (`#FAF8F4` / `#4A6B16`) e ícones `any` + `maskable` (`192px` e `512px`);
  - Meta tags de instalação para iOS Safari (`apple-mobile-web-app-capable`, `apple-touch-icon`) e Android Chrome (`mobile-web-app-capable`);
  - Splash screen HTML/CSS instantânea integrada ao evento `flutter-first-frame`.
- **Desktop (Windows, macOS e Linux):**
  - Ícone `.ico` multi-resolução no Windows e `AppIcon.appiconset` no macOS;
  - Layout responsivo automático (`ehTelaLarga`): barra de navegação inferior em telas estreitas (`< 720px`) e barra lateral completa em telas largas (`>= 720px`).

---

## 11. Resultados dos Testes Automatizados

Para executar todas as verificações de código e suítes de testes (nenhum teste altera dados do banco real):

```bash
# Análise estática e testes do aplicativo Flutter:
flutter analyze
flutter test

# Análise estática e testes do backend:
cd backend
dart analyze
dart test
```

### Resumo da Execução Atual

| Suíte | Arquivo | Casos de Teste | Status |
| :--- | :--- | :---: | :---: |
| **Frontend — Regras de Sprint (US01 a US09)** | `test/regras_sprint_test.dart` | 15 | **15/15 Aprovados** |
| **Frontend — Formatadores, Turnos e Repositório** | `test/widget_test.dart` | 10 | **10/10 Aprovados** |
| **Frontend — Fluxo Integrado Cliente / Terapeuta / Admin** | `test/cliente_demo_fluxo_test.dart` | 7 | **7/7 Aprovados** |
| **Backend — Regras de Negócio e Validações (US01 a US09)** | `backend/test/backend_test.dart` | 15 | **15/15 Aprovados** |
| **Backend — Autenticação Cliente, Token HMAC e Clube Rokuzen** | `backend/test/cliente_fidelidade_test.dart` | 17 | **17/17 Aprovados** |
| **Análise Estática (`flutter analyze` / `dart analyze`)** | `lib/`, `test/` e `backend/` | — | **0 erros** |

---

## 12. Limitações Conhecidas e Melhorias Futuras

1. **Autenticação por Token Assinado (JWT) e Hash de Senhas:**
   - Para manter compatibilidade direta com a tabela legada `usr` da Rokuzen (onde `usr_003_c` armazena senhas em texto plano), a validação atual compara a coluna existente e utiliza o cabeçalho `X-Admin-Id` nas rotas administrativas. Antes de expor o backend na internet pública, deve-se adicionar emissão de tokens JWT assinados em `/auth/login` e middleware de verificação em todas as rotas privadas.
2. **Confirmação por Código (OTP/SMTP) na Redefinição de Senha:**
   - O fluxo *"Esqueci minha senha"* foi simplificado para a apresentação acadêmica (verificando o cadastro do e-mail em `usr_019_c` antes de permitir a troca). Em produção, deve enviar um código temporário por e-mail antes de efetivar a alteração.
3. **Módulo do Perfil Cliente:**
   - Implementação da jornada do cliente final para consulta de disponibilidade e autoagendamento pelo aplicativo.

---

## 13. Equipe de Desenvolvimento

Projeto desenvolvido no **Instituto Mauá de Tecnologia (IMT)** para a disciplina **Projeto Integrador Interdisciplinar (TTI206)**:

| Integrante | GitHub |
| :--- | :--- |
| **Arthur Alves** | [@aalves10](https://github.com/aalves10) |
| **Gabriel Salve** | [@Gabriel Salve](https://github.com/gasalve) |
| **Lucas Cecareli Ribeiro** | [@LucasCecareli](https://github.com/LucasCecareli) |
| **Matheus Fantini** | [@mfantini01](https://github.com/mfantini01) |
| **Murilo Martinon** | [@Murilo1603](https://github.com/Murilo1603) |
| **Nicolas Aragão** | [@NicolasLoccatto](https://github.com/NicolasLoccatto) |
