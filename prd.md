# Pilot Bots no R1Delta 5.1.2: erros corrigidos e suas causas

Registro das correções feitas para o Pilot Bots voltar a funcionar no R1Delta 5.1.2 e conviver com o Frontier Overhaul (FO) e o R1.5Delta AllStar Project. Cada item diz o sintoma, a causa e a correção.

Situação em 17/12/2026:

| Combinação | Situação |
|---|---|
| Pilot Bots sozinho | Funcionando, testado em partida |
| Pilot Bots + FO (versão atual) | Funcionando, testado em partida |
| Pilot Bots + AllStar (versão ajustada para a 5.1.2) | Funcionando, testado em partida, respawn normal |
| Pilot Bots + FO + AllStar | Arquivos mesclados; falta testar no jogo |

---

## 1. Porte para o R1Delta 5.1.2

O R1Delta 5.x mudou de estrutura: o cliente fica em `%LOCALAPPDATA%\R1Delta\current` (sem as antigas pastas `app-*`). O jogo passou a usar os binários do Titanfall Online (`r1delta\bin_tfo`), e o servidor se chama `server_local.dll`.

### 1.1 A DLL dos bots não carregava mais

- **Causa:** a instalação antiga acrescentava a `pilotbots.dll` à lista de imports da `tier0.dll`. Na 5.x, a `tier0.dll` é a versão do Titanfall Online, assinada digitalmente, e o instalador se recusa a alterar arquivos assinados.
- **Correção:** o import agora vai na `r1delta\bin_delta\r1delta.dll`, que não é assinada. A `pilotbots.dll` fica na mesma pasta. Sem atalho especial: os bots aparecem para quem instalar, abrindo o jogo normalmente.

### 1.2 O servidor não era encontrado

- **Causa:** o módulo do servidor mudou de nome, de `server.dll` para `server_local.dll`. O arquivo em si é idêntico.
- **Correção:** a DLL procura `server_local.dll` e, se não achar, `server.dll`. Isso vale também para o aviso de carregamento de DLL.

### 1.3 Os endereços das funções de script estavam errados

- **Causa:** a `launcher.dll` da 5.x é a versão do Titanfall Online, compilada de outro jeito. Os 12 endereços das funções do Squirrel mudaram. Além disso, `sq_pushinteger` e `sq_pushfloat` recebem a VM como primeiro argumento nessa versão.
- **Correção:** uma tabela de builds (`kLauncherBuilds`) com os endereços da versão retail e da TFO, escolhida por assinatura de bytes, e funções de envoltório (`PushInteger`, `PushFloat`) que chamam no formato certo. Os endereços foram tirados da própria tabela de endereços do R1Delta dentro da `r1delta.dll`.

### 1.4 O gancho do CreateNewVM conflitava com o R1Delta

- **Causa:** o R1Delta 5.x já intercepta `CreateNewVM`, então o início da função é um salto, não o código original.
- **Correção:** a DLL detecta esse caso e encadeia o gancho por cima do do R1Delta.

### 1.5 A verificação da VM falsa olhava o módulo errado

- **Causa:** a verificação esperava o código do R1Delta dentro da `tier0.dll`. Na 5.x ele está na `r1delta.dll`.
- **Correção:** a verificação aceita os dois módulos.

### 1.6 Os endereços do engine estavam errados

- **Causa:** a `engine.dll` também é a versão do Titanfall Online.
- **Correção:** novos endereços e assinatura para `CL_CopyExistingEntity` e `Host_Error`, escolhidos de acordo com a build.

### 1.7 As convars dos bots não eram registradas

Afeta `pm_bot_count`, `pm_bot_lethality`, `delta_bot_fill_target` e `delta_bot_difficulty`.

- **Causa:** o engine do Titanfall Online não tem o construtor de ConVar como função separada (o compilador o embutiu), então não havia o que chamar.
- **Correção:** a DLL clona uma convar do próprio R1Delta (`bot_kick_on_death` ou `delta_required_addons`) pela interface `VEngineCvar007`. Ela copia as tabelas virtuais, chama o `ConVar::Create` do modelo e registra a convar se preciso.
- **Erro no caminho:** na primeira versão, um dos modelos tinha um nome inventado (`delta_bot_tick_rate`). Foi trocado por `delta_required_addons`, que existe.

### 1.8 Os modos novos da 5.1.2 sumiam do menu

- **Causa:** o Pilot Bots instala cópias de `mp/_simulation.nut` e `ui/menu_mode_select.nut` com as mudanças dos bots. Essas cópias eram de uma versão antiga do R1Delta e escondiam os modos novos da 5.1.2.
- **Correção:** mesclagem a três (original antigo, nossa versão, versão da 5.1.2). As mudanças dos bots ficaram por cima dos arquivos da 5.1.2, sem conflitos.

---

## 2. Frontier Overhaul atualizado

### 2.1 Os bots não sabiam mais usar a faca, a cobertura, o holograma e a Thunderbolt

- **Causa:** a versão antiga do FO usava nomes provisórios para esses itens. A versão nova trocou pelos definitivos:

  | Antes | Agora |
  |---|---|
  | `mp_weapon_mega5` | `mp_weapon_throwing_knife` (faca) |
  | `mp_weapon_mega6` | `mp_ability_deployable_cover` (cobertura) |
  | `mp_weapon_mega7` | `mp_ability_hologram` (holograma) |
  | `mp_weapon_mega3` | `mp_titanweapon_minigun` (Thunderbolt) |

  A IA dos bots reconhecia esses itens pelo nome antigo. Os bots ainda os carregavam, mas não sabiam usá-los: arremessar a faca reto, lutar dentro da cobertura, mandar o holograma como isca, girar e controlar o superaquecimento da Thunderbolt.
- **Correção** (`mp/_pilotbots_ai.nut`): as constantes usam os nomes novos, e a função `BotWeaponClass` traduz os nomes antigos para os novos. Funciona com as duas versões do FO. A faixa de distância da Thunderbolt passou a usar os valores ajustados para ela (450 a 900).
- **Verificado:** os arquivos das armas novas são iguais aos antigos, só com outro nome. A exceção é o dano da Thunderbolt contra titãs, um pouco maior.

### 2.2 Os bots usam as armas novas do FO

Isso já funcionava; não precisou de correção. Os bots sorteiam o loadout da mesma lista de itens que o jogador vê no menu, e o FO registra as armas novas nela: Flatline, Volt, PDW, SM12, Valkyrie, arco, Twin-B, Wingman Elite, faca, granada de fumaça, cobertura, holograma e Thunderbolt. Confirmado nos logs da partida.

---

## 3. R1.5Delta AllStar Project

### 3.1 O jogo fechava com "UI SCRIPT COMPILE ERROR: invalid constant eRankedContributionType.BombPlanted"

O erro acontece só com o AllStar ligado, com ou sem Pilot Bots.

- **Causa:** o AllStar substitui arquivos inteiros do R1Delta (`_consts.nut`, `_pdef.nut`, `_items.nut`, `class_titan.nut` e outros 20). As cópias dele foram feitas sobre os scripts do R1Delta de fim de novembro e início de dezembro de 2026. A 5.1.2 veio depois e acrescentou o modo Defuse ("bb"). O `_ranked_shared.nut` da 5.1.2 procura constantes do Defuse que não existem no `_consts.nut` antigo do AllStar, e a interface não compila.
- **Correção:** o repositório do AllStar é um fork dos scripts oficiais do R1Delta (`r1delta/deltamods`). Para cada arquivo, achamos a versão oficial em que o autor trabalhou e fizemos uma mesclagem a três: arquivo da 5.1.2 + só as mudanças do AllStar.
  - Arquivos que o AllStar copiou sem mudar foram retirados, e o jogo usa os da 5.1.2.
  - Conflitos resolvidos: o modo Defuse e o `r1dot5_campaign` do AllStar ficam os dois no `_consts.nut`.
  - O `delta_english.txt` é UTF-16; foi convertido para mesclar e gravado de volta em UTF-16.
- Essa versão ajustada só existe na máquina de teste. Vale mandar para o autor do AllStar, porque a versão publicada quebra para qualquer pessoa na 5.1.2.

### 3.2 As opções dos bots sumiam do menu da partida privada

- **Causa:** o AllStar também traz um `ui/menu_mode_select.nut`, e o arquivo de um addon tem prioridade sobre o que o Pilot Bots instala na pasta do R1Delta.
- **Correção:** mesclagem do nosso menu com o dele. Entra o modo `ttdm_auto` do AllStar, ficam os botões dos bots e o modo Defuse da 5.1.2. O AllStar removia o Defuse apenas por ter sido feito numa versão anterior a ele.

### 3.3 Relato: com Pilot Bots + AllStar, o jogador não conseguia renascer

- **Situação:** não se repetiu com o AllStar ajustado para a 5.1.2. Na partida de teste (Attrition, mp_fracture, 10 bots), o jogador morreu várias vezes, inclusive dentro de um titã, e renasceu normalmente. Não houve nenhum erro de script.
- **Causa provável (não confirmada):** o AllStar dessincronizado com a versão do R1Delta em uso, como no item 3.1. Se o problema voltar, é preciso pegar o `gamesdk.log` logo depois de acontecer.

### 3.4 Os bots usam os titãs do AllStar

Isso já funcionava; não precisou de correção. O AllStar registra Ion, Legion, Scorch, Tone, Northstar e Ronin na mesma lista de titãs do menu, e os bots sorteiam dela. Na partida de teste, 4 dos 10 bots pegaram titãs do AllStar.

---

## 4. FO + AllStar juntos (em teste)

### 4.1 Os dois addons se sobrescrevem

- **Causa:** o FO e o AllStar substituem os mesmos 23 arquivos centrais: `_items.nut`, `_consts.nut`, `_pdef.nut`, `_base_gametype.nut`, os `.set` dos titãs, armas de titã e outros. Para cada arquivo só a cópia de um dos addons vale, então o jogo acaba com metade de cada mod e quebra. Isso acontece com ou sem Pilot Bots.
- **Correção (feita, falta testar):** um addon de compatibilidade com os 23 arquivos mesclados (mudanças do AllStar aplicadas sobre os arquivos do FO). O instalador do Pilot Bots vai colocá-lo quando encontrar os dois addons.
- **Como os conflitos foram resolvidos:**
  - Funções e itens novos de cada lado: entram os dois. Os titãs, passivas e mods de arma do AllStar entram por cima do FO.
  - Números de persistência (`_pdef.nut`) que os dois usavam para coisas diferentes foram renumerados em sequência. Ficou: `hydraulic_launcher 30`, `shredder_rounds 31`, `plasma_rifle 32`, `full_burst 33`, `auto_rifle 34`.
  - Balanceamento que os dois mudaram (vida e soco dos titãs, recarga e explosão da shotgun de titã, mísseis de ombro): vale o do FO.
  - Execução de titã: vale a do FO (aleatória), que já cobre os titãs do AllStar.
  - Texturas da minigun: as do FO.
- **Falta:** descobrir qual addon tem prioridade quando dois trazem o mesmo arquivo (teste com addons-sonda em andamento) e testar os três juntos no jogo.

---

## 5. Não são erros

- **Log "asked for mp_weapon_X but still has mp_weapon_throwing_knife":** o bot ainda estava com a granada ou a faca na mão no instante da checagem de troca de arma. Acontece igual com granada, satchel e fumaça, e é registrado uma vez por bot.
- **Bots mais letais:** pedido da comunidade, não correção. A pontaria dos níveis 0 a 3 ficou cerca de 15% mais precisa; o nível Captain não mudou.

## Pendências

- Testar FO + AllStar + Pilot Bots juntos.
- Corrigir os textos desalinhados no menu de configurações da partida privada.
- Adaptar o instalador para a 5.x:
  - achar `%LOCALAPPDATA%\R1Delta\current` e ler o `sq.version`;
  - alterar a `r1delta.dll` em vez da `tier0.dll`;
  - detectar FO e AllStar e instalar as peças de compatibilidade.
