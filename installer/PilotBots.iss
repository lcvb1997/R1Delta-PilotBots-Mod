; Instalador do Pilot Bots para R1Delta 5.x
; Instala os arquivos da mod no cliente do R1Delta (%LOCALAPPDATA%\R1Delta\current, ou outra pasta escolhida).
; Nenhuma DLL do jogo e substituida: o codigo nativo dos bots fica em pilotbots.dll, e o
; PilotBotsSetupHelper acrescenta uma entrada de importacao na r1delta.dll (a tier0.dll da 5.x e assinada e
; nao pode ser alterada) para o Windows carregar a pilotbots.dll junto.
; Poe sempre os addons de compatibilidade com Frontier Overhaul / R1.5Delta AllStar no topo do addonlist.txt (o
; primeiro da lista vence quando dois addons tem o mesmo arquivo), tambem sem esses addons na pasta; a
; pilotbots.dll os liga ou desliga cada vez que o jogo abre (UpdateCompatAddons); ver installer\compat.
; Faz backup dos arquivos originais (por versao do R1Delta) e restaura tudo ao desinstalar.

#define AppName "Pilot Bots para R1Delta"
; Mesma versao de native/src/version.h.
#define AppVer "3.1.3"
; Versao do R1Delta para a qual os scripts da mod e as compatibilidades foram feitos (os scripts sao arquivos
; do R1Delta com as mudancas dos bots; ver tambem installer\compat\build_compat.py --client-version).
#define R1DeltaVer "5.1.3"
; Dois instaladores saem deste arquivo: o normal, e com /DTitanPaint o que tambem instala o addon de pintura dos
; Titans (installer\payload\POTitanPaint). Sao o mesmo programa (mesmo AppId): um instala por cima do outro, e o
; normal nao mexe num addon de pintura que ja esteja la.
#ifdef TitanPaint
  #define OutSuffix "_TitanPaint"
#else
  #define OutSuffix ""
#endif
; So para testar sem tocar na instalacao de verdade: /DAppGuid=...
#ifndef AppGuid
  #define AppGuid "6B0C0E55-4F55-4C57-9D55-7B1C5B07B075"
#endif

[Setup]
AppId={{{#AppGuid}}
AppName={#AppName}
AppVersion={#AppVer}
AppPublisher=lcvb1997
VersionInfoVersion={#AppVer}.0
VersionInfoCompany=lcvb1997
VersionInfoDescription=Pilot Bots for R1Delta installer
VersionInfoProductName=Pilot Bots for R1Delta
VersionInfoProductVersion={#AppVer}
VersionInfoCopyright=Copyright (C) 2026 lcvb1997. GPL-3.0.
DefaultDirName={localappdata}\PilotBotsR1Delta
DisableDirPage=yes
DisableProgramGroupPage=yes
DisableReadyPage=no
PrivilegesRequired=lowest
OutputDir=..\release
OutputBaseFilename=PilotBots_R1Delta_Setup_{#AppVer}{#OutSuffix}
Compression=lzma2
SolidCompression=yes
WizardStyle=modern
UninstallDisplayName={#AppName}
CloseApplications=no

[Languages]
Name: "ptbr"; MessagesFile: "compiler:Languages\BrazilianPortuguese.isl"
Name: "en"; MessagesFile: "compiler:Default.isl"
Name: "ru"; MessagesFile: "compiler:Languages\Russian.isl"
Name: "zh"; MessagesFile: "ChineseSimplified.isl"

[CustomMessages]
ptbr.PickTitle=Cliente do R1Delta
ptbr.PickSub=Escolha em qual pasta do R1Delta instalar o Pilot Bots.
ptbr.PickHelp=Normalmente e a pasta "current" do R1Delta, ja marcada. Quando o R1Delta atualizar, rode este instalador de novo.
ptbr.AddFolder=Adicionar pasta...
ptbr.AddPrompt=Selecione a pasta do cliente R1Delta (a que contem a pasta "r1delta"):
ptbr.NotAClient=Essa pasta nao parece um cliente R1Delta 5 (nao tem r1delta\bin_delta\r1delta.dll).
ptbr.NoneFound=Nenhum cliente R1Delta encontrado automaticamente. Use "Adicionar pasta..." para indicar onde ele esta.
ptbr.NoneSelected=Marque pelo menos uma pasta.
ptbr.CopyFail=Nao foi possivel copiar o arquivo abaixo. Feche o jogo e o launcher do R1Delta e tente de novo.
ptbr.VersionWarn=Este R1Delta e a versao %1, mas o Pilot Bots foi feito para a %2. Pode nao funcionar. Instalar mesmo assim?
ptbr.PrePatched=A r1delta.dll desta pasta ja foi alterada para o Pilot Bots, mas este instalador nao tem o backup dela:%n%1%n%nReinstale ou repare o R1Delta pelo launcher e rode este instalador de novo. Esta pasta foi pulada.
ptbr.PrepareFail=Nao foi possivel preparar a r1delta.dll desta pasta (erro %2). Feche o jogo e o launcher e tente de novo:%n%1
ptbr.DoneCompatAS=Compatibilidade com o R1.5Delta AllStar instalada.
ptbr.DoneCompatBoth=Compatibilidade entre Frontier Overhaul e R1.5Delta AllStar instalada.
ptbr.DoneCompatNote=A compatibilidade com Frontier Overhaul / R1.5Delta AllStar fica instalada e e ligada ou desligada sozinha cada vez que o jogo abre, conforme esses addons estejam na pasta e ligados. Pode instala-los ou liga-los depois do Pilot Bots.
ptbr.CompatVersion=A compatibilidade com Frontier Overhaul / AllStar foi feita para o R1Delta %1 e nao foi instalada na versao %2.
ptbr.AllStarMismatch=O R1.5Delta AllStar encontrado nao e a versao para a qual esta versao do Pilot Bots foi feita. A correcao dele nao foi instalada, e o AllStar pode dar erros de script neste R1Delta. Procure uma versao mais nova do Pilot Bots.
ptbr.BothMismatch=O Frontier Overhaul e o R1.5Delta AllStar encontrados nao sao as versoes para as quais esta versao do Pilot Bots foi feita. A compatibilidade entre os dois nao foi instalada: deixe so um deles ligado.
ptbr.NoGamePath=A pasta do jogo do R1Delta nao foi encontrada, entao os addons (Frontier Overhaul / AllStar) nao foram verificados.
en.PickTitle=R1Delta client
en.PickSub=Choose which R1Delta folder gets Pilot Bots.
en.PickHelp=This is normally R1Delta's "current" folder, already ticked. When R1Delta updates, run this installer again.
en.AddFolder=Add folder...
en.AddPrompt=Select the R1Delta client folder (the one containing the "r1delta" folder):
en.NotAClient=That folder does not look like an R1Delta 5 client (no r1delta\bin_delta\r1delta.dll).
en.NoneFound=No R1Delta client found automatically. Use "Add folder..." to point to it.
en.NoneSelected=Tick at least one folder.
en.CopyFail=Could not copy the file below. Close the game and the R1Delta launcher and try again.
en.VersionWarn=This R1Delta is version %1, but Pilot Bots was made for %2. It may not work. Install anyway?
en.PrePatched=The r1delta.dll in this folder was already changed for Pilot Bots, but this installer has no backup of it:%n%1%n%nReinstall or repair R1Delta from the launcher and run this installer again. This folder was skipped.
en.PrepareFail=Could not prepare the r1delta.dll in this folder (error %2). Close the game and the launcher and try again:%n%1
en.DoneCompatAS=R1.5Delta AllStar compatibility installed.
en.DoneCompatBoth=Frontier Overhaul + R1.5Delta AllStar compatibility installed.
en.DoneCompatNote=The Frontier Overhaul / R1.5Delta AllStar compatibility is installed and turns itself on or off each time the game starts, depending on whether those addons are in the folder and enabled. You can install or enable them after Pilot Bots.
en.CompatVersion=The Frontier Overhaul / AllStar compatibility was made for R1Delta %1, so it was not installed on version %2.
en.AllStarMismatch=The R1.5Delta AllStar found is not the version this Pilot Bots release was made for. Its fix was not installed, and AllStar may show script errors on this R1Delta. Look for a newer Pilot Bots release.
en.BothMismatch=The Frontier Overhaul and R1.5Delta AllStar found are not the versions this Pilot Bots release was made for. The compatibility between them was not installed: keep only one of the two enabled.
en.NoGamePath=R1Delta's game folder was not found, so the addons (Frontier Overhaul / AllStar) were not checked.

ru.PickTitle=Клиент R1Delta
ru.PickSub=Выберите папку R1Delta, в которую нужно установить Pilot Bots.
ru.PickHelp=Обычно это папка "current" R1Delta, она уже отмечена. После обновления R1Delta запустите этот установщик снова.
ru.AddFolder=Добавить папку...
ru.AddPrompt=Выберите папку клиента R1Delta (ту, где находится папка "r1delta"):
ru.NotAClient=Эта папка не похожа на клиент R1Delta 5 (нет r1delta\bin_delta\r1delta.dll).
ru.NoneFound=Клиент R1Delta не найден автоматически. Нажмите "Добавить папку...", чтобы указать его расположение.
ru.NoneSelected=Отметьте хотя бы одну папку.
ru.CopyFail=Не удалось скопировать файл ниже. Закройте игру и лаунчер R1Delta и повторите попытку.
ru.VersionWarn=Это R1Delta версии %1, а Pilot Bots сделан для %2. Может не работать. Всё равно установить?
ru.PrePatched=r1delta.dll в этой папке уже изменена для Pilot Bots, но у установщика нет её резервной копии:%n%1%n%nПереустановите или восстановите R1Delta через лаунчер и запустите установщик снова. Эта папка пропущена.
ru.PrepareFail=Не удалось подготовить r1delta.dll в этой папке (ошибка %2). Закройте игру и лаунчер и повторите попытку:%n%1
ru.DoneCompatAS=Совместимость с R1.5Delta AllStar установлена.
ru.DoneCompatBoth=Совместимость Frontier Overhaul и R1.5Delta AllStar установлена.
ru.DoneCompatNote=Совместимость с Frontier Overhaul / R1.5Delta AllStar установлена и включается или отключается сама при каждом запуске игры, в зависимости от того, установлены и включены ли эти аддоны. Их можно установить или включить после Pilot Bots.
ru.CompatVersion=Совместимость с Frontier Overhaul / AllStar сделана для R1Delta %1 и не была установлена на версию %2.
ru.AllStarMismatch=Найденный R1.5Delta AllStar — не та версия, для которой сделан этот выпуск Pilot Bots. Исправление для него не установлено, и AllStar может выдавать ошибки скриптов в этой версии R1Delta. Поищите более новый выпуск Pilot Bots.
ru.BothMismatch=Найденные Frontier Overhaul и R1.5Delta AllStar — не те версии, для которых сделан этот выпуск Pilot Bots. Совместимость между ними не установлена: оставьте включённым только один из них.
ru.NoGamePath=Папка игры R1Delta не найдена, поэтому аддоны (Frontier Overhaul / AllStar) не проверялись.
zh.PickTitle=R1Delta 客户端
zh.PickSub=选择要安装 Pilot Bots 的 R1Delta 文件夹。
zh.PickHelp=通常是 R1Delta 的 "current" 文件夹,已默认勾选。R1Delta 更新后,请再次运行此安装程序。
zh.AddFolder=添加文件夹...
zh.AddPrompt=请选择 R1Delta 客户端文件夹(包含 "r1delta" 子文件夹的那个):
zh.NotAClient=该文件夹不像是 R1Delta 5 客户端(没有 r1delta\bin_delta\r1delta.dll)。
zh.NoneFound=未自动找到 R1Delta 客户端。请使用"添加文件夹..."指定其位置。
zh.NoneSelected=请至少勾选一个文件夹。
zh.CopyFail=无法复制下面的文件。请关闭游戏和 R1Delta 启动器后重试。
zh.VersionWarn=此 R1Delta 版本为 %1,但 Pilot Bots 是为 %2 制作的。可能无法正常工作。仍要安装吗?
zh.PrePatched=此文件夹中的 r1delta.dll 已经为 Pilot Bots 修改过,但安装程序没有它的备份:%n%1%n%n请通过启动器重新安装或修复 R1Delta,然后再次运行此安装程序。已跳过此文件夹。
zh.PrepareFail=无法处理此文件夹中的 r1delta.dll(错误 %2)。请关闭游戏和启动器后重试:%n%1
zh.DoneCompatAS=已安装 R1.5Delta AllStar 兼容补丁。
zh.DoneCompatBoth=已安装 Frontier Overhaul 与 R1.5Delta AllStar 的兼容补丁。
zh.DoneCompatNote=Frontier Overhaul / R1.5Delta AllStar 兼容补丁已安装,每次启动游戏时会根据这些附加组件是否存在并启用而自动开启或关闭。可以在安装 Pilot Bots 之后再安装或启用它们。
zh.CompatVersion=Frontier Overhaul / AllStar 兼容补丁是为 R1Delta %1 制作的,因此未安装到 %2 版本。
zh.AllStarMismatch=找到的 R1.5Delta AllStar 不是此版本 Pilot Bots 所对应的版本。未安装其修复补丁,AllStar 在此 R1Delta 上可能出现脚本错误。请寻找更新的 Pilot Bots 版本。
zh.BothMismatch=找到的 Frontier Overhaul 和 R1.5Delta AllStar 不是此版本 Pilot Bots 所对应的版本。未安装两者之间的兼容补丁:请只启用其中一个。
zh.NoGamePath=未找到 R1Delta 的游戏文件夹,因此未检查附加组件(Frontier Overhaul / AllStar)。

ptbr.DonePaint=Addon de pintura dos Titans instalado. As cores sao escolhidas no lobby, na edicao de cada loadout de Titan.
ptbr.NoPaint=A pasta do jogo do R1Delta nao foi encontrada, entao o addon de pintura dos Titans nao foi instalado.
en.DonePaint=Titan paint addon installed. Pick the colors in the lobby, when editing each Titan loadout.
en.NoPaint=R1Delta's game folder was not found, so the Titan paint addon was not installed.
ru.DonePaint=Аддон окраски титанов установлен. Цвета выбираются в лобби при редактировании каждого набора титана.
ru.NoPaint=Папка игры R1Delta не найдена, поэтому аддон окраски титанов не установлен.
zh.DonePaint=已安装泰坦涂装附加组件。可在大厅编辑每个泰坦配置时选择颜色。
zh.NoPaint=未找到 R1Delta 的游戏文件夹,因此未安装泰坦涂装附加组件。

[Files]
Source: "payload\POMotorNativoBots\*"; DestDir: "{app}\payload\bin_delta"; Flags: recursesubdirs createallsubdirs ignoreversion
Source: "payload\POScriptsIABots\*"; DestDir: "{app}\payload\scripts\vscripts"; Flags: recursesubdirs createallsubdirs ignoreversion
Source: "payload\POMenuETextos\*"; DestDir: "{app}\payload\resource"; Flags: recursesubdirs createallsubdirs ignoreversion
Source: "payload\POCompat\*"; DestDir: "{app}\compat"; Flags: recursesubdirs createallsubdirs ignoreversion
; o que a pilotbots.dll usa para ligar ou desligar os addons de compatibilidade cada vez que o jogo abre
Source: "payload\POCompat\compat.txt"; DestDir: "{app}\payload\bin_delta\pilotbots_compat"; Flags: ignoreversion
Source: "payload\POCompat\*.sha1"; DestDir: "{app}\payload\bin_delta\pilotbots_compat"; Flags: ignoreversion
Source: "ferramentas\PilotBotsSetupHelper.exe"; DestDir: "{app}"; Flags: ignoreversion
#ifdef TitanPaint
; direto na pasta de addons do jogo; o proprio Inno Setup tira estes arquivos ao desinstalar
Source: "payload\POTitanPaint\*"; DestDir: "{code:PaintDir}"; Check: HaveGame; Flags: recursesubdirs createallsubdirs ignoreversion
#endif

[InstallDelete]
#ifdef TitanPaint
Type: filesandordirs; Name: "{code:PaintDir}"; Check: HaveGame
#endif
; o mesmo utilitario com o nome antigo (ate a 2.1.6)
Type: files; Name: "{app}\pbinject.exe"
; payload de uma versao anterior: arquivos que sairam da mod nao podem ser copiados de novo
Type: filesandordirs; Name: "{app}\payload"
Type: filesandordirs; Name: "{app}\compat"

[UninstallDelete]
Type: filesandordirs; Name: "{app}\backup"
Type: filesandordirs; Name: "{app}\backup5"
Type: filesandordirs; Name: "{app}\payload"
Type: filesandordirs; Name: "{app}\compat"
Type: files; Name: "{app}\manifest.txt"
Type: files; Name: "{app}\files.txt"
Type: files; Name: "{app}\manifest5.txt"
Type: files; Name: "{app}\files5.txt"
Type: files; Name: "{app}\addons5.txt"
Type: files; Name: "{app}\paint5.txt"

[Code]
const
  CoreDll = 'bin_delta\r1delta.dll';
  { Versao 2.x (clientes app-* do launcher antigo): so para desinstalar o que ela deixou. }
  OldTier0 = 'bin_delta\tier0.dll';
  CompatAS = 'PilotBots.Compat_AllStar';
  CompatBoth = 'PilotBots.Compat_FO_AllStar';
  PaintAddon = 'PilotBots.TitanPaint';

var
  PickPage: TWizardPage;
  PickList: TNewCheckListBox;
  AddBtn: TNewButton;
  InstalledCount: Integer;
  FirstClient: String;
  Summary: String;

{ ---------- utilidades ---------- }

{ Lista (caminhos relativos) todos os arquivos de Base, recursivo. }
procedure CollectFiles(const Base, Rel: String; List: TStringList);
var
  FR: TFindRec;
begin
  if FindFirst(Base + Rel + '*', FR) then
  try
    repeat
      if (FR.Name <> '.') and (FR.Name <> '..') then
      begin
        if FR.Attributes and FILE_ATTRIBUTE_DIRECTORY <> 0 then
          CollectFiles(Base, Rel + FR.Name + '\', List)
        else
          List.Add(Rel + FR.Name);
      end;
    until not FindNext(FR);
  finally
    FindClose(FR);
  end;
end;

function CopyOver(const Src, Dst: String): Boolean;
begin
  ForceDirectories(ExtractFilePath(Dst));
  Result := FileCopy(Src, Dst, False);
  if not Result then
    MsgBox(CustomMessage('CopyFail') + #13#10#13#10 + Dst, mbError, MB_OK);
end;

function CopyTree(const Src, Dst: String): Boolean;
var
  L: TStringList;
  I: Integer;
begin
  Result := True;
  L := TStringList.Create;
  try
    CollectFiles(AddBackslash(Src), '', L);
    for I := 0 to L.Count - 1 do
      if not CopyOver(AddBackslash(Src) + L[I], AddBackslash(Dst) + L[I]) then
      begin
        Result := False;
        Exit;
      end;
  finally
    L.Free;
  end;
end;

procedure AddSummary(const S: String);
begin
  if Summary <> '' then
    Summary := Summary + #13#10#13#10;
  Summary := Summary + S;
end;

{ O texto entre aspas que vem depois de Key (ex.: "addontitle" "Nome") ; vazio se nao houver. }
function QuotedAfter(const Data, Key: String): String;
var
  S: String;
  P: Integer;
begin
  Result := '';
  P := Pos(Lowercase('"' + Key + '"'), Lowercase(Data));
  if P = 0 then Exit;
  S := Copy(Data, P + Length(Key) + 2, MaxInt);
  P := Pos('"', S);
  if P = 0 then Exit;
  S := Copy(S, P + 1, MaxInt);
  P := Pos('"', S);
  if P = 0 then Exit;
  Result := Copy(S, 1, P - 1);
end;

{ O primeiro texto entre aspas da linha (no addonlist.txt, o nome do addon). }
function FirstQuoted(const Line: String): String;
var
  S: String;
  P: Integer;
begin
  Result := '';
  P := Pos('"', Line);
  if P = 0 then Exit;
  S := Copy(Line, P + 1, MaxInt);
  P := Pos('"', S);
  if P = 0 then Exit;
  Result := Copy(S, 1, P - 1);
end;

{ Valor de "chave=valor" em compat\compat.txt. }
function CompatValue(const Key: String): String;
var
  L: TStringList;
  I: Integer;
begin
  Result := '';
  L := TStringList.Create;
  try
    if FileExists(ExpandConstant('{app}\compat\compat.txt')) then
      L.LoadFromFile(ExpandConstant('{app}\compat\compat.txt'));
    for I := 0 to L.Count - 1 do
      if CompareText(Copy(L[I], 1, Length(Key) + 1), Key + '=') = 0 then
        Result := Trim(Copy(L[I], Length(Key) + 2, MaxInt));
  finally
    L.Free;
  end;
end;

{ ---------- cliente ---------- }

{ Versao do cliente, de sq.version (<version>5.1.2</version>); vazio se nao houver. }
function ClientVersion(const Target: String): String;
var
  Data: AnsiString;
  S: String;
  P: Integer;
begin
  Result := '';
  if not LoadStringFromFile(AddBackslash(Target) + 'sq.version', Data) then Exit;
  S := String(Data);
  P := Pos('<version>', S);
  if P = 0 then Exit;
  S := Copy(S, P + 9, MaxInt);
  P := Pos('</version>', S);
  if P = 0 then Exit;
  Result := Trim(Copy(S, 1, P - 1));
end;

function HasClient(const Dir: String): Boolean;
begin
  Result := FileExists(AddBackslash(Dir) + 'r1delta\' + CoreDll);
end;

{ A r1delta.dll ja importa a pilotbots.dll? }
function ImportPresent(const Dll: String): Boolean;
var
  Rc: Integer;
begin
  Result := FileExists(Dll) and
            Exec(ExpandConstant('{app}\PilotBotsSetupHelper.exe'), '--check "' + Dll + '"', '', SW_HIDE,
                 ewWaitUntilTerminated, Rc) and (Rc = 0);
end;

procedure AddClient(const Dir: String; Checked: Boolean);
var
  I: Integer;
  Caption: String;
begin
  for I := 0 to PickList.Items.Count - 1 do
    if CompareText(PickList.ItemSubItem[I], Dir) = 0 then
    begin
      PickList.Checked[I] := True;
      Exit;
    end;
  Caption := ExtractFileName(RemoveBackslash(Dir));
  if ClientVersion(Dir) <> '' then
    Caption := Caption + ' (R1Delta ' + ClientVersion(Dir) + ')';
  PickList.AddCheckBox(Caption, Dir, 0, Checked, True, False, False, nil);
end;

procedure AddBtnClick(Sender: TObject);
var
  Dir: String;
begin
  Dir := '';
  if BrowseForFolder(CustomMessage('AddPrompt'), Dir, False) then
  begin
    Dir := RemoveBackslash(Dir);
    if HasClient(Dir) then
      AddClient(Dir, True)
    else
      MsgBox(CustomMessage('NotAClient'), mbError, MB_OK);
  end;
end;

procedure InitializeWizard;
var
  Help: TNewStaticText;
  Dir: String;
begin
  PickPage := CreateCustomPage(wpWelcome, CustomMessage('PickTitle'), CustomMessage('PickSub'));

  Help := TNewStaticText.Create(PickPage);
  Help.Parent := PickPage.Surface;
  Help.Left := 0;
  Help.Top := 0;
  Help.Width := PickPage.SurfaceWidth;
  Help.AutoSize := False;
  Help.WordWrap := True;
  Help.Height := ScaleY(32);
  Help.Caption := CustomMessage('PickHelp');

  PickList := TNewCheckListBox.Create(PickPage);
  PickList.Parent := PickPage.Surface;
  PickList.Left := 0;
  PickList.Top := Help.Height + ScaleY(8);
  PickList.Width := PickPage.SurfaceWidth;
  PickList.Height := PickPage.SurfaceHeight - PickList.Top - ScaleY(36);

  AddBtn := TNewButton.Create(PickPage);
  AddBtn.Parent := PickPage.Surface;
  AddBtn.Caption := CustomMessage('AddFolder');
  AddBtn.Left := 0;
  AddBtn.Top := PickPage.SurfaceHeight - ScaleY(28);
  AddBtn.Width := ScaleX(130);
  AddBtn.Height := ScaleY(26);
  AddBtn.OnClick := @AddBtnClick;

  Dir := ExpandConstant('{localappdata}\R1Delta\current');
  if HasClient(Dir) then
    AddClient(Dir, True);
  { instalacao silenciosa/teste: /CLIENTDIR="pasta" instala so nessa pasta }
  if ExpandConstant('{param:CLIENTDIR|}') <> '' then
  begin
    PickList.Items.Clear;
    AddClient(RemoveBackslash(ExpandConstant('{param:CLIENTDIR|}')), True);
  end;
  if (PickList.Items.Count = 0) and not WizardSilent then
    MsgBox(CustomMessage('NoneFound'), mbInformation, MB_OK);
end;

function NextButtonClick(CurPageID: Integer): Boolean;
var
  I: Integer;
  Ver, Want: String;
begin
  Result := True;
  if CurPageID = PickPage.ID then
  begin
    Result := False;
    for I := 0 to PickList.Items.Count - 1 do
      if PickList.Checked[I] then
        Result := True;
    if not Result then
      MsgBox(CustomMessage('NoneSelected'), mbError, MB_OK)
    else
    begin
      Want := '{#R1DeltaVer}';
      for I := 0 to PickList.Items.Count - 1 do
      begin
        Ver := ClientVersion(PickList.ItemSubItem[I]);
        if PickList.Checked[I] and (Ver <> '') and (Want <> '') and (Ver <> Want) then
          if MsgBox(FmtMessage(CustomMessage('VersionWarn'), [Ver, Want]), mbConfirmation, MB_YESNO) = IDNO then
            Result := False;
      end;
    end;
  end;
end;

{ manifest5.txt: uma linha por cliente, "indice|pasta|versao do R1Delta". Backup dos originais em
  backup5\indice\versao\ (o launcher troca a pasta "current" inteira a cada atualizacao, entao um backup
  so vale para a versao em que foi feito). Files inclui a r1delta.dll, que nao vem no payload: so e
  salva e depois recebe a importacao. }
procedure InstallInto(const Target: String; Files, Manifest: TStringList);
var
  I, Idx, Line, P, Rc: Integer;
  Ver, OldVer, BackupBase, Src, Dst, Bak, CoreDst, CoreBak: String;
begin
  Ver := ClientVersion(Target);
  if Ver = '' then
    Ver := 'unknown';
  Idx := -1;
  Line := -1;
  OldVer := '';
  for I := 0 to Manifest.Count - 1 do
  begin
    P := Pos('|', Manifest[I]);
    Src := Copy(Manifest[I], P + 1, MaxInt);
    if Pos('|', Src) > 0 then
    begin
      OldVer := Copy(Src, Pos('|', Src) + 1, MaxInt);
      Src := Copy(Src, 1, Pos('|', Src) - 1);
    end;
    if CompareText(Src, Target) = 0 then
    begin
      Idx := StrToIntDef(Copy(Manifest[I], 1, P - 1), -1);
      Line := I;
      Break;
    end;
  end;
  if Idx < 0 then
  begin
    Idx := Manifest.Count;
    OldVer := '';
    Manifest.Add('');
    Line := Manifest.Count - 1;
  end;
  { O backup de outra versao do R1Delta nao serve mais: o launcher ja trocou esses arquivos. }
  if (OldVer <> '') and (OldVer <> Ver) then
    DelTree(ExpandConstant('{app}\backup5\') + IntToStr(Idx) + '\' + OldVer, True, True, True);
  Manifest[Line] := IntToStr(Idx) + '|' + Target + '|' + Ver;

  BackupBase := ExpandConstant('{app}\backup5\') + IntToStr(Idx) + '\' + Ver + '\';
  CoreDst := AddBackslash(Target) + 'r1delta\' + CoreDll;
  CoreBak := BackupBase + CoreDll;

  { Sem o original da r1delta.dll nao da para desinstalar depois. }
  if not FileExists(CoreBak) and ImportPresent(CoreDst) then
  begin
    MsgBox(FmtMessage(CustomMessage('PrePatched'), [Target]), mbError, MB_OK);
    Exit;
  end;

  { Backups primeiro. Arquivo que nao existia antes da primeira instalacao ganha um marcador .pbnew,
    para uma reinstalacao nao salvar a copia da mod como se fosse original. }
  for I := 0 to Files.Count - 1 do
  begin
    Dst := AddBackslash(Target) + 'r1delta\' + Files[I];
    Bak := BackupBase + Files[I];
    if not FileExists(Bak) and not FileExists(Bak + '.pbnew') then
    begin
      ForceDirectories(ExtractFilePath(Bak));
      if FileExists(Dst) then
        FileCopy(Dst, Bak, False)
      else
        SaveStringToFile(Bak + '.pbnew', '', False);
    end;
  end;
  if not FileExists(CoreBak) then
  begin
    MsgBox(FmtMessage(CustomMessage('PrepareFail'), [CoreDst, 'backup']), mbError, MB_OK);
    Exit;
  end;

  for I := 0 to Files.Count - 1 do
  begin
    Src := ExpandConstant('{app}\payload\') + Files[I];
    Dst := AddBackslash(Target) + 'r1delta\' + Files[I];
    Bak := BackupBase + Files[I];
    if FileExists(Src) then
    begin
      if not CopyOver(Src, Dst) then
        Exit;
    end
    else if CompareText(Files[I], CoreDll) <> 0 then
    begin
      { Arquivo de uma versao anterior da mod que esta versao nao usa mais: volta o original, ou some
        se nao existia antes da mod. }
      if FileExists(Bak) then
        CopyOver(Bak, Dst)
      else if FileExists(Bak + '.pbnew') then
        DeleteFile(Dst);
    end;
  end;

  { PilotBotsSetupHelper deixa como esta uma DLL que ja tem a importacao (e retorna 0). }
  if not Exec(ExpandConstant('{app}\PilotBotsSetupHelper.exe'), '"' + CoreDst + '" "' + CoreDst + '"', '',
              SW_HIDE, ewWaitUntilTerminated, Rc) or (Rc <> 0) then
  begin
    MsgBox(FmtMessage(CustomMessage('PrepareFail'), [CoreDst, IntToStr(Rc)]), mbError, MB_OK);
    Exit;
  end;
  InstalledCount := InstalledCount + 1;
  if FirstClient = '' then
    FirstClient := Target;
end;

{ ---------- addons (Frontier Overhaul / R1.5Delta AllStar) ---------- }

function GameAddonsRoot(var Root: String): Boolean;
begin
  { teste: /GAMEDIR="pasta" no lugar da pasta do jogo registrada pelo R1Delta }
  Root := ExpandConstant('{param:GAMEDIR|}');
  Result := ((Root <> '') or RegQueryStringValue(HKEY_CURRENT_USER, 'Software\R1Delta', 'InstallPath', Root)) and
            DirExists(AddBackslash(Root) + 'r1');
  if Result then
    Root := AddBackslash(Root) + 'r1\';
end;

#ifdef TitanPaint
function HaveGame: Boolean;
var
  Root: String;
begin
  Result := GameAddonsRoot(Root);
end;

{ So e usada com HaveGame; sem a pasta do jogo devolve uma pasta que nao existe, nunca vazio. }
function PaintDir(Param: String): String;
var
  Root: String;
begin
  if GameAddonsRoot(Root) then
    Result := Root + 'addons\' + PaintAddon
  else
    Result := ExpandConstant('{app}\no_game_folder');
end;
#endif

{ Pasta (nome) do addon com esse titulo no addoninfo.txt; vazio se nao houver. }
function FindAddon(const Addons, Title: String): String;
var
  FR: TFindRec;
  Data: AnsiString;
begin
  Result := '';
  if FindFirst(Addons + '*', FR) then
  try
    repeat
      if (FR.Attributes and FILE_ATTRIBUTE_DIRECTORY <> 0) and (FR.Name <> '.') and (FR.Name <> '..') and
         LoadStringFromFile(Addons + FR.Name + '\addoninfo.txt', Data) and
         (CompareText(QuotedAfter(String(Data), 'addontitle'), Title) = 0) then
      begin
        Result := FR.Name;
        Exit;
      end;
    until not FindNext(FR);
  finally
    FindClose(FR);
  end;
end;

{ O addon esta ligado no addonlist.txt? Um addon que nao esta na lista o R1Delta acrescenta ligado. }
function AddonEnabled(List: TStringList; const Name: String): Boolean;
var
  I: Integer;
begin
  Result := True;
  for I := 0 to List.Count - 1 do
    if CompareText(FirstQuoted(List[I]), Name) = 0 then
      Result := QuotedAfter(List[I], Name) = '1';
end;

{ Cada linha de ListFile e "caminho|sha1": todos os arquivos precisam existir em Dir com esse conteudo. Quem confere e
  o PilotBotsSetupHelper (--match), com CRLF lido como LF, do mesmo jeito que a pilotbots.dll: o AllStar baixado como
  ZIP do GitHub e o clonado com git tem fins de linha diferentes. Count = numero de linhas da lista. }
function MatchesFingerprint(const ListFile, Dir: String; var Count: Integer): Boolean;
var
  L: TStringList;
  I, Rc: Integer;
begin
  Count := 0;
  L := TStringList.Create;
  try
    L.LoadFromFile(ListFile);
    for I := 0 to L.Count - 1 do
      if Pos('|', L[I]) > 0 then
        Count := Count + 1;
  finally
    L.Free;
  end;
  Result := Exec(ExpandConstant('{app}\PilotBotsSetupHelper.exe'), '--match "' + ListFile + '" "' + RemoveBackslash(Dir) + '"',
                 '', SW_HIDE, ewWaitUntilTerminated, Rc) and (Rc = 0);
end;

{ O AllStar e exatamente o usado nas mesclagens: os mesmos arquivos de script e texto, nenhum a mais. }
function AllStarMatches(const Dir: String): Boolean;
var
  L: TStringList;
  N: Integer;
begin
  Result := MatchesFingerprint(ExpandConstant('{app}\compat\allstar.sha1'), Dir, N);
  if not Result then Exit;
  L := TStringList.Create;
  try
    CollectFiles(Dir, 'scripts\', L);
    CollectFiles(Dir, 'resource\', L);
    Result := L.Count = N;
  finally
    L.Free;
  end;
end;

{ Os arquivos que o FO e o AllStar tem em comum sao exatamente os mesclados, com o conteudo esperado. }
function FOMatches(const FODir, ASDir: String): Boolean;
var
  L: TStringList;
  I, N, Common: Integer;
begin
  Result := MatchesFingerprint(ExpandConstant('{app}\compat\fo.sha1'), FODir, N);
  if not Result then Exit;
  L := TStringList.Create;
  try
    CollectFiles(ASDir, '', L);
    Common := 0;
    for I := 0 to L.Count - 1 do
      if (CompareText(L[I], 'addoninfo.txt') <> 0) and FileExists(FODir + L[I]) then
        Common := Common + 1;
    Result := Common = N;
  finally
    L.Free;
  end;
end;

{ Tira as linhas dos addons de compatibilidade e poe as de Names ("nome|0" ou "nome|1") no topo (o primeiro da
  lista vence). Um addon que nao esta na lista o R1Delta liga: os de compatibilidade entram sempre, mesmo com "0". }
procedure UpdateAddonList(const ListFile: String; List: TStringList; Names: TStringList);
var
  I, J, Top, P: Integer;
begin
  for I := List.Count - 1 downto 0 do
    if (CompareText(FirstQuoted(List[I]), CompatAS) = 0) or (CompareText(FirstQuoted(List[I]), CompatBoth) = 0) then
      List.Delete(I);
  { Sem addonlist.txt o R1Delta liga todos os addons; so se cria um se houver compatibilidade a pôr. }
  if (List.Count = 0) and (Names.Count = 0) then
    Exit;
  if List.Count = 0 then
  begin
    List.Add('"AddonList"');
    List.Add('{');
    List.Add('}');
  end;
  Top := -1;
  for I := 0 to List.Count - 1 do
    if (Top < 0) and (Trim(List[I]) = '{') then
      Top := I;
  if Top < 0 then Exit;
  for J := Names.Count - 1 downto 0 do
  begin
    P := Pos('|', Names[J]);
    List.Insert(Top + 1, #9 + '"' + Copy(Names[J], 1, P - 1) + '"' + #9#9 + '"' + Copy(Names[J], P + 1, MaxInt) + '"');
  end;
  List.SaveToFile(ListFile);
end;

{ Tira a linha do addon de pintura; com Add, poe ela de novo, ligada, logo abaixo das de compatibilidade (acima dos
  outros addons, para o botao de pintura do menu valer). }
procedure UpdatePaintLine(const ListFile: String; Add: Boolean);
var
  List: TStringList;
  I, At: Integer;
begin
  { Sem addonlist.txt o R1Delta liga todos os addons. }
  if not FileExists(ListFile) then Exit;
  List := TStringList.Create;
  try
    List.LoadFromFile(ListFile);
    for I := List.Count - 1 downto 0 do
      if CompareText(FirstQuoted(List[I]), PaintAddon) = 0 then
        List.Delete(I);
    if Add then
    begin
      At := -1;
      for I := 0 to List.Count - 1 do
        if ((At < 0) and (Trim(List[I]) = '{')) or (CompareText(FirstQuoted(List[I]), CompatAS) = 0) or
           (CompareText(FirstQuoted(List[I]), CompatBoth) = 0) then
          At := I + 1;
      if At < 0 then Exit;
      List.Insert(At, #9 + '"' + PaintAddon + '"' + #9#9 + '"1"');
    end;
    List.SaveToFile(ListFile);
  finally
    List.Free;
  end;
end;

#ifdef TitanPaint
procedure InstallPaint;
var
  Root: String;
begin
  if not GameAddonsRoot(Root) then
  begin
    AddSummary(CustomMessage('NoPaint'));
    Exit;
  end;
  UpdatePaintLine(Root + 'addonlist.txt', True);
  SaveStringToFile(ExpandConstant('{app}\paint5.txt'), Root, False);
  AddSummary(CustomMessage('DonePaint'));
end;
#endif

function OnOff(B: Boolean): String;
begin
  if B then
    Result := '1'
  else
    Result := '0';
end;

{ Os addons de compatibilidade vao sempre para a pasta de addons, tambem sem Frontier Overhaul / AllStar (ha quem
  os instale depois do Pilot Bots). Aqui ficam ligados so se o addon de origem ja esta la, ligado e na versao
  usada nas mesclagens; a pilotbots.dll refaz essa conta cada vez que o jogo abre (UpdateCompatAddons). }
procedure InstallAddons(const Client: String);
var
  Root, Addons, ListFile, FO, AllStar, Want, Ver: String;
  List, Names, Copies, Rec: TStringList;
  I: Integer;
  HaveAS, HaveBoth, ASOn, BothOn, ASUsed, FOUsed: Boolean;
begin
  if not GameAddonsRoot(Root) then
  begin
    AddSummary(CustomMessage('NoGamePath'));
    Exit;
  end;
  Addons := Root + 'addons\';
  ListFile := Root + 'addonlist.txt';
  List := TStringList.Create;
  Names := TStringList.Create;
  Copies := TStringList.Create;
  Rec := TStringList.Create;
  try
    if FileExists(ListFile) then
      List.LoadFromFile(ListFile);
    { os de uma instalacao anterior: refeitos abaixo }
    DelTree(Addons + CompatAS, True, True, True);
    DelTree(Addons + CompatBoth, True, True, True);

    AllStar := FindAddon(Addons, CompatValue('allstar_title'));
    FO := FindAddon(Addons, CompatValue('fo_title'));
    ASUsed := (AllStar <> '') and AddonEnabled(List, AllStar);
    FOUsed := (FO <> '') and AddonEnabled(List, FO);
    Want := CompatValue('client_version');
    if Want = '' then
      Want := '{#R1DeltaVer}';
    Ver := ClientVersion(Client);
    HaveAS := False;
    HaveBoth := False;
    if Ver <> Want then
    begin
      if ASUsed or FOUsed then
        AddSummary(FmtMessage(CustomMessage('CompatVersion'), [Want, Ver]));
    end
    else
    begin
      { Arquivos que o AllStar copiou do R1Delta sem mudar: a versao deste cliente vence a copia velha. }
      HaveAS := CopyTree(ExpandConstant('{app}\compat\') + CompatAS, Addons + CompatAS);
      Copies.LoadFromFile(ExpandConstant('{app}\compat\client_copy.txt'));
      for I := 0 to Copies.Count - 1 do
        if HaveAS and (Trim(Copies[I]) <> '') and FileExists(AddBackslash(Client) + 'r1delta\' + Copies[I]) then
          HaveAS := CopyOver(AddBackslash(Client) + 'r1delta\' + Copies[I], Addons + CompatAS + '\' + Copies[I]);
      if not HaveAS then
        DelTree(Addons + CompatAS, True, True, True);
      HaveBoth := HaveAS and CopyTree(ExpandConstant('{app}\compat\') + CompatBoth, Addons + CompatBoth);
      if not HaveBoth then
        DelTree(Addons + CompatBoth, True, True, True);
    end;

    ASOn := False;
    BothOn := False;
    if HaveAS and ASUsed then
    begin
      ASOn := AllStarMatches(Addons + AllStar + '\');
      if ASOn then
        AddSummary(CustomMessage('DoneCompatAS'))
      else
        AddSummary(CustomMessage('AllStarMismatch'));
    end;
    if HaveBoth and ASOn and FOUsed then
    begin
      BothOn := FOMatches(Addons + FO + '\', Addons + AllStar + '\');
      if BothOn then
        AddSummary(CustomMessage('DoneCompatBoth'))
      else
        AddSummary(CustomMessage('BothMismatch'));
    end;
    if HaveBoth then
      Names.Add(CompatBoth + '|' + OnOff(BothOn));
    if HaveAS then
    begin
      Names.Add(CompatAS + '|' + OnOff(ASOn));
      AddSummary(CustomMessage('DoneCompatNote'));
    end;
    UpdateAddonList(ListFile, List, Names);

    Rec.Add(Root);
    if HaveAS then
      Rec.Add(CompatAS);
    if HaveBoth then
      Rec.Add(CompatBoth);
    Rec.SaveToFile(ExpandConstant('{app}\addons5.txt'));
  finally
    List.Free;
    Names.Free;
    Copies.Free;
    Rec.Free;
  end;
end;

{ ---------- instalacao ---------- }

procedure CurStepChanged(CurStep: TSetupStep);
var
  Files, Old, Manifest: TStringList;
  I: Integer;
  Payload, FilesTxt, ManTxt: String;
begin
  if CurStep <> ssPostInstall then
    Exit;

  Payload := ExpandConstant('{app}\payload\');
  FilesTxt := ExpandConstant('{app}\files5.txt');
  ManTxt := ExpandConstant('{app}\manifest5.txt');

  Files := TStringList.Create;
  Old := TStringList.Create;
  Manifest := TStringList.Create;
  try
    CollectFiles(Payload, '', Files);
    if Files.IndexOf(CoreDll) < 0 then
      Files.Add(CoreDll);
    if FileExists(ManTxt) then
      Manifest.LoadFromFile(ManTxt);
    if FileExists(FilesTxt) then
    begin
      Old.LoadFromFile(FilesTxt);
      for I := 0 to Old.Count - 1 do
        if Files.IndexOf(Old[I]) < 0 then
          Files.Add(Old[I]);
    end;
    InstalledCount := 0;
    FirstClient := '';
    for I := 0 to PickList.Items.Count - 1 do
      if PickList.Checked[I] then
        InstallInto(PickList.ItemSubItem[I], Files, Manifest);

    Files.SaveToFile(FilesTxt);
    Manifest.SaveToFile(ManTxt);
  finally
    Files.Free;
    Old.Free;
    Manifest.Free;
  end;

  if FirstClient <> '' then
    InstallAddons(FirstClient);
#ifdef TitanPaint
  InstallPaint;
#endif
end;

procedure CurPageChanged(CurPageID: Integer);
begin
  if (CurPageID = wpFinished) and (Summary <> '') then
    WizardForm.FinishedLabel.Caption := WizardForm.FinishedLabel.Caption + #13#10#13#10 + Summary;
end;

function UpdateReadyMemo(Space, NewLine, MemoUserInfoInfo, MemoDirInfo, MemoTypeInfo,
  MemoComponentsInfo, MemoGroupInfo, MemoTasksInfo: String): String;
var
  I: Integer;
begin
  Result := '';
  for I := 0 to PickList.Items.Count - 1 do
    if PickList.Checked[I] then
      Result := Result + Space + PickList.ItemSubItem[I] + NewLine;
end;

{ ---------- desinstalacao ---------- }

procedure UninstallAddons;
var
  Rec, List, Names: TStringList;
  I: Integer;
  Root: String;
begin
  if not FileExists(ExpandConstant('{app}\addons5.txt')) then Exit;
  Rec := TStringList.Create;
  List := TStringList.Create;
  Names := TStringList.Create;
  try
    Rec.LoadFromFile(ExpandConstant('{app}\addons5.txt'));
    if Rec.Count = 0 then Exit;
    Root := Rec[0];
    for I := 1 to Rec.Count - 1 do
      DelTree(Root + 'addons\' + Rec[I], True, True, True);
    if FileExists(Root + 'addonlist.txt') then
    begin
      List.LoadFromFile(Root + 'addonlist.txt');
      UpdateAddonList(Root + 'addonlist.txt', List, Names);
    end;
  finally
    Rec.Free;
    List.Free;
    Names.Free;
  end;
end;

{ Os arquivos o Inno Setup tira; aqui sai a linha do addonlist.txt, se foi este instalador que pos o addon. }
procedure UninstallPaint;
var
  Root: AnsiString;
begin
  if LoadStringFromFile(ExpandConstant('{app}\paint5.txt'), Root) and (Root <> '') then
    UpdatePaintLine(String(Root) + 'addonlist.txt', False);
end;

{ Volta os originais de um cliente. Se o R1Delta foi atualizado depois da instalacao, o launcher ja trocou
  os arquivos e o backup e de outra versao: nada e restaurado. Arquivos que a mod acrescentou so somem se a
  r1delta.dll nao importa mais a pilotbots.dll (senao o jogo nao abriria). }
procedure UninstallClient(const Target, Ver, BackupBase: String; Files: TStringList; IsOld: Boolean);
var
  J: Integer;
  Dst, Bak, Core: String;
  SameVer, MayDelete: Boolean;
begin
  if IsOld then
    Core := OldTier0
  else
    Core := CoreDll;
  SameVer := IsOld or (ClientVersion(Target) = Ver);
  MayDelete := SameVer or not ImportPresent(AddBackslash(Target) + 'r1delta\' + CoreDll);
  for J := 0 to Files.Count - 1 do
  begin
    Dst := AddBackslash(Target) + 'r1delta\' + Files[J];
    Bak := BackupBase + Files[J];
    if FileExists(Bak) then
    begin
      if SameVer then
        FileCopy(Bak, Dst, False);
    end
    else if MayDelete and (CompareText(Files[J], Core) <> 0) then
      DeleteFile(Dst);
  end;
end;

procedure UninstallFrom(const FilesTxt, ManTxt, BackupDir: String; IsOld: Boolean);
var
  Files, Manifest: TStringList;
  I, P, Idx: Integer;
  Target, Ver, Rest: String;
begin
  if not (FileExists(FilesTxt) and FileExists(ManTxt)) then
    Exit;
  Files := TStringList.Create;
  Manifest := TStringList.Create;
  try
    Files.LoadFromFile(FilesTxt);
    Manifest.LoadFromFile(ManTxt);
    for I := 0 to Manifest.Count - 1 do
    begin
      P := Pos('|', Manifest[I]);
      Idx := StrToIntDef(Copy(Manifest[I], 1, P - 1), -1);
      Rest := Copy(Manifest[I], P + 1, MaxInt);
      Ver := '';
      if Pos('|', Rest) > 0 then
      begin
        Ver := Copy(Rest, Pos('|', Rest) + 1, MaxInt);
        Rest := Copy(Rest, 1, Pos('|', Rest) - 1);
      end;
      Target := Rest;
      if (Idx < 0) or not DirExists(Target) then
        Continue;
      if IsOld then
        UninstallClient(Target, '', BackupDir + IntToStr(Idx) + '\', Files, True)
      else
        UninstallClient(Target, Ver, BackupDir + IntToStr(Idx) + '\' + Ver + '\', Files, False);
    end;
  finally
    Files.Free;
    Manifest.Free;
  end;
end;

procedure CurUninstallStepChanged(CurUninstallStep: TUninstallStep);
begin
  if CurUninstallStep <> usUninstall then
    Exit;
  UninstallFrom(ExpandConstant('{app}\files5.txt'), ExpandConstant('{app}\manifest5.txt'),
                ExpandConstant('{app}\backup5\'), False);
  { o que a versao 2.x deixou nos clientes app-* antigos, se ainda existirem }
  UninstallFrom(ExpandConstant('{app}\files.txt'), ExpandConstant('{app}\manifest.txt'),
                ExpandConstant('{app}\backup\'), True);
  UninstallAddons;
  UninstallPaint;
end;
