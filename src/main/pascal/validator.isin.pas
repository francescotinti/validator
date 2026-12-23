(* ISIN, the number of a security (ISO 6166): two letters of a country, nine letters or digits, a check digit. *)
unit validator.isin;

interface

uses
  SysUtils, validator.core, validator.checkdigit, validator.country;

type
  TIsinValidator = class(TValidator)
  private
    FCheckCountry: Boolean;
  public
    { With ACheckCountry the first two letters must be a country of ISO 3166 or one of the prefixes
      that are not countries (XS for international securities, EZ, EU...). }
    constructor Create(ACheckCountry: Boolean);
    function Validate(const Text: string; out Value: string): string; override;
    property CheckCountry: Boolean read FCheckCountry;
  end;

{ Shared instances: any two letters, or a known prefix only. }
function IsinValidator: TIsinValidator;
function IsinCountryValidator: TIsinValidator;

implementation

const
  { prefixes in use that are not countries (the list of ANNA, the association of the numbering agencies) }
  OtherPrefixes = 'EZ XS EU XA XB XC XD XF QS QT QW';

var
  GIsin, GIsinCountry: TIsinValidator;

constructor TIsinValidator.Create(ACheckCountry: Boolean);
begin
  inherited Create('isin');
  FCheckCountry := ACheckCountry;
end;

function TIsinValidator.Validate(const Text: string; out Value: string): string;
var
  Code: string;
  Index: Int;
begin
  Value := '';
  Code := ValidatorUpper(ValidatorTrim(Text));
  if Code = '' then
    Exit(FaultEmpty);
  for Index := 0 to Length(Code) - 1 do
    if not ValidatorIsDigit(Code[Index]) and not ValidatorIsLetter(Code[Index]) then
      Exit(FaultFormat);
  if Length(Code) <> 12 then
    Exit(FaultLength);
  if not ValidatorIsLetter(Code[0]) or not ValidatorIsLetter(Code[1]) or not ValidatorIsDigit(Code[11]) then
    Exit(FaultFormat);
  if FCheckCountry and not IsCountryCode(Copy(Code, 0, 2)) and not ValidatorHasWord(OtherPrefixes, Copy(Code, 0, 2)) then
    Exit(FaultCountry);
  if not IsinCheckDigit().IsValid(Code) then
    Exit(FaultCheckDigit);
  Value := Code;
  Result := FaultNone;
end;

function IsinValidator: TIsinValidator;
begin
  Result := GIsin;
end;

function IsinCountryValidator: TIsinValidator;
begin
  Result := GIsinCountry;
end;

initialization
  GIsin := TIsinValidator.Create(False);
  GIsinCountry := TIsinValidator.Create(True);

end.
