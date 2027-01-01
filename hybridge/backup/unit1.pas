unit Unit1;

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, Forms, Controls, Graphics, Dialogs, StdCtrls, StrUtils, FileUtil,
  Buttons, Process, ClipBrd, ExtCtrls, ubarcodes, DefaultTranslator, IniFiles;

type

  { TMainForm }

  TMainForm = class(TForm)
    BarcodeQR1: TBarcodeQR;
    BypassBox: TComboBox;
    EditUDPPort: TComboBox;
    DNSProtoBox: TComboBox;
    Label3: TLabel;
    Label8: TLabel;
    RadioGroup1: TRadioGroup;
    SpeedAuto: TCheckBox;
    SpeedUPEdit: TEdit;
    SpeedDownEdit: TEdit;
    EditLocalMixed: TEdit;
    Image1: TImage;
    Label10: TLabel;
    Label6: TLabel;
    Label7: TLabel;
    MaskBox: TComboBox;
    CreateBtn: TBitBtn;
    CopyBtn: TBitBtn;
    EditServerIP: TEdit;
    Label1: TLabel;
    Label2: TLabel;
    Label4: TLabel;
    Label5: TLabel;
    Memo1: TMemo;
    SaveDialog1: TSaveDialog;
    Shape1: TShape;
    StartBtn: TSpeedButton;
    StopBtn: TSpeedButton;
    StaticText1: TStaticText;
    procedure CopyBtnClick(Sender: TObject);
    procedure CreateBtnClick(Sender: TObject);
    procedure EditLocalMixedKeyPress(Sender: TObject; var Key: char);
    procedure EditServerIPKeyPress(Sender: TObject; var Key: char);
    procedure EditUDPPortKeyPress(Sender: TObject; var Key: char);
    procedure FormClose(Sender: TObject; var CloseAction: TCloseAction);
    procedure FormCreate(Sender: TObject);
    procedure FormShow(Sender: TObject);
    procedure SpeedAutoChange(Sender: TObject);
    procedure StartBtnClick(Sender: TObject);
    procedure StartProcess(command: string);
    procedure StopBtnClick(Sender: TObject);
    procedure LoadConfiguration;
    procedure CreateClientConfig(AUTH_PASS, OBFS_PASS: string);
    procedure CreateResetFirewallScript;
    procedure SaveSettings;
    procedure LoadSettings;

  private

  public

  end;

var
  MainForm: TMainForm;

resourcestring
  SConfigutarionFound = 'The configuration has already been created! Overwrite?';

implementation

uses
  service_state_trd, JSONHelper;

  //Путь ~/.config/hybridge/hybridge.conf
var
  CONF: string;


  {$R *.lfm}

  { TMainForm }


//Сохранение настроек формы
procedure TMainForm.SaveSettings;
var
  Ini: TIniFile;
begin
  Ini := TIniFile.Create(CONF);
  try
    Ini.WriteInteger('TApplication.MainForm', 'MainForm_Top', MainForm.Top);
    Ini.WriteInteger('TApplication.MainForm', 'MainForm_Left', MainForm.Left);
    Ini.WriteInteger('TApplication.MainForm', 'MainForm_Width', MainForm.Width);
    Ini.WriteInteger('TApplication.MainForm', 'MainForm_Height', MainForm.Height);

    Ini.ReadString('TApplication.MainForm', 'SaveDialog1_InitialDir',
      SaveDialog1.InitialDir);
  finally
    Ini.Free;
  end;
end;

// Аварийный скрипт сброса цепочек правил port hopping
procedure TMainForm.CreateResetFirewallScript;
var
  S: TStringList;
begin
  S := TStringList.Create;

  S.Add('#!/bin/bash');
  S.Add('');

  S.Add('# Hysteria2 iptables cleanup utility');
  S.Add('#');
  S.Add('# Removes stale HYSTERIA-* NAT chains and all references to them');
  S.Add('# from both IPv4 (iptables) and IPv6 (ip6tables) rules.');
  S.Add('#');
  S.Add('# This may be necessary when Hysteria2 fails to restart with port hopping');
  S.Add('# enabled, reporting "Chain already exists" while creating its NAT rules.');
  S.Add('# In some cases, systemctl restart may leave stale chains behind,');
  S.Add('# even though a separate stop followed by start cleans them correctly.');
  S.Add('#');
  S.Add('# Run this script manually before starting Hysteria2 again.');
  S.Add('# It does not modify unrelated firewall chains or rules.');

  S.Add('');
  S.Add('systemctl stop hysteria-server');
  S.Add('');

  S.Add('for bin in iptables ip6tables; do');
  S.Add('    command -v "$bin" >/dev/null 2>&1 || continue');
  S.Add('');
  S.Add('    echo "Cleaning $bin NAT..."');
  S.Add('');
  S.Add('    # Remove all references to HYSTERIA-* chains');
  S.Add('    while read -r chain; do');
  S.Add('        [ -n "$chain" ] || continue');
  S.Add('');
  S.Add('        "$bin" -t nat -S "$chain" 2>/dev/null |');
  S.Add('        awk ''/-j HYSTERIA-/ {$1="-D"; print}'' |');
  S.Add('        while read -r rule; do');
  S.Add('            read -r -a args <<< "$rule"');
  S.Add('            "$bin" -t nat "${args[@]}" 2>/dev/null');
  S.Add('        done');
  S.Add('    done < <("$bin" -t nat -S | awk ''/^-N / {print $2} /^-P / {print $2}'')');
  S.Add('');
  S.Add('    # Flush and delete HYSTERIA-* chains');
  S.Add('    while read -r chain; do');
  S.Add('        [ -n "$chain" ] || continue');
  S.Add('');
  S.Add('        echo "Removing $chain..."');
  S.Add('        "$bin" -t nat -F "$chain" &&');
  S.Add('        "$bin" -t nat -X "$chain"');
  S.Add('    done < <("$bin" -t nat -S | awk ''/^-N HYSTERIA-/ {print $2}'')');
  S.Add('');
  S.Add('done');
  S.Add('');
  S.Add('echo "Firewall cleanup completed."');

  S.SaveToFile(GetUserDir +
    '.config/hybridge/config/server/etc/hysteria/reset-firewall.sh');

  StartProcess('chmod +x ' + GetUserDir +
    '.config/hybridge/config/server/etc/hysteria/reset-firewall.sh');
end;

//Загрузка настроек формы
procedure TMainForm.LoadSettings;
var
  Ini: TIniFile;
begin
  //  if not FileExists(CONF) then Exit;
  Ini := TIniFile.Create(CONF);
  try
    MainForm.Top := Ini.ReadInteger('TApplication.MainForm', 'MainForm_Top',
      MainForm.Top);
    MainForm.Left := Ini.ReadInteger('TApplication.MainForm',
      'MainForm_Left', MainForm.Left);
    MainForm.Width := Ini.ReadInteger('TApplication.MainForm',
      'MainForm_Width', MainForm.Width);
    MainForm.Height := Ini.ReadInteger('TApplication.MainForm',
      'MainForm_Height', MainForm.Height);

    SaveDialog1.InitialDir := Ini.ReadString('TApplication.MainForm',
      'SaveDialog1_InitialDir', GetUserDir);

  finally
    Ini.Free;
  end;
end;

// Получение URI
function BuildHysteria2URI(Server: string; Port: string; Password: string;
  ObfsType: string; ObfsPassword: string; Insecure: boolean; UpMbps: string;
  DownMbps: string; Name: string): string;
var
  Params: string;
begin
  Params := '';

  if Insecure then
    Params := Params + 'insecure=1&';

  if ObfsType <> '' then
    Params := Params + 'obfs=' + ObfsType + '&';

  if ObfsPassword <> '' then
    Params := Params + 'obfs-password=' + ObfsPassword + '&';

  if UpMbps <> '' then
    Params := Params + 'upmbps=' + UpMbps + '&';

  if DownMbps <> '' then
    Params := Params + 'downmbps=' + DownMbps + '&';

  if Params.EndsWith('&') then
    Delete(Params, Length(Params), 1);

  Result := Format('hy2://%s@%s:%s/?%s#%s', [Password, Server, Port, Params, Name]);
end;

//Получение из YAML
function GetNestedYAMLValue(const FileName: string; const Path: array of string): string;
var
  SL: TStringList;
  I, Level: integer;
  Line, Trimmed, Key, Value: string;
  CurrentLevel: integer;
  ColonPos: integer;
begin
  Result := '';
  if not FileExists(FileName) then Exit;

  SL := TStringList.Create;
  try
    SL.LoadFromFile(FileName);
    CurrentLevel := -1;

    for I := 0 to SL.Count - 1 do
    begin
      Line := SL[I];
      Trimmed := Trim(Line);
      if Trimmed = '' then Continue;

      // уровень отступа (2 пробела = 1 уровень)
      Level := (Length(Line) - Length(TrimLeft(Line))) div 2;

      // найдём ключ и значение через двоеточие
      ColonPos := Pos(':', Trimmed);
      if ColonPos = 0 then Continue;

      Key := Trim(Copy(Trimmed, 1, ColonPos - 1));
      Value := Trim(Copy(Trimmed, ColonPos + 1, MaxInt));

      // если ключ совпадает с текущим уровнем пути
      if (Level <= High(Path)) and (Key = Path[Level]) then
        CurrentLevel := Level;

      // если мы дошли до последнего элемента пути — берём значение
      if CurrentLevel = High(Path) then
      begin
        Result := Value;

        // убираем ведущий двоеточие
        if (Result <> '') and (Result[1] = ':') then
          Delete(Result, 1, 1);

        Result := Trim(Result);
        Exit;
      end;
    end;
  finally
    SL.Free;
  end;
end;

//Общая процедура запуска команд (асинхронная)
procedure TMainForm.StartProcess(command: string);
var
  ExProcess: TProcess;
begin
  ExProcess := TProcess.Create(nil);
  try
    ExProcess.Executable := '/bin/bash';
    ExProcess.Parameters.Add('-c');
    ExProcess.Parameters.Add(command);
    ExProcess.Options := ExProcess.Options + [poWaitOnExit];
    ExProcess.Execute;
  finally
    ExProcess.Free;
  end;
end;

//Создание конфига клиента
// https://v2.hysteria.network/docs/advanced/Full-Client-Config/
procedure TMainForm.CreateClientConfig(AUTH_PASS, OBFS_PASS: string);
var
  Conf: TStringList;
  SPEED_UP, SPEED_DOWN, OBFS_TYPE: string;
begin
  Conf := TStringList.Create;

  try
    Conf.Add('{');
    Conf.Add('"log": {');
    Conf.Add('  "level": "info"');
    Conf.Add('},');
    Conf.Add('');
    Conf.Add('"dns": {');
    Conf.Add('  "servers": [');
    Conf.Add('    {');
    Conf.Add('      "tag": "remote",');
    Conf.Add('      "type": "' + DNSProtoBox.Text + '",');
    Conf.Add('      "server": "1.0.0.1",');
    Conf.Add('      "detour": "proxy"');
    Conf.Add('    },');
    Conf.Add('    {');
    Conf.Add('      "tag": "local",');
    Conf.Add('      "type": "local"');
    Conf.Add('    }');
    Conf.Add('  ],');
    Conf.Add('');
    Conf.Add('  "rules": [');
    Conf.Add('    {');

    //Поддержка зоны .рф
    if BypassBox.Text <> '.ru' then
      Conf.Add('      "domain_suffix": ["' + BypassBox.Text + '"],')
    else
      Conf.Add('      "domain_suffix": [".ru", ".su", ".xn--p1ai"],');

    Conf.Add('      "server": "local"');
    Conf.Add('    }');
    Conf.Add('  ],');
    Conf.Add('  "final": "remote"');
    Conf.Add('},');
    Conf.Add('');
    Conf.Add('"inbounds": [');
    Conf.Add('  {');
    Conf.Add('    "type": "mixed",');
    Conf.Add('    "tag": "mixed-in",');
    Conf.Add('    "listen": "127.0.0.1",');
    Conf.Add('    "set_system_proxy": true,');
    Conf.Add('    "listen_port": ' + EditLocalMixed.Text);
    Conf.Add('  }');
    Conf.Add('],');
    Conf.Add('');
    Conf.Add('"outbounds": [');
    Conf.Add('  {');
    Conf.Add('    "type": "hysteria2",');
    Conf.Add('    "tag": "proxy",');
    Conf.Add('    "server": "' + EditServerIP.Text + '",');

    // Порты(ы) сервера
    if Pos('-', EditUDPPort.Text) = 0 then
      Conf.Add('    "server_port": ' + EditUDPPort.Text + ',')
    else
      Conf.Add('    "server_ports": ["' + StringReplace(EditUDPPort.Text,
        '-', ':', [rfReplaceAll]) + '"],');

    Conf.Add('    "password": "' + AUTH_PASS + '",');

    //Скорость Manual/Auto
    if SpeedAuto.Checked then
    begin
      Conf.Add('    "up_mbps": ' + SpeedUPEdit.Text + ',');
      Conf.Add('    "down_mbps": ' + SpeedDownEdit.Text + ',');
    end;

    Conf.Add('');
    Conf.Add('    "tls": {');
    Conf.Add('      "enabled": true,');
    Conf.Add('      "insecure": true');
    Conf.Add('    },');
    Conf.Add('');

    //OBFS_TYPE
    case RadioGroup1.ItemIndex of
      0:
      begin
        Conf.Add('    "obfs": {');
        Conf.Add('      "type": "salamander",');
        Conf.Add('      "password": "' + OBFS_PASS + '"');
        Conf.Add('    }');
      end;
      1:
      begin
        Conf.Add('    "obfs": {');
        Conf.Add('      "type": "gecko",');
        Conf.Add('      "password": "' + OBFS_PASS + '",');
        //min_packet_size, Default = 512, Должен быть >= 512
        Conf.Add('      "min_packet_size": 512,');
        //max_packet_size, Default = 1200, Должен быть >= 512 и <= 2048
        Conf.Add('      "max_packet_size": 1200');
        Conf.Add('    }');
      end
    end;

    Conf.Add('  },');
    Conf.Add('');
    Conf.Add('  {');
    Conf.Add('    "type": "direct",');
    Conf.Add('    "tag": "direct"');
    Conf.Add('  }');
    Conf.Add('],');

    Conf.Add('');
    Conf.Add('"route": {');
    Conf.Add('  "default_domain_resolver": "local",');
    Conf.Add('');
    Conf.Add('  "rules": [');

    Conf.Add('    {');
    Conf.Add('      "action": "sniff"');
    Conf.Add('    },');
    Conf.Add('    {');
    Conf.Add('      "ip_is_private": true,');
    Conf.Add('      "outbound": "direct"');
    Conf.Add('    },');

    Conf.Add('    {');
    //Поддержка зоны .рф
    if BypassBox.Text <> '.ru' then
      Conf.Add('      "domain_suffix": ["' + BypassBox.Text + '"],')
    else
      Conf.Add('      "domain_suffix": [".ru", ".su", ".xn--p1ai"],');

    Conf.Add('      "outbound": "direct"');
    Conf.Add('    }');
    Conf.Add('  ],');
    Conf.Add('');
    Conf.Add('  "final": "proxy"');
    Conf.Add('}');
    Conf.Add('}');

    // Сохраняем конфиг клиента
    Conf.SaveToFile(GetUserDir + '.config/hybridge/config/client.json');

    //Получаем URI
    //Управление скоростью
    if SpeedAuto.Checked then
    begin
      SPEED_UP := SpeedUpEdit.Text;
      SPEED_DOWN := SpeedDownEdit.Text;
    end;
    //Тип обфускатора
    case RadioGroup1.ItemIndex of
      0: OBFS_TYPE := 'salamander';
      1: OBFS_TYPE := 'gecko';
    end;

    Memo1.Text := BuildHysteria2URI(EditServerIP.Text, EditUDPPort.Text,
      AUTH_PASS, OBFS_TYPE, OBFS_PASS, True, SPEED_UP, SPEED_DOWN, 'HyBridge');

    //Показываем QR-код (LazBarCodes)
    BarCodeQR1.Text := Memo1.Text;
  finally
    Conf.Free;
  end;
end;

//Загрузка конфигурации клиента и байпас
procedure TMainForm.LoadConfiguration;
var
  AUTH_PASS, OBFS_PASS, OBFS_TYPE, config: string;
begin
  // Если конфигурация клиента существует - читаем настройки в поля
  config := GetUserDir + '.config/hybridge/config/client.json';

  if FileExists(config) then
  begin
    // server
    EditServerIP.Text := GetJSONValue(config, 'outbounds[0].server');

    // server_port / server_ports UDP
    EditUDPPort.Text := GetJSONValue(config, 'outbounds[0].server_port');
    if Trim(EditUDPPort.Text) = '' then
      EditUDPPort.Text := StringReplace(GetJSONValue(config,
        'outbounds[0].server_ports[0]'), ':', '-', [rfReplaceAll]);

    //  EditUDPPort.Text := GetJSONValue(config, 'outbounds[0].server_ports[0]');

    // Bypass
    BypassBox.Text := GetJSONValue(config, 'dns.rules[0].domain_suffix[0]');

    // DNS Protocol tcp/udp
    DNSProtoBox.Text := GetJSONValue(config, 'dns.servers[0].type[0]');

    // local_port SOCKS5
    EditLocalMixed.Text := GetJSONValue(config, 'inbounds[0].listen_port');

    // SpeedUP
    SpeedUPEdit.Text := GetJSONValue(config, 'outbounds[0].up_mbps');

    // SpeedDown
    SpeedDownEdit.Text := GetJSONValue(config, 'outbounds[0].down_mbps');

    // Speed Auto/Manual
    if (SpeedUPEdit.Text = '') or (SpeedDownEdit.Text = '') then
      SpeedAuto.Checked := False
    else
      SpeedAuto.Checked := True;

    AUTH_PASS := GetJSONValue(config, 'outbounds[0].password');

    OBFS_PASS := GetJSONValue(config, 'outbounds[0].obfs.password');

    //OBFS (Salamander, Gecko)
    OBFS_TYPE := GetJSONValue(config, 'outbounds[0].obfs.type');
    case OBFS_TYPE of
      'salamander': RadioGroup1.ItemIndex := 0;
      'gecko': RadioGroup1.ItemIndex := 1;
      else
        RadioGroup1.ItemIndex := 0;
    end;

    //--server--
    config := GetUserDir + '.config/hybridge/config/server/etc/hysteria/config.yaml';

    //Masquerade (Mask)
    MaskBox.Text := GetNestedYAMLValue(config, ['masquerade', 'proxy', 'url']);

    //Получаем URI
    Memo1.Text := BuildHysteria2URI(EditServerIP.Text, EditUDPPort.Text,
      AUTH_PASS, OBFS_TYPE, OBFS_PASS, True,
      // Boolean, без кавычек
      SpeedUpEdit.Text,          // UpMbps
      SpeedDownEdit.Text,        // DownMbps
      'HyBridge'     // Name
      );

    //Показываем QR-код (LazBarCodes)
    BarCodeQR1.Text := Memo1.Text;

    StartBtn.Enabled := True;
  end
  else
    //Иначе блокируем запуск и ждём создания конфигурации клиента
    StartBtn.Enabled := False;
end;

//Stop
procedure TMainForm.StopBtnClick(Sender: TObject);
begin
  StartProcess('systemctl --user stop hybridge.service; systemctl --user disable hybridge.service');
end;

//Создать конфиги, сертификаты и QR-код
// https://v2.hysteria.network/docs/advanced/Full-Client-Config/
// https://v2.hysteria.network/docs/advanced/Full-Server-Config/
procedure TMainForm.CreateBtnClick(Sender: TObject);
var
  Conf: TStringList;
  AUTH_PASS, OBFS_PASS: string;
begin
  Application.ProcessMessages;

  EditServerIP.Text := Trim(EditServerIP.Text);
  EditUDPPort.Text := Trim(EditUDPPort.Text);
  MaskBox.Text := Trim(MaskBox.Text);
  ByPassBox.Text := Trim(ByPassBox.Text);
  EditLocalMixed.Text := Trim(EditLocalMixed.Text);
  DNSProtoBox.Text := Trim(DNSProtoBox.Text);
  SpeedUPEdit.Text := Trim(SpeedUPEdit.Text);
  SpeedDownEdit.Text := Trim(SpeedDownEdit.Text);

  if (EditServerIP.Text = '') or (EditUDPPort.Text = '') or
    (MaskBox.Text = '') or (ByPassBox.Text = '') or (EditLocalMixed.Text = '') or
    (DNSProtoBox.Text = '') then Exit;

  if SpeedAuto.Checked and ((SpeedUPEdit.Text = '') or (SpeedDownEdit.Text = '')) then
    Exit;

  if FileExists(GetUserDir + '.config/hybridge/config/server/etc/hysteria/cert.pem') then
    if MessageDlg(SConfigutarionFound, mtWarning, [mbYes, mbNo], 0) <> mrYes then Exit;

  //Останавливаем сервис
  StopBtn.Click;

  //Очищаем рабочий каталог рекурсивно
  StartProcess('[ -d ~/.config/hybridge/config ] && rm -rf ~/.config/hybridge/config');

  //Нарезаем директории для будущих конфигов
  ForceDirectories(GetUserDir + '.config/hybridge/config/server/etc/hysteria');

  // Генерация случайных паролей
  if RunCommand('bash', ['-c', 'head /dev/urandom | tr -dc A-Za-z0-9 | head -c16'],
    AUTH_PASS) then
    AUTH_PASS := Trim(AUTH_PASS);

  if RunCommand('bash', ['-c', 'head /dev/urandom | tr -dc A-Za-z0-9 | head -c16'],
    OBFS_PASS) then
    OBFS_PASS := Trim(OBFS_PASS);

  //Создание конфигов и комбинированного сертификата
  Conf := TStringList.Create;
  try
    // Генерация self-signed сертификата 100 лет
    StartProcess('openssl req -x509 -nodes -days 36500 -newkey rsa:2048 ' +
      '-keyout ~/.config/hybridge/config/server/etc/hysteria/cert.pem -out ' +
      '~/.config/hybridge/config/server/etc/hysteria/cert.pem -subj "/CN=localhost"');

    // Для диапазона портов
    Conf.Add('listen: :' + EditUDPPort.Text);
    Conf.Add('');
    Conf.Add('tls:');
    Conf.Add('  cert: /etc/hysteria/cert.pem');
    Conf.Add('  key: /etc/hysteria/cert.pem');
    Conf.Add('');
    Conf.Add('auth:');
    Conf.Add('  type: password');
    Conf.Add('  password: ' + AUTH_PASS);
    Conf.Add('');

    //OBFS_TYPE
    case RadioGroup1.ItemIndex of
      0:
      begin
        Conf.Add('obfs:');
        Conf.Add('  type: salamander');
        Conf.Add('  salamander:');
        Conf.Add('    password: ' + OBFS_PASS);
        Conf.Add('');
      end;
      1:
      begin
        Conf.Add('obfs:');
        Conf.Add('  type: gecko');
        Conf.Add('  gecko:');
        Conf.Add('    password: ' + OBFS_PASS);
        // Управляется с клиента
        // Conf.Add('    minPacketSize: 512');
        // Conf.Add('    maxPacketSize: 1200');
      end;
    end;

    Conf.Add('');
    Conf.Add('masquerade:');
    Conf.Add('  type: proxy');
    Conf.Add('  proxy:');
    Conf.Add('    url: ' + MaskBox.Text);
    Conf.Add('    rewriteHost: true');
    Conf.Add('');
    Conf.Add('quic:');
    //YouTube: "...повторите подключение позже; Default=30s"
    Conf.Add('  maxIdleTimeout: 30s');
    Conf.Add('  initStreamReceiveWindow: 8388608');
    Conf.Add('  maxStreamReceiveWindow: 8388608');
    Conf.Add('  initConnReceiveWindow: 20971520');
    Conf.Add('  maxConnReceiveWindow: 20971520');
    Conf.Add('  maxIncomingStreams: 1024');
    Conf.Add('  disablePathMTUDiscovery: false');

    //Сохраняем конфиг сервера
    Conf.SaveToFile(GetUserDir +
      '.config/hybridge/config/server/etc/hysteria/config.yaml');

    // Создаём аварийный скрипт для сброса цепочек правил port hopping
    CreateResetFirewallScript;

    //Создаём конфиг Клиента
    CreateClientConfig(AUTH_PASS, OBFS_PASS);

    //Выгружаем архив конфигураций и сертификаты
    if SaveDialog1.Execute then
    begin
      if not AnsiEndsText('.tar.gz', SaveDialog1.FileName) then
      begin
        if SameText(ExtractFileExt(SaveDialog1.FileName), '.gz') then
          SaveDialog1.FileName := ChangeFileExt(SaveDialog1.FileName, '.tar.gz')
        else
          SaveDialog1.FileName := SaveDialog1.FileName + '.tar.gz';
      end;

      //Создаём архив cd ~/.config/hybridge/config/ && tar czf config.tar.gz ./config и выгружаем
      //   StartProcess('chmod 644 ~/.config/hybridge/config/server/etc/hysteria/* ; ' +
      StartProcess(
        'chmod -R u=rwX,go=rX ~/.config/hybridge; tar -zcf ~/.config/hybridge/hybridge-config.tar.gz -C ~/.config/hybridge config');

      CopyFile(GetUserDir + '.config/hybridge/hybridge-config.tar.gz',
        SaveDialog1.FileName, [cffOverwriteFile]);
    end;

    if FileExists(GetUserDir + '.config/hybridge/config/client.json') then
      StartBtn.Enabled := True;

  finally
    Conf.Free;
  end;
end;

// Локальный порт - только цифры
procedure TMainForm.EditLocalMixedKeyPress(Sender: TObject; var Key: char);
begin
  // Проверяем нажатую клавишу
  case Key of
    // Разрешаем цифры
    '0'..'9': key := key;
    // Разрешаем BackSpace
    #8: key := key;
      // Все прочие клавиши «гасим»
    else
      key := #0;
  end;
end;

//IP-адрес серера: ввод цифр и точек
procedure TMainForm.EditServerIPKeyPress(Sender: TObject; var Key: char);
begin
  // Проверяем нажатую клавишу
  case Key of
    // Разрешаем цифры
    '0'..'9': key := key;
    // Разрешаем BackSpace и '-', '.'
    #8, '.': key := key;
      // Все прочие клавиши «гасим»
    else
      key := #0;
  end;
end;


// Порт(ы) сервера
procedure TMainForm.EditUDPPortKeyPress(Sender: TObject; var Key: char);
begin
  // Проверяем нажатую клавишу
  case Key of
    // Разрешаем цифры
    '0'..'9': key := key;
    // Разрешаем BackSpace и '-'
    #8, '-': key := key;
      // Все прочие клавиши «гасим»
    else
      key := #0;
  end;
end;

//Сохранение настроек формы
procedure TMainForm.FormClose(Sender: TObject; var CloseAction: TCloseAction);
begin
  SaveSettings;
end;

procedure TMainForm.FormCreate(Sender: TObject);
var
  bmp: TBitmap;
begin
  MainForm.Caption := Application.Title;

  // Устраняем баг иконки приложения
  bmp := TBitmap.Create;
  try
    bmp.PixelFormat := pf32bit;
    bmp.Assign(Image1.Picture.Graphic);
    Application.Icon.Assign(bmp);
  finally
    bmp.Free;
  end;

  //Рабочий каталог
  if not DirectoryExists(GetUserDir + '.config/hybridge') then
    ForceDirectories(GetUserDir + '.config/hybridge');

  CONF := GetUserDir + '.config/hybridge/hybridge.conf';
end;

//Копирование URI в буфер
procedure TMainForm.CopyBtnClick(Sender: TObject);
begin
  ClipBoard.AsText := Memo1.Text;
end;

procedure TMainForm.FormShow(Sender: TObject);
begin
  //Загрузка настроек формы
  LoadSettings;

  CopyBtn.Height := CreateBtn.Height;
  StartBtn.Height := CreateBtn.Height;
  StopBtn.Height := CreateBtn.Height;

  //Наполняем поля из конфигов клиента и сервера
  LoadConfiguration;

  //Запускаем поток сканирования порта
  ServiceState.Create(False);
end;

procedure TMainForm.SpeedAutoChange(Sender: TObject);
begin
  if SpeedAuto.Checked then
  begin
    SpeedUpEdit.Enabled := True;
    SpeedDownEdit.Enabled := True;
    if SpeedUpEdit.Text = '' then SpeedUpEdit.Text := '50';
    if SpeedDownEdit.Text = '' then SpeedDownEdit.Text := '100';
  end
  else
  begin
    SpeedUpEdit.Enabled := False;
    SpeedDownEdit.Enabled := False;
  end;
end;

//Start
procedure TMainForm.StartBtnClick(Sender: TObject);
var
  config, AUTH_PASS, OBFS_PASS: string;
begin
  EditServerIP.Text := Trim(EditServerIP.Text);
  EditUDPPort.Text := Trim(EditUDPPort.Text);
  MaskBox.Text := Trim(MaskBox.Text);
  ByPassBox.Text := Trim(ByPassBox.Text);
  EditLocalMixed.Text := Trim(EditLocalMixed.Text);
  DNSProtoBox.Text := Trim(DNSProtoBox.Text);
  SpeedUPEdit.Text := Trim(SpeedUPEdit.Text);
  SpeedDownEdit.Text := Trim(SpeedDownEdit.Text);


  if (EditServerIP.Text = '') or (EditUDPPort.Text = '') or
    (MaskBox.Text = '') or (ByPassBox.Text = '') or (EditLocalMixed.Text = '') or
    (DNSProtoBox.Text = '') then Exit;

  if SpeedAuto.Checked and ((SpeedUPEdit.Text = '') or (SpeedDownEdit.Text = '')) then
    Exit;

  config := GetUserDir + '.config/hybridge/config/client.json';

  if not FileExists(config) then Exit;

  //Забираем уже созданные пароли
  AUTH_PASS := GetJSONValue(config, 'outbounds[0].password');
  OBFS_PASS := GetJSONValue(config, 'outbounds[0].obfs.password');

  //Пересоздаём конфиг клиента
  CreateClientConfig(AUTH_PASS, OBFS_PASS);

  StartProcess('systemctl --user restart hybridge.service && systemctl --user enable hybridge.service');
end;

end.
