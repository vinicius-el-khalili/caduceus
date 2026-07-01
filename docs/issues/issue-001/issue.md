# Issue 0001: Dois dispositivos instalados na mesma função de um veículo

## Contexto

No Caduceus, um dispositivo de rastreamento é enviado ao cliente e depois um técnico o instala em um
veículo, onde ele assume uma **função** (`role`): `position` (posições por GPS) ou `identifier`
(identificação do motorista). A regra de negócio é que **cada função de um veículo deve ser exercida
por um único dispositivo** — é o que garante que a frota saiba, sem ambiguidade, qual dispositivo
responde por cada coisa em cada veículo.

## Problema

Relato do time de operações:

> "Ao instalar um dispositivo em um veículo, sem querer instalamos **dois** e o sistema deixou. O
> veículo ficou com dois dispositivos na mesma função. Isso não deveria ser possível, mas o sistema
> não barrou. Precisamos corrigir e criar a trava pra não acontecer de novo."

## Como reproduzir

1. Com os seeds carregados, anote o `id` de um veículo e de **dois** dispositivos `ready_to_install`.
2. No GraphiQL, rode a mutation de instalação para o **primeiro** dispositivo, na função `POSITION`:

   ```graphql
   mutation {
     installDevice(vehicleId: "1", deviceId: "1", technicianId: "1", role: POSITION) { id }
   }
   ```
3. Rode a **mesma** mutation de novo, trocando apenas o `deviceId` para o segundo dispositivo
   (mantendo o mesmo `vehicleId` e `role: POSITION`).
4. Observe que a **segunda instalação também é aceita**.
5. Consulte o veículo e veja **dois** dispositivos na função `position`:

   ```graphql
   query { vehicle(id: "1") { plate installations { role device { uniqueId } } } }
   ```

## Resultado esperado

A segunda instalação na mesma função deveria ser **recusada**, com uma mensagem clara de que aquela
função do veículo já está ocupada. Em nenhum momento um veículo deveria ficar com mais de um
dispositivo na mesma função.

## Critério de aceite

- [ ] Tentar instalar um segundo dispositivo numa função já ocupada de um veículo é **recusado**,
      com uma mensagem de erro compreensível (não um erro técnico/quebra).
- [ ] Um veículo nunca passa a ter mais de um dispositivo por função.
- [ ] A trava vale para as duas funções (`position` e `identifier`).
- [ ] O fluxo legítimo continua funcionando: instalar dispositivos em funções **diferentes** do mesmo
      veículo segue permitido, e a primeira instalação de cada função ocorre normalmente.
