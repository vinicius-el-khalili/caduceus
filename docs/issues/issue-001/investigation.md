# Investigação — Issue 0001

Diagnóstico técnico do bug "dois dispositivos na mesma função de um veículo".
Registra **o que foi descoberto** (causa-raiz, fatos do código, insight de domínio). As **decisões**
de implementação e seus trade-offs ficam nos ADRs — ver [Decisões a registrar](#decisões-a-registrar).

## Objetivo

Entender **por que** o sistema permitiu duas instalações na mesma função do mesmo veículo, e onde a
proteção deveria existir — antes de propor o conserto.

## Reprodução

Procedimento (com os seeds carregados):

1. Rodar a mutation `installDevice` para `(vehicleId: "1", role: POSITION)` com um `deviceId` A.
2. Rodar a **mesma** mutation trocando só o `deviceId` para B (mesmo veículo e `role`).
3. A **segunda** chamada também retorna sucesso — e o veículo passa a ter dois dispositivos na
   função `position`.

A análise de código abaixo explica **por que** isso ocorre.

## Causa-raiz

A regra "um dispositivo por `(veículo, função)`" **não é garantida em lugar nenhum**. Seguindo o
caminho de uma instalação, do GraphQL ao banco:

```
schema.ex → resolvers.ex → installations.ex (install_device/1) → changeset → Repo → Postgres
```

Em três pontos onde a trava poderia estar, ela falta:

1. **Contexto — `Installations.install_device/1`** (`lib/caduceus/installations.ex`)
   Monta os atributos e insere a instalação dentro de um `Multi`. **Nunca pergunta** se já existe um
   dispositivo naquela função do veículo — insere direto.

2. **Changeset — `Installation.changeset/2`** (`lib/caduceus/installations/installation.ex`)
   Faz `cast`, `validate_required` e `assoc_constraint` das FKs, mas **não tem `unique_constraint`**
   para `(vehicle_id, role)`. Não há nenhuma validação de unicidade.

3. **Banco — migration `..._create_installations.exs`** (`priv/repo/migrations/`)
   Cria apenas índices **comuns** (de busca) em `vehicle_id`, `device_id`, `technician_id`. **Não há
   nenhum índice único** envolvendo `(vehicle_id, role)`.

Como nenhuma das camadas impõe a regra, a segunda inserção é aceita normalmente.

## Por que as foreign keys existentes não resolvem

A tabela já tem FKs (`installation → vehicle`, `→ device`, `→ technician`). Mas FK é **integridade
referencial** — garante que a referência aponta para um registro que **existe**. Não tem nada a ver
com **unicidade** do par `(vehicle_id, role)`. São espécies diferentes de constraint, com propósitos
diferentes. As FKs continuam corretas; o que falta é uma constraint **nova**, de unicidade.

## Insight de domínio: a tabela é append-only

Detalhe que muda o desenho da solução: instalar **nunca remove** uma linha de `installations`. O que
o fluxo altera é o **`status` do dispositivo** (`device.ex`: `:ready_to_install → :active`). Não
existe `uninstalled_at` nem soft-delete na instalação — a tabela só cresce.

Consequência: uma trava ingênua sobre `(vehicle_id, role)` cobrindo **todas** as instalações
impediria, para sempre, trocar o dispositivo de uma função, mesmo depois de o anterior sair de
operação. Isso abre uma decisão (índice **total** vs **parcial**) — registrada em ADR.

## Ausência de modelagem de desinstalação (ponto crítico)

Aprofundando o item acima: **não existe nenhuma modelagem de desinstalação no sistema** — nem
comportamento, nem estado que a suporte na tabela certa.

- **Nenhum fluxo de desinstalação existe.** Não há função, mutation ou changeset que desinstale um
  dispositivo. A única transição implementada é `:ready_to_install → :active`
  (`Device.install_changeset/2`).
- **Device — vocabulário sem comportamento.** O enum de status até declara os estados finais:
  ```elixir
  @statuses [:ready_to_install, :active, :uninstalled, :lost]
  ```
  Mas `:uninstalled` e `:lost` são **inalcançáveis** — nenhum código transiciona para eles. É
  intenção de design registrada, sem implementação.
- **Installation — ausência total.** O schema de instalações **não tem nada** de ciclo de vida: sem
  `status`, sem `uninstalled_at`, sem flag de "ativa". Uma vez criada, a instalação é sempre "atual";
  não há como marcá-la como encerrada.

### Por que isso é decisivo para o conserto

O estado ("ativo/desinstalado") hoje vive — parcialmente — no **device** (`status`), mas a regra de
unicidade é sobre **`installations`**. Há um **descasamento de tabela**:

> Um índice único **parcial** em `installations` só pode filtrar por colunas da **própria**
> `installations`. Ele não enxerga `device.status`.

Portanto, **marcar o device como `:uninstalled` não habilitaria um índice parcial** — a linha de
`installations` continuaria dizendo `(vehicle_id, role)`, e o índice (que só olha a tabela de
instalações) continuaria bloqueando um substituto.

Ou seja: para um dia suportar "trocar o dispositivo de uma função" via índice parcial, seria preciso
**primeiro modelar o ciclo de vida da instalação** — levar um marcador de "encerrada" para dentro da
própria `installations` (ex.: `uninstalled_at NULL = ativa`). Essa é uma **decisão de modelagem que
precede** a escolha do índice.

### Implicação de escopo

O card pede apenas travar a duplicata **atual**, e para isso **não** é necessário modelar
desinstalação. Fica o registro: a evolução para um índice parcial **depende** de uma decisão anterior
— "modelar o ciclo de vida da instalação" — que hoje **não existe em lugar nenhum**.

## A regra de negócio (enunciada com precisão)

> Em cada veículo, cada função (`role`) é exercida por no máximo um dispositivo.
> Equivale a: não pode haver duas instalações com a mesma função no mesmo veículo.

A unicidade é do **par** `(vehicle_id, role)` — não de `role` isolado (proibiria a função no sistema
inteiro) nem de `vehicle_id` isolado (proibiria um veículo ter `position` **e** `identifier`). Por
isso a trava é uma chave única **composta**.

## Conclusão

O conserto precisa garantir a unicidade **no banco** (única camada que a impõe de forma atômica,
inclusive sob concorrência) e **traduzir** o erro resultante em uma mensagem amigável no changeset. A
camada web (schema GraphQL / resolver) não muda — o resolver já converte `{:error, changeset}` em
mensagem de API.

## Decisões a registrar

Cada uma vira um ADR, com alternativas e trade-offs:

- **Onde impor a unicidade** — constraint no banco vs. checagem no serviço (`unsafe_validate_unique`).
  Envolve a corrida TOCTOU e por que `unique_constraint` sozinha não basta.
- **Índice total vs parcial** — dirigido pela decisão (hoje inexistente) de **modelar o ciclo de
  vida da instalação**; ver a seção acima. No escopo atual, o total resolve; o parcial fica
  **condicionado** a essa modelagem prévia.
- **Como expor o erro** — mensagem e campo do `unique_constraint`.
