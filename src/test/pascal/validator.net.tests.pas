(* Network names: addresses, Punycode, domains, e-mail, URLs. The Punycode values were taken from
   another implementation (the "idna" codec of Python). *)
unit validator.net.tests;

interface

uses
  blaise.testing, SysUtils, Classes, Generics.Collections,
  validator.core, validator.punycode, validator.tlds, validator.inet, validator.domain, validator.email,
  validator.url;

type
  TNetTests = class(TTestCase)
  private
    function Told(Validator: TValidator; const Text: string): string;
    function Repeated(const Piece: string; Times: Int): string;
    procedure AllTold(Validator: TValidator; const Expected, Texts: string);
  published
    procedure TestInet4;
    procedure TestInet6;
    procedure TestEitherAddress;
    procedure TestUtf8;
    procedure TestPunycode;
    procedure TestTheListOfTlds;
    procedure TestDomains;
    procedure TestDomainsWithOtherLetters;
    procedure TestLocalAndUnknownDomains;
    procedure TestEmail;
    procedure TestEmailLengths;
    procedure TestUrls;
    procedure TestUrlsRefused;
    procedure TestOtherSchemesAndLocalHosts;
    procedure TestSharedBetweenThreads;
  end;

implementation

function TNetTests.Told(Validator: TValidator; const Text: string): string;
var
  Fault, Value: string;
begin
  Fault := Validator.Validate(Text, Value);
  if Fault = FaultNone then
    Result := 'ok ' + Value
  else
  begin
    AssertEquals('no value with a fault', '', Value);
    Result := Fault;
  end;
end;

function TNetTests.Repeated(const Piece: string; Times: Int): string;
var
  Index: Int;
begin
  Result := '';
  for Index := 1 to Times do
    Result := Result + Piece;
end;

procedure TNetTests.AllTold(Validator: TValidator; const Expected, Texts: string);
var
  List: TList<String>;
  Index: Int;
begin
  List := ValidatorSplit(Texts, 32);
  for Index := 0 to List.Count - 1 do
    if Expected = 'ok' then
      AssertEquals(List[Index], 'ok ' + List[Index], Told(Validator, List[Index]))
    else
      AssertEquals(List[Index], Expected, Told(Validator, List[Index]));
end;

procedure TNetTests.TestInet4;
begin
  AllTold(Inet4Validator(), 'ok', '0.0.0.0 192.0.2.1 255.255.255.255 10.0.0.1 127.0.0.1');
  AllTold(Inet4Validator(), FaultFormat, '256.0.0.1 1.2.3 1.2.3.4.5 1.2.3. .1.2.3 1..2.3 01.2.3.4 1.2.3.04 '
    + '1.2.3.a 1.2.3.-4 1,2,3,4 1.2.3.4/24 ::1 1234.1.1.1');
  AssertEquals('ok 192.0.2.1', Told(Inet4Validator(), '  192.0.2.1 '));
  AssertEquals(FaultEmpty, Told(Inet4Validator(), ' '));
  AssertEquals('ipv4', Inet4Validator().Name);
end;

procedure TNetTests.TestInet6;
begin
  AllTold(Inet6Validator(), 'ok', ':: ::1 1:: 2001:db8::1 2001:0db8:85a3:0000:0000:8a2e:0370:7334 1:2:3:4:5:6:7:8 '
    + '1:2:3:4:5:6:7:: ::2:3:4:5:6:7:8 fe80::1 ::ffff:192.0.2.1 64:ff9b::192.0.2.33 1:2:3:4:5:6:192.0.2.1 '
    + '1::8 1:2::7:8');
  AllTold(Inet6Validator(), FaultFormat, ': ::: :1 1: 1:2:3:4:5:6:7 1:2:3:4:5:6:7:8:9 1::2::3 12345::1 g::1 '
    + '1:2:3:4:5:6:7:192.0.2.1 ::1%eth0 2001:db8::/32 1:2:3:4:5:6:7:8:: ::1:2:3:4:5:6:7:8 1.2.3.4 '
    + '::192.0.2.256 :1::2 1::2: 1:::2 192.0.2.1::1 1:2:3:4:192.0.2.1:5:6 ::-1');
  AssertEquals('small letters in the value', 'ok 2001:db8::ab', Told(Inet6Validator(), ' 2001:DB8::aB '));
  AssertEquals('ipv6', Inet6Validator().Name);
end;

procedure TNetTests.TestEitherAddress;
begin
  AssertEquals('ok 192.0.2.1', Told(InetAddressValidator(), '192.0.2.1'));
  AssertEquals('ok ::1', Told(InetAddressValidator(), '::1'));
  AssertEquals(FaultFormat, Told(InetAddressValidator(), 'example.com'));
  AssertEquals(FaultFormat, Told(Inet4Validator(), '::1'));
  AssertEquals(FaultFormat, Told(Inet6Validator(), '192.0.2.1'));
  AssertEquals('ip', InetAddressValidator().Name);
end;

procedure TNetTests.TestUtf8;
var
  Points: TList<Int>;
begin
  Points := TList<Int>.Create();
  AssertTrue(Utf8ToCodePoints('aü例' + Chr(240) + Chr(159) + Chr(152) + Chr(128), Points));
  AssertEquals(4, Points.Count);
  AssertEquals(97, Points[0]);
  AssertEquals(252, Points[1]);
  AssertEquals(20363, Points[2]);
  AssertEquals(128512, Points[3]);
  AssertEquals('ü', CodePointToUtf8(252));
  AssertEquals('例', CodePointToUtf8(20363));
  AssertEquals(Chr(240) + Chr(159) + Chr(152) + Chr(128), CodePointToUtf8(128512));
  { a byte alone, a sequence cut short, a longer form of a short character, half of a pair }
  AssertFalse(Utf8ToCodePoints('a' + Chr(252) + 'b', TList<Int>.Create()));
  AssertFalse(Utf8ToCodePoints('a' + Chr(195), TList<Int>.Create()));
  AssertFalse(Utf8ToCodePoints(Chr(192) + Chr(175), TList<Int>.Create()));
  AssertFalse(Utf8ToCodePoints(Chr(224) + Chr(128) + Chr(175), TList<Int>.Create()));
  AssertFalse(Utf8ToCodePoints(Chr(237) + Chr(160) + Chr(128), TList<Int>.Create()));
  AssertFalse(Utf8ToCodePoints(Chr(244) + Chr(144) + Chr(128) + Chr(128), TList<Int>.Create()));
  AssertEquals(252, LowerCodePoint(220));
  AssertEquals(215, LowerCodePoint(215));
  AssertEquals(269, LowerCodePoint(268));
  AssertEquals(322, LowerCodePoint(321));
  AssertEquals(255, LowerCodePoint(376));
  AssertEquals(969, LowerCodePoint(937));
  AssertEquals(1103, LowerCodePoint(1071));
  AssertEquals(1104, LowerCodePoint(1024));
  AssertEquals(20363, LowerCodePoint(20363));
end;

procedure TNetTests.TestPunycode;
var
  Words, Codes: TList<String>;
  Index: Int;
  Encoded, Decoded: string;
begin
  Words := ValidatorSplit('münchen bücher 例え españa россия ελλάδα', 32);
  Codes := ValidatorSplit('mnchen-3ya bcher-kva r8jz45g espaa-rta h1alffa9f hxakic4aa', 32);
  for Index := 0 to Words.Count - 1 do
  begin
    AssertTrue(Words[Index], PunycodeEncode(Words[Index], Encoded));
    AssertEquals(Words[Index], Codes[Index], Encoded);
    AssertTrue(Codes[Index], PunycodeDecode(Codes[Index], Decoded));
    AssertEquals(Codes[Index], Words[Index], Decoded);
  end;
  { nothing but ASCII: the text and a dash }
  AssertTrue(PunycodeEncode('abc', Encoded));
  AssertEquals('abc-', Encoded);
  AssertFalse('not UTF-8', PunycodeEncode('a' + Chr(255), Encoded));
  AssertFalse('a sign that is no digit', PunycodeDecode('mnchen-3y!', Decoded));
  AssertFalse('cut short', PunycodeDecode('mnchen-3', Decoded));
  { capitals lowered before encoding, also outside ASCII }
  AssertTrue(LabelToAscii('MÜNCHEN', Encoded));
  AssertEquals('xn--mnchen-3ya', Encoded);
  AssertTrue(LabelToAscii('Čeština', Encoded));
  AssertEquals('xn--etina-gya30d', Encoded);
  AssertTrue(LabelToAscii('ŁÓDŹ', Encoded));
  AssertEquals('xn--d-uga0v4h', Encoded);
  AssertTrue(LabelToAscii('Example', Encoded));
  AssertEquals('example', Encoded);
  AssertFalse(LabelToAscii('ex' + Chr(200), Encoded));
end;

procedure TNetTests.TestTheListOfTlds;
begin
  AssertTrue('a list of a sensible size', TldListCount > 1000);
  AssertTrue(Pos('Version', TldListVersion) >= 0);
  AssertTrue(IsListedTld('it'));
  AssertTrue(IsListedTld('com'));
  AssertTrue(IsListedTld('museum'));
  AssertTrue(IsListedTld('aaa'));
  AssertTrue(IsListedTld('xn--p1ai'));
  AssertFalse(IsListedTld('IT'));
  AssertFalse(IsListedTld('invalidtld'));
  AssertFalse(IsListedTld(''));
  AssertFalse(IsListedTld('it com'));
  AssertFalse(IsListedTld('i'));
  AssertTrue(DomainValidator().IsValidTld('it'));
  AssertTrue(DomainValidator().IsValidTld('.COM'));
  AssertTrue(DomainValidator().IsValidTld('рф'));
  AssertFalse(DomainValidator().IsValidTld('invalidtld'));
  AssertFalse(DomainValidator().IsValidTld(''));
end;

procedure TNetTests.TestDomains;
begin
  AllTold(DomainValidator(), 'ok', 'example.com a.b.c.d.it xn--mnchen-3ya.de 3com.com a-b.co.uk x.museum');
  AssertEquals('ok example.com', Told(DomainValidator(), ' EXAMPLE.Com '));
  AllTold(DomainValidator(), FaultFormat, 'example -a.com a-.com a..com .com example.com. a_b.com a,b.com '
    + 'exa$mple.com a.b- com. .');
  AssertEquals(FaultFormat, Told(DomainValidator(), 'exa mple.com'));
  AllTold(DomainValidator(), FaultTld, 'example.invalidtld example.c example.123 192.0.2.1');
  AssertEquals(FaultEmpty, Told(DomainValidator(), '  '));
  AssertEquals('ok ' + Repeated('a', 63) + '.com', Told(DomainValidator(), Repeated('a', 63) + '.com'));
  AssertEquals(FaultLength, Told(DomainValidator(), Repeated('a', 64) + '.com'));
  { 253 characters at most: three labels of 63, one of 57, and "com" }
  AssertEquals('ok', Copy(Told(DomainValidator(), Repeated(Repeated('a', 63) + '.', 3) + Repeated('b', 57) + '.com'), 0, 2));
  AssertEquals(FaultLength, Told(DomainValidator(), Repeated(Repeated('a', 63) + '.', 3) + Repeated('b', 58) + '.com'));
  AssertEquals('domain', DomainValidator().Name);
end;

procedure TNetTests.TestDomainsWithOtherLetters;
begin
  AssertEquals('ok xn--mnchen-3ya.de', Told(DomainValidator(), 'münchen.de'));
  AssertEquals('ok xn--mnchen-3ya.de', Told(DomainValidator(), 'MÜNCHEN.DE'));
  AssertEquals('ok xn--e1afmkfd.xn--p1ai', Told(DomainValidator(), 'пример.рф'));
  AssertEquals('ok www.xn--bcher-kva.example.org', Told(DomainValidator(), 'www.bücher.example.org'));
  AssertEquals('not UTF-8', FaultFormat, Told(DomainValidator(), 'm' + Chr(252) + 'nchen.de'));
  { a label that grows past 63 characters once encoded }
  AssertEquals(FaultLength, Told(DomainValidator(), Repeated('ü', 60) + '.de'));
end;

procedure TNetTests.TestLocalAndUnknownDomains;
var
  Open: TDomainValidator;
begin
  AllTold(LocalDomainValidator(), 'ok', 'localhost intranet server.lan example.com db-1.internal');
  AllTold(LocalDomainValidator(), FaultFormat, '-server server- a..b .lan');
  Open := TDomainValidator.Create(False, True);
  AssertEquals('ok example.newthing', Told(Open, 'example.newthing'));
  AssertEquals('ok example.com', Told(Open, 'example.com'));
  AssertEquals('digits are not a top-level domain', FaultTld, Told(Open, 'example.123'));
  AssertEquals(FaultTld, Told(Open, 'example.x'));
  AssertEquals(FaultFormat, Told(Open, 'example'));
  AssertTrue(Open.AllowUnknownTld);
  AssertFalse(Open.AllowLocal);
end;

procedure TNetTests.TestEmail;
begin
  AllTold(EmailValidator(), 'ok', 'name@example.com a@b.it first.last@example.co.uk user+tag@example.org '
    + 'o''brien@example.ie x_y-z@example.com 123@example.com a!#$%&*/=?^{|}~b@example.com');
  AssertEquals('the name as written, the domain lowered', 'ok Name.Surname@example.com',
    Told(EmailValidator(), ' Name.Surname@EXAMPLE.Com '));
  AssertEquals('ok x@xn--mnchen-3ya.de', Told(EmailValidator(), 'x@münchen.de'));
  AllTold(EmailValidator(), FaultFormat, 'name name.example.com a@b@c.com');
  AssertEquals(FaultFormat, Told(EmailValidator(), 'a b@c.com'));
  AssertEquals(FaultFormat, Told(EmailValidator(), '"john smith"@example.com'));
  AllTold(EmailValidator(), FaultLocalPart, '.a@b.com a.@b.com a..b@b.com @b.com "john"@example.com '
    + 'a(b)@example.com a,b@example.com a<b>@example.com a;b@example.com a:b@example.com a[b]@example.com '
    + 'ü@example.com a\b@example.com');
  AllTold(EmailValidator(), FaultHost, 'a@ a@b a@-b.com a@b..com a@[192.0.2.1] a@b_c.com a@example.com.');
  AllTold(EmailValidator(), FaultTld, 'a@b.invalidtld a@192.0.2.1 a@example.c');
  AssertEquals(FaultEmpty, Told(EmailValidator(), ''));
  AssertEquals('ok root@localhost', Told(LocalEmailValidator(), 'root@localhost'));
  AssertEquals(FaultHost, Told(EmailValidator(), 'root@localhost'));
  AssertTrue(EmailValidator().IsValidLocalPart('a.b'));
  AssertFalse(EmailValidator().IsValidLocalPart(''));
  AssertEquals('email', EmailValidator().Name);
end;

procedure TNetTests.TestEmailLengths;
var
  Host: string;
begin
  AssertEquals('ok', Copy(Told(EmailValidator(), Repeated('a', 64) + '@example.com'), 0, 2));
  AssertEquals(FaultLocalPart, Told(EmailValidator(), Repeated('a', 65) + '@example.com'));
  { 64 and 1 and 189 make 254; one more is too many, though the domain alone would do }
  Host := Repeated(Repeated('b', 61) + '.', 3) + 'com';
  AssertEquals(189, Length(Host));
  AssertEquals('ok', Copy(Told(EmailValidator(), Repeated('a', 64) + '@' + Host), 0, 2));
  AssertEquals(FaultLength, Told(EmailValidator(), Repeated('a', 64) + '@b' + Host));
  AssertEquals('ok b' + Host, Told(DomainValidator(), 'b' + Host));
end;

procedure TNetTests.TestUrls;
begin
  AllTold(UrlValidator(), 'ok', 'https://example.com http://example.com/ https://example.com/a/b.html '
    + 'https://example.com:8443/a%20b https://example.com?x=1&y=2 https://example.com#top '
    + 'https://example.com/a?b=c#d http://192.0.2.1/ http://192.0.2.1:8080 https://example.com/~user/(1)/a;b=c '
    + 'https://example.com/a//b https://example.com/?q=a+b&r=%C3%BC https://example.com:65535 https://example.com:1');
  AssertEquals('ok http://example.com/Path?Q=1#Frag', Told(UrlValidator(), ' HTTP://Example.COM/Path?Q=1#Frag '));
  AssertEquals('ok http://[2001:db8::1]:8080/x', Told(UrlValidator(), 'http://[2001:DB8::1]:8080/x'));
  AssertEquals('ok https://[::1]', Told(UrlValidator(), 'https://[::1]'));
  AssertEquals('ok https://xn--mnchen-3ya.de/straße?q=ü', Told(UrlValidator(), 'https://münchen.de/straße?q=ü'));
  AssertEquals('url', UrlValidator().Name);
end;

procedure TNetTests.TestUrlsRefused;
begin
  AllTold(UrlValidator(), FaultScheme, 'example.com ftp://example.com javascript:alert(1) ://example.com '
    + 'mailto:name@example.com //example.com 1http://example.com ht_tp://example.com data:text/plain,hello '
    + 'file:///etc/passwd');
  AllTold(UrlValidator(), FaultHost, 'https:// https:///path https://user@example.com/ '
    + 'https://user:secret@example.com/ https://[::1 https://[::1]x https://[1.2.3.4] https://-a.com '
    + 'https://a..com/ http://localhost/ https://example.com./ https://?x=1');
  AssertEquals(FaultHost, Told(UrlValidator(), 'https://exa mple.com/'));
  AllTold(UrlValidator(), FaultPort, 'https://example.com:0/ https://example.com:65536/ https://example.com:/ '
    + 'https://example.com:80a/ https://example.com:-1/ https://example.com:123456/ https://[::1]:/ '
    + 'https://example.com:8080:9090/');
  AllTold(UrlValidator(), FaultTld, 'https://example.invalidtld/ http://256.1.1.1/');
  AllTold(UrlValidator(), FaultFormat, 'https://example.com/a%2 https://example.com/a%zz https://example.com/% '
    + 'https://example.com/<script> https://example.com/a"b https://example.com/a\b https://example.com/{x} '
    + 'https://example.com/a|b https://example.com/a^b');
  AssertEquals(FaultFormat, Told(UrlValidator(), 'https://example.com/a b'));
  AssertEquals(FaultFormat, Told(UrlValidator(), 'https://example.com/a' + Chr(9) + 'b'));
  AssertEquals(FaultFormat, Told(UrlValidator(), 'https://example.com/a' + Chr(127)));
  AssertEquals(FaultEmpty, Told(UrlValidator(), ''));
  AssertEquals('ok', Copy(Told(UrlValidator(), 'https://example.com/' + Repeated('a', 2063)), 0, 2));
  AssertEquals(FaultLength, Told(UrlValidator(), 'https://example.com/' + Repeated('a', 2064)));
end;

procedure TNetTests.TestOtherSchemesAndLocalHosts;
var
  Files: TUrlValidator;
begin
  AllTold(LocalUrlValidator(), 'ok', 'http://localhost/ http://localhost:8080/admin http://server.lan/x '
    + 'https://example.com/');
  AssertEquals(FaultScheme, Told(LocalUrlValidator(), 'ftp://localhost/'));
  Files := TUrlValidator.Create('ftp sftp', nil);
  AssertEquals('ok ftp://example.com/file.txt', Told(Files, 'FTP://example.com/file.txt'));
  AssertEquals('ok sftp://example.com:22/x', Told(Files, 'sftp://example.com:22/x'));
  AssertEquals(FaultScheme, Told(Files, 'https://example.com/'));
  AssertEquals('ftp sftp', Files.Schemes);
end;

type
  TNetWorker = class(TThread)
  public
    Wrong: Int;
    procedure Execute; override;
  end;

procedure TNetWorker.Execute;
var
  Turn: Int;
  Value: string;
begin
  Wrong := 0;
  for Turn := 1 to 2000 do
  begin
    if (EmailValidator().Validate('Name@MÜNCHEN.de', Value) <> FaultNone) or (Value <> 'Name@xn--mnchen-3ya.de') then
      Wrong := Wrong + 1;
    if (UrlValidator().Validate('HTTPS://Example.com:8443/a?b#c', Value) <> FaultNone)
      or (Value <> 'https://example.com:8443/a?b#c') then
      Wrong := Wrong + 1;
    if EmailValidator().Check('a@b.invalidtld') <> FaultTld then
      Wrong := Wrong + 1;
    if not Inet6Validator().IsValid('2001:db8::1') then
      Wrong := Wrong + 1;
  end;
end;

procedure TNetTests.TestSharedBetweenThreads;
var
  Workers: TList<TNetWorker>;
  Index, Wrong: Int;
begin
  Workers := TList<TNetWorker>.Create();
  for Index := 1 to 8 do
    Workers.Add(TNetWorker.Create(False));
  Wrong := 0;
  for Index := 0 to Workers.Count - 1 do
  begin
    Workers[Index].WaitFor();
    Wrong := Wrong + Workers[Index].Wrong;
  end;
  AssertEquals(0, Wrong);
end;

initialization
  RegisterTest(TNetTests);

end.
