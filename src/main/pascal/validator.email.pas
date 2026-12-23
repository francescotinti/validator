(* E-mail addresses: "name@example.com". *)
unit validator.email;

interface

uses
  SysUtils, validator.core, validator.domain;

type
  (* What is accepted before the @: letters, digits and the signs of RFC 5322 (!#$%&'*+/=?^_`{|}~-),
    in pieces divided by single dots, 64 characters at most. Not accepted, though the standards
    allow them and almost no mail system does: a part in quotes ("john smith"@...), letters outside
    ASCII before the @, an address in brackets after it (name@[192.0.2.1]).

    After the @ a domain name, checked by a TDomainValidator: letters outside ASCII are accepted
    there. The whole address 254 characters at most.

    The value keeps what is before the @ as it was written (capitals may matter to who receives)
    and has the domain in ASCII and lowercase.

    The faults: 'format' (no @, more than one, a space), 'local', 'length', and those of the
    domain: 'host' for its 'format', 'tld'. It says that an address is written right, not that
    somebody reads it. *)
  TEmailValidator = class(TValidator)
  private
    FDomain: TDomainValidator;
  public
    { ADomain: who checks the part after the @; nil for the names on the Internet. }
    constructor Create(ADomain: TDomainValidator);
    function Validate(const Text: string; out Value: string): string; override;
    function IsValidLocalPart(const Local: string): Boolean;
    property Domain: TDomainValidator read FDomain;
  end;

{ Shared instances: addresses on the Internet; addresses of a local network too (name@localhost). }
function EmailValidator: TEmailValidator;
function LocalEmailValidator: TEmailValidator;

implementation

const
  LocalSigns = '!#$%&''*+/=?^_`{|}~-';

var
  GEmail, GLocalEmail: TEmailValidator;

constructor TEmailValidator.Create(ADomain: TDomainValidator);
begin
  inherited Create('email');
  if ADomain = nil then
    FDomain := DomainValidator()
  else
    FDomain := ADomain;
end;

function TEmailValidator.IsValidLocalPart(const Local: string): Boolean;
var
  Index, Character: Int;
  AfterDot: Boolean;
begin
  Result := False;
  if (Local = '') or (Length(Local) > 64) then
    Exit;
  AfterDot := True;
  for Index := 0 to Length(Local) - 1 do
  begin
    Character := Local[Index];
    if Character = 46 then
    begin
      if AfterDot then
        Exit;
      AfterDot := True;
    end
    else
    begin
      if not (ValidatorIsDigit(Character) or ValidatorIsLetter(Character)
        or ((Character < 128) and (Pos(Chr(Character), LocalSigns) >= 0))) then
        Exit;
      AfterDot := False;
    end;
  end;
  Result := not AfterDot;
end;

function TEmailValidator.Validate(const Text: string; out Value: string): string;
var
  Address, Local, Host, Fault: string;
  At, Index: Int;
begin
  Value := '';
  Address := ValidatorTrim(Text);
  if Address = '' then
    Exit(FaultEmpty);
  At := -1;
  for Index := 0 to Length(Address) - 1 do
  begin
    if Address[Index] <= 32 then
      Exit(FaultFormat);
    if Address[Index] = 64 then
    begin
      if At >= 0 then
        Exit(FaultFormat);
      At := Index;
    end;
  end;
  if At < 0 then
    Exit(FaultFormat);
  Local := Copy(Address, 0, At);
  if not IsValidLocalPart(Local) then
    Exit(FaultLocalPart);
  Fault := FDomain.Validate(Copy(Address, At + 1, Length(Address) - At - 1), Host);
  if (Fault = FaultFormat) or (Fault = FaultEmpty) then
    Exit(FaultHost);
  if Fault <> FaultNone then
    Exit(Fault);
  if Length(Local) + 1 + Length(Host) > 254 then
    Exit(FaultLength);
  Value := Local + '@' + Host;
  Result := FaultNone;
end;

function EmailValidator: TEmailValidator;
begin
  Result := GEmail;
end;

function LocalEmailValidator: TEmailValidator;
begin
  Result := GLocalEmail;
end;

initialization
  GEmail := TEmailValidator.Create(DomainValidator());
  GLocalEmail := TEmailValidator.Create(LocalDomainValidator());

end.
