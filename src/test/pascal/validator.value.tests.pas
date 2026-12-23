(* Values: numbers, dates and times, texts with a shape. *)
unit validator.value.tests;

interface

uses
  blaise.testing, SysUtils, Classes, Generics.Collections, Text.Regex, Numerics.Decimal,
  validator.core, validator.number, validator.date, validator.regex;

type
  TValueTests = class(TTestCase)
  private
    function Told(Validator: TValidator; const Text: string): string;
    procedure AllTold(Validator: TValidator; const Expected, Texts: string);
  published
    procedure TestStyles;
    procedure TestIntegers;
    procedure TestIntegerLimits;
    procedure TestThousands;
    procedure TestDecimals;
    procedure TestDecimalLimits;
    procedure TestPlainNumbers;
    procedure TestPercentAndCurrency;
    procedure TestTheDecimalOfBlaiseReadsTheValue;
    procedure TestDates;
    procedure TestDatesThatDoNotExist;
    procedure TestTimes;
    procedure TestDateLimits;
    procedure TestPatterns;
    procedure TestRegex;
    procedure TestRegexThatCostsTooMuch;
    procedure TestSharedBetweenThreads;
  end;

implementation

function TValueTests.Told(Validator: TValidator; const Text: string): string;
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

procedure TValueTests.AllTold(Validator: TValidator; const Expected, Texts: string);
var
  List: TList<String>;
  Index: Int;
begin
  { the texts are divided by a bar: some have spaces }
  List := ValidatorSplit(Texts, 124);
  for Index := 0 to List.Count - 1 do
    AssertEquals('[' + List[Index] + ']', Expected, Told(Validator, List[Index]));
end;

function Raises(const Decimals, Group: string): Boolean;
begin
  Result := False;
  try
    TNumberStyle.Create(Decimals, Group);
  except
    on Problem: Exception do
      Result := True;
  end;
end;

procedure TValueTests.TestStyles;
begin
  AssertEquals(',', ItalianNumbers().DecimalSeparators);
  AssertEquals('.', ItalianNumbers().GroupSeparator);
  AssertEquals('', PlainNumbers().GroupSeparator);
  AssertEquals(',.', EasyNumbers().DecimalSeparators);
  AssertTrue('the same on both sides', Raises(',', ','));
  AssertTrue('no decimal separator', Raises('', '.'));
  AssertTrue('a digit', Raises('1', ''));
  AssertTrue('the minus', Raises(',', '-'));
  AssertTrue('a space', Raises(',', ' '));
  AssertTrue('two characters for the thousands', Raises(',', '..'));
  AssertFalse(Raises(',', ''''));
end;

procedure TValueTests.TestIntegers;
var
  Whole: TIntegerValidator;
  Number: Int64;
begin
  Whole := NewIntegerValidator(ItalianNumbers());
  AssertEquals('integer', Whole.Name);
  AssertEquals('ok 0', Told(Whole, '0'));
  AssertEquals('ok 42', Told(Whole, ' 42 '));
  AssertEquals('ok -42', Told(Whole, '-42'));
  AssertEquals('ok 42', Told(Whole, '+42'));
  AssertEquals('ok 7', Told(Whole, '007'));
  AssertEquals('ok 0', Told(Whole, '-0'));
  AssertEquals('ok 0', Told(Whole, '000'));
  AssertEquals('ok 999999999999999999', Told(Whole, '999999999999999999'));
  AllTold(Whole, FaultFormat, 'abc|12a|1 2|--1|+-1|-|+|1-|12.|.|,|1,|,5|1e3|0x10|١٢');
  AllTold(Whole, FaultFraction, '12,5|0,0|-1,25');
  AssertEquals(FaultEmpty, Told(Whole, '  '));
  AssertEquals('', Whole.Parse('1.234', Number));
  AssertEquals(Int64(1234), Number);
  AssertEquals(FaultFormat, Whole.Parse('x', Number));
  AssertEquals(Int64(0), Number);
end;

procedure TValueTests.TestIntegerLimits;
var
  Age, Any: TIntegerValidator;
begin
  Age := TIntegerValidator.Create('age', PlainNumbers(), 0, 130);
  AssertEquals('ok 0', Told(Age, '0'));
  AssertEquals('ok 130', Told(Age, '130'));
  AssertEquals(FaultMin, Told(Age, '-1'));
  AssertEquals(FaultMax, Told(Age, '131'));
  AssertEquals(Int64(130), Age.Max);
  Any := NewIntegerValidator(PlainNumbers());
  { too large to be held at all }
  AssertEquals(FaultMax, Told(Any, '9999999999999999999'));
  AssertEquals(FaultMin, Told(Any, '-9999999999999999999'));
  AssertEquals(FaultMax, Told(Any, '123456789012345678901234567890'));
end;

procedure TValueTests.TestThousands;
var
  Italian, English, Plain, Swiss: TIntegerValidator;
begin
  Italian := NewIntegerValidator(ItalianNumbers());
  AllTold(Italian, 'ok 1234567', '1.234.567|1234567');
  AssertEquals('ok 1000', Told(Italian, '1.000'));
  AssertEquals('ok -12345', Told(Italian, '-12.345'));
  AllTold(Italian, FaultFormat, '12.34|1.2345|1234.567|.123|123.|1..234|1.234.56|1,234,567|0.1234.567');
  English := NewIntegerValidator(EnglishNumbers());
  AssertEquals('ok 1234567', Told(English, '1,234,567'));
  AssertEquals('what is a thousand in Italy is a decimal in England', FaultFraction, Told(English, '1.234'));
  Plain := NewIntegerValidator(PlainNumbers());
  AssertEquals(FaultFormat, Told(Plain, '1,234'));
  AssertEquals(FaultFraction, Told(Plain, '1.234'));
  Swiss := NewIntegerValidator(TNumberStyle.Create('.', ''''));
  AssertEquals('ok 1234567', Told(Swiss, '1''234''567'));
end;

procedure TValueTests.TestDecimals;
var
  Italian, Easy, Two: TDecimalValidator;
begin
  Italian := NewDecimalValidator(ItalianNumbers());
  AssertEquals('decimal', Italian.Name);
  AssertEquals('ok 1234.50', Told(Italian, '1.234,50'));
  AssertEquals('ok 0.10', Told(Italian, '0,10'));
  AssertEquals('ok -0.5', Told(Italian, '-0,5'));
  AssertEquals('ok 12', Told(Italian, '12'));
  AssertEquals('ok 0', Told(Italian, '-0'));
  AssertEquals('ok 0.00', Told(Italian, '-0,00'));
  AssertEquals('ok 7.25', Told(Italian, '007,25'));
  AssertEquals('as long as it is written', 'ok 123456789012345678901234567890.123456789012345678901234567890',
    Told(Italian, '123456789012345678901234567890,123456789012345678901234567890'));
  AllTold(Italian, FaultFormat, '12,|,5|1,2,3|1.234.5,0|1,234.5|12,3.4|abc|1,5e3|12,5,|12 ,5');
  Easy := NewDecimalValidator(EasyNumbers());
  AssertEquals('ok 12.5', Told(Easy, '12,5'));
  AssertEquals('ok 12.5', Told(Easy, '12.5'));
  AssertEquals('no thousands in this style', FaultFormat, Told(Easy, '1.234,5'));
  Two := TDecimalValidator.Create('price', ItalianNumbers(), 2, '', '', '');
  AssertEquals('ok 9.90', Told(Two, '9,90'));
  AssertEquals('ok 9.9', Told(Two, '9,9'));
  AssertEquals('ok 9', Told(Two, '9'));
  AssertEquals(FaultFraction, Told(Two, '9,901'));
  AssertEquals(2, Two.MaxFraction);
end;

procedure TValueTests.TestDecimalLimits;
var
  Share: TDecimalValidator;
  Refused: Boolean;
begin
  Share := TDecimalValidator.Create('share', ItalianNumbers(), NumberAnyFraction, '-10', '99.99', '');
  AssertEquals('ok -10', Told(Share, '-10'));
  AssertEquals('ok -10.00', Told(Share, '-10,00'));
  AssertEquals('ok 99.99', Told(Share, '99,99'));
  AssertEquals('ok 99.990', Told(Share, '99,990'));
  AssertEquals('ok 0', Told(Share, '0'));
  AssertEquals(FaultMin, Told(Share, '-10,01'));
  AssertEquals(FaultMin, Told(Share, '-100'));
  AssertEquals(FaultMax, Told(Share, '99,991'));
  AssertEquals(FaultMax, Told(Share, '100'));
  AssertEquals(FaultMax, Told(Share, '1.000'));
  AssertEquals('-10', Share.Min);
  Refused := False;
  try
    TDecimalValidator.Create('wrong', ItalianNumbers(), 2, '1,5', '', '');
  except
    on Problem: Exception do
      Refused := True;
  end;
  AssertTrue('a limit written with a comma', Refused);
end;

procedure TValueTests.TestPlainNumbers;
begin
  AssertTrue(IsPlainNumber('0'));
  AssertTrue(IsPlainNumber('-12'));
  AssertTrue(IsPlainNumber('3.50'));
  AssertFalse(IsPlainNumber(''));
  AssertFalse(IsPlainNumber('-'));
  AssertFalse(IsPlainNumber('3.'));
  AssertFalse(IsPlainNumber('.5'));
  AssertFalse(IsPlainNumber('3,5'));
  AssertFalse(IsPlainNumber('+3'));
  AssertFalse(IsPlainNumber('1.2.3'));
  AssertEquals(0, ComparePlainNumbers('1.50', '1.5'));
  AssertEquals(0, ComparePlainNumbers('0', '-0.00'));
  AssertEquals(0, ComparePlainNumbers('007', '7'));
  AssertEquals(-1, ComparePlainNumbers('1.49', '1.5'));
  AssertEquals(1, ComparePlainNumbers('1.51', '1.5'));
  AssertEquals(-1, ComparePlainNumbers('9', '10'));
  AssertEquals(1, ComparePlainNumbers('-9', '-10'));
  AssertEquals(-1, ComparePlainNumbers('-1', '1'));
  AssertEquals(1, ComparePlainNumbers('0.001', '0'));
  AssertEquals(-1, ComparePlainNumbers('-0.001', '0'));
  AssertEquals(1, ComparePlainNumbers('100000000000000000000000000001', '100000000000000000000000000000'));
  AssertEquals(-1, ComparePlainNumbers('0.1', '0.10000000000000000000000001'));
end;

procedure TValueTests.TestPercentAndCurrency;
var
  Percent, Euro: TDecimalValidator;
begin
  Percent := NewPercentValidator(ItalianNumbers());
  AssertEquals('percent', Percent.Name);
  AllTold(Percent, 'ok 12.5', '12,5%|12,5 %|12,5| 12,5% |%12,5');
  AllTold(Percent, FaultFormat, '12,5%%|%|12,5 percento|1 2%');
  Euro := NewCurrencyValidator(ItalianNumbers(), '€ EUR', 2);
  AssertEquals('currency', Euro.Name);
  AllTold(Euro, 'ok 1234.50', '1.234,50|€ 1.234,50|€1.234,50|1.234,50 €|1.234,50€|EUR 1.234,50|1.234,50 EUR');
  AssertEquals('ok -9.90', Told(Euro, '-9,90 €'));
  AssertEquals(FaultFraction, Told(Euro, '9,901 €'));
  AllTold(Euro, FaultFormat, '$ 9,90|€ € 9,90|€|9,90 euro|EUR');
end;

procedure TValueTests.TestTheDecimalOfBlaiseReadsTheValue;
var
  Fault, Value: string;
  Amount: TDecimal;
begin
  { the value is made for DecFromStr: three times 0.10 is 0.30, with no binary fraction in between }
  Fault := NewDecimalValidator(ItalianNumbers()).Validate('0,10', Value);
  AssertEquals('', Fault);
  Amount := DecFromStr(Value);
  AssertEquals('0.30', (Amount + Amount + Amount).ToPlainString());
  Fault := NewDecimalValidator(ItalianNumbers()).Validate('-1.234.567,89', Value);
  AssertEquals('-1234567.89', DecFromStr(Value).ToPlainString());
end;

procedure TValueTests.TestDates;
var
  Year, Month, Day, Hour, Minute, Second: Int;
begin
  AssertEquals('ok 2026-12-25', Told(IsoDateValidator(), '2026-12-25'));
  AssertEquals('ok 2026-12-25', Told(ItalianDateValidator(), '25/12/2026'));
  AssertEquals('ok 2026-03-05', Told(ItalianDateValidator(), ' 5/3/2026 '));
  AssertEquals('ok 2026-03-05', Told(ItalianDateValidator(), '05/03/2026'));
  AssertEquals('ok 0033-04-03', Told(ItalianDateValidator(), '3/4/0033'));
  AssertEquals('date', ItalianDateValidator().Name);
  AssertTrue(ItalianDateValidator().HasDate);
  AssertFalse(ItalianDateValidator().HasTime);
  AllTold(IsoDateValidator(), FaultFormat, '25/12/2026|2026-12-5|2026-1-25|26-12-25|2026-12-25T10:00|2026/12/25|20261225|2026-12-|abcd-12-25|2026-12-255');
  AllTold(ItalianDateValidator(), FaultFormat, '25-12-2026|25/12/26|25/12|25/12/2026/1|/12/2026|25//2026|125/12/2026|25/12/20266|25 / 12 / 2026|dieci/12/2026');
  AssertEquals(FaultEmpty, Told(IsoDateValidator(), ''));
  AssertEquals('', ItalianDateValidator().Parse('29/2/2028', Year, Month, Day, Hour, Minute, Second));
  AssertEquals(2028, Year);
  AssertEquals(2, Month);
  AssertEquals(29, Day);
  AssertEquals(0, Hour + Minute + Second);
end;

procedure TValueTests.TestDatesThatDoNotExist;
begin
  AllTold(ItalianDateValidator(), FaultInvalid, '31/2/2026|30/2/2028|29/2/2027|29/2/1900|31/4/2026|31/6/2026|31/9/2026|31/11/2026|0/1/2026|1/0/2026|1/13/2026|32/1/2026|1/1/0000|99/99/2026');
  AllTold(ItalianDateValidator(), 'ok 2028-02-29', '29/2/2028|29/02/2028');
  AssertEquals('ok 2000-02-29', Told(ItalianDateValidator(), '29/2/2000'));
  AssertEquals('ok 2026-12-31', Told(ItalianDateValidator(), '31/12/2026'));
  AssertTrue(IsLeapYear(2028));
  AssertTrue(IsLeapYear(2000));
  AssertFalse(IsLeapYear(1900));
  AssertFalse(IsLeapYear(2026));
  AssertEquals(29, DaysInMonth(2028, 2));
  AssertEquals(28, DaysInMonth(2026, 2));
  AssertEquals(30, DaysInMonth(2026, 11));
  AssertEquals(31, DaysInMonth(2026, 12));
  AssertEquals(0, DaysInMonth(2026, 13));
  AssertEquals(0, DaysInMonth(2026, 0));
end;

procedure TValueTests.TestTimes;
var
  Seconds: TDateValidator;
begin
  AssertEquals('ok 18:05:00', Told(TimeValidator(), '18:05'));
  AssertEquals('ok 08:05:00', Told(TimeValidator(), '8:05'));
  AssertEquals('ok 00:00:00', Told(TimeValidator(), '0:00'));
  AssertEquals('ok 23:59:00', Told(TimeValidator(), '23:59'));
  AllTold(TimeValidator(), FaultInvalid, '24:00|25:10|12:60|99:99');
  AllTold(TimeValidator(), FaultFormat, '18.05|18:5|18:05:00|18|:05|18:|6pm|18 :05');
  AssertEquals('time', TimeValidator().Name);
  AssertTrue(TimeValidator().HasTime);
  Seconds := TDateValidator.Create('time', 'HH:mm:ss', '', '');
  AssertEquals('ok 18:05:09', Told(Seconds, '18:05:09'));
  AssertEquals(FaultInvalid, Told(Seconds, '18:05:60'));
  AssertEquals(FaultFormat, Told(Seconds, '8:05:09'));
  AssertEquals('ok 2026-12-25T18:05:00', Told(IsoDateTimeValidator(), '2026-12-25T18:05'));
  AssertEquals('ok 2026-03-05T08:05:00', Told(ItalianDateTimeValidator(), '5/3/2026 8:05'));
  AssertEquals(FaultInvalid, Told(ItalianDateTimeValidator(), '31/2/2026 8:05'));
  AssertEquals(FaultInvalid, Told(ItalianDateTimeValidator(), '5/3/2026 24:05'));
  AssertEquals(FaultFormat, Told(ItalianDateTimeValidator(), '5/3/2026'));
  AssertEquals('datetime', ItalianDateTimeValidator().Name);
end;

procedure TValueTests.TestDateLimits;
var
  Year, Office, Stay: TDateValidator;
begin
  Year := TDateValidator.Create('date', 'd/M/yyyy', '2026-01-01', '2026-12-31');
  AssertEquals('ok 2026-01-01', Told(Year, '1/1/2026'));
  AssertEquals('ok 2026-12-31', Told(Year, '31/12/2026'));
  AssertEquals(FaultMin, Told(Year, '31/12/2025'));
  AssertEquals(FaultMax, Told(Year, '1/1/2027'));
  AssertEquals('one limit only', 'ok 9999-12-31', Told(TDateValidator.Create('date', 'd/M/yyyy', '2026-01-01', ''), '31/12/9999'));
  Office := TDateValidator.Create('time', 'H:mm', '09:00:00', '18:00:00');
  AssertEquals('ok 09:00:00', Told(Office, '9:00'));
  AssertEquals('ok 18:00:00', Told(Office, '18:00'));
  AssertEquals(FaultMin, Told(Office, '8:59'));
  AssertEquals(FaultMax, Told(Office, '18:01'));
  Stay := TDateValidator.Create('datetime', 'd/M/yyyy H:mm', '2026-12-25T12:00:00', '');
  AssertEquals(FaultMin, Told(Stay, '25/12/2026 11:59'));
  AssertEquals('ok 2026-12-25T12:00:00', Told(Stay, '25/12/2026 12:00'));
  AssertEquals('2026-01-01', Year.Min);
end;

function PatternRefused(const Pattern, Min: string): Boolean;
begin
  Result := False;
  try
    TDateValidator.Create('x', Pattern, Min, '');
  except
    on Problem: Exception do
      Result := True;
  end;
end;

procedure TValueTests.TestPatterns;
var
  Dotted, Compact: TDateValidator;
begin
  Dotted := TDateValidator.Create('date', 'dd.MM.yyyy', '', '');
  AssertEquals('ok 2026-12-25', Told(Dotted, '25.12.2026'));
  AssertEquals('two letters want two digits', FaultFormat, Told(Dotted, '5.3.2026'));
  AssertEquals('dd.MM.yyyy', Dotted.Pattern);
  Compact := TDateValidator.Create('date', 'yyyyMMdd', '', '');
  AssertEquals('ok 2026-12-25', Told(Compact, '20261225'));
  AssertEquals(FaultInvalid, Told(Compact, '20261332'));
  AssertEquals('ok 2026-12-25', Told(TDateValidator.Create('date', 'M/d/yyyy', '', ''), '12/25/2026'));
  AssertTrue('a year of two letters', PatternRefused('dd/MM/yy', ''));
  AssertTrue('a month by name', PatternRefused('dd MMM yyyy', ''));
  AssertTrue('the day twice', PatternRefused('d/d/yyyy', ''));
  AssertTrue('no year', PatternRefused('dd/MM', ''));
  AssertTrue('minutes alone', PatternRefused('mm', ''));
  AssertTrue('seconds without the rest', PatternRefused('d/M/yyyy ss', ''));
  AssertTrue('nothing to read', PatternRefused('--', ''));
  AssertTrue('a limit in another form', PatternRefused('d/M/yyyy', '1/1/2026'));
  AssertTrue('a limit with the time, for a date', PatternRefused('d/M/yyyy', '2026-01-01T00:00:00'));
  AssertFalse(PatternRefused('d/M/yyyy', '2026-01-01'));
end;

procedure TValueTests.TestRegex;
var
  Plate, Loose: TRegexValidator;
  Caught: TList<String>;
  Refused: Boolean;
begin
  { an Italian number plate }
  Plate := TRegexValidator.Create('plate', '([A-Z]{2})(\d{3})([A-Z]{2})', True, RegexStepLimit);
  AssertEquals('plate', Plate.Name);
  AssertEquals('the text, not what the groups caught', 'ok AB123CD', Told(Plate, ' AB123CD '));
  AssertEquals(FaultFormat, Told(Plate, 'ab123cd'));
  AssertEquals(FaultFormat, Told(Plate, 'AB123CDE'));
  AssertEquals(FaultFormat, Told(Plate, 'xAB123CD'));
  AssertEquals(FaultEmpty, Told(Plate, ''));
  Caught := Plate.Groups('AB123CD');
  AssertEquals(3, Caught.Count);
  AssertEquals('AB', Caught[0]);
  AssertEquals('123', Caught[1]);
  AssertEquals('CD', Caught[2]);
  AssertTrue(Plate.Groups('nothing') = nil);
  Loose := TRegexValidator.Create('plate', '[A-Z]{2}\d{3}[A-Z]{2}', False, RegexStepLimit);
  AssertEquals('ok ab123cd', Told(Loose, 'ab123cd'));
  AssertEquals(0, Loose.Groups('ab123cd').Count);
  AssertEquals('[A-Z]{2}\d{3}[A-Z]{2}', Loose.Pattern);
  { an alternative must match whole, not its first branch alone }
  AssertEquals(FaultFormat, Told(TRegexValidator.Create('x', 'a|ab', True, RegexStepLimit), 'abc'));
  AssertEquals('ok ab', Told(TRegexValidator.Create('x', 'a|ab', True, RegexStepLimit), 'ab'));
  Refused := False;
  try
    TRegexValidator.Create('broken', '[a-', True, RegexStepLimit);
  except
    on Problem: ERegexSyntaxError do
      Refused := True;
  end;
  AssertTrue(Refused);
end;

procedure TValueTests.TestRegexThatCostsTooMuch;
var
  Slow: TRegexValidator;
  Text: string;
  Index: Int;
begin
  Slow := TRegexValidator.Create('slow', '(x+x+)+y', True, 20000);
  Text := '';
  for Index := 1 to 200 do
    Text := Text + 'x';
  AssertEquals('refused, not waited for', FaultFormat, Told(Slow, Text));
  AssertEquals('ok ' + Text + 'y', Told(Slow, Text + 'y'));
end;

type
  TValueWorker = class(TThread)
  public
    Wrong: Int;
    Whole: TIntegerValidator;
    Amount: TDecimalValidator;
    Plate: TRegexValidator;
    procedure Execute; override;
  end;

procedure TValueWorker.Execute;
var
  Turn: Int;
  Value: string;
begin
  Wrong := 0;
  for Turn := 1 to 3000 do
  begin
    if (Whole.Validate('1.234.567', Value) <> FaultNone) or (Value <> '1234567') then
      Wrong := Wrong + 1;
    if (Amount.Validate('€ 1.234,50', Value) <> FaultNone) or (Value <> '1234.50') then
      Wrong := Wrong + 1;
    if (ItalianDateValidator().Validate('29/2/2028', Value) <> FaultNone) or (Value <> '2028-02-29') then
      Wrong := Wrong + 1;
    if ItalianDateValidator().Check('29/2/2027') <> FaultInvalid then
      Wrong := Wrong + 1;
    if (Plate.Check('AB123CD') <> FaultNone) or (Plate.Check('AB12CD') <> FaultFormat) then
      Wrong := Wrong + 1;
  end;
end;

procedure TValueTests.TestSharedBetweenThreads;
var
  Workers: TList<TValueWorker>;
  Worker: TValueWorker;
  Index, Wrong: Int;
  Whole: TIntegerValidator;
  Amount: TDecimalValidator;
  Plate: TRegexValidator;
begin
  { one object of each, used by eight threads at once }
  Whole := NewIntegerValidator(ItalianNumbers());
  Amount := NewCurrencyValidator(ItalianNumbers(), '€ EUR', 2);
  Plate := TRegexValidator.Create('plate', '[A-Z]{2}\d{3}[A-Z]{2}', True, RegexStepLimit);
  Workers := TList<TValueWorker>.Create();
  for Index := 1 to 8 do
  begin
    Worker := TValueWorker.Create(True);
    Worker.Whole := Whole;
    Worker.Amount := Amount;
    Worker.Plate := Plate;
    Workers.Add(Worker);
    Worker.Start();
  end;
  Wrong := 0;
  for Index := 0 to Workers.Count - 1 do
  begin
    Workers[Index].WaitFor();
    Wrong := Wrong + Workers[Index].Wrong;
  end;
  AssertEquals(0, Wrong);
end;

initialization
  RegisterTest(TValueTests);

end.
