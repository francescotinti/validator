(* Italy: the tax code of a person or of a company (codice fiscale), the VAT number (partita IVA), the
   postcode (CAP). *)
unit validator.it;

interface

uses
  SysUtils, validator.core, validator.checkdigit, validator.date;

type
  (* The tax code: sixteen characters for a person ("RSSMRA85T10A562S": surname, name, year, month,
     day and sex, town, a check letter), eleven digits for a company, which has the same number as its
     VAT number. Spaces are taken away, small letters accepted; the value is in capitals.

     For a person it looks at the shape, at the day of birth (it must exist: no 31st of April; a woman
     has 40 added to the day) and at the check letter; it knows the codes where digits were replaced by
     letters because two people had the same one. It does not say that the town exists nor that the
     code is of the person who wrote it.

     The faults: 'format', 'length', 'invalid' (a day of birth that does not exist), 'checkdigit'. *)
  TItalianTaxCodeValidator = class(TValidator)
  private
    FAllowCompany: Boolean;
  public
    { AAllowCompany: the eleven digits of a company too. }
    constructor Create(AAllowCompany: Boolean);
    function Validate(const Text: string; out Value: string): string; override;
    property AllowCompany: Boolean read FAllowCompany;
  end;

  (* The VAT number: eleven digits, with or without "IT" in front; the value is the digits alone.
     The faults: 'format', 'length', 'invalid' (the three digits of the tax office are not one),
     'checkdigit'. *)
  TItalianVatValidator = class(TValidator)
  public
    constructor Create;
    function Validate(const Text: string; out Value: string): string; override;
  end;

  (* The postcode: five digits from 00010 to 98168. It does not say that the code is in use. *)
  TItalianPostcodeValidator = class(TValidator)
  public
    constructor Create;
    function Validate(const Text: string; out Value: string): string; override;
  end;

{ Shared instances; the first accepts companies too, the second people only. }
function ItalianTaxCodeValidator: TItalianTaxCodeValidator;
function ItalianPersonTaxCodeValidator: TItalianTaxCodeValidator;
function ItalianVatValidator: TItalianVatValidator;
function ItalianPostcodeValidator: TItalianPostcodeValidator;

{ The fault of the eleven digits of an Italian VAT number, already without spaces and prefix. }
function ItalianVatFault(const Digits: string): string;
{ The check letter of the first fifteen characters of a tax code, in capitals; '' when they cannot have one. }
function ItalianTaxCodeCheckLetter(const Body: string): string;

implementation

const
  { what a character is worth in an odd place (the first, the third...), for 0-9 and then for A-Z }
  OddValues = '01 00 05 07 09 13 15 17 19 21 01 00 05 07 09 13 15 17 19 21 02 04 18 20 11 03 06 08 12 14 16 10 22 25 24 23';
  MonthLetters = 'ABCDEHLMPRST';
  { the letters that stand for the digits 0-9 when a code had to be changed }
  ReplacedDigits = 'LMNPQRSTUV';

var
  GTaxCode, GPersonTaxCode: TItalianTaxCodeValidator;
  GVat: TItalianVatValidator;
  GPostcode: TItalianPostcodeValidator;

function ItalianTaxCodeCheckLetter(const Body: string): string;
var
  Index, Value, Total, Character: Int;
begin
  Result := '';
  if Length(Body) <> 15 then
    Exit;
  Total := 0;
  for Index := 0 to 14 do
  begin
    Character := Body[Index];
    Value := CheckDigitValueOf(Character);
    if (Value < 0) or ((Character >= 97) and (Character <= 122)) then
      Exit;
    { letters count from 0 here, and in the table they come after the ten digits }
    if Index mod 2 = 0 then
      Total := Total + ValidatorToInt(Copy(OddValues, Value * 3, 2))
    else if Value > 9 then
      Total := Total + Value - 10
    else
      Total := Total + Value;
  end;
  Result := Chr(65 + Total mod 26);
end;

{ The digit at a place of a personal tax code, also when a letter stands for it; -1 otherwise. }
function DigitAt(const Code: string; Index: Int): Int;
begin
  if ValidatorIsDigit(Code[Index]) then
    Result := Code[Index] - 48
  else
    Result := Pos(Copy(Code, Index, 1), ReplacedDigits);
end;

function ItalianVatFault(const Digits: string): string;
var
  Office: Int;
begin
  if not ValidatorIsDigits(Digits) then
    Exit(FaultFormat);
  if Length(Digits) <> 11 then
    Exit(FaultLength);
  if Copy(Digits, 0, 7) = '0000000' then
    Exit(FaultInvalid);
  Office := ValidatorToInt(Copy(Digits, 7, 3));
  if not (((Office >= 1) and (Office <= 100)) or (Office = 120) or (Office = 121) or (Office = 888) or (Office = 999)) then
    Exit(FaultInvalid);
  if not LuhnCheckDigit().IsValid(Digits) then
    Exit(FaultCheckDigit);
  Result := FaultNone;
end;

{ TItalianTaxCodeValidator }

constructor TItalianTaxCodeValidator.Create(AAllowCompany: Boolean);
begin
  inherited Create('ittaxcode');
  FAllowCompany := AAllowCompany;
end;

function TItalianTaxCodeValidator.Validate(const Text: string; out Value: string): string;
var
  Trimmed, Code: string;
  Index, Day, Month, Year: Int;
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
  if FAllowCompany and (Length(Code) = 11) and ValidatorIsDigits(Code) then
  begin
    Result := ItalianVatFault(Code);
    if Result = FaultNone then
      Value := Code;
    Exit;
  end;
  if Length(Code) <> 16 then
    Exit(FaultLength);
  { six letters, then digits (or their letters) with the letter of the month and the one of the town }
  for Index := 0 to 15 do
    if (Index < 6) or (Index = 8) or (Index = 11) or (Index = 15) then
    begin
      if not ValidatorIsLetter(Code[Index]) then
        Exit(FaultFormat);
    end
    else if DigitAt(Code, Index) < 0 then
      Exit(FaultFormat);
  Month := Pos(Copy(Code, 8, 1), MonthLetters) + 1;
  if Month < 1 then
    Exit(FaultInvalid);
  Day := DigitAt(Code, 9) * 10 + DigitAt(Code, 10);
  if Day > 40 then
    Day := Day - 40;
  { the century is not in the code: the 29th of February is taken for good in every year that can
    have had one (the year 00 too: it was a leap year in 2000) }
  Year := 2000 + DigitAt(Code, 6) * 10 + DigitAt(Code, 7);
  if (Day < 1) or (Day > DaysInMonth(Year, Month)) then
    Exit(FaultInvalid);
  if ItalianTaxCodeCheckLetter(Copy(Code, 0, 15)) <> Copy(Code, 15, 1) then
    Exit(FaultCheckDigit);
  Value := Code;
  Result := FaultNone;
end;

{ TItalianVatValidator }

constructor TItalianVatValidator.Create;
begin
  inherited Create('itvat');
end;

function TItalianVatValidator.Validate(const Text: string; out Value: string): string;
var
  Trimmed, Code: string;
begin
  Value := '';
  Trimmed := ValidatorUpper(ValidatorTrim(Text));
  if Trimmed = '' then
    Exit(FaultEmpty);
  if not ValidatorWithoutSeparators(Trimmed, ' ', Code) then
    Exit(FaultFormat);
  if Copy(Code, 0, 2) = 'IT' then
    Code := Copy(Code, 2, Length(Code) - 2);
  if Code = '' then
    Exit(FaultFormat);
  Result := ItalianVatFault(Code);
  if Result = FaultNone then
    Value := Code;
end;

{ TItalianPostcodeValidator }

constructor TItalianPostcodeValidator.Create;
begin
  inherited Create('itpostcode');
end;

function TItalianPostcodeValidator.Validate(const Text: string; out Value: string): string;
var
  Code: string;
  Number: Int;
begin
  Value := '';
  Code := ValidatorTrim(Text);
  if Code = '' then
    Exit(FaultEmpty);
  if not ValidatorIsDigits(Code) then
    Exit(FaultFormat);
  if Length(Code) <> 5 then
    Exit(FaultLength);
  Number := ValidatorToInt(Code);
  if (Number < 10) or (Number > 98168) then
    Exit(FaultInvalid);
  Value := Code;
  Result := FaultNone;
end;

function ItalianTaxCodeValidator: TItalianTaxCodeValidator;
begin
  Result := GTaxCode;
end;

function ItalianPersonTaxCodeValidator: TItalianTaxCodeValidator;
begin
  Result := GPersonTaxCode;
end;

function ItalianVatValidator: TItalianVatValidator;
begin
  Result := GVat;
end;

function ItalianPostcodeValidator: TItalianPostcodeValidator;
begin
  Result := GPostcode;
end;

initialization
  GTaxCode := TItalianTaxCodeValidator.Create(True);
  GPersonTaxCode := TItalianTaxCodeValidator.Create(False);
  GVat := TItalianVatValidator.Create();
  GPostcode := TItalianPostcodeValidator.Create();

end.
