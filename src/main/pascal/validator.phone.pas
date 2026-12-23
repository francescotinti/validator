(* Telephone numbers in the international form (E.164): "+39 06 1234 5678". *)
unit validator.phone;

interface

uses
  SysUtils, validator.core;

type
  (* A plus (or two zeros) and the prefix of the country, then the number; spaces, dashes, dots,
     slashes and brackets between the digits are taken away. The value is the plus and the digits:
     "+390612345678", the form to keep and to dial.

     From 8 to 15 digits, the first not a zero. It does not know which prefixes exist nor how long a
     number of each country is: it says that a number is written like one, not that it rings.

     A number written without the prefix of the country is refused ('country'), unless a default
     prefix was given: then that is put in front of the number as it is. That is right for Italy,
     where the zero of a land line stays ("06 1234 5678" is "+39 06 1234 5678"); it is wrong for the
     countries where the first zero goes away when calling from abroad.

     The faults: 'format', 'country', 'length'. *)
  TPhoneValidator = class(TValidator)
  private
    FDefaultPrefix: string;
  public
    { ADefaultPrefix: the digits of a country's prefix ('39'), '' to want it always written. }
    constructor Create(const ADefaultPrefix: string);
    function Validate(const Text: string; out Value: string): string; override;
    property DefaultPrefix: string read FDefaultPrefix;
  end;

{ Shared instances: the prefix always; Italian when it is not there. }
function PhoneValidator: TPhoneValidator;
function ItalianPhoneValidator: TPhoneValidator;

implementation

var
  GPhone, GItalianPhone: TPhoneValidator;

constructor TPhoneValidator.Create(const ADefaultPrefix: string);
begin
  inherited Create('phone');
  if (ADefaultPrefix <> '') and (not ValidatorIsDigits(ADefaultPrefix) or (Length(ADefaultPrefix) > 3)
    or (ADefaultPrefix[0] = 48)) then
    raise Exception.Create('TPhoneValidator: a prefix is one to three digits, the first not a zero');
  FDefaultPrefix := ADefaultPrefix;
end;

function TPhoneValidator.Validate(const Text: string; out Value: string): string;
var
  Trimmed, Digits: string;
  Index, Character, Open: Int;
  International: Boolean;
begin
  Value := '';
  Trimmed := ValidatorTrim(Text);
  if Trimmed = '' then
    Exit(FaultEmpty);
  International := False;
  Index := 0;
  if Trimmed[0] = 43 then
  begin
    International := True;
    Index := 1;
  end;
  Digits := '';
  Open := 0;
  while Index < Length(Trimmed) do
  begin
    Character := Trimmed[Index];
    if ValidatorIsDigit(Character) then
      Digits := Digits + Copy(Trimmed, Index, 1)
    else if Character = 40 then
      Open := Open + 1
    else if Character = 41 then
    begin
      Open := Open - 1;
      if Open < 0 then
        Exit(FaultFormat);
    end
    else if not ((Character = 32) or (Character = 45) or (Character = 46) or (Character = 47)) then
      Exit(FaultFormat);
    Index := Index + 1;
  end;
  if (Open <> 0) or (Digits = '') then
    Exit(FaultFormat);
  if not International and (Copy(Digits, 0, 2) = '00') then
  begin
    International := True;
    Digits := Copy(Digits, 2, Length(Digits) - 2);
  end;
  if not International then
  begin
    if FDefaultPrefix = '' then
      Exit(FaultCountry);
    Digits := FDefaultPrefix + Digits;
  end;
  if (Digits = '') or (Digits[0] = 48) then
    Exit(FaultCountry);
  if (Length(Digits) < 8) or (Length(Digits) > 15) then
    Exit(FaultLength);
  Value := '+' + Digits;
  Result := FaultNone;
end;

function PhoneValidator: TPhoneValidator;
begin
  Result := GPhone;
end;

function ItalianPhoneValidator: TPhoneValidator;
begin
  Result := GItalianPhone;
end;

initialization
  GPhone := TPhoneValidator.Create('');
  GItalianPhone := TPhoneValidator.Create('39');

end.
