{
  Export list of challenges 
}
unit UserScript;

const
  // skip those records
  sRecordsToSkip = 'REFR,PGRD,PHZD,ACHR,NAVM,NAVI,LAND';

var
  slExport: TStringList;

function Initialize: integer;
begin
  Result := 0;
  slExport := TStringList.Create;
end;

function Process(e: IInterface): integer;
var
  edid, formid, fullName, requiredCount, challengeFrequency, reward, reward2, fltv: string;
  L0, L1, L2, L3, L4, L5: IInterface;
begin
  Result := 0;
  if not Assigned(e) then
    Exit;

  if Pos(Signature(e), sRecordsToSkip) <> 0 then
    Exit;

  edid := EditorID(e);

  // Change this to what ever your extracting the challenges for.
  if Copy(edid, 1, 6) <> 'DE2026' then
    Exit;

  formid := IntToHex(FixedFormID(e), 8);
  fullName := GetElementEditValues(e, 'FULL');
  requiredCount := GetElementEditValues(e, 'TNAM');
  challengeFrequency := GetElementEditValues(e, 'CNAM');
  reward := GetElementEditValues(e, 'MNAM');

  // get 'rewards' element ElementByName(e,'Rewards')
  // get 'reward' child element ElementByName(rewards, 'reward')
  // get 'DNAM' child element ElementBySignature(reward, 'DNAM')
  // open reward element (GMRW) LinksTo(DNAM)
  // do it all over again for QRCX to get GLOB
  // get FLTV from GLOB GetElementeditValues(GLOB,'FLTV')
  // we should have our scrip value for this challenge
  L0 := ElementByName(e, 'Rewards');
  L1 := ElementByName(L0, 'reward');
  L2 := LinksTo(ElementBySignature(L1, 'DNAM'));
  L3 := ElementByName(L2, 'Rewards List');
  L4 := ElementByName(L3, 'reward');
  L5 := LinksTo(ElementBySignature(L4, 'QRCX'));
  fltv := GetElementEditValues(L5, 'FLTV');

  reward2 := StringReplace(fltv, '.000000', '', [rfReplaceAll, rfIgnoreCase]);

  if formid = '00843ECA' then
    reward := '⭐⭐⭐⭐📦';

  slExport.Add(fullName + '|' + requiredCount + '|' + challengeFrequency + '|' + reward + reward2 + '|' + formid);
  AddMessage(edid);
end;


function Finalize: integer;
var
  dlgSave: TSaveDialog;
  ExportFileName: string;
begin
  Result := 0;
  if slExport.Count <> 0 then begin
    dlgSave := TSaveDialog.Create(nil);
    try
      dlgSave.Options := dlgSave.Options + [ofOverwritePrompt];
      dlgSave.Filter := 'text (*.txt)|*.txt';
      if DirectoryExists('\\doc\todd\src\76Challenges') then
        dlgSave.InitialDir := '\\doc\todd\src\76Challenges';
      dlgSave.FileName := 'dmp_challenges.txt';
      if dlgSave.Execute then begin
        ExportFileName := dlgSave.FileName;
        AddMessage('Saving ' + ExportFileName);
        slExport.SaveToFile(ExportFileName);
      end;
    finally
      dlgSave.Free;
    end;
  end;
  slExport.Free;
end;


end.
