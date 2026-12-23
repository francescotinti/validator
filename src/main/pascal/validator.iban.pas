(* IBAN, the international number of a bank account (ISO 13616): two letters of a country, two check
   digits, then what the country decided.

   The table of the countries (89: country, length, shape) was derived by a script from the table in
   IBANValidator.java of Apache Commons Validator (Apache License 2.0), as it was on 2026-12-23, which
   in turn follows the IBAN registry of SWIFT. It is the one part of this library taken from their
   source rather than written from the standards. *)
unit validator.iban;

interface

uses
  SysUtils, validator.core, validator.checkdigit;

type
  { "IT60 X054 2811 1010 0000 0123 456" or "IT60X0542811101000000123456", letters of either case.
    The value has no spaces and capitals. The faults, in the order they are looked for: 'format'
    (a character that cannot be there), 'country' (not one that has IBANs), 'length' (not the one of
    that country), 'format' (a letter where the country wants a digit), 'checkdigit'. }
  TIbanValidator = class(TValidator)
  private
    function EntryOf(const Country: string): string;
  public
    constructor Create;
    function Validate(const Text: string; out Value: string): string; override;
    { How long an IBAN of that country is; 0 for a country that has none. }
    function LengthOf(const Country: string): Int;
    function HasCountry(const Country: string): Boolean;
    { In groups of four, as it is printed; '' when Text is not a right IBAN. }
    function Printed(const Text: string): string;
  end;

function IbanValidator: TIbanValidator;

implementation

const
  { country, then what follows it: N digits, A letters, C letters or digits, each with how many }
  Structures = 'ADN10C12 AEN21 ALN10C16 ATN18 AZN2A4C20 BAN18 BEN14 BGN2A4N6C8 BHN2A4C14 BIN25 BRN25A1C1 '
    + 'BYN2C4N4C16 CHN7C12 CRN20 CYN10C16 CZN22 DEN20 DJN25 DKN16 DON2C4N20 EEN18 EGN27 ESN22 FIN16 FKN2A2N12 '
    + 'FON16 FRN12C11N2 GBN2A4N14 GEN2A2N16 GIN2A4C15 GLN16 GRN9C16 GTN2C24 HNN2A4N20 HRN19 HUN26 IEN2A4N14 '
    + 'ILN21 IQN2A4N15 ISN24 ITN2A1N10C12 JON2A4N4C18 KWN2A4C22 KZN5C13 LBN6C20 LCN2A4C24 LIN7C12 LTN18 LUN5C13 '
    + 'LVN2A4C13 LYN23 MCN12C11N2 MDN2C20 MEN20 MKN5C10N2 MNN18 MRN25 MTN2A4N5C18 MUN2A4N19A3 NIN2A4N20 NLN2A4N10 '
    + 'NON13 OMN5C16 PKN2A4C16 PLN26 PSN2A4C21 PTN23 QAN2A4C21 RON2A4C16 RSN20 RUN16C15 SAN4C18 SCN2A4N20A3 SDN16 '
    + 'SEN22 SIN17 SKN22 SMN2A1N10C12 SON21 STN23 SVN2A4N20 TLN21 TNN22 TRN8C16 UAN8C19 VAN20 VGN2A4N16 XKN18 '
    + 'YEN2A4N4C18';

var
  GIban: TIbanValidator;

constructor TIbanValidator.Create;
begin
  inherited Create('iban');
end;

function TIbanValidator.EntryOf(const Country: string): string;
var
  Start, Finish: Int;
  Padded: string;
begin
  Result := '';
  if (Length(Country) <> 2) or not ValidatorIsLetter(Country[0]) or not ValidatorIsLetter(Country[1]) then
    Exit;
  Padded := ' ' + Structures + ' ';
  Start := Pos(' ' + ValidatorUpper(Country), Padded);
  if Start < 0 then
    Exit;
  Start := Start + 1;
  Finish := Start;
  while Padded[Finish] <> 32 do
    Finish := Finish + 1;
  Result := Copy(Padded, Start, Finish - Start);
end;

{ One step of an entry: the kind at Position and the count after it; Position moves past them. }
function NextStep(const Entry: string; var Position: Int; out Count: Int): Int;
begin
  Result := Entry[Position];
  Position := Position + 1;
  Count := 0;
  while (Position < Length(Entry)) and ValidatorIsDigit(Entry[Position]) do
  begin
    Count := Count * 10 + (Entry[Position] - 48);
    Position := Position + 1;
  end;
end;

function TIbanValidator.LengthOf(const Country: string): Int;
var
  Entry: string;
  Position, Count: Int;
begin
  Entry := EntryOf(Country);
  if Entry = '' then
    Exit(0);
  Result := 2;
  Position := 2;
  while Position < Length(Entry) do
  begin
    NextStep(Entry, Position, Count);
    Result := Result + Count;
  end;
end;

function TIbanValidator.HasCountry(const Country: string): Boolean;
begin
  Result := EntryOf(Country) <> '';
end;

function TIbanValidator.Validate(const Text: string; out Value: string): string;
var
  Code, Trimmed, Entry: string;
  Index, Position, Count, Kind, Place, Character: Int;
begin
  Value := '';
  Trimmed := ValidatorUpper(ValidatorTrim(Text));
  if Trimmed = '' then
    Exit(FaultEmpty);
  if not ValidatorWithoutSeparators(Trimmed, ' ', Code) then
    Exit(FaultFormat);
  for Index := 0 to Length(Code) - 1 do
    if not ValidatorIsDigit(Code[Index]) and not ValidatorIsLetter(Code[Index]) then
      Exit(FaultFormat);
  if (Length(Code) < 2) or not ValidatorIsLetter(Code[0]) or not ValidatorIsLetter(Code[1]) then
    Exit(FaultFormat);
  Entry := EntryOf(Copy(Code, 0, 2));
  if Entry = '' then
    Exit(FaultCountry);
  if Length(Code) <> LengthOf(Copy(Code, 0, 2)) then
    Exit(FaultLength);
  Position := 2;
  Place := 2;
  while Position < Length(Entry) do
  begin
    Kind := NextStep(Entry, Position, Count);
    for Index := 1 to Count do
    begin
      Character := Code[Place];
      { N: a digit; A: a letter; C: either, which the loop above has already seen }
      if ((Kind = 78) and not ValidatorIsDigit(Character)) or ((Kind = 65) and not ValidatorIsLetter(Character)) then
        Exit(FaultFormat);
      Place := Place + 1;
    end;
  end;
  if not IbanCheckDigit().IsValid(Code) then
    Exit(FaultCheckDigit);
  Value := Code;
  Result := FaultNone;
end;

function TIbanValidator.Printed(const Text: string): string;
var
  Code: string;
  Index: Int;
begin
  Result := '';
  if Validate(Text, Code) <> FaultNone then
    Exit;
  for Index := 0 to Length(Code) - 1 do
  begin
    if (Index > 0) and (Index mod 4 = 0) then
      Result := Result + ' ';
    Result := Result + Copy(Code, Index, 1);
  end;
end;

function IbanValidator: TIbanValidator;
begin
  Result := GIban;
end;

initialization
  GIban := TIbanValidator.Create();

end.
