(* Numbers as people write them: "1.234,50" in Italy, "1,234.50" in England, "12,5 %", "€ 9,90".

   Who calls says how numbers are written (a TNumberStyle): nothing is taken from the machine the
   program runs on. The value of a right number is always in the same plain form, the one a program
   and a database read: an optional minus, digits, and a dot before the decimals ("-1234.50"). *)
unit validator.number;

interface

uses
  SysUtils, Generics.Collections, validator.core;

const
  NumberNoMin = -9223372036854775807;
  NumberNoMax = 9223372036854775807;
  { any number of decimals }
  NumberAnyFraction = -1;

type
  { How numbers are written: the characters that divide the whole part from the decimals (each one
    of the text is accepted) and the one that divides the thousands ('' when there is none). When a
    number has thousands separators they must be in the right places: "1.234.567", not "12.34". }
  TNumberStyle = class
  private
    FDecimalSeparators, FGroupSeparator: string;
  public
    { Raises when the same character is on both sides, or a separator is a digit or a sign. }
    constructor Create(const ADecimalSeparators, AGroupSeparator: string);
    property DecimalSeparators: string read FDecimalSeparators;
    property GroupSeparator: string read FGroupSeparator;
  end;

  { A whole number, from AMin to AMax. The faults: 'format', 'fraction' (it has decimals), 'min', 'max'
    (also when it is too large to be held at all). }
  TIntegerValidator = class(TValidator)
  private
    FStyle: TNumberStyle;
    FMin, FMax: Int64;
  public
    constructor Create(const AName: string; AStyle: TNumberStyle; AMin, AMax: Int64);
    function Validate(const Text: string; out Value: string): string; override;
    { The same, with the number. }
    function Parse(const Text: string; out Number: Int64): string;
    property Style: TNumberStyle read FStyle;
    property Min: Int64 read FMin;
    property Max: Int64 read FMax;
  end;

  { A number with decimals, of any size: it is checked and compared as text, never turned into a
    binary fraction, so "0,10" stays 0.10 (Numerics.Decimal reads the value: DecFromStr).
    AMaxFraction: how many decimals at most (NumberAnyFraction for any; 0 for none).
    AMin, AMax: in the plain form ("-10", "99.99"), '' for no limit.
    ASymbols: words that may stand before or after the number, with or without a space, and are not
    part of the value: "%" for a percentage, "€ EUR" for an amount; '' for none.
    The faults: 'format', 'fraction', 'min', 'max'. }
  TDecimalValidator = class(TValidator)
  private
    FStyle: TNumberStyle;
    FMaxFraction: Int;
    FMin, FMax: string;
    FSymbols: TList<String>;
  public
    { Raises when AMin or AMax is not a number in the plain form. }
    constructor Create(const AName: string; AStyle: TNumberStyle; AMaxFraction: Int; const AMin, AMax, ASymbols: string);
    function Validate(const Text: string; out Value: string): string; override;
    property Style: TNumberStyle read FStyle;
    property MaxFraction: Int read FMaxFraction;
    property Min: string read FMin;
    property Max: string read FMax;
  end;

{ Shared styles: "1.234,5"; "1,234.5"; "1234.5" and nothing else; "1234,5" or "1234.5", the comma
  and the dot both for the decimals and no thousands (what a form that does not want to argue takes). }
function ItalianNumbers: TNumberStyle;
function EnglishNumbers: TNumberStyle;
function PlainNumbers: TNumberStyle;
function EasyNumbers: TNumberStyle;

{ A whole number of any size (name 'integer'), a number with any decimals ('decimal'), a percentage
  with or without its sign ('percent'), an amount with at most ADecimals decimals and the given
  symbols ('currency': "€ EUR"). New objects: keep them. }
function NewIntegerValidator(AStyle: TNumberStyle): TIntegerValidator;
function NewDecimalValidator(AStyle: TNumberStyle): TDecimalValidator;
function NewPercentValidator(AStyle: TNumberStyle): TDecimalValidator;
function NewCurrencyValidator(AStyle: TNumberStyle; const ASymbols: string; ADecimals: Int): TDecimalValidator;

{ True for a number in the plain form: "0", "-12", "3.50". }
function IsPlainNumber(const Text: string): Boolean;
{ -1, 0 or 1 as the first number in the plain form is smaller than, equal to or larger than the second. }
function ComparePlainNumbers(const First, Second: string): Int;

implementation

var
  GItalian, GEnglish, GPlain, GEasy: TNumberStyle;

constructor TNumberStyle.Create(const ADecimalSeparators, AGroupSeparator: string);
var
  Index, Character: Int;
  All: string;
begin
  inherited Create();
  All := ADecimalSeparators + AGroupSeparator;
  for Index := 0 to Length(All) - 1 do
  begin
    Character := All[Index];
    if ValidatorIsDigit(Character) or (Character = 43) or (Character = 45) or (Character <= 32) then
      raise Exception.Create('TNumberStyle: "' + Copy(All, Index, 1) + '" cannot be a separator');
  end;
  if (ADecimalSeparators = '') or (Length(AGroupSeparator) > 1)
    or ((AGroupSeparator <> '') and (Pos(AGroupSeparator, ADecimalSeparators) >= 0)) then
    raise Exception.Create('TNumberStyle: one character for the thousands, different from those of the decimals');
  FDecimalSeparators := ADecimalSeparators;
  FGroupSeparator := AGroupSeparator;
end;

{ The parts of a number written in a style. Whole has no separators and no zeros in front (one zero
  for zero); Fraction is the decimals as written, '' when there are none. }
function ReadNumber(Style: TNumberStyle; const Text: string; out Negative: Boolean; out Whole, Fraction: string): string;
var
  Index, GroupDigits, Groups, Character: Int;
  InFraction, HasFraction: Boolean;
  One: string;
begin
  Negative := False;
  Whole := '';
  Fraction := '';
  if Text = '' then
    Exit(FaultEmpty);
  Index := 0;
  if (Text[0] = 43) or (Text[0] = 45) then
  begin
    Negative := Text[0] = 45;
    Index := 1;
  end;
  InFraction := False;
  HasFraction := False;
  Groups := 0;
  GroupDigits := 0;
  while Index < Length(Text) do
  begin
    Character := Text[Index];
    One := Copy(Text, Index, 1);
    if ValidatorIsDigit(Character) then
    begin
      if InFraction then
        Fraction := Fraction + One
      else
      begin
        Whole := Whole + One;
        GroupDigits := GroupDigits + 1;
      end;
    end
    else if not InFraction and (One = Style.GroupSeparator) then
    begin
      { the first group from one to three digits, the others three }
      if (GroupDigits = 0) or (GroupDigits > 3) or ((Groups > 0) and (GroupDigits <> 3)) then
        Exit(FaultFormat);
      Groups := Groups + 1;
      GroupDigits := 0;
    end
    else if not InFraction and (Pos(One, Style.DecimalSeparators) >= 0) then
    begin
      InFraction := True;
      HasFraction := True;
    end
    else
      Exit(FaultFormat);
    Index := Index + 1;
  end;
  if (Whole = '') or ((Groups > 0) and (GroupDigits <> 3)) or (HasFraction and (Fraction = '')) then
    Exit(FaultFormat);
  while (Length(Whole) > 1) and (Whole[0] = 48) do
    Whole := Copy(Whole, 1, Length(Whole) - 1);
  Result := FaultNone;
end;

function OnlyZeros(const Digits: string): Boolean;
var
  Index: Int;
begin
  Result := True;
  for Index := 0 to Length(Digits) - 1 do
    if Digits[Index] <> 48 then
      Exit(False);
end;

function IsPlainNumber(const Text: string): Boolean;
var
  Index, Start, Dot: Int;
begin
  Result := False;
  Start := 0;
  if (Text <> '') and (Text[0] = 45) then
    Start := 1;
  Dot := Pos('.', Text);
  if Dot < 0 then
    Dot := Length(Text);
  if (Dot = Start) or (Dot = Length(Text) - 1) then
    Exit;
  for Index := Start to Length(Text) - 1 do
    if (Index <> Dot) and not ValidatorIsDigit(Text[Index]) then
      Exit;
  Result := True;
end;

{ The size of a plain number without its sign: whole part without zeros in front, decimals without zeros at the end. }
procedure PartsOf(const Text: string; out Negative: Boolean; out Whole, Fraction: string);
var
  Body: string;
  Dot: Int;
begin
  Negative := (Text <> '') and (Text[0] = 45);
  Body := Text;
  if Negative then
    Body := Copy(Text, 1, Length(Text) - 1);
  Dot := Pos('.', Body);
  if Dot < 0 then
  begin
    Whole := Body;
    Fraction := '';
  end
  else
  begin
    Whole := Copy(Body, 0, Dot);
    Fraction := Copy(Body, Dot + 1, Length(Body) - Dot - 1);
  end;
  while (Length(Whole) > 1) and (Whole[0] = 48) do
    Whole := Copy(Whole, 1, Length(Whole) - 1);
  while (Fraction <> '') and (Fraction[Length(Fraction) - 1] = 48) do
    Fraction := Copy(Fraction, 0, Length(Fraction) - 1);
  if OnlyZeros(Whole) and (Fraction = '') then
    Negative := False;
end;

function CompareDigits(const First, Second: string): Int;
var
  Index: Int;
begin
  for Index := 0 to Length(First) - 1 do
  begin
    if Index >= Length(Second) then
      Exit(1);
    if First[Index] < Second[Index] then
      Exit(-1);
    if First[Index] > Second[Index] then
      Exit(1);
  end;
  if Length(Second) > Length(First) then
    Result := -1
  else
    Result := 0;
end;

function ComparePlainNumbers(const First, Second: string): Int;
var
  FirstNegative, SecondNegative: Boolean;
  FirstWhole, FirstFraction, SecondWhole, SecondFraction: string;
begin
  PartsOf(First, FirstNegative, FirstWhole, FirstFraction);
  PartsOf(Second, SecondNegative, SecondWhole, SecondFraction);
  if FirstNegative and not SecondNegative then
    Exit(-1);
  if SecondNegative and not FirstNegative then
    Exit(1);
  if Length(FirstWhole) <> Length(SecondWhole) then
  begin
    if Length(FirstWhole) < Length(SecondWhole) then
      Result := -1
    else
      Result := 1;
  end
  else
  begin
    Result := CompareDigits(FirstWhole, SecondWhole);
    if Result = 0 then
      Result := CompareDigits(FirstFraction, SecondFraction);
  end;
  if FirstNegative then
    Result := -Result;
end;

{ TIntegerValidator }

constructor TIntegerValidator.Create(const AName: string; AStyle: TNumberStyle; AMin, AMax: Int64);
begin
  inherited Create(AName);
  FStyle := AStyle;
  FMin := AMin;
  FMax := AMax;
end;

function TIntegerValidator.Parse(const Text: string; out Number: Int64): string;
var
  Negative: Boolean;
  Whole, Fraction: string;
  Index: Int;
begin
  Number := 0;
  Result := ReadNumber(FStyle, ValidatorTrim(Text), Negative, Whole, Fraction);
  if Result <> FaultNone then
    Exit;
  if Fraction <> '' then
    Exit(FaultFraction);
  { eighteen digits always fit }
  if Length(Whole) > 18 then
  begin
    if Negative then
      Exit(FaultMin);
    Exit(FaultMax);
  end;
  for Index := 0 to Length(Whole) - 1 do
    Number := Number * 10 + (Whole[Index] - 48);
  if Negative then
    Number := -Number;
  if Number < FMin then
  begin
    Number := 0;
    Exit(FaultMin);
  end;
  if Number > FMax then
  begin
    Number := 0;
    Exit(FaultMax);
  end;
end;

function TIntegerValidator.Validate(const Text: string; out Value: string): string;
var
  Number: Int64;
begin
  Value := '';
  Result := Parse(Text, Number);
  if Result = FaultNone then
    Value := IntToStr(Number);
end;

{ TDecimalValidator }

constructor TDecimalValidator.Create(const AName: string; AStyle: TNumberStyle; AMaxFraction: Int;
  const AMin, AMax, ASymbols: string);
begin
  inherited Create(AName);
  if ((AMin <> '') and not IsPlainNumber(AMin)) or ((AMax <> '') and not IsPlainNumber(AMax)) then
    raise Exception.Create('TDecimalValidator: the limits are written like "-10" or "99.99"');
  FStyle := AStyle;
  FMaxFraction := AMaxFraction;
  FMin := AMin;
  FMax := AMax;
  if ASymbols = '' then
    FSymbols := TList<String>.Create()
  else
    FSymbols := ValidatorSplit(ASymbols, 32);
end;

function TDecimalValidator.Validate(const Text: string; out Value: string): string;
var
  Body, Symbol, Whole, Fraction, Plain: string;
  Negative: Boolean;
  Index: Int;
begin
  Value := '';
  Body := ValidatorTrim(Text);
  { one symbol, before or after }
  for Index := 0 to FSymbols.Count - 1 do
  begin
    Symbol := FSymbols[Index];
    if (Symbol <> '') and (Length(Body) > Length(Symbol)) then
    begin
      if Copy(Body, 0, Length(Symbol)) = Symbol then
      begin
        Body := ValidatorTrim(Copy(Body, Length(Symbol), Length(Body) - Length(Symbol)));
        Break;
      end;
      if Copy(Body, Length(Body) - Length(Symbol), Length(Symbol)) = Symbol then
      begin
        Body := ValidatorTrim(Copy(Body, 0, Length(Body) - Length(Symbol)));
        Break;
      end;
    end;
  end;
  Result := ReadNumber(FStyle, Body, Negative, Whole, Fraction);
  if Result <> FaultNone then
    Exit;
  if (FMaxFraction >= 0) and (Length(Fraction) > FMaxFraction) then
    Exit(FaultFraction);
  Plain := Whole;
  if Fraction <> '' then
    Plain := Plain + '.' + Fraction;
  if Negative and not (OnlyZeros(Whole) and OnlyZeros(Fraction)) then
    Plain := '-' + Plain;
  if (FMin <> '') and (ComparePlainNumbers(Plain, FMin) < 0) then
    Exit(FaultMin);
  if (FMax <> '') and (ComparePlainNumbers(Plain, FMax) > 0) then
    Exit(FaultMax);
  Value := Plain;
end;

function ItalianNumbers: TNumberStyle;
begin
  Result := GItalian;
end;

function EnglishNumbers: TNumberStyle;
begin
  Result := GEnglish;
end;

function PlainNumbers: TNumberStyle;
begin
  Result := GPlain;
end;

function EasyNumbers: TNumberStyle;
begin
  Result := GEasy;
end;

function NewIntegerValidator(AStyle: TNumberStyle): TIntegerValidator;
begin
  Result := TIntegerValidator.Create('integer', AStyle, NumberNoMin, NumberNoMax);
end;

function NewDecimalValidator(AStyle: TNumberStyle): TDecimalValidator;
begin
  Result := TDecimalValidator.Create('decimal', AStyle, NumberAnyFraction, '', '', '');
end;

function NewPercentValidator(AStyle: TNumberStyle): TDecimalValidator;
begin
  Result := TDecimalValidator.Create('percent', AStyle, NumberAnyFraction, '', '', '%');
end;

function NewCurrencyValidator(AStyle: TNumberStyle; const ASymbols: string; ADecimals: Int): TDecimalValidator;
begin
  Result := TDecimalValidator.Create('currency', AStyle, ADecimals, '', '', ASymbols);
end;

initialization
  GItalian := TNumberStyle.Create(',', '.');
  GEnglish := TNumberStyle.Create('.', ',');
  GPlain := TNumberStyle.Create('.', '');
  GEasy := TNumberStyle.Create(',.', '');

end.
