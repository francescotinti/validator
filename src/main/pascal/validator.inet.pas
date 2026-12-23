(* Internet addresses as people write them: IPv4 ("192.0.2.1") and IPv6 ("2001:db8::1"). *)
unit validator.inet;

interface

uses
  SysUtils, Generics.Collections, validator.core;

type
  { The value is the address without the spaces around, IPv6 in small letters. The only fault is 'format'. }
  TInetAddressValidator = class(TValidator)
  private
    FAllowV4, FAllowV6: Boolean;
  public
    constructor Create(AAllowV4, AAllowV6: Boolean);
    function Validate(const Text: string; out Value: string): string; override;
    { Four numbers from 0 to 255 divided by dots, written without zeros in front. }
    function IsValidInet4(const Address: string): Boolean;
    { Eight groups of up to four hexadecimal digits divided by colons; "::" once for a run of zero
      groups; the last two groups may be an IPv4 address. No zone ("%eth0"), no prefix ("/64"). }
    function IsValidInet6(const Address: string): Boolean;
  end;

{ Shared instances: either kind, IPv4 only, IPv6 only. }
function InetAddressValidator: TInetAddressValidator;
function Inet4Validator: TInetAddressValidator;
function Inet6Validator: TInetAddressValidator;

implementation

var
  GInet, GInet4, GInet6: TInetAddressValidator;

constructor TInetAddressValidator.Create(AAllowV4, AAllowV6: Boolean);
begin
  if AAllowV4 and not AAllowV6 then
    inherited Create('ipv4')
  else if AAllowV6 and not AAllowV4 then
    inherited Create('ipv6')
  else
    inherited Create('ip');
  FAllowV4 := AAllowV4;
  FAllowV6 := AAllowV6;
end;

function TInetAddressValidator.IsValidInet4(const Address: string): Boolean;
var
  Parts: TList<String>;
  Index, Number: Int;
begin
  Result := False;
  Parts := ValidatorSplit(Address, 46);
  if Parts.Count <> 4 then
    Exit;
  for Index := 0 to 3 do
  begin
    if (Length(Parts[Index]) > 3) or ((Length(Parts[Index]) > 1) and (Parts[Index][0] = 48)) then
      Exit;
    Number := ValidatorToInt(Parts[Index]);
    if (Number < 0) or (Number > 255) then
      Exit;
  end;
  Result := True;
end;

function IsHexGroup(const Group: string): Boolean;
var
  Index, Character: Int;
begin
  Result := (Length(Group) >= 1) and (Length(Group) <= 4);
  for Index := 0 to Length(Group) - 1 do
  begin
    Character := Group[Index];
    if not (ValidatorIsDigit(Character) or ((Character >= 65) and (Character <= 70))
      or ((Character >= 97) and (Character <= 102))) then
      Exit(False);
  end;
end;

{ The groups of one side of an address: how many (an IPv4 address at the end, where allowed, counts
  for two). False when a piece is not a group. An empty side has none. }
function CountGroups(const Side: string; AllowInet4Last: Boolean; Owner: TInetAddressValidator; out Groups: Int): Boolean;
var
  Parts: TList<String>;
  Index: Int;
begin
  Groups := 0;
  if Side = '' then
    Exit(True);
  Parts := ValidatorSplit(Side, 58);
  for Index := 0 to Parts.Count - 1 do
    if AllowInet4Last and (Index = Parts.Count - 1) and (Pos('.', Parts[Index]) >= 0) then
    begin
      if not Owner.IsValidInet4(Parts[Index]) then
        Exit(False);
      Groups := Groups + 2;
    end
    else
    begin
      if not IsHexGroup(Parts[Index]) then
        Exit(False);
      Groups := Groups + 1;
    end;
  Result := True;
end;

function TInetAddressValidator.IsValidInet6(const Address: string): Boolean;
var
  Gap, Before, After: Int;
  Right: string;
begin
  Result := False;
  Gap := Pos('::', Address);
  if Gap < 0 then
  begin
    Result := CountGroups(Address, True, Self, Before) and (Before = 8);
    Exit;
  end;
  Right := Copy(Address, Gap + 2, Length(Address) - Gap - 2);
  { "::" once only, and never three colons }
  if (Pos('::', Right) >= 0) or ((Right <> '') and (Right[0] = 58)) then
    Exit;
  { "::" stands for at least one group }
  Result := CountGroups(Copy(Address, 0, Gap), False, Self, Before) and CountGroups(Right, True, Self, After)
    and (Before + After <= 7);
end;

function TInetAddressValidator.Validate(const Text: string; out Value: string): string;
var
  Address: string;
  Index: Int;
begin
  Value := '';
  Address := ValidatorTrim(Text);
  if Address = '' then
    Exit(FaultEmpty);
  if FAllowV4 and IsValidInet4(Address) then
  begin
    Value := Address;
    Exit(FaultNone);
  end;
  if FAllowV6 and IsValidInet6(Address) then
  begin
    for Index := 0 to Length(Address) - 1 do
      if (Address[Index] >= 65) and (Address[Index] <= 90) then
        Value := Value + Chr(Address[Index] + 32)
      else
        Value := Value + Copy(Address, Index, 1);
    Exit(FaultNone);
  end;
  Result := FaultFormat;
end;

function InetAddressValidator: TInetAddressValidator;
begin
  Result := GInet;
end;

function Inet4Validator: TInetAddressValidator;
begin
  Result := GInet4;
end;

function Inet6Validator: TInetAddressValidator;
begin
  Result := GInet6;
end;

initialization
  GInet := TInetAddressValidator.Create(True, True);
  GInet4 := TInetAddressValidator.Create(True, False);
  GInet6 := TInetAddressValidator.Create(False, True);

end.
