{
  Generate csv file of form ID list contents
  export Leveled lists LVLO entries
	idealy this will loop through the first leveled list and get elements from the sub leveled lists its not there yet in fact it is barely usable
	Version: 0.1
	run the folloing to clean up the output. ya this could be done in the script. I barely understand what the script is doing and dont want to break it.
	sed dmp_minerva.txt -e 's/BS02_SpecialVendor_Minerva_LL._GoldVendor.//g' -e 's/.\[\w*:\w*\].//g' -e 's/ .*Plan: //' -e 's/"/|/' |sort //"
	Version 0.1.1
	the output has been cleaned up and gold values added. 
	NOTE: Gold value does not have Minerva's discount applied

	version 0.2.0
	used scratchy's script as a base to get rid of the deeply nested loops

  
  Inventory list ID | Plan Name | gold value 
	01|Farmable Dirt Tiles|50
	01|Sympto-Matic|2000|

	TODO get this thing to start from formid 005FFDEB and follow the trail 
    
}
unit UserScript;

const
  MinervaFormID = $005FFDEB;
  TargetFileName = 'SeventySix.esm';
  DefaultExportDir = '\\doc\todd\src\76Challenges';

var
  slExport: TStringList;
  bProcessed: boolean;

function Initialize: integer;
begin
  Result := 0;
  bProcessed := False;
  slExport := TStringList.Create;
end;

function FindMinervaRecord(e: IInterface): IInterface;
var
  i: integer;
  f, rec: IInterface;
begin
  Result := nil;
  for i := 0 to FileCount - 1 do begin
    f := FileByIndex(i);
    if LowerCase(GetFileName(f)) = LowerCase(TargetFileName) then begin
      rec := RecordByFormID(f, MinervaFormID, False);
      if Assigned(rec) then begin
        Result := WinningOverride(rec);
        Exit;
      end;
    end;
  end;

  if FileCount > 0 then begin
    rec := RecordByFormID(FileByIndex(0), MinervaFormID, False);
    if Assigned(rec) then begin
      Result := WinningOverride(rec);
      Exit;
    end;
  end;

  if Assigned(e) and (Signature(e) = 'LVLI') then
    Result := WinningOverride(e);
end;

function ExtractListID(listRecord: IInterface): string;
var
  edid: string;
  p: integer;
begin
  edid := GetElementEditValues(listRecord, 'EDID');
  p := Pos('GoldVendor_', edid);
  if p > 0 then
    Result := Copy(edid, p + Length('GoldVendor_'), Length(edid))
  else
    Result := Copy(edid, 43, Length(edid));
end;

procedure ExportInventoryEntries(listRecord: IInterface; listID: string; depth: integer);
var
  entries, entry, ref, itemRecord, bvgoEl, globRecord, fltvEl: IInterface;
  j: integer;
  itemName, bullionVal, line: string;
begin
  if (not Assigned(listRecord)) or (depth > 10) then
    Exit;

  entries := ElementByPath(listRecord, 'Leveled List Entries'); // Get array of Leveled List entries https://ptb.discord.com/channels/471930020454072348/483466910571167746/1101658577023803442
  if not Assigned(entries) then
    Exit;

  for j := 0 to ElementCount(entries) - 1 do begin // For each FormID entry
    // Minerva linked records ( ie BS02_SpecialVendor_Minerva_LLS_GoldVendor_01 [LVLI:00602235] )
    // LVLI \ Leveled List Entries \ Leveled List Entry \ LVLO - LVLO \ Reference
    entry := ElementByIndex(entries, j); // Grab j'th Leveled list Entry
    ref := ElementByPath(entry, 'LVLO\Reference');
    if not Assigned(ref) then
      Continue;
    itemRecord := LinksTo(ref); // Get referenced record's mainRecordElement
    if not Assigned(itemRecord) then
      Continue;
    itemRecord := WinningOverride(itemRecord);

    // Recurse if a sub-entry is another leveled list
    if Signature(itemRecord) = 'LVLI' then begin
      ExportInventoryEntries(itemRecord, listID, depth + 1);
      Continue;
    end;

    // this should be the LVLO/reference that is in the j'th Leveled list entry
    // W05_Recipe_Armor_SecretService_ArmLeft_GoldVendor "Plan: Secret Service Left Arm" [BOOK:0059D543]
    itemName := GetElementEditValues(itemRecord, 'FULL');
    if Pos('Plan: ', itemName) = 1 then
      itemName := StringReplace(itemName, 'Plan: ', '', [rfIgnoreCase])
    else if Pos('Plan:', itemName) = 1 then
      itemName := StringReplace(itemName, 'Plan:', '', [rfIgnoreCase]);

    // if BVGO has a GLOB FLTV value then that is used for the gold value of the item
    bullionVal := '';
    bvgoEl := ElementBySignature(itemRecord, 'BVGO');
    if Assigned(bvgoEl) then begin
      globRecord := LinksTo(bvgoEl);
      if Assigned(globRecord) then begin
        globRecord := WinningOverride(globRecord);
        fltvEl := ElementBySignature(globRecord, 'FLTV');
        if Assigned(fltvEl) then
          bullionVal := IntToStr(Round(GetNativeValue(fltvEl)));
      end;
    end;
    if bullionVal = '' then
      bullionVal := GetElementEditValues(itemRecord, 'DATA\Value');

    line := listID + '|' + itemName + '|' + bullionVal;
    AddMessage(line);
    slExport.Add(line);
  end;
end;

function Process(e: IInterface): integer;
var
  rootRecord, entries, entry, ref, subListRecord: IInterface;
  i: integer;
  listID: string;
begin
  Result := 0;
  if bProcessed then
    Exit;

  rootRecord := FindMinervaRecord(e);
  if (not Assigned(rootRecord)) or (Signature(rootRecord) <> 'LVLI') then
    Exit;

  bProcessed := True;
  entries := ElementByPath(rootRecord, 'Leveled List Entries'); // Get array of Leveled List entries https://ptb.discord.com/channels/471930020454072348/483466910571167746/1101658577023803442
  if not Assigned(entries) then
    Exit;

  for i := 0 to ElementCount(entries) - 1 do begin // For each FormID entry
    // Minerva main record '005FFDEB'
    // LVLI \ Leveled List Entries \ Leveled List Entry \ LVLO - LVLO \ Reference
    entry := ElementByIndex(entries, i); // Grab i'th Leveled list Entry
    ref := ElementByPath(entry, 'LVLO\Reference');
    if not Assigned(ref) then
      Continue;
    subListRecord := LinksTo(ref); // Get referenced record's mainRecordElement
    if not Assigned(subListRecord) then
      Continue;
    subListRecord := WinningOverride(subListRecord);

    listID := ExtractListID(subListRecord); // BS02_SpecialVendor_Minerva_LLS_GoldVendor_01 => 01
    if Pos('M', listID) <> 0 then // if this is a 'big' sale skip it
      Continue;

    // this should be the LVLO/reference that is in the i'th Leveled list entry
    ExportInventoryEntries(subListRecord, listID, 0);
  end;
end;

function Finalize: integer;
var
  dlgSave: TSaveDialog;
  ExportFileName: string;
begin
  Result := 0;
  if slExport.Count <> 0 then begin
    slExport.Sort;
    dlgSave := TSaveDialog.Create(nil);
    try
      dlgSave.Options := dlgSave.Options + [ofOverwritePrompt];
      dlgSave.Filter := 'text (*.txt)|*.txt';
      if DirectoryExists(DefaultExportDir) then
        dlgSave.InitialDir := DefaultExportDir;
      dlgSave.FileName := 'dmp_minerva.txt';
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
