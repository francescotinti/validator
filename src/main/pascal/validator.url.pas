(* Addresses of the web: "https://example.com/path?query#fragment" (RFC 3986). *)
unit validator.url;

interface

uses
  SysUtils, validator.core, validator.domain, validator.inet;

const
  UrlWebSchemes = 'http https';

type
  { scheme "://" host [":" port] [path] ["?" query] ["#" fragment]

    The scheme must be one of the accepted ones. The host is a domain name (checked by a
    TDomainValidator, letters outside ASCII accepted), an IPv4 address or an IPv6 address in
    brackets. The port, when there is one, is from 1 to 65535. In the rest: no spaces, no control
    characters, a % always followed by two hexadecimal digits; letters outside ASCII are let through
    as they are (a browser shows them so, and encodes them when it sends).

    Not accepted: a name and a password before the host ("https://user:secret@host/": it is how a
    link pretends to go elsewhere), a scheme alone ("mailto:", "data:").

    The value has the scheme and the host in lowercase, the host in ASCII; the rest as written.

    The faults: 'scheme', 'host', 'tld', 'port', 'length' (more than 2083 characters), 'format'. }
  TUrlValidator = class(TValidator)
  private
    FSchemes: string;
    FDomain: TDomainValidator;
  public
    { ASchemes: names in lowercase divided by spaces (UrlWebSchemes for the web).
      ADomain: who checks a host that is a name; nil for the names on the Internet. }
    constructor Create(const ASchemes: string; ADomain: TDomainValidator);
    function Validate(const Text: string; out Value: string): string; override;
    property Schemes: string read FSchemes;
  end;

{ Shared instances: http and https on the Internet; the same with local hosts too (http://localhost:8080/). }
function UrlValidator: TUrlValidator;
function LocalUrlValidator: TUrlValidator;

implementation

const
  UrlMaxLength = 2083;

var
  GUrl, GLocalUrl: TUrlValidator;

constructor TUrlValidator.Create(const ASchemes: string; ADomain: TDomainValidator);
begin
  inherited Create('url');
  FSchemes := ASchemes;
  if ADomain = nil then
    FDomain := DomainValidator()
  else
    FDomain := ADomain;
end;

function IsHexDigit(Character: Int): Boolean;
begin
  Result := ValidatorIsDigit(Character) or ((Character >= 65) and (Character <= 70))
    or ((Character >= 97) and (Character <= 102));
end;

{ The rest of a URL after the host: what RFC 3986 allows in a path, a query and a fragment, with
  bytes outside ASCII let through. }
function IsRest(const Text: string): Boolean;
var
  Index, Character: Int;
begin
  Result := False;
  for Index := 0 to Length(Text) - 1 do
  begin
    Character := Text[Index];
    if (Character <= 32) or (Character = 127) then
      Exit;
    (* the quote, the angle brackets, the backslash, the caret, the backtick, the braces and the bar *)
    if (Character = 34) or (Character = 60) or (Character = 62) or (Character = 92) or (Character = 94)
      or (Character = 96) or (Character = 123) or (Character = 124) or (Character = 125) then
      Exit;
    if (Character = 37) and not ((Index + 2 < Length(Text)) and IsHexDigit(Text[Index + 1])
      and IsHexDigit(Text[Index + 2])) then
      Exit;
  end;
  Result := True;
end;

function TUrlValidator.Validate(const Text: string; out Value: string): string;
var
  Address, Scheme, Authority, Rest, Host, Port, Fault: string;
  Index, Colon, Finish, Number, Bracket: Int;
begin
  Value := '';
  Address := ValidatorTrim(Text);
  if Address = '' then
    Exit(FaultEmpty);
  if Length(Address) > UrlMaxLength then
    Exit(FaultLength);
  Colon := Pos('://', Address);
  if Colon < 1 then
    Exit(FaultScheme);
  Scheme := Copy(Address, 0, Colon);
  for Index := 0 to Length(Scheme) - 1 do
    if not (ValidatorIsLetter(Scheme[Index]) or ((Index > 0) and (ValidatorIsDigit(Scheme[Index])
      or (Scheme[Index] = 43) or (Scheme[Index] = 45) or (Scheme[Index] = 46)))) then
      Exit(FaultScheme);
  { the list is in lowercase: capitals in the scheme are lowered by hand, letters only }
  Host := '';
  for Index := 0 to Length(Scheme) - 1 do
    if (Scheme[Index] >= 65) and (Scheme[Index] <= 90) then
      Host := Host + Chr(Scheme[Index] + 32)
    else
      Host := Host + Copy(Scheme, Index, 1);
  Scheme := Host;
  if not ValidatorHasWord(FSchemes, Scheme) then
    Exit(FaultScheme);
  { the authority ends at the first / ? or # }
  Finish := Colon + 3;
  while (Finish < Length(Address)) and (Address[Finish] <> 47) and (Address[Finish] <> 63)
    and (Address[Finish] <> 35) do
    Finish := Finish + 1;
  Authority := Copy(Address, Colon + 3, Finish - Colon - 3);
  Rest := Copy(Address, Finish, Length(Address) - Finish);
  if Authority = '' then
    Exit(FaultHost);
  if Pos('@', Authority) >= 0 then
    Exit(FaultHost);
  Port := '';
  if Authority[0] = 91 then
  begin
    Bracket := Pos(']', Authority);
    if Bracket < 0 then
      Exit(FaultHost);
    if Inet6Validator().Validate(Copy(Authority, 1, Bracket - 1), Host) <> FaultNone then
      Exit(FaultHost);
    Host := '[' + Host + ']';
    if Bracket < Length(Authority) - 1 then
    begin
      if Authority[Bracket + 1] <> 58 then
        Exit(FaultHost);
      Port := Copy(Authority, Bracket + 2, Length(Authority) - Bracket - 2);
      if Port = '' then
        Exit(FaultPort);
    end;
  end
  else
  begin
    Colon := Pos(':', Authority);
    if Colon >= 0 then
    begin
      Port := Copy(Authority, Colon + 1, Length(Authority) - Colon - 1);
      Authority := Copy(Authority, 0, Colon);
      if Port = '' then
        Exit(FaultPort);
    end;
    if Inet4Validator().IsValid(Authority) then
      Host := Authority
    else
    begin
      Fault := FDomain.Validate(Authority, Host);
      if Fault = FaultTld then
        Exit(FaultTld);
      if Fault <> FaultNone then
        Exit(FaultHost);
    end;
  end;
  if Port <> '' then
  begin
    Number := ValidatorToInt(Port);
    if (Length(Port) > 5) or (Number < 1) or (Number > 65535) then
      Exit(FaultPort);
    Host := Host + ':' + Port;
  end;
  if not IsRest(Rest) then
    Exit(FaultFormat);
  Value := Scheme + '://' + Host + Rest;
  Result := FaultNone;
end;

function UrlValidator: TUrlValidator;
begin
  Result := GUrl;
end;

function LocalUrlValidator: TUrlValidator;
begin
  Result := GLocalUrl;
end;

initialization
  GUrl := TUrlValidator.Create(UrlWebSchemes, DomainValidator());
  GLocalUrl := TUrlValidator.Create(UrlWebSchemes, LocalDomainValidator());

end.
