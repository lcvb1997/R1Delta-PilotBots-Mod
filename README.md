# Pilot Bots for R1Delta

Script-driven pilot bots for [R1Delta](https://github.com/r1delta/r1delta) (Titanfall 1) private matches.
The bots run, jump, wallrun, call in and pilot titans and fight using real player movement physics.

*Versão em português abaixo.*

## Installation

### R1Delta 5.x

R1Delta 5 installs the game in a single `%LOCALAPPDATA%\R1Delta\current` folder (no more `app-*` folders), and the
installer below still targets the 2.14 layout. Until it is updated, install with the script:

1. Build (`build.bat`, see [Building](#building)): it produces `build\pilotbots.dll` and `build\PilotBotsSetupHelper.exe`
   (the Inno Setup step at the end can fail if Inno Setup isn't installed; the script doesn't need it).
2. Close the game and the R1Delta launcher.
3. Run `powershell -ExecutionPolicy Bypass -File installer\install.ps1` (add `-Uninstall` to remove it).
4. Host a private match: bot count and lethality are in the match settings menu.

The script reads the Titanfall folder from the registry (`HKCU\Software\R1Delta`, `InstallPath`); pass `-GameRoot`
and `-GameDir` to point it elsewhere. The launcher replaces `current` on every update, so run it again afterwards.

### R1Delta 2.14.x

Pilot Bots 2.2.0 and later need R1Delta 5.x. For 2.14.x, use Pilot Bots 2.1.7:

1. Download `PilotBots_R1Delta_Setup_<version>.exe` from [Releases](../../releases).
2. Close the game and the R1Delta launcher.
3. Run the installer and tick the client versions (`app-*` folders) that should get the mod.
4. Host a private match: bot count and lethality are in the match settings menu.

When the launcher updates R1Delta to a new version, run the installer again so the new folder gets the mod.
To remove it, use Windows "Apps" (**Pilot Bots para R1Delta**). Everything the installer changed is restored.

The installer is available in English, Portuguese, Russian and Chinese.

## How it works

- **`pilotbots.dll`**: the bots' native code (usercmd input for bots, pathfinding over the map's AI node graph,
  bot creation, the `pm_bot_count`/`pm_bot_lethality` convars). It hooks the game binaries directly
  (`launcher.dll` and the listen server, `server_local.dll` on R1Delta 5.x).
- **No official R1Delta binary is replaced.** `PilotBotsSetupHelper.exe` only adds one import entry
  (`pilotbots.dll!PilotBots_Init`) to a module R1Delta loads, so Windows loads `pilotbots.dll` along with it. On
  R1Delta 5.x that is the empty stub `bin_delta\nmcogame64.dll` (the `bin_tfo` DLLs are hash-checked by the launcher);
  on 2.14.x it was `tier0.dll`. The original is backed up and restored on uninstall.
- On R1Delta 5.x `pilotbots.dll` waits until R1Delta has installed its own hooks and chains onto them with MinHook,
  so both run. Script natives are registered through the server VM's `RegisterFunction`, and the convars are
  registered with the engine's `ICvar`.
- **Scripts**: the bot brain (`mp/_pilotbots_ai.nut`, `mp/_pilotbots_botmanager.nut`), loaded by R1Delta autorun scripts
  (`autorun/sv_pilotbots*.nut`) that hook into the match without editing the game's own scripts. On R1Delta 5.x
  they are an R1Delta addon (`<Titanfall>\r1\addons\PilotBots`), so they are enabled and disabled from the game's
  addon list and never overwrite game files.

Before installing each hook the DLL checks the target bytes. If anything doesn't match it leaves that part alone
and logs the reason to `r1delta\bin_delta\pilotbots.log`.

### Limitations

- Works when hosting from the game client (listen server). It has no effect on the dedicated server (`R1Delta_DS.exe`).
- A few official files are still overridden (`_death_package.nut`, `_simulation.nut`, `mp_switchback.nut`,
  `mp_wargames.nut`, `menu_mode_select.nut`, `match_settings.menu`), now merged with R1Delta 5.1.2's versions. If a
  later R1Delta version changes those same files, the addon's copies hide those changes until the mod is updated.
- Bots join Attrition, Team Deathmatch, Hardpoint, Coop and Titan Brawl. Other modes (including 5.1's new `bb`)
  run without bots.

## Changelog

### 2.2.0

- **R1Delta 5.x support** (tested with R1Delta 5.1.2: TDM on Fracture and Hardpoint on Runoff with 7 bots).
  - `pilotbots.dll` is loaded through an import in R1Delta's stub `bin_delta\nmcogame64.dll` instead of `tier0.dll`.
  - Hooks wait for R1Delta's own and chain onto them; offsets and byte checks updated for 5.x.
  - Script natives are registered with the server VM's `RegisterFunction`, and the convars with `ICvar`.
    The squirrel API calls follow 5.x's signatures.
  - The scripts, menu and texts are installed as an R1Delta addon in `<Titanfall>\r1\addons\PilotBots`.
    R1Delta loads the addon's localization itself.
  - The overridden official files are merged with R1Delta 5.1.2's (for example the new `bb` mode in
    `menu_mode_select.nut`).
  - New `installer\install.ps1` installs and uninstalls for 5.x. The Inno Setup installer (`PilotBots.iss`)
    still has the 2.14.x layout and has not been ported yet.
  - R1Delta 2.14.x is no longer supported; use 2.1.7 there.

### 2.1.7

- **Installer flagged by Windows Defender** (`Program:Win32/Contebrew.A!ml`, a false positive from Defender's
  machine-learning check): the installer's helper tool is now called `PilotBotsSetupHelper.exe` (it was
  `pbinject.exe`). The installer and both binaries now carry file details (publisher, product, description,
  version), and the installer uses standard compression. Nothing in the mod's behavior changed. The old
  `pbinject.exe` is removed on update.

### 2.1.6

- **Captains (Frontier Overhaul, Attrition and Hardpoint):** like the captains piloting titans in the campaign
  intros, a captain bot ("Maj. Kane", "Capt. Voss") now takes the place of a dead bot. There's at most one in the
  match, and none for 60 seconds after one dies. An on-screen message says when a captain arrives and when it falls.
  - **Against you:** only when you play alone against bots. The bots' team gets one after losing 8 bots (6 on high
    lethality, 5 on very high).
  - **For you:** when your team falls behind by a sixth of the score limit, one joins your team: 50 points of
    Attrition's 300, 67 of Hardpoint's 400. Not once the leading team is near the limit (90%).
  - **Titan:** it always arrives in a titan, by titanfall. The first captain of a match waits until a titan has
    been called in. Its titan has 1.5x the health and twice the shield, and amped primary, ordnance and tactical
    where the game has an amped version. It only leaves the titan when doomed or to deal with a rider.
  - **Elite AI:** sharper aim, faster reactions, more dashes and more aggressive pushes, and it goes after human
    players first. With a long-range gun (40mm, railgun, charge cannon) its aim is steadier still and every shot is
    led. It only punches an enemy titan below 25% health.
  - **Damage:** captains do 1.5x damage to bot titans, AI titans included. Titans of human players and of other
    captains take the usual damage.
  - On foot it wears the captain model from the campaign.
- **Titan cores:** bot titans now use their core (Damage, Shield or Dash). They set it off in a titan fight, or when
  badly hurt with an enemy in sight. How quickly they use it once it's ready depends on the lethality. During the
  core they dash more often.
- **Full matches with Frontier Overhaul:** the match fills every slot with bots (6 vs 6 with one player) when the bot
  count in the match settings is at its maximum or was never changed. A lower count is respected. With every slot
  taken, another player can't join mid-match.

### 2.1.5

- **Kraber Pilots!:** bots with the Kraber always aim through the scope, hold a steadier aim and only fire once the
  crosshair has settled on the target, one shot per bolt. A pilot or grunt up close gets the sidearm instead.
- **Default lethality with Frontier Overhaul:** with Frontier Overhaul installed the bots start at very high
  lethality, like its soldiers. Without it they stay at normal. It can still be changed in the match settings.

#### Bug fixes

- **Frontier Overhaul conflict:** Frontier Overhaul ships an older copy of the bot manager under the same file
  name (`mp/_pilotbots_manager.nut`), and addon files take priority, so that copy ran instead of ours. With
  Frontier Overhaul installed, the newer bot manager changes never took effect: no bots in Frontier Defense and
  Titan Brawl, and none of the 2.1.3 and 2.1.4 team balance and bot creation fixes. Ours is now `mp/_pilotbots_botmanager.nut`
  and is always the one loaded. Bots still get Frontier Overhaul's pilot names.
- **Bots standing still:** fixed bots that joined mid-match (for example to fill a slot) standing in one spot for
  the whole match, killed over and over at the same spawn. Frontier Overhaul's name list repeats names, and a
  repeated name came in as "(1)Pilot Eta", which the bot manager didn't recognise, so the bot never got its AI.
  Names are now checked before use, and a bot that still ends up without AI is taken over within a few seconds.
- **Frontier Defense on Dig Site:** fixed the match never starting (a 15 minute timer, "Internal Server script
  error", then an instant victory with no waves). The bot manager registered a game state callback, which changed
  the order the game runs its own ones in, and Frontier Defense started before its intro was set up. The bot
  manager no longer adds game state callbacks.
- **Titans on capture points (Hardpoint Domination):** bot titans no longer park on a point they already hold. They
  keep their distance and keep fighting instead of blocking the way in.
- **Capture points on Box (and MIA, Nest2):** these maps have capture triggers with no shape, so bots never counted
  as standing on a point. Bots now count within a radius of the point.
- **Respawn on small maps:** fixed players stuck on the death screen on Box, as pilot or as titan, when every spawn
  point was in sight of a bot. After a couple of seconds without a safe spawn point the player spawns at one in
  enemy sight, and titans drop at pilot spawns on maps without titan spawn points.

### 2.1.4

- **Frontier Defense:** bots now play it. They join the players' squad and ride the wave dropships back in.
  - Mortar and nuke titans get bot squads sent after them. Nuke titans are fought from range, never punched or
    ridden, and bots run when one is doomed.
  - Bots go out to meet the waves and patrol the enemy routes between them. From wave 4 on, bots also defend the
    harvester when enemies reach it or it takes damage.
  - Sentry turrets are set up in the open, overlooking the enemy routes, instead of wherever the bot stood.
- **Titan Brawl:** bots now play it. They spawn in titans like everyone else, and never eject or hop out (the mode
  doesn't allow it). Fixed titan bots being "crushed" the moment they landed after a respawn.
- **Suicide spectres** (Frontier Overhaul and Frontier Defense): bots no longer kick or punch them. They shoot them
  first and back off when one runs at them.
- **Electric smoke** now blocks the bots' sight, from foot and from titans. On high and very high lethality a bot
  keeps shooting at a target that just went into the smoke for a moment, with poor aim.
- Tested with R1Delta 2.14.14.

#### Bug fixes

- **Team balance:** fixed teams ending up 6 vs 4 when several players were on the same side (for example 4 players
  plus 2 bots against only 4 bots). The bot count and the teams are checked again every few seconds: missing bots
  come back, and a dead bot on the bigger team moves to the smaller one, so it settles at 6 vs 5 (one slot stays
  open so another player can join).
- **Rodeo:** fixed players still being thrown off the map while rodeoing a bot's titan, at the source. While a rider
  is on (or just got off), a bot titan's dash and punch are blocked, and the punch push and the eject throw are
  capped. Any launch that still happens is clamped and logged.
- **Slaved Warheads / Multi-Target Missiles:** bot titans now fire them. The lock-on warning code cleared the lock
  right before the shot, so players saw the warning and nothing came. Multi-Target locks are now built by the bot
  while it holds the button.
- **Frontier Defense respawn:** fixed a script error when a player was killed by another player (for example a bot's
  grenade or rocket). It stopped the kill callbacks, and neither the bots nor the players could respawn.
- **Sentry turrets (Frontier Defense):** fixed pilots in titans never getting out to place the turrets handed out
  after a wave, which left the harvester poorly defended. The titan bot now gets out, sets the turret up and climbs
  back in.
- **Capture the Point:** fixed pilots in titans trying to capture points, which doesn't work from inside a titan.
  The bot now gets out near the point, captures it on foot and climbs back into its titan once the point is ours.

### 2.1.3

- Titan bots no longer eject early: they used to eject at 15% of their normal health, before the titan was even
  doomed. Now they only eject once doomed, after a short moment or when the doomed health runs low.
- A bot no longer hops out of its titan to deal with a rider in the middle of a fight with another titan. When it's
  winning (or the enemy titan is doomed) it finishes the fight first; when it's losing it backs off out of the
  enemy titan's sight, and only then hops out to shoot the rider. Electric smoke is still the first answer.
- Fixed players still being thrown far while rodeoing a bot's titan: the titan's punch pushes a pilot even when it
  can't damage a rider. Bot titans no longer punch while an enemy rides them or has just jumped off.
- Cloaked pilots leaping for a rodeo are no longer seen and punched by bot titans: from a cockpit a cloaked pilot
  is only spotted up close, and moving fast no longer gives it away.
- Bots that fail to be created (no free slot, e.g. while a player is still loading the map) are tried again a few
  seconds later instead of being left out. Players still loading count as taking a slot.

### 2.1.2

- Players now get the lock-on warning (the "LOCKING ON" / "LOCKED" box and alarm) when a bot locks onto them
  with the Archer, Multi-Target Missiles or Slaved Warheads.
- Bots now fire the Archer: the game's lock-on never completes for bots, so it is set from script after the
  bot has held its sights on the titan for a moment. If the Archer keeps failing to fire, bots stop using it
  for the rest of the map.
- Titan bots now use Slaved Warheads. Before, they waited for a lock that never came and never fired them.
- Cloak now works against bots: they only spot a cloaked pilot up close (closer still from a titan), a bit farther
  when it's sprinting or wallrunning or has just shot them. Before, bots, and titans above all, saw cloaked
  pilots at any range.
- Fixed bots that never spawned on some maps (Airbase): they could get a pilot class the map doesn't accept
  (`pilot_male_dm`), or a body without the dropship intro animations, and the spawn errored out.
- Bot loadouts now change from match to match. The game's random roll was never seeded, so every match
  gave the bots the same weapons.
- Frontier Overhaul: fixed the script error when executing a piloted titan outside Attrition.
- Fixed players being thrown high into the air when jumping off a bot's titan after a rodeo: the titan dashed
  while the pilot was still against its hull. Bot titans no longer dash while an enemy rides them or for a moment
  after it lets go, and no longer swat at a pilot that just jumped off.
- Bots now use the Smart Pistol MK5 properly: the game's lock-on never builds for bots, so the locks are built from
  script at the weapon's own targeting time (3 on pilots, 2 on spectres, 1 on grunts) and the bot fires once
  locked. The victim sees the locks build like from a player.
- Bots now use the Charge Rifle against titans. R1Delta's weapon file doesn't mark it as anti-titan, so bots
  never took it out.
- Bots and titans now die in death pits (e.g. the shaft on Outpost 207): the map's death triggers never touch
  bots, and their damage barely scratches a titan.
- Bot names: the meme names are gone, replaced by Titanfall-style names (Elena Castro, Pilot Hudson, Marauder 2-1,
  Santiago [MCOR]...), with more surnames such as Castro, Hudson, Marques, Santiago and Alphonse.

### 2.1.1

- Fixed the recurring "Internal Server script error" with Frontier Overhaul's Hologram: the decoy no longer
  gets an anti-titan weapon handed to it when it spots a titan (also for holograms used by human players).
- Bots no longer use the Hologram while holding an anti-titan weapon.
- Bots no longer stand still waiting for a Deployable Cover dome that didn't come up (pressed while recharging).

### 2.1.0

**Compatibility**
- Works alongside Aphelion's Frontier Overhaul mod and other script mods (Big thanks to Aphelion!):
  the bot hooks moved out of the game's scripts (`_base_gametype`, `_mapspawn_mp`, `class_titan`,
  `class_wallrun`, `_titan_health`) into R1Delta autorun scripts.
- Older copies of the bot scripts shipped by other mods are detected and replaced at match start.
- Bot scripts renamed to `_pilotbots_ai.nut` / `_pilotbots_manager.nut` so they no longer clash with same-named files.
- Menu text moved to its own localization files (`resource/pilotbots_<language>.txt`), loaded by `pilotbots.dll`.
- The private match settings are sent through a dedicated command instead of a modified `_lobby.nut`.

**Aphelion's Frontier Overhaul gear** (only used when a bot carries it)
- Throwing Knife: thrown straight at pilots and infantry up close, never at titans.
- Deployable Cover: dropped when taking fire; the bot fights from inside the dome.
- Hologram: sent at the enemy to open a fight, when losing one, or when shot from out of sight.
- AG-8 Thunderbolt: the trigger is held through the spin-up and released before the gun overheats.

**Fixes**
- Lobby menus with Frontier Overhaul: sliders showing 500, raw `#PM_...` text, stuck on the burn card tutorial.
- "Internal Server script error" when entering a private match lobby (bot scripts no longer load in the lobby).
- Bot kill replays back in third person, and bots no longer die right after spawning (team spawn fix).
- Script error when an NPC spectre rodeoed a bot's titan.
- Script errors are now written to `r1delta\bin_delta\pilotbots.log` with their callstack.

### 2.0.0

- The bots' native code moved from a modified `tier0.dll` into `pilotbots.dll`: the official `tier0.dll` is kept
  and the mod survives R1Delta updates (run the installer again after each one).
- New installer with backup and full restore on uninstall, in English, Portuguese, Russian and Chinese.

## Repository layout

| Folder | Contents |
|---|---|
| `native/src/pilotbots.cpp` | `pilotbots.dll` |
| `native/tools/setup_helper.cpp` | `PilotBotsSetupHelper.exe`, the installer's tool that adds the import entry (`nmcogame64.dll` on 5.x, `tier0.dll` on 2.14.x) |
| `native/src/version.h` | version and file details for both binaries (`*.rc` version resources) |
| `native/thirdparty/minhook` | [MinHook](https://github.com/TsudaKageyu/minhook) (own copy, separate from R1Delta's) |
| `installer/PilotBots.iss` | installer (Inno Setup 6), R1Delta 2.14.x |
| `installer/install.ps1`, `installer/addoninfo.txt` | install script and addon description, R1Delta 5.x |
| `installer/payload/POScriptsIABots` | scripts → `scripts\vscripts` (in the addon on 5.x, in `r1delta` on 2.14.x) |
| `installer/payload/POMenuETextos` | menus and localization → `resource` (same) |
| `installer/payload/POMotorNativoBots` | `pilotbots.dll` → `r1delta\bin_delta` (produced by the build) |

## Building

Requirements: Visual Studio 2022 or newer (Desktop development with C++) and [Inno Setup 6](https://jrsoftware.org/isinfo.php).

```
build.bat
```

Produces `release\PilotBots_R1Delta_Setup_<version>.exe` and `release\pilotbots.dll`.
The version lives in `installer/PilotBots.iss` (`AppVer`) and `native/src/version.h` (`PILOTBOTS_VERSION`, `PILOTBOTS_VERSION_NUM`).

---

## Português

Bots pilotos controlados por script para partidas privadas no [R1Delta](https://github.com/r1delta/r1delta) (Titanfall 1).
Os bots correm, pulam, fazem wallrun, chamam e pilotam titãs e lutam usando a física real de jogador.

**Instalação:** baixe `PilotBots_R1Delta_Setup_<versão>.exe` em [Releases](../../releases), feche o jogo e o launcher,
rode o instalador e marque as versões do cliente (pastas `app-*`) que devem receber a mod. A quantidade e a
letalidade dos bots ficam no menu de configurações da partida privada. Quando o launcher atualizar o R1Delta,
rode o instalador de novo. Para remover, use "Aplicativos" do Windows; tudo volta ao original.

**Como funciona:** o código nativo dos bots fica na `pilotbots.dll`, que se liga direto aos binários do jogo.
A `tier0.dll` oficial é mantida: o instalador faz backup dela e o `PilotBotsSetupHelper.exe` só acrescenta uma entrada de
importação para o Windows carregar a `pilotbots.dll` junto, então cada atualização do R1Delta mantém as próprias
correções. Cada hook confere os bytes antes de ser instalado; problemas ficam em `r1delta\bin_delta\pilotbots.log`.

**Limitações:** só funciona ao hospedar pelo cliente (sem efeito no `R1Delta_DS.exe`). Alguns arquivos oficiais
ainda são substituídos (feitos sobre o R1Delta 2.14.x); o resto entra por scripts autorun, sem alterar o jogo.

**Instalação no R1Delta 5.x:** o instalador ainda é o da 2.14.x. Compile com `build.bat` e rode
`installer\install.ps1` com o jogo e o launcher fechados (`-Uninstall` remove). A mod vira um addon do R1Delta em
`<Titanfall>\r1\addons\PilotBots`, e a `pilotbots.dll` é carregada por uma importação no `bin_delta\nmcogame64.dll`
(o módulo vazio do R1Delta) em vez da `tier0.dll`. Rode o script de novo depois de cada atualização do launcher.

**Novidades da 2.2.0:** suporte ao R1Delta 5.x (testado no 5.1.2): carregamento pelo `nmcogame64.dll`, hooks
encadeados nos do R1Delta, natives registradas pelo `RegisterFunction` da VM do servidor, scripts instalados como
addon, arquivos oficiais substituídos mesclados com os do 5.1.2 e o novo `installer\install.ps1`.

**Novidades da 2.1.7:**
- **Instalador marcado pelo Windows Defender** (`Program:Win32/Contebrew.A!ml`, um falso positivo da verificação por
  machine learning do Defender): o utilitário do instalador agora se chama `PilotBotsSetupHelper.exe` (era
  `pbinject.exe`). O instalador e os dois binários agora têm informações do arquivo (autor, produto, descrição,
  versão), e o instalador usa a compressão padrão. Nada mudou no funcionamento da mod. O `pbinject.exe` antigo é
  apagado na atualização.

**Novidades da 2.1.6:**
- **Capitães (Frontier Overhaul, Attrition e Hardpoint):** como os capitães que pilotam titãs nas introduções da
  campanha, um bot capitão ("Maj. Kane", "Capt. Voss") agora entra no lugar de um bot morto. Existe no máximo um
  na partida, e nenhum outro entra nos 60 segundos depois que um morre. Uma mensagem na tela avisa quando um
  capitão chega e quando cai.
  - **Contra você:** só quando você joga sozinho contra bots. O time dos bots ganha um capitão depois de perder 8
    bots (6 na letalidade alta, 5 na muito alta).
  - **A seu favor:** quando o seu time fica atrás por um sexto do limite de pontos, um capitão entra no seu time:
    50 pontos dos 300 do Attrition, 67 dos 400 do Hardpoint. Ele não entra se o time da frente já estiver perto do
    limite (90%).
  - **Titã:** ele sempre chega de titã, caindo do céu. O primeiro capitão da partida espera algum titã ser chamado.
    O titã dele tem 1,5x a vida e o dobro do escudo, e a arma principal, o ordnance e a tática amplificados, quando
    o jogo tem a versão amplificada. Ele só sai do titã quando ele fica condenado ou para lidar com um rodeio.
  - **IA de elite:** mira mais precisa, reação mais rápida, mais dashes e avanços mais agressivos, e ele vai atrás
    dos jogadores humanos primeiro. Com arma de longa distância (40mm, railgun, canhão de carga), a mira fica mais
    firme ainda e todo tiro é antecipado. Ele só soca um titã inimigo abaixo de 25% de vida.
  - **Dano:** os capitães dão 1,5x de dano em titãs de bots, incluindo os titãs de IA. Titãs de jogadores humanos e
    de outros capitães levam o dano normal.
  - A pé, ele usa o modelo de capitão da campanha.
- **Core dos titãs:** os titãs bots agora usam o core (Damage, Shield ou Dash). Eles ativam numa luta contra outro
  titã, ou quando estão muito feridos com um inimigo à vista. A rapidez com que usam o core depois de pronto depende
  da letalidade. Durante o core, dão dash com mais frequência.
- **Partidas cheias com o Frontier Overhaul:** a partida preenche todas as vagas com bots (6 contra 6 com um
  jogador) quando a quantidade de bots na configuração da partida está no máximo ou nunca foi mudada. Uma quantidade
  menor é respeitada. Com todas as vagas ocupadas, outro jogador não consegue entrar no meio da partida.

**Novidades da 2.1.5:**
- **Kraber:** os bots com a Kraber sempre miram pela luneta, têm a mira mais firme e só atiram quando a mira assenta
  no alvo, um tiro por ferrolho. Contra um piloto ou soldado colado, sacam a arma secundária.
- **Letalidade padrão com o Frontier Overhaul:** com o Frontier Overhaul instalado, os bots começam com letalidade
  muito alta, como os soldados dele. Sem ele, continuam em normal. Dá para mudar na configuração da partida.

**Correções de bugs da 2.1.5:**
- **Conflito com o Frontier Overhaul:** o Frontier Overhaul traz uma cópia antiga do gerenciador de bots com o mesmo
  nome de arquivo (`mp/_pilotbots_manager.nut`), e os arquivos de addon têm prioridade, então era essa cópia que
  rodava no lugar da nossa. Com o Frontier Overhaul instalado, as mudanças mais novas no gerenciador nunca
  funcionaram: sem bots no Frontier Defense e na Disputa de Titãs, e sem as correções de equilíbrio dos times e de
  criação de bots da 2.1.3 e da 2.1.4. O nosso agora é `mp/_pilotbots_botmanager.nut` e é sempre o carregado. Os bots continuam com os
  nomes de piloto do Frontier Overhaul.
- **Bots parados:** corrigidos os bots que entravam no meio da partida (por exemplo, para preencher uma vaga) e
  ficavam parados no mesmo lugar a partida inteira, morrendo várias vezes no mesmo spawn. A lista de nomes do
  Frontier Overhaul repete nomes, e um nome repetido entrava como "(1)Pilot Eta", que o gerenciador não
  reconhecia, então o bot ficava sem IA. Agora os nomes são conferidos antes, e um bot que ainda assim fique sem
  IA é assumido em poucos segundos.
- **Frontier Defense no Dig Site:** corrigida a partida que nunca começava (relógio de 15 minutos, "Internal Server
  script error" e depois vitória direta, sem ondas). O gerenciador registrava um callback de estado da partida, o
  que mudava a ordem em que o jogo roda os seus, e o Frontier Defense começava antes de a introdução estar pronta.
  O gerenciador não registra mais callbacks de estado da partida.
- **Titãs nos pontos (Hardpoint Domination):** os titãs bots não estacionam mais em cima de um ponto que já é do
  time. Eles ficam a uma distância e continuam lutando, em vez de bloquear a passagem.
- **Pontos de captura no Box (e MIA, Nest2):** esses mapas têm gatilhos de captura sem forma, então os bots nunca
  contavam como dentro do ponto. Agora os bots contam dentro de um raio em volta do ponto.
- **Respawn em mapas pequenos:** corrigido o jogador preso na tela de morte no Box, como piloto ou como titã, quando
  todos os pontos de spawn estavam à vista de algum bot. Depois de alguns segundos sem ponto seguro, o jogador
  nasce num ponto à vista do inimigo, e os titãs caem em pontos de piloto nos mapas sem pontos de titã.

**Novidades da 2.1.4:**
- **Frontier Defense:** os bots agora jogam o modo. Eles entram no esquadrão dos jogadores e voltam nos dropships
  das ondas.
  - Titãs morteiro e nucleares recebem esquadrões de bots. Os nucleares são combatidos de longe, sem soco nem
    rodeio, e os bots fogem quando um fica condenado.
  - Os bots saem para interceptar as ondas e patrulham as rotas inimigas entre elas. A partir da onda 4, também
    defendem a colhedora quando os inimigos chegam nela ou ela toma dano.
  - As torretas sentinela são montadas em lugares abertos, com vista para as rotas inimigas, em vez de onde o bot
    estivesse.
- **Disputa de Titãs:** os bots agora jogam o modo. Eles nascem dentro do titã como todo mundo e nunca ejetam nem
  saem dele (o modo não permite). Corrigido o titã bot "esmagado" no instante em que caía após o respawn.
- **Suicide spectres** (Frontier Overhaul e Frontier Defense): os bots não chutam nem socam mais esses espectros.
  Eles atiram neles primeiro e recuam quando um vem correndo.
- **Fumaça elétrica:** agora bloqueia a visão dos bots, a pé e em titãs. Nas letalidades alta e muito alta, o bot
  continua atirando por um instante num alvo que acabou de entrar na fumaça, com mira ruim.
- Testado com o R1Delta 2.14.14.

**Correções de bugs da 2.1.4:**
- **Equilíbrio dos times:** corrigidos os times ficando 6 contra 4 quando vários jogadores estavam do mesmo lado
  (por exemplo, 4 jogadores mais 2 bots contra só 4 bots). A quantidade de bots e os times são conferidos de novo a
  cada poucos segundos: os bots que faltam voltam, e um bot morto do time maior passa para o menor, até ficar 6
  contra 5 (uma vaga fica livre para outro jogador entrar).
- **Rodeio:** corrigido na origem o jogador ainda sendo arremessado para fora do mapa durante um rodeio no titã de
  um bot. Com alguém montado (ou que acabou de sair), o dash e o soco do titã bot ficam bloqueados, e o empurrão do
  soco e o arremesso da ejeção são limitados. Qualquer lançamento que ainda aconteça é contido e registrado no log.
- **Slaved Warheads / Multi-Target Missiles:** os titãs bots agora disparam essas armas. O código do aviso de lock
  apagava a trava logo antes do disparo, então o jogador via o aviso e nada vinha. As travas do Multi-Target agora
  são feitas pelo bot enquanto ele segura o botão.
- **Respawn no Frontier Defense:** corrigido um erro de script quando um jogador era morto por outro jogador (por
  exemplo, granada ou foguete de um bot). Ele interrompia os callbacks de morte, e nem os bots nem os jogadores
  conseguiam renascer.
- **Torretas no Frontier Defense:** corrigido o piloto dentro do titã não saindo para montar a torreta entregue
  no fim da onda, deixando a colhedora desprotegida. Agora o titã bot desembarca, monta a torreta e embarca de
  volta.
- **Capture the Point:** corrigido o piloto no titã tentando capturar pontos, o que não funciona dentro do titã.
  Agora o bot desembarca perto do ponto, captura a pé e volta para o titã quando o ponto é dele.

**Novidades da 2.1.3:**
- Os titãs bots não ejetam mais antes da hora: eles ejetavam com 15% da vida normal, antes de o titã entrar em
  estado crítico. Agora só ejetam com o titã em estado crítico, depois de um instante ou quando a vida crítica
  está acabando.
- O bot não sai mais do titã para lidar com um rodeio no meio de uma luta contra outro titã. Se estiver ganhando
  (ou se o titã inimigo estiver em estado crítico), ele termina a luta primeiro; se estiver perdendo, ele se afasta
  até sair da vista do titã inimigo, e só então sai para atirar no piloto montado. A fumaça elétrica continua
  sendo a primeira resposta.
- Corrigido o jogador ainda sendo arremessado longe durante um rodeio no titã de um bot: o soco do titã empurra o
  piloto mesmo quando não causa dano a quem está montado. Os titãs bots não dão mais soco enquanto um inimigo está
  montado neles nem logo depois que ele salta.
- Pilotos camuflados saltando para um rodeio não são mais vistos e socados pelos titãs bots: de dentro do cockpit,
  um piloto camuflado só é visto de perto, e se mover rápido não o denuncia mais.
- Bots que falham ao ser criados (sem vaga livre, por exemplo enquanto um jogador ainda carrega o mapa) são
  tentados de novo alguns segundos depois, em vez de ficarem de fora. Jogadores ainda carregando contam como uma
  vaga ocupada.

**Novidades da 2.1.2:**
- Os jogadores agora recebem o aviso de lock (o balão "TRAVANDO" / "TRAVADO" e o alarme) quando um bot trava
  neles com o Archer, os Multi-Target Missiles ou as Slaved Warheads.
- Os bots agora disparam o Archer: o lock do jogo nunca completa para bots, então ele é feito por script depois
  que o bot mantém a mira no titã por um instante. Se o Archer continuar sem disparar, os bots deixam de usá-lo
  até o fim do mapa.
- Os titãs bots agora usam as Slaved Warheads. Antes, eles esperavam um lock que nunca vinha e nunca disparavam.
- O cloak agora funciona contra os bots: eles só enxergam um piloto camuflado de perto (mais perto ainda de dentro
  de um titã), um pouco mais longe se ele estiver correndo, fazendo wallrun ou se acabou de atirar neles. Antes,
  os bots, e principalmente os titãs, viam pilotos camuflados a qualquer distância.
- Corrigidos bots que nunca nasciam em alguns mapas (Airbase): eles podiam receber uma classe de piloto que o mapa
  não aceita (`pilot_male_dm`), ou um corpo sem as animações de saída do dropship, e o spawn dava erro.
- Os loadouts dos bots agora mudam a cada partida. O sorteio do jogo nunca era inicializado, então os bots
  recebiam as mesmas armas em todas as partidas.
- Frontier Overhaul: corrigido o erro de script ao executar um titã pilotado fora do modo Attrition.
- Corrigido o jogador sendo arremessado para o alto ao saltar do titã de um bot depois de um rodeo: o titã dava
  dash enquanto o piloto ainda estava encostado no casco. Os titãs bots não dão mais dash enquanto um inimigo está
  montado neles nem logo depois que ele solta, e não tentam mais acertar um piloto que acabou de saltar.
- Os bots agora usam a Smart Pistol MK5 direito: o lock do jogo nunca se forma para bots, então os locks são feitos
  por script no tempo da própria arma (3 em pilotos, 2 em spectres, 1 em soldados) e o bot dispara com o lock
  completo. A vítima vê os locks se formando como contra um jogador.
- Os bots agora usam o Charge Rifle contra titãs. O arquivo da arma no R1Delta não a marca como antititã, então
  os bots nunca a sacavam.
- Bots e titãs agora morrem nos fossos letais (por exemplo, o poço do Outpost 207): os triggers de morte do mapa
  nunca tocam bots, e o dano deles mal arranha um titã.
- Nomes dos bots: os nomes de meme saíram e deram lugar a nomes no estilo Titanfall (Elena Castro, Pilot Hudson,
  Marauder 2-1, Santiago [MCOR]...), com mais sobrenomes, como Castro, Hudson, Marques, Santiago e Alphonse.

**Novidades da 2.1.1:** corrigido o "Internal Server script error" recorrente com o holograma do Frontier Overhaul
(também quando usado por jogadores); os bots não lançam holograma segurando arma antitanque e não ficam mais
parados esperando um domo de cobertura que não subiu.

**Novidades da 2.1.0:**
- **Compatibilidade:** compatível com o Frontier Overhaul e outras mods de script. Os ganchos dos bots saíram dos
  scripts do jogo, cópias antigas dos scripts de bots vindas de outras mods são substituídas, e os textos e
  configurações do menu ficaram independentes.
- **Itens do FO:** os bots usam a faca, a cobertura, o holograma e a minigun do Frontier Overhaul quando os carregam.
- **Correções:**
  - menu com o FO (sliders em 500, textos `#PM_`, travado no tutorial de burn cards);
  - "Internal Server script error" no lobby;
  - replay em terceira pessoa;
  - bots morrendo logo ao nascer;
  - erro com spectres fazendo rodeo.
- **Log:** erros de script agora vão para o `pilotbots.log`.

**Compilar:** Visual Studio 2022+ (C++ para desktop) e Inno Setup 6, depois rode `build.bat`.

## License / Licença

GPL-3.0 (see [LICENSE.md](LICENSE.md)), as this project is derived from R1Delta.
MinHook is BSD-2-Clause ([native/thirdparty/minhook/LICENSE.txt](native/thirdparty/minhook/LICENSE.txt)).
