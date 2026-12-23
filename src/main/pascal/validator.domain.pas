(* Domain names: "example.com", "münchen.de". *)
unit validator.domain;

interface

uses
  SysUtils, Generics.Collections, validator.core, validator.punycode, validator.tlds;

type
  { A name is its labels divided by dots. Each label: from 1 to 63 letters, digits and dashes, no
    dash at either end; the whole name at most 253 characters; at least two labels, and the last one a
    top-level domain of the list of IANA (validator.tlds, with its date).

    Letters outside ASCII are accepted and written as the domain name system wants them: the value
    is always in ASCII and lowercase ("xn--mnchen-3ya.de"), the form to keep and to compare.

    The faults: 'format' (a character or a dash that cannot be there, an empty label, a dot at the
    end), 'length', 'tld'. It says that a name is written right, not that it exists. }
  TDomainValidator = class(TValidator)
  private
    FAllowLocal, FAllowUnknownTld: Boolean;
  public
    { AAllowLocal: names of one label too ("localhost", "intranet") and any last label.
      AAllowUnknownTld: the last label need not be in the list, as long as it is made of letters
      (the list grows: a program that cannot be updated may prefer this). }
    constructor Create(AAllowLocal, AAllowUnknownTld: Boolean);
    function Validate(const Text: string; out Value: string): string; override;
    { True for a top-level domain of the list, in any case, with or without the dot in front,
      in ASCII or not: 'it', '.COM', 'рф'. }
    function IsValidTld(const Name: string): Boolean;
    property AllowLocal: Boolean read FAllowLocal;
    property AllowUnknownTld: Boolean read FAllowUnknownTld;
  end;

{ Shared instances: names on the Internet; local names too. }
function DomainValidator: TDomainValidator;
function LocalDomainValidator: TDomainValidator;

implementation

var
  GDomain, GLocalDomain: TDomainValidator;

constructor TDomainValidator.Create(AAllowLocal, AAllowUnknownTld: Boolean);
begin
  inherited Create('domain');
  FAllowLocal := AAllowLocal;
  FAllowUnknownTld := AAllowUnknownTld;
end;

function IsLabel(const Text: string): Boolean;
var
  Index, Character: Int;
begin
  Result := (Text <> '') and (Text[0] <> 45) and (Text[Length(Text) - 1] <> 45);
  for Index := 0 to Length(Text) - 1 do
  begin
    Character := Text[Index];
    if not (ValidatorIsDigit(Character) or ((Character >= 97) and (Character <= 122)) or (Character = 45)) then
      Exit(False);
  end;
end;

function IsLetters(const Text: string): Boolean;
var
  Index: Int;
begin
  Result := Text <> '';
  for Index := 0 to Length(Text) - 1 do
    if not ValidatorIsLetter(Text[Index]) then
      Exit(False);
end;

function TDomainValidator.IsValidTld(const Name: string): Boolean;
var
  Ascii, Trimmed: string;
begin
  Trimmed := ValidatorTrim(Name);
  if (Trimmed <> '') and (Trimmed[0] = 46) then
    Trimmed := Copy(Trimmed, 1, Length(Trimmed) - 1);
  Result := LabelToAscii(Trimmed, Ascii) and IsListedTld(Ascii);
end;

function TDomainValidator.Validate(const Text: string; out Value: string): string;
var
  Labels: TList<String>;
  Index: Int;
  Name, Ascii, Last: string;
begin
  Value := '';
  Name := ValidatorTrim(Text);
  if Name = '' then
    Exit(FaultEmpty);
  Labels := ValidatorSplit(Name, 46);
  Name := '';
  for Index := 0 to Labels.Count - 1 do
  begin
    if not LabelToAscii(Labels[Index], Ascii) or not IsLabel(Ascii) then
      Exit(FaultFormat);
    if Length(Ascii) > 63 then
      Exit(FaultLength);
    if Index > 0 then
      Name := Name + '.';
    Name := Name + Ascii;
    Last := Ascii;
  end;
  if Length(Name) > 253 then
    Exit(FaultLength);
  if not FAllowLocal then
  begin
    if Labels.Count < 2 then
      Exit(FaultFormat);
    if not IsListedTld(Last) and not (FAllowUnknownTld and (Length(Last) >= 2) and IsLetters(Last)) then
      Exit(FaultTld);
  end;
  Value := Name;
  Result := FaultNone;
end;

function DomainValidator: TDomainValidator;
begin
  Result := GDomain;
end;

function LocalDomainValidator: TDomainValidator;
begin
  Result := GLocalDomain;
end;

initialization
  GDomain := TDomainValidator.Create(False, False);
  GLocalDomain := TDomainValidator.Create(True, False);

end.
