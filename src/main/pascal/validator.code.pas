(* A code with a shape, a length and a check digit: the general case, and the product numbers
   (EAN-13, EAN-8, UPC-A) made with it. *)
unit validator.code;

interface

uses
  SysUtils, Text.Regex, validator.core, validator.checkdigit;

const
  { no limit on that side }
  CodeAnyLength = -1;
  { what a pattern may cost on one text before the text is refused: codes are short }
  CodeStepLimit = 100000;

type
  (* The text, without the spaces around, must match the whole pattern (a regular expression of
    Text.Regex; '' for none). When the pattern has groups the code is what the groups caught, one
    after the other: that is how separators are taken away, "(\d{4})-(\d{4})". Then the length,
    then the check digit (nil for none). *)
  TCodeValidator = class(TValidator)
  private
    FRegex: TRegex;
    FMinLength, FMaxLength: Int;
    FCheckDigit: TCheckDigit;
  public
    { Raises ERegexSyntaxError for a pattern that is not one. }
    constructor Create(const AName, APattern: string; AMinLength, AMaxLength: Int; ACheckDigit: TCheckDigit);
    function Validate(const Text: string; out Value: string): string; override;
    property MinLength: Int read FMinLength;
    property MaxLength: Int read FMaxLength;
    property CheckDigit: TCheckDigit read FCheckDigit;
  end;

{ Shared instances: digits only, the EAN check digit. }
function Ean13Validator: TCodeValidator;
function Ean8Validator: TCodeValidator;
function UpcAValidator: TCodeValidator;

implementation

var
  GEan13, GEan8, GUpcA: TCodeValidator;

constructor TCodeValidator.Create(const AName, APattern: string; AMinLength, AMaxLength: Int;
  ACheckDigit: TCheckDigit);
begin
  inherited Create(AName);
  FRegex := nil;
  if APattern <> '' then
  begin
    FRegex := TRegex.Create('^(?:' + APattern + ')$');
    FRegex.StepLimit := CodeStepLimit;
  end;
  FMinLength := AMinLength;
  FMaxLength := AMaxLength;
  FCheckDigit := ACheckDigit;
end;

function TCodeValidator.Validate(const Text: string; out Value: string): string;
var
  Code: string;
  Found: TMatch;
  Matched: Boolean;
  Index: Int;
begin
  Value := '';
  Code := ValidatorTrim(Text);
  if Code = '' then
    Exit(FaultEmpty);
  if FRegex <> nil then
  begin
    Matched := False;
    try
      Found := FRegex.Match(Code);
      Matched := Found.Success;
    except
      { too costly to tell: not a code }
      on Problem: ERegexComplexity do
        Matched := False;
    end;
    if not Matched then
      Exit(FaultFormat);
    if FRegex.GroupCount > 0 then
    begin
      Code := '';
      for Index := 1 to FRegex.GroupCount do
        Code := Code + Found.GroupValue(Index);
    end;
  end;
  if ((FMinLength >= 0) and (Length(Code) < FMinLength)) or ((FMaxLength >= 0) and (Length(Code) > FMaxLength)) then
    Exit(FaultLength);
  if (FCheckDigit <> nil) and not FCheckDigit.IsValid(Code) then
    Exit(FaultCheckDigit);
  Value := Code;
  Result := FaultNone;
end;

function Ean13Validator: TCodeValidator;
begin
  Result := GEan13;
end;

function Ean8Validator: TCodeValidator;
begin
  Result := GEan8;
end;

function UpcAValidator: TCodeValidator;
begin
  Result := GUpcA;
end;

initialization
  GEan13 := TCodeValidator.Create('ean13', '\d+', 13, 13, Ean13CheckDigit());
  GEan8 := TCodeValidator.Create('ean8', '\d+', 8, 8, Ean13CheckDigit());
  GUpcA := TCodeValidator.Create('upca', '\d+', 12, 12, Ean13CheckDigit());

end.
