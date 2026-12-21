{
  Export list of challenges for use with 76challenges.php

  it would be nice to have the script pre slelect the correct formid and sort and uniq the output. 
}
unit UserScript;

const
  // skip those records (used in fallback mode if CHAL group is not found)
  sRecordsToSkip = 'REFR,PGRD,PHZD,ACHR,NAVM,NAVI,LAND';
  DefaultExportDir = '\\doc\todd\src\76Challenges';

var
  slExport: TStringList;
  bAutoProcessed, bTriedAutoScan: boolean;

function Initialize: integer;
begin
  Result := 0;
  bAutoProcessed := False;
  bTriedAutoScan := False;
  slExport := TStringList.Create;
  slExport.Sorted := True;
  slExport.Duplicates := dupIgnore;
end;

function GetChallengeFlair(edid: string): string;
begin
  if Pos('_Halloween_', edid) <> 0 then
    Result := '🎃'
  else if Pos('Pitt_Challenge_', edid) <> 0 then
    Result := '🪓'
  else if (Pos('_Love_', edid) <> 0) or (Pos('_Valentines_', edid) <> 0) then
    Result := '❤️'
  else if Pos('_ST_Patrick_', edid) <> 0 then
    Result := '☘️'
  else if Pos('_Easter', edid) <> 0 then
    Result := '🐰'
  else if Pos('BoS_Challenge_', edid) <> 0 then
    Result := '⛈️'
  else if Pos('_RECURRING_', edid) <> 0 then
    Result := '🔁'
  else if Pos('_Expeditions_', edid) <> 0 then
    Result := '🗺️'
  else if Pos('_GoldStar', edid) <> 0 then
    Result := '⭐'
  else if Pos('_SummerCamp_', edid) <> 0 then
    Result := '🏕️'
  else if Pos('_Birthday_', edid) <> 0 then
    Result := '🎂'
  else if Pos('_Week1', edid) <> 0 then
    Result := 'Week1'
  else if Pos('_Week2', edid) <> 0 then
    Result := 'Week2'
  else
    Result := '';
end;

function GetChallengeScoreReward(rec: IInterface): string;
var
  rewards, rewardEntry, dnamEl, gmrwRec, rewardsList, listEntry, qrcxEl, globRec, fltvEl: IInterface;
  i, j: integer;
begin
  Result := '';
  // get 'Rewards' -> 'reward' -> DNAM (GMRW) -> 'Rewards List' -> 'reward' -> QRCX (GLOB) -> FLTV
  rewards := ElementByName(rec, 'Rewards');
  if not Assigned(rewards) then
    Exit;

  for i := 0 to ElementCount(rewards) - 1 do begin
    rewardEntry := ElementByIndex(rewards, i);
    dnamEl := ElementBySignature(rewardEntry, 'DNAM');
    if not Assigned(dnamEl) then
      Continue;
    gmrwRec := LinksTo(dnamEl);
    if not Assigned(gmrwRec) then
      Continue;
    gmrwRec := WinningOverride(gmrwRec);

    rewardsList := ElementByName(gmrwRec, 'Rewards List');
    if not Assigned(rewardsList) then
      Continue;

    for j := 0 to ElementCount(rewardsList) - 1 do begin
      listEntry := ElementByIndex(rewardsList, j);
      qrcxEl := ElementBySignature(listEntry, 'QRCX');
      if not Assigned(qrcxEl) then
        Continue;
      globRec := LinksTo(qrcxEl);
      if not Assigned(globRec) then
        Continue;
      globRec := WinningOverride(globRec);
      fltvEl := ElementBySignature(globRec, 'FLTV');
      if Assigned(fltvEl) then begin
        Result := IntToStr(Round(GetNativeValue(fltvEl)));
        Exit;
      end;
    end;
  end;
end;

procedure ProcessRecord(e: IInterface);
var
  edid, formid, fullName, requiredCount, challengeFrequency, flair, reward, reward2, line: string;
begin
  if not Assigned(e) then
    Exit;
  if Pos(Signature(e), sRecordsToSkip) <> 0 then
    Exit;

  edid := EditorID(e);
  // ackually i only want score challenges. everything else is handled elsewhere.
  if Pos('SCORE_', edid) <> 1 then
    Exit;

  challengeFrequency := GetElementEditValues(e, 'CNAM');
  // if challengeFrequency is not 'Daily', 'Weekly', 'Monthly' or 'Event', then skip it
  if (Pos('Daily', challengeFrequency) = 0) and
     (Pos('Weekly', challengeFrequency) = 0) and
     (Pos('Monthly', challengeFrequency) = 0) and
     (Pos('Event', challengeFrequency) = 0) then begin
    AddMessage('Skipping ' + edid + ' with frequency ' + challengeFrequency);
    Exit;
  end;

  formid := IntToHex(FixedFormID(e), 8);
  fullName := GetElementEditValues(e, 'FULL');
  requiredCount := GetElementEditValues(e, 'TNAM');
  reward := GetElementEditValues(e, 'MNAM');
  reward2 := GetChallengeScoreReward(e);
  flair := GetChallengeFlair(edid);

  if Pos('00843ECA', formid) <> 0 then
    reward := '⭐⭐⭐⭐📦';

  line := fullName + '|' + requiredCount + '|' + challengeFrequency + '|' + flair + '|' + reward + reward2 + '|' + formid;
  slExport.Add(line);
  AddMessage(edid);
end;

procedure ProcessGroup(grp: IInterface);
var
  i: integer;
  child: IInterface;
begin
  if not Assigned(grp) then
    Exit;

  for i := 0 to ElementCount(grp) - 1 do begin
    child := ElementByIndex(grp, i);
    if ElementType(child) = etGroupRecord then
      ProcessGroup(child)
    else if (ElementType(child) = etMainRecord) and IsWinningOverride(child) then
      ProcessRecord(child);
  end;
end;

function Process(e: IInterface): integer;
var
  fIdx: integer;
  f, grp: IInterface;
begin
  Result := 0;
  if bAutoProcessed then
    Exit;

  if not bTriedAutoScan then begin
    bTriedAutoScan := True;
    for fIdx := 0 to FileCount - 1 do begin
      f := FileByIndex(fIdx);
      grp := GroupBySignature(f, 'CHAL');
      if not Assigned(grp) then
        Continue;
      bAutoProcessed := True;
      ProcessGroup(grp);
    end;
    if bAutoProcessed then
      Exit;
  end;

  ProcessRecord(e);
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
      if DirectoryExists(DefaultExportDir) then
        dlgSave.InitialDir := DefaultExportDir;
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
  if Assigned(slExport) then
    slExport.Free;
end;


end.
