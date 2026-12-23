(* Codes: the general validator, product numbers, ISBN, ISSN, ISIN, IBAN, payment cards. *)
unit validator.code.tests;

interface

uses
  blaise.testing, SysUtils, Classes, Generics.Collections, Text.Regex,
  validator.core, validator.checkdigit, validator.country, validator.code, validator.isbn, validator.isin,
  validator.iban, validator.creditcard;

type
  TCodeTests = class(TTestCase)
  private
    { "fault value" of a text, as one line }
    function Told(Validator: TValidator; const Text: string): string;
  published
    procedure TestTheHelpers;
    procedure TestTheBaseSupportsNothing;
    procedure TestACodeOfOurOwn;
    procedure TestAPatternThatCostsTooMuch;
    procedure TestProductNumbers;
    procedure TestIsbn;
    procedure TestIssn;
    procedure TestIsin;
    procedure TestCountries;
    procedure TestIban;
    procedure TestEveryCountryOfTheIbanTable;
    procedure TestCards;
    procedure TestCardBrandsChosen;
    procedure TestSharedBetweenThreads;
  end;

implementation

function TCodeTests.Told(Validator: TValidator; const Text: string): string;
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
  AssertEquals('Check says the same', Fault, Validator.Check(Text));
  AssertEquals('IsValid says the same', Fault = FaultNone, Validator.IsValid(Text));
end;

procedure TCodeTests.TestTheHelpers;
var
  Compact: string;
  Pieces: TList<String>;
begin
  AssertEquals('a b', ValidatorTrim('  a b' + Chr(9) + Chr(10)));
  AssertEquals('', ValidatorTrim('   '));
  AssertEquals('AB-12Z', ValidatorUpper('ab-12z'));
  AssertTrue(ValidatorIsDigits('0123456789'));
  AssertFalse(ValidatorIsDigits(''));
  AssertFalse(ValidatorIsDigits('12a'));
  AssertEquals(2720, ValidatorToInt('2720'));
  AssertEquals(-1, ValidatorToInt('27x0'));
  AssertEquals(-1, ValidatorToInt('1234567890'));
  AssertTrue(ValidatorWithoutSeparators('12 34-56', ' -', Compact));
  AssertEquals('123456', Compact);
  AssertFalse('two together', ValidatorWithoutSeparators('12  34', ' -', Compact));
  AssertEquals('', Compact);
  AssertFalse('at the start', ValidatorWithoutSeparators('-1234', ' -', Compact));
  AssertFalse('at the end', ValidatorWithoutSeparators('1234-', ' -', Compact));
  AssertFalse('nothing', ValidatorWithoutSeparators('', ' -', Compact));
  Pieces := ValidatorSplit('a,,b', 44);
  AssertEquals(3, Pieces.Count);
  AssertEquals('', Pieces[1]);
  AssertEquals(1, ValidatorSplit('', 44).Count);
  AssertTrue(ValidatorHasWord('one two three', 'two'));
  AssertFalse(ValidatorHasWord('one two three', 'tw'));
  AssertFalse(ValidatorHasWord('one two three', 'one two'));
  AssertFalse(ValidatorHasWord('one two three', ''));
end;

procedure TCodeTests.TestTheBaseSupportsNothing;
var
  Base: TValidator;
begin
  Base := TValidator.Create('nothing');
  AssertEquals('nothing', Base.Name);
  AssertEquals(FaultUnsupported, Told(Base, 'anything'));
end;

procedure TCodeTests.TestACodeOfOurOwn;
var
  Order, Plain, Short: TCodeValidator;
  Refused: Boolean;
begin
  { an order number: two letters, a dash, six digits of which the last is a Luhn digit }
  Order := TCodeValidator.Create('order', '([A-Z]{2})-(\d{6})', 8, 8, nil);
  AssertEquals('order', Order.Name);
  AssertEquals('ok AB123456', Told(Order, ' AB-123456 '));
  AssertEquals(FaultFormat, Told(Order, 'AB123456'));
  AssertEquals(FaultFormat, Told(Order, 'AB-123456 and more'));
  AssertEquals(FaultFormat, Told(Order, 'xAB-123456'));
  AssertEquals(FaultEmpty, Told(Order, '   '));
  { no groups: the code is the whole text; the check digit after the shape }
  Plain := TCodeValidator.Create('number', '\d+', 4, 6, LuhnCheckDigit());
  AssertEquals('ok 2030', Told(Plain, '2030'));
  AssertEquals(FaultCheckDigit, Told(Plain, '2031'));
  AssertEquals(FaultLength, Told(Plain, '203'));
  AssertEquals(FaultLength, Told(Plain, '2030203'));
  AssertEquals(FaultFormat, Told(Plain, '20a0'));
  { no pattern, no limit, no check digit: anything that is not empty }
  Short := TCodeValidator.Create('any', '', CodeAnyLength, CodeAnyLength, nil);
  AssertEquals('ok x y', Told(Short, ' x y '));
  Refused := False;
  try
    TCodeValidator.Create('broken', '(\d', 1, 2, nil);
  except
    on Problem: ERegexSyntaxError do
      Refused := True;
  end;
  AssertTrue('a pattern that is not one is told at once', Refused);
end;

procedure TCodeTests.TestAPatternThatCostsTooMuch;
var
  Greedy: TCodeValidator;
  Text: string;
  Index: Int;
begin
  { the classic pattern that makes a backtracking matcher count for years: refused, not waited for }
  Greedy := TCodeValidator.Create('greedy', '(x+x+)+y', CodeAnyLength, CodeAnyLength, nil);
  Text := '';
  for Index := 1 to 60 do
    Text := Text + 'x';
  AssertEquals(FaultFormat, Told(Greedy, Text));
  { and what a group caught is the code }
  AssertEquals('ok xx', Told(Greedy, 'xxy'));
end;

procedure TCodeTests.TestProductNumbers;
begin
  AssertEquals('ok 9780072129519', Told(Ean13Validator(), '9780072129519'));
  AssertEquals(FaultCheckDigit, Told(Ean13Validator(), '9780072129510'));
  AssertEquals(FaultLength, Told(Ean13Validator(), '73513537'));
  AssertEquals(FaultFormat, Told(Ean13Validator(), '978007212951X'));
  AssertEquals('ok 73513537', Told(Ean8Validator(), '73513537'));
  AssertEquals(FaultLength, Told(Ean8Validator(), '9780072129519'));
  AssertEquals('ok 036000291452', Told(UpcAValidator(), '036000291452'));
  AssertEquals(FaultCheckDigit, Told(UpcAValidator(), '036000291453'));
  AssertEquals('ean13', Ean13Validator().Name);
end;

procedure TCodeTests.TestIsbn;
var
  Kept: TIsbnValidator;
begin
  AssertEquals('ok 9780306406157', Told(IsbnValidator(), '0-306-40615-2'));
  AssertEquals('ok 9780306406157', Told(IsbnValidator(), ' 0 306 40615 2 '));
  AssertEquals('ok 9780306406157', Told(IsbnValidator(), '0306406152'));
  AssertEquals('ok 9780306406157', Told(IsbnValidator(), '978-0-306-40615-7'));
  AssertEquals('ok 9780201633856', Told(IsbnValidator(), '0-201-63385-x'));
  AssertEquals('ok 9791090146501', Told(IsbnValidator(), '9791090146501'));
  AssertEquals(FaultCheckDigit, Told(IsbnValidator(), '0-306-40615-3'));
  AssertEquals(FaultCheckDigit, Told(IsbnValidator(), '978-0-306-40615-8'));
  AssertEquals(FaultLength, Told(IsbnValidator(), '0-306-40615'));
  AssertEquals(FaultFormat, Told(IsbnValidator(), '0--306-40615-2'));
  AssertEquals(FaultFormat, Told(IsbnValidator(), '0-306-4O615-2'));
  AssertEquals('an X that is not the last', FaultFormat, Told(IsbnValidator(), '03064X6152'));
  AssertEquals('thirteen digits of something else', FaultFormat, Told(IsbnValidator(), '4025515373438'));
  AssertEquals(FaultEmpty, Told(IsbnValidator(), ''));
  AssertTrue(IsbnValidator().IsValidIsbn10('0-306-40615-2'));
  AssertFalse(IsbnValidator().IsValidIsbn13('0-306-40615-2'));
  AssertTrue(IsbnValidator().IsValidIsbn13('9780306406157'));
  AssertEquals('9780201633856', IsbnValidator().ConvertToIsbn13('020163385X'));
  AssertEquals('', IsbnValidator().ConvertToIsbn13('0201633851'));
  AssertEquals('', IsbnValidator().ConvertToIsbn13('9780306406157'));
  { ten characters kept as they are }
  Kept := TIsbnValidator.Create(False);
  AssertEquals('ok 020163385X', Told(Kept, '0-201-63385-X'));
  AssertEquals('ok 9780306406157', Told(Kept, '978-0-306-40615-7'));
  AssertEquals('isbn', Kept.Name);
end;

procedure TCodeTests.TestIssn;
begin
  AssertEquals('ok 03178471', Told(IssnValidator(), '0317-8471'));
  AssertEquals('ok 03178471', Told(IssnValidator(), '03178471'));
  AssertEquals('ok 1050124X', Told(IssnValidator(), 'issn 1050-124x'));
  AssertEquals(FaultCheckDigit, Told(IssnValidator(), '0317-8472'));
  AssertEquals(FaultLength, Told(IssnValidator(), '0317847'));
  AssertEquals('the dash in the wrong place', FaultFormat, Told(IssnValidator(), '031-78471'));
  AssertEquals(FaultFormat, Told(IssnValidator(), '0317 8471'));
  AssertEquals(FaultEmpty, Told(IssnValidator(), ' '));
  AssertEquals('9770317847001', IssnValidator().ConvertToEan13('0317-8471', '00'));
  AssertEquals('9771050124008', IssnValidator().ConvertToEan13('1050-124X', '00'));
  AssertEquals('', IssnValidator().ConvertToEan13('0317-8471', '0'));
  AssertEquals('', IssnValidator().ConvertToEan13('0317-8472', '00'));
  AssertEquals('03178471', IssnValidator().ExtractFromEan13('9770317847001'));
  AssertEquals('1050124X', IssnValidator().ExtractFromEan13('9771050124008'));
  AssertEquals('a book, not a periodical', '', IssnValidator().ExtractFromEan13('9780306406157'));
  AssertEquals('', IssnValidator().ExtractFromEan13('9770317847002'));
end;

procedure TCodeTests.TestIsin;
begin
  AssertEquals('ok US0378331005', Told(IsinValidator(), 'US0378331005'));
  AssertEquals('ok US0378331005', Told(IsinValidator(), ' us0378331005 '));
  AssertEquals(FaultCheckDigit, Told(IsinValidator(), 'US0378331004'));
  AssertEquals(FaultLength, Told(IsinValidator(), 'US037833100'));
  AssertEquals(FaultFormat, Told(IsinValidator(), 'U50378331005'));
  AssertEquals(FaultFormat, Told(IsinValidator(), 'US037833100A'));
  AssertEquals(FaultFormat, Told(IsinValidator(), 'US03783 31005'));
  AssertEquals(FaultEmpty, Told(IsinValidator(), ''));
  { a prefix that is no country: right for the digits, refused only when the country is asked for }
  AssertEquals('ok XS0000000009', Told(IsinCountryValidator(), 'XS0000000009'));
  AssertEquals('ok EZ0000000003', Told(IsinCountryValidator(), 'EZ0000000003'));
  AssertEquals('ok GB0002634946', Told(IsinCountryValidator(), 'GB0002634946'));
end;

procedure TCodeTests.TestCountries;
var
  Digit: string;
begin
  AssertTrue(IsCountryCode('IT'));
  AssertTrue(IsCountryCode('ZW'));
  AssertTrue(IsCountryCode('AD'));
  AssertFalse(IsCountryCode('it'));
  AssertFalse(IsCountryCode('ZZ'));
  AssertFalse(IsCountryCode('I'));
  AssertFalse(IsCountryCode('IT '));
  AssertFalse(IsCountryCode('T Z'));
  { a made-up country with the check digit it would have }
  AssertTrue(IsinCheckDigit().Calculate('ZZ000000000', Digit));
  AssertEquals('ok ZZ000000000' + Digit, Told(IsinValidator(), 'ZZ000000000' + Digit));
  AssertEquals(FaultCountry, Told(IsinCountryValidator(), 'ZZ000000000' + Digit));
end;

procedure TCodeTests.TestIban;
begin
  AssertEquals('ok IT60X0542811101000000123456', Told(IbanValidator(), 'IT60X0542811101000000123456'));
  AssertEquals('ok IT60X0542811101000000123456', Told(IbanValidator(), ' it60 x054 2811 1010 0000 0123 456 '));
  AssertEquals('ok GB29NWBK60161331926819', Told(IbanValidator(), 'GB29 NWBK 6016 1331 9268 19'));
  AssertEquals(FaultCheckDigit, Told(IbanValidator(), 'IT60X0542811101000000123457'));
  AssertEquals('two neighbours swapped', FaultCheckDigit, Told(IbanValidator(), 'IT60X0542811101000000124356'));
  AssertEquals(FaultLength, Told(IbanValidator(), 'IT60X054281110100000012345'));
  AssertEquals(FaultLength, Told(IbanValidator(), 'IT60X05428111010000001234567'));
  AssertEquals('a digit where Italy wants a letter', FaultFormat, Told(IbanValidator(), 'IT6010542811101000000123456'));
  AssertEquals('a letter where Italy wants a digit', FaultFormat, Told(IbanValidator(), 'IT60X05428111O1000000123456'));
  AssertEquals(FaultFormat, Told(IbanValidator(), 'IT60-X054-2811'));
  AssertEquals(FaultFormat, Told(IbanValidator(), 'IT60  X0542811101000000123456'));
  AssertEquals(FaultFormat, Told(IbanValidator(), '6060X0542811101000000123456'));
  AssertEquals(FaultFormat, Told(IbanValidator(), 'I'));
  AssertEquals('the United States have no IBAN', FaultCountry, Told(IbanValidator(), 'US60X0542811101000000123456'));
  AssertEquals(FaultEmpty, Told(IbanValidator(), ''));
  AssertEquals(27, IbanValidator().LengthOf('IT'));
  AssertEquals(27, IbanValidator().LengthOf('it'));
  AssertEquals(22, IbanValidator().LengthOf('DE'));
  AssertEquals(15, IbanValidator().LengthOf('NO'));
  AssertEquals(31, IbanValidator().LengthOf('MT'));
  AssertEquals(0, IbanValidator().LengthOf('US'));
  AssertEquals(0, IbanValidator().LengthOf('N1'));
  AssertEquals(0, IbanValidator().LengthOf('ITA'));
  AssertTrue(IbanValidator().HasCountry('SM'));
  AssertFalse(IbanValidator().HasCountry('US'));
  AssertEquals('IT60 X054 2811 1010 0000 0123 456', IbanValidator().Printed('it60x0542811101000000123456'));
  AssertEquals('BE68 5390 0754 7034', IbanValidator().Printed('BE68539007547034'));
  AssertEquals('', IbanValidator().Printed('BE68539007547035'));
end;

procedure TCodeTests.TestEveryCountryOfTheIbanTable;
var
  Examples: TList<String>;
  Index: Int;
  Code: string;
begin
  { one example from the registry for each of these countries: the length and the shape of the
    table agree with a number that exists }
  Examples := ValidatorSplit('AD1200012030200359100100 AT611904300234573201 BE68539007547034 '
    + 'GB29NWBK60161331926819 IT60X0542811101000000123456 DE89370400440532013000 FR1420041010050500013M02606 '
    + 'NL91ABNA0417164300 ES9121000418450200051332 CH9300762011623852957 SM86U0322509800000000270100 '
    + 'MT84MALT011000012345MTLCAST001S', 32);
  for Index := 0 to Examples.Count - 1 do
  begin
    Code := Examples[Index];
    AssertEquals('ok ' + Code, Told(IbanValidator(), Code));
    AssertEquals(Code, Length(Code), IbanValidator().LengthOf(Copy(Code, 0, 2)));
  end;
end;

procedure TCodeTests.TestCards;
var
  Numbers, Brands: TList<String>;
  Index: Int;
begin
  Numbers := ValidatorSplit('4111111111111111 4012888888881881 4222222222222 4000000000000000006 5555555555554444 '
    + '5105105105105100 2223003122003222 2221000000000009 2720999999999996 378282246310005 371449635398431 '
    + '6011111111111117 6011000990139424 6500000000000002 30569309025904 38520000023237 36700102000000 '
    + '3530111333300000 3566002020360505', 32);
  Brands := ValidatorSplit('visa visa visa visa mastercard mastercard mastercard mastercard mastercard amex amex '
    + 'discover discover discover diners diners diners jcb jcb', 32);
  AssertEquals(Numbers.Count, Brands.Count);
  for Index := 0 to Numbers.Count - 1 do
  begin
    AssertEquals('ok ' + Numbers[Index], Told(CreditCardValidator(), Numbers[Index]));
    AssertEquals(Numbers[Index], Brands[Index], CreditCardValidator().BrandOf(Numbers[Index]));
  end;
  AssertEquals('ok 4111111111111111', Told(CreditCardValidator(), ' 4111 1111 1111 1111 '));
  AssertEquals('ok 4111111111111111', Told(CreditCardValidator(), '4111-1111-1111-1111'));
  AssertEquals(FaultCheckDigit, Told(CreditCardValidator(), '4111111111111112'));
  AssertEquals(FaultFormat, Told(CreditCardValidator(), '4111 1111  1111 1111'));
  AssertEquals(FaultFormat, Told(CreditCardValidator(), '4111x11111111111'));
  AssertEquals(FaultLength, Told(CreditCardValidator(), '41111111111'));
  AssertEquals(FaultLength, Told(CreditCardValidator(), '41111111111111111111'));
  AssertEquals(FaultEmpty, Told(CreditCardValidator(), ''));
  { right for Luhn, of no brand: just past the Mastercard range, a Maestro }
  AssertEquals(FaultBrand, Told(CreditCardValidator(), '2721000000000004'));
  AssertEquals(FaultBrand, Told(CreditCardValidator(), '5019717010103742'));
  AssertEquals('', CreditCardValidator().BrandOf('2721000000000004'));
  AssertEquals('', CreditCardValidator().BrandOf('4111 1111'));
  { the right first digits with the length of another brand: a Visa of fifteen }
  AssertEquals('', CreditCardValidator().BrandOf('411111111111111'));
end;

procedure TCodeTests.TestCardBrandsChosen;
var
  Two, Any: TCreditCardValidator;
  Refused: Boolean;
begin
  Two := TCreditCardValidator.Create('visa mastercard');
  AssertEquals('ok 4111111111111111', Told(Two, '4111111111111111'));
  AssertEquals('ok 5555555555554444', Told(Two, '5555555555554444'));
  AssertEquals(FaultBrand, Told(Two, '378282246310005'));
  AssertEquals('', Two.BrandOf('378282246310005'));
  Any := TCreditCardValidator.Create(CardAnyBrand);
  AssertEquals('ok 5019717010103742', Told(Any, '5019717010103742'));
  AssertEquals(FaultCheckDigit, Told(Any, '5019717010103743'));
  AssertEquals('', Any.BrandOf('4111111111111111'));
  Refused := False;
  try
    TCreditCardValidator.Create('visa bancomat');
  except
    on Problem: Exception do
      Refused := Pos('bancomat', Problem.Message) >= 0;
  end;
  AssertTrue('a brand it does not know is told at once', Refused);
end;

type
  TCodeWorker = class(TThread)
  public
    Wrong: Int;
    procedure Execute; override;
  end;

procedure TCodeWorker.Execute;
var
  Turn: Int;
  Value: string;
begin
  Wrong := 0;
  for Turn := 1 to 3000 do
  begin
    if (IbanValidator().Validate('it60 x054 2811 1010 0000 0123 456', Value) <> FaultNone)
      or (Value <> 'IT60X0542811101000000123456') then
      Wrong := Wrong + 1;
    if (IsbnValidator().Validate('0-306-40615-2', Value) <> FaultNone) or (Value <> '9780306406157') then
      Wrong := Wrong + 1;
    if CreditCardValidator().BrandOf('5555555555554444') <> 'mastercard' then
      Wrong := Wrong + 1;
    { the one with a compiled pattern inside }
    if (Ean13Validator().Validate('9780072129519', Value) <> FaultNone) or (Ean13Validator().Check('97800721295x9') <> FaultFormat) then
      Wrong := Wrong + 1;
  end;
end;

procedure TCodeTests.TestSharedBetweenThreads;
var
  Workers: TList<TCodeWorker>;
  Index, Wrong: Int;
begin
  Workers := TList<TCodeWorker>.Create();
  for Index := 1 to 8 do
    Workers.Add(TCodeWorker.Create(False));
  Wrong := 0;
  for Index := 0 to Workers.Count - 1 do
  begin
    Workers[Index].WaitFor();
    Wrong := Wrong + Workers[Index].Wrong;
  end;
  AssertEquals(0, Wrong);
end;

initialization
  RegisterTest(TCodeTests);

end.
