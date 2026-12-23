(* Books and periodicals: ISBN (ten or thirteen characters) and ISSN. *)
unit validator.isbn;

interface

uses
  SysUtils, validator.core, validator.checkdigit;

type
  { "0-306-40615-2", "0 306 40615 2", "0306406152", "978-0-306-40615-7": one space or one dash
    between the parts, or nothing. The value has no separators; with Convert an ISBN of ten
    characters becomes the one of thirteen (978 in front, a new check digit), the form in use since 2007. }
  TIsbnValidator = class(TValidator)
  private
    FConvert: Boolean;
    function Compact(const Text: string; out Code: string): string;
  public
    constructor Create(AConvert: Boolean);
    function Validate(const Text: string; out Value: string): string; override;
    function IsValidIsbn10(const Text: string): Boolean;
    function IsValidIsbn13(const Text: string): Boolean;
    { The ISBN of thirteen characters for one of ten, without separators; '' when it is not a right one. }
    function ConvertToIsbn13(const Isbn10: string): string;
    property Convert: Boolean read FConvert;
  end;

  { "0317-8471", "03178471", "ISSN 0317-8471". The value is the eight characters without the dash. }
  TIssnValidator = class(TValidator)
  public
    constructor Create;
    function Validate(const Text: string; out Value: string): string; override;
    { The EAN-13 of a periodical: 977, the first seven digits, the two of the issue ('00' for the
      title itself), a check digit. '' when the ISSN is not right or Suffix is not two digits. }
    function ConvertToEan13(const Issn, Suffix: string): string;
    { Back: the ISSN inside an EAN-13 that begins with 977; '' otherwise. }
    function ExtractFromEan13(const Ean13: string): string;
  end;

{ Shared instances; IsbnValidator() converts to thirteen characters. }
function IsbnValidator: TIsbnValidator;
function IssnValidator: TIssnValidator;

implementation

var
  GIsbn: TIsbnValidator;
  GIssn: TIssnValidator;

{ TIsbnValidator }

constructor TIsbnValidator.Create(AConvert: Boolean);
begin
  inherited Create('isbn');
  FConvert := AConvert;
end;

function TIsbnValidator.Compact(const Text: string; out Code: string): string;
var
  Trimmed: string;
  Index: Int;
begin
  Code := '';
  Trimmed := ValidatorUpper(ValidatorTrim(Text));
  if Trimmed = '' then
    Exit(FaultEmpty);
  if not ValidatorWithoutSeparators(Trimmed, ' -', Code) then
    Exit(FaultFormat);
  { digits, and an X only as the tenth character }
  for Index := 0 to Length(Code) - 1 do
    if not ValidatorIsDigit(Code[Index]) and not ((Code[Index] = 88) and (Index = 9) and (Length(Code) = 10)) then
      Exit(FaultFormat);
  if (Length(Code) <> 10) and (Length(Code) <> 13) then
    Exit(FaultLength);
  if (Length(Code) = 13) and (Copy(Code, 0, 3) <> '978') and (Copy(Code, 0, 3) <> '979') then
    Exit(FaultFormat);
  if not IsbnCheckDigit().IsValid(Code) then
    Exit(FaultCheckDigit);
  Result := FaultNone;
end;

function TIsbnValidator.Validate(const Text: string; out Value: string): string;
var
  Code: string;
begin
  Value := '';
  Result := Compact(Text, Code);
  if Result <> FaultNone then
    Exit;
  if FConvert and (Length(Code) = 10) then
    Value := ConvertToIsbn13(Code)
  else
    Value := Code;
end;

function TIsbnValidator.IsValidIsbn10(const Text: string): Boolean;
var
  Code: string;
begin
  Result := (Compact(Text, Code) = FaultNone) and (Length(Code) = 10);
end;

function TIsbnValidator.IsValidIsbn13(const Text: string): Boolean;
var
  Code: string;
begin
  Result := (Compact(Text, Code) = FaultNone) and (Length(Code) = 13);
end;

function TIsbnValidator.ConvertToIsbn13(const Isbn10: string): string;
var
  Code, Body, Digit: string;
begin
  Result := '';
  if (Compact(Isbn10, Code) <> FaultNone) or (Length(Code) <> 10) then
    Exit;
  Body := '978' + Copy(Code, 0, 9);
  if Ean13CheckDigit().Calculate(Body, Digit) then
    Result := Body + Digit;
end;

{ TIssnValidator }

constructor TIssnValidator.Create;
begin
  inherited Create('issn');
end;

function TIssnValidator.Validate(const Text: string; out Value: string): string;
var
  Code: string;
  Index: Int;
begin
  Value := '';
  Code := ValidatorUpper(ValidatorTrim(Text));
  if Code = '' then
    Exit(FaultEmpty);
  if Copy(Code, 0, 5) = 'ISSN ' then
    Code := Copy(Code, 5, Length(Code) - 5);
  { the dash, when there is one, is in the middle }
  if (Length(Code) = 9) and (Code[4] = 45) then
    Code := Copy(Code, 0, 4) + Copy(Code, 5, 4);
  for Index := 0 to Length(Code) - 1 do
    if not ValidatorIsDigit(Code[Index]) and not ((Code[Index] = 88) and (Index = 7) and (Length(Code) = 8)) then
      Exit(FaultFormat);
  if Length(Code) <> 8 then
    Exit(FaultLength);
  if not IssnCheckDigit().IsValid(Code) then
    Exit(FaultCheckDigit);
  Value := Code;
  Result := FaultNone;
end;

function TIssnValidator.ConvertToEan13(const Issn, Suffix: string): string;
var
  Code, Body, Digit: string;
begin
  Result := '';
  if (Validate(Issn, Code) <> FaultNone) or (Length(Suffix) <> 2) or not ValidatorIsDigits(Suffix) then
    Exit;
  Body := '977' + Copy(Code, 0, 7) + Suffix;
  if Ean13CheckDigit().Calculate(Body, Digit) then
    Result := Body + Digit;
end;

function TIssnValidator.ExtractFromEan13(const Ean13: string): string;
var
  Code, Body, Digit: string;
begin
  Result := '';
  Code := ValidatorTrim(Ean13);
  if (Length(Code) <> 13) or (Copy(Code, 0, 3) <> '977') or not Ean13CheckDigit().IsValid(Code) then
    Exit;
  Body := Copy(Code, 3, 7);
  if IssnCheckDigit().Calculate(Body, Digit) then
    Result := Body + Digit;
end;

function IsbnValidator: TIsbnValidator;
begin
  Result := GIsbn;
end;

function IssnValidator: TIssnValidator;
begin
  Result := GIssn;
end;

initialization
  GIsbn := TIsbnValidator.Create(True);
  GIssn := TIssnValidator.Create();

end.
