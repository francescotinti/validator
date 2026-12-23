(* Check digits. The right codes come from the standards and from public examples; each list was
   checked with a second implementation before being written here. *)
unit validator.checkdigit.tests;

interface

uses
  blaise.testing, SysUtils, Classes, Generics.Collections, validator.checkdigit;

type
  TCheckDigitTests = class(TTestCase)
  private
    function Words(const Text: string): TList<String>;
    { every code of the list: right as it is, wrong with another last character, and its last
      character is the one Calculate gives for the rest }
    procedure CheckAll(Routine: TCheckDigit; const Name, Codes: string);
    procedure CheckWrong(Routine: TCheckDigit; const Name, Codes: string);
  published
    procedure TestLuhn;
    procedure TestEan13;
    procedure TestIsbn10;
    procedure TestIsbn;
    procedure TestIssn;
    procedure TestAba;
    procedure TestCusip;
    procedure TestSedol;
    procedure TestIsin;
    procedure TestIban;
    procedure TestVerhoeff;
    procedure TestTheBaseRefuses;
    procedure TestSharedBetweenThreads;
  end;

implementation

function Verdict(Accepted: Boolean): string;
begin
  if Accepted then
    Result := 'valid'
  else
    Result := 'refused';
end;

function TCheckDigitTests.Words(const Text: string): TList<String>;
var
  Index, Start: Int;
  Padded: string;
begin
  Result := TList<String>.Create();
  Padded := Text + ' ';
  Start := 0;
  for Index := 0 to Length(Padded) - 1 do
    if Padded[Index] = 32 then
    begin
      if Index > Start then
        Result.Add(Copy(Padded, Start, Index - Start));
      Start := Index + 1;
    end;
end;

procedure TCheckDigitTests.CheckAll(Routine: TCheckDigit; const Name, Codes: string);
var
  List: TList<String>;
  Index: Int;
  Code, Body, Last, Other, Digit: string;
begin
  List := Words(Codes);
  AssertTrue(Name + ': codes to try', List.Count > 0);
  for Index := 0 to List.Count - 1 do
  begin
    Code := List[Index];
    Body := Copy(Code, 0, Length(Code) - 1);
    Last := Copy(Code, Length(Code) - 1, 1);
    AssertEquals(Name + ' ' + Code, 'valid', Verdict(Routine.IsValid(Code)));
    if Last = '5' then
      Other := '6'
    else
      Other := '5';
    AssertEquals(Name + ' ' + Body + Other, 'refused', Verdict(Routine.IsValid(Body + Other)));
    AssertTrue(Name + ' computes for ' + Body, Routine.Calculate(Body, Digit));
    AssertEquals(Name + ' check digit of ' + Body, Last, Digit);
  end;
end;

procedure TCheckDigitTests.CheckWrong(Routine: TCheckDigit; const Name, Codes: string);
var
  List: TList<String>;
  Index: Int;
  Digit: string;
begin
  List := Words(Codes);
  for Index := 0 to List.Count - 1 do
    AssertEquals(Name + ' ' + List[Index], 'refused', Verdict(Routine.IsValid(List[Index])));
  AssertFalse(Name + ': empty', Routine.IsValid(''));
  AssertFalse(Name + ': nothing to compute from', Routine.Calculate('', Digit));
  AssertEquals(Name + ': no digit for nothing', '', Digit);
end;

procedure TCheckDigitTests.TestLuhn;
var
  Digit: string;
begin
  CheckAll(LuhnCheckDigit(), 'Luhn',
    '4417123456789113 4222222222222 378282246310005 5105105105105100 6011000990139424 79927398713');
  CheckWrong(LuhnCheckDigit(), 'Luhn', '4417123456789112 441712345678911X 4417-1234-5678-9113 0000000000000000 0');
  AssertFalse('a letter in the body', LuhnCheckDigit().Calculate('44171234A678911', Digit));
end;

procedure TCheckDigitTests.TestEan13;
begin
  CheckAll(Ean13CheckDigit(), 'EAN',
    '9780072129519 9780764558313 4025515373438 0095673400332 73513537 036000291452');
  CheckWrong(Ean13CheckDigit(), 'EAN', '9780072129510 978007212951X 0000000000000');
end;

procedure TCheckDigitTests.TestIsbn10;
var
  Digit: string;
begin
  CheckAll(Isbn10CheckDigit(), 'ISBN-10', '1930110995 020163385X 1932394354 1590596277 0306406152');
  { X only in the last place, and only as a capital }
  CheckWrong(Isbn10CheckDigit(), 'ISBN-10', '193011099X 02016X3850 020163385x 0000000000');
  AssertTrue(Isbn10CheckDigit().Calculate('020163385', Digit));
  AssertEquals('X', Digit);
end;

procedure TCheckDigitTests.TestIsbn;
var
  Digit: string;
begin
  AssertTrue('ten', IsbnCheckDigit().IsValid('020163385X'));
  AssertTrue('thirteen', IsbnCheckDigit().IsValid('9780072129519'));
  AssertFalse('ten, wrong', IsbnCheckDigit().IsValid('0201633851'));
  AssertFalse('thirteen, wrong', IsbnCheckDigit().IsValid('9780072129518'));
  { a right EAN of another length is not an ISBN }
  AssertFalse('eight', IsbnCheckDigit().IsValid('73513537'));
  AssertFalse('empty', IsbnCheckDigit().IsValid(''));
  AssertTrue(IsbnCheckDigit().Calculate('020163385', Digit));
  AssertEquals('X', Digit);
  AssertTrue(IsbnCheckDigit().Calculate('978007212951', Digit));
  AssertEquals('9', Digit);
  AssertFalse('eleven characters', IsbnCheckDigit().Calculate('97800721295', Digit));
end;

procedure TCheckDigitTests.TestIssn;
begin
  CheckAll(IssnCheckDigit(), 'ISSN',
    '03178471 1050124X 15626865 10637710 17487188 02642875 17500095 11881534 19111479 19111460 00016772 1365201X');
  CheckWrong(IssnCheckDigit(), 'ISSN', '03178472 1050-124X X0501241 00000000');
end;

procedure TCheckDigitTests.TestAba;
begin
  CheckAll(AbaCheckDigit(), 'ABA', '123456780 123123123 011000015 111000038 231381116 121181976');
  CheckWrong(AbaCheckDigit(), 'ABA', '123456789 12345678A 000000000');
end;

procedure TCheckDigitTests.TestCusip;
begin
  CheckAll(CusipCheckDigit(), 'CUSIP',
    '037833100 931142103 837649128 392690QT3 594918104 86770G101 Y8295N109 G8572F100');
  { the check digit is a digit; a sign is not a letter }
  CheckWrong(CusipCheckDigit(), 'CUSIP', '0378331009 03783310A 0378-3100');
  AssertTrue('letters of either case', CusipCheckDigit().IsValid('392690qt3'));
end;

procedure TCheckDigitTests.TestSedol;
var
  Digit: string;
begin
  CheckAll(SedolCheckDigit(), 'SEDOL', '0263494 0870612 B06LQ97 3437575 B07LF55 B0WNLY7 B0YBKJ7 4155586');
  CheckWrong(SedolCheckDigit(), 'SEDOL', '0263497 026349A 02634940 B06-Q97');
  AssertFalse('seven characters already', SedolCheckDigit().Calculate('0263494', Digit));
end;

procedure TCheckDigitTests.TestIsin;
begin
  CheckAll(IsinCheckDigit(), 'ISIN',
    'US0378331005 BMG8571G1096 AU0000XVGZA3 GB0002634946 FR0004026250 DK0009763344 GB00B03MLX29 '
    + 'US7562071065 US56845T3059 LU0327357389 US032511BN64 INE112A01023 EZ0000000003 XS0000000009');
  CheckWrong(IsinCheckDigit(), 'ISIN', 'US037833100O US0378331004 US03783 3100 US0378331005!');
end;

procedure TCheckDigitTests.TestIban;
var
  List: TList<String>;
  Index: Int;
  Code, Digit: string;
begin
  List := Words('AD1200012030200359100100 AT611904300234573201 BE68539007547034 GB29NWBK60161331926819 '
    + 'IT60X0542811101000000123456 DE89370400440532013000 FR1420041010050500013M02606 NL91ABNA0417164300 '
    + 'ES9121000418450200051332 CH9300762011623852957 SM86U0322509800000000270100 MT84MALT011000012345MTLCAST001S');
  for Index := 0 to List.Count - 1 do
  begin
    Code := List[Index];
    AssertEquals(Code, 'valid', Verdict(IbanCheckDigit().IsValid(Code)));
    { the two check digits, whatever stands in their place }
    AssertTrue(IbanCheckDigit().Calculate(Copy(Code, 0, 2) + '00' + Copy(Code, 4, Length(Code) - 4), Digit));
    AssertEquals('check digits of ' + Code, Copy(Code, 2, 2), Digit);
    AssertTrue(IbanCheckDigit().Calculate(Code, Digit));
    AssertEquals('again, from the whole code ' + Code, Copy(Code, 2, 2), Digit);
    { two neighbours swapped }
    AssertEquals('swapped ' + Code, 'refused', Verdict(IbanCheckDigit().IsValid(
      Copy(Code, 0, 6) + Copy(Code, 7, 1) + Copy(Code, 6, 1) + Copy(Code, 8, Length(Code) - 8))
      and (Copy(Code, 6, 1) <> Copy(Code, 7, 1))));
  end;
  { 00, 01 and 99 give the right remainder for some codes and are never right }
  CheckWrong(IbanCheckDigit(), 'IBAN', 'GB29NWBK60161331926818 GB29 NWBK 6016 1331 9268 19 GB29-NWBK60161331926819 AT61 X');
  AssertFalse('a two-digit check that can never be', IbanCheckDigit().IsValid('GB00NWBK60161331926819'));
  AssertFalse('too short to compute', IbanCheckDigit().Calculate('GB29', Digit));
end;

procedure TCheckDigitTests.TestVerhoeff;
begin
  CheckAll(VerhoeffCheckDigit(), 'Verhoeff', '15 1428570 12345678902 2363');
  CheckWrong(VerhoeffCheckDigit(), 'Verhoeff', '1428571 14285A0 2336 21345678902');
end;

procedure TCheckDigitTests.TestTheBaseRefuses;
var
  Base: TCheckDigit;
  Digit: string;
begin
  { a routine that forgets to say how: nothing is right, rather than everything }
  Base := TCheckDigit.Create();
  AssertFalse(Base.IsValid('123'));
  AssertFalse(Base.Calculate('123', Digit));
  AssertEquals(10, CheckDigitValueOf(65));
  AssertEquals(35, CheckDigitValueOf(122));
  AssertEquals(-1, CheckDigitValueOf(45));
end;

type
  TCheckDigitWorker = class(TThread)
  public
    Wrong: Int;
    procedure Execute; override;
  end;

procedure TCheckDigitWorker.Execute;
var
  Round: Int;
  Digit: string;
begin
  Wrong := 0;
  for Round := 1 to 20000 do
  begin
    if not IbanCheckDigit().IsValid('IT60X0542811101000000123456') then
      Wrong := Wrong + 1;
    if IsinCheckDigit().IsValid('US0378331004') then
      Wrong := Wrong + 1;
    if not (LuhnCheckDigit().Calculate('441712345678911', Digit) and (Digit = '3')) then
      Wrong := Wrong + 1;
    if not VerhoeffCheckDigit().IsValid('12345678902') then
      Wrong := Wrong + 1;
  end;
end;

procedure TCheckDigitTests.TestSharedBetweenThreads;
var
  Workers: TList<TCheckDigitWorker>;
  Index, Wrong: Int;
begin
  { the shared instances keep nothing between two calls }
  Workers := TList<TCheckDigitWorker>.Create();
  for Index := 1 to 8 do
    Workers.Add(TCheckDigitWorker.Create(False));
  Wrong := 0;
  for Index := 0 to Workers.Count - 1 do
  begin
    Workers[Index].WaitFor();
    Wrong := Wrong + Workers[Index].Wrong;
  end;
  AssertEquals(0, Wrong);
end;

initialization
  RegisterTest(TCheckDigitTests);

end.
