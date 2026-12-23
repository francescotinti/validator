(* The VAT numbers of the European Union, as the VIES service writes them: two letters of the country
   and what the country decided ("IT00743110157", "DE136695976", "NL004495445B01").

   Attribution. The rules of Bulgaria, Cyprus, the Czech Republic, Spain, France, Ireland, Lithuania,
   Latvia, Malta, the Netherlands, Romania, Sweden, Slovakia and Northern Ireland (weights, moduli,
   which numbers hold a date of birth, the order of the cases) were learnt by reading python-stdnum,
   by Arthur de Jong and contributors, https://arthurdejong.org/python-stdnum/, distributed under the
   GNU Lesser General Public License 2.1 or later. The Pascal here is written anew from those rules;
   the answers of the two were compared on 210 000 generated numbers. *)
unit validator.eu;

interface

uses
  SysUtils, Generics.Collections, validator.core, validator.checkdigit, validator.date, validator.it;

type
  (* Spaces, dots and dashes between the parts are taken away, small letters accepted; the value is
     the two letters and the number, in capitals and with nothing in between.

     For every country it knows the shape of the number and computes its check digits (for some
     numbers of a person: that the date of birth inside it exists). The prefixes are those of VIES:
     EL for Greece, XI for Northern Ireland.

     It says that a number is written right. Whether it is registered is asked to VIES, over the
     network: nothing here does that.

     The faults: 'format' (a character that cannot be there, or not the shape of that country),
     'country' (no prefix, or one that is not of the Union), 'invalid', 'checkdigit'. *)
  TEuVatValidator = class(TValidator)
  private
    FDefaultCountry: string;
  public
    { ADefaultCountry: the country of a number written without the two letters ('IT'), '' to want them always. }
    constructor Create(const ADefaultCountry: string);
    function Validate(const Text: string; out Value: string): string; override;
    function HasCountry(const Country: string): Boolean;
    property DefaultCountry: string read FDefaultCountry;
  end;

const
  { the countries whose check digits are computed: all of them }
  EuVatCheckedCountries = 'AT BE BG CY CZ DE DK EE EL ES FI FR HR HU IE IT LT LU LV MT NL PL PT RO SE SI SK XI';

{ Shared instances: the two letters always; Italian when they are not there. }
function EuVatValidator: TEuVatValidator;
function EuVatItalianValidator: TEuVatValidator;

implementation

const
  { country:shapes, divided by a bar. N digits, A letters, C letters or digits, X a letter or + or *,
    each with how many; a small letter is that letter, as a capital }
  Shapes = 'AT:uN8 BE:N10 BG:N9|N10 CY:N8A1 CZ:N8|N9|N10 DE:N9 DK:N8 EE:N9 EL:N9 ES:C1N7C1 FI:N8 FR:C2N9 HR:N11 '
    + 'HU:N8 IE:N7A1|N7A2|N1X1N5A1 IT:N11 LT:N9|N12 LU:N8 LV:N11 MT:N8 NL:N9bN2 PL:N10 PT:N9 '
    + 'RO:N2|N3|N4|N5|N6|N7|N8|N9|N10 SE:N12 SI:N8 SK:N10 XI:N9|N12|gdN3|haN3';

var
  GEuVat, GEuVatItalian: TEuVatValidator;

function ShapesOf(const Country: string): string;
var
  Start, Finish: Int;
  Padded: string;
begin
  Result := '';
  if Length(Country) <> 2 then
    Exit;
  Padded := ' ' + Shapes + ' ';
  Start := Pos(' ' + Country + ':', Padded);
  if Start < 0 then
    Exit;
  Start := Start + 4;
  Finish := Start;
  while Padded[Finish] <> 32 do
    Finish := Finish + 1;
  Result := Copy(Padded, Start, Finish - Start);
end;

function MatchesShape(const Shape, Text: string): Boolean;
var
  Position, Place, Kind, Count, Step, Character: Int;
begin
  Result := False;
  Position := 0;
  Place := 0;
  while Position < Length(Shape) do
  begin
    Kind := Shape[Position];
    Position := Position + 1;
    if (Kind >= 97) and (Kind <= 122) then
    begin
      if (Place >= Length(Text)) or (Text[Place] <> Kind - 32) then
        Exit;
      Place := Place + 1;
      Continue;
    end;
    Count := 0;
    while (Position < Length(Shape)) and ValidatorIsDigit(Shape[Position]) do
    begin
      Count := Count * 10 + (Shape[Position] - 48);
      Position := Position + 1;
    end;
    for Step := 1 to Count do
    begin
      if Place >= Length(Text) then
        Exit;
      Character := Text[Place];
      { N: 78, A: 65, C: 67, X: 88 }
      if ((Kind = 78) and not ValidatorIsDigit(Character))
        or ((Kind = 65) and not ((Character >= 65) and (Character <= 90)))
        or ((Kind = 67) and not (ValidatorIsDigit(Character) or ((Character >= 65) and (Character <= 90))))
        or ((Kind = 88) and not (((Character >= 65) and (Character <= 90)) or (Character = 43) or (Character = 42))) then
        Exit;
      Place := Place + 1;
    end;
  end;
  Result := Place = Length(Text);
end;

function MatchesAnyShape(const List, Text: string): Boolean;
var
  Each: TList<String>;
  Index: Int;
begin
  Result := False;
  Each := ValidatorSplit(List, 124);
  for Index := 0 to Each.Count - 1 do
    if MatchesShape(Each[Index], Text) then
      Exit(True);
end;

{ The digits of Text from First, as many as the weights, each times its weight ("9,8,7"). }
function WeightedSum(const Text: string; First: Int; const Weights: string): Int;
var
  Each: TList<String>;
  Index: Int;
begin
  Result := 0;
  Each := ValidatorSplit(Weights, 44);
  for Index := 0 to Each.Count - 1 do
    Result := Result + (Text[First + Index] - 48) * ValidatorToInt(Each[Index]);
end;

function DigitAt(const Text: string; Index: Int): Int;
begin
  Result := Text[Index] - 48;
end;

{ ISO 7064, modulus 11 and 10: the check digit of the first Count digits. }
function Mod1110(const Text: string; Count: Int): Int;
var
  Index, Product, Sum: Int;
begin
  Product := 10;
  for Index := 0 to Count - 1 do
  begin
    Sum := (DigitAt(Text, Index) + Product) mod 10;
    if Sum = 0 then
      Sum := 10;
    Product := (2 * Sum) mod 11;
  end;
  Result := (11 - Product) mod 10;
end;

{ The number written in Text modulo Modulus, a digit at a time: no number is too long for it. }
function Remainder(const Text: string; Modulus: Int): Int;
var
  Index: Int;
begin
  Result := 0;
  for Index := 0 to Length(Text) - 1 do
    Result := (Result * 10 + (Text[Index] - 48)) mod Modulus;
end;

function DateExists(Year, Month, Day: Int): Boolean;
begin
  Result := (Month >= 1) and (Month <= 12) and (Day >= 1) and (Day <= DaysInMonth(Year, Month));
end;

{ Bulgaria. Nine digits: a company. Ten: a person (the date of birth and a check digit), a foreigner,
  or another subject, each with its weights. }
function BulgarianRight(const Number: string): Boolean;
var
  Sum, Index, Check, Year, Month: Int;
begin
  if Length(Number) = 9 then
  begin
    Sum := 0;
    for Index := 0 to 7 do
      Sum := Sum + (Index + 1) * DigitAt(Number, Index);
    Check := Sum mod 11;
    if Check = 10 then
    begin
      Sum := 0;
      for Index := 0 to 7 do
        Sum := Sum + (Index + 3) * DigitAt(Number, Index);
      Check := Sum mod 11;
    end;
    Exit(Check mod 10 = DigitAt(Number, 8));
  end;
  Year := 1900 + ValidatorToInt(Copy(Number, 0, 2));
  Month := ValidatorToInt(Copy(Number, 2, 2));
  if Month > 40 then
  begin
    Year := Year + 100;
    Month := Month - 40;
  end
  else if Month > 20 then
  begin
    Year := Year - 100;
    Month := Month - 20;
  end;
  if DateExists(Year, Month, ValidatorToInt(Copy(Number, 4, 2)))
    and ((WeightedSum(Number, 0, '2,4,8,5,10,9,7,3,6') mod 11) mod 10 = DigitAt(Number, 9)) then
    Exit(True);
  if WeightedSum(Number, 0, '21,19,17,13,11,9,7,3,1') mod 10 = DigitAt(Number, 9) then
    Exit(True);
  { a result of 10 is the check digit of no number }
  Check := (11 - WeightedSum(Number, 0, '4,3,2,7,6,5,4,3,2') mod 11) mod 11;
  Result := Check = DigitAt(Number, 9);
end;

{ Cyprus: eight digits and a letter, computed from the digits; those in the odd places count through a table. }
function CypriotRight(const Number: string): Boolean;
var
  Table: TList<String>;
  Sum, Index: Int;
begin
  if Copy(Number, 0, 2) = '12' then
    Exit(False);
  Table := ValidatorSplit('1,0,5,7,9,13,15,17,19,21', 44);
  Sum := 0;
  for Index := 0 to 7 do
    if Index mod 2 = 0 then
      Sum := Sum + ValidatorToInt(Table[DigitAt(Number, Index)])
    else
      Sum := Sum + DigitAt(Number, Index);
  Result := Number[8] = 65 + Sum mod 26;
end;

{ The birth number of the Czech Republic and of Slovakia, nine digits (until 1953) or ten: a date that
  exists, and for ten digits the first nine modulo 11. }
function BirthNumberRight(const Number: string): Boolean;
var
  Year, Month: Int;
begin
  Year := 1900 + ValidatorToInt(Copy(Number, 0, 2));
  Month := (ValidatorToInt(Copy(Number, 2, 2)) mod 50) mod 20;
  if Length(Number) = 9 then
  begin
    if Year >= 1980 then
      Year := Year - 100;
    if Year > 1953 then
      Exit(False);
  end
  else if Year < 1954 then
    Year := Year + 100;
  if not DateExists(Year, Month, ValidatorToInt(Copy(Number, 4, 2))) then
    Exit(False);
  Result := (Length(Number) = 9) or (Remainder(Copy(Number, 0, 9), 11) mod 10 = DigitAt(Number, 9));
end;

{ Czech Republic. Eight digits: a company. Nine beginning with 6: a special case. Otherwise the birth number of a person. }
function CzechRight(const Number: string): Boolean;
var
  Sum, Index, Check: Int;
begin
  if Length(Number) = 8 then
  begin
    if Number[0] = 57 then
      Exit(False);
    Sum := 0;
    for Index := 0 to 6 do
      Sum := Sum + (8 - Index) * DigitAt(Number, Index);
    Check := (11 - Sum mod 11) mod 11;
    if Check = 0 then
      Check := 1;
    Exit(Check mod 10 = DigitAt(Number, 7));
  end;
  if (Length(Number) = 9) and (Number[0] = 54) then
  begin
    Sum := 0;
    for Index := 0 to 6 do
      Sum := Sum + (8 - Index) * DigitAt(Number, Index + 1);
    Check := 8 - (10 - Sum mod 11);
    if Check < 0 then
      Check := Check + 10;
    Exit(Check mod 10 = DigitAt(Number, 8));
  end;
  Result := BirthNumberRight(Number);
end;

{ Slovakia: the birth number of a person, or ten digits divisible by 11 with the third among 2 3 4 7 8 9. }
function SlovakRight(const Number: string): Boolean;
begin
  if BirthNumberRight(Number) then
    Exit(True);
  Result := (Number[0] <> 48) and (Pos(Copy(Number, 2, 1), '234789') >= 0) and (Remainder(Number, 11) = 0);
end;

{ Spain. A person (eight digits and a letter), a foreigner (X, Y or Z in front), K, L, M in front, or a
  company: a letter, seven digits and a check that is a digit or the letter standing for it. }
function SpanishRight(const Number: string): Boolean;
const
  Letters = 'TRWAGMYFPDXBNJZSQVHLCKE';
  Companies = 'ABCDEFGHJNPQRSUVW';
  ForDigit = 'JABCDEFGHI';
var
  First, Last: Int;
  Digit: string;
begin
  First := Number[0];
  Last := Number[8];
  if (First = 75) or (First = 76) or (First = 77) then
    Exit(Last = Letters[Remainder(Copy(Number, 1, 7), 23)]);
  if ValidatorIsDigit(First) then
    Exit(Last = Letters[Remainder(Copy(Number, 0, 8), 23)]);
  if (First >= 88) and (First <= 90) then
    Exit(Last = Letters[Remainder(IntToStr(First - 88) + Copy(Number, 1, 7), 23)]);
  if Pos(Copy(Number, 0, 1), Companies) < 0 then
    Exit(False);
  if not LuhnCheckDigit().Calculate(Copy(Number, 1, 7), Digit) then
    Exit(False);
  Result := (Last = Digit[0]) or (Last = ForDigit[Digit[0] - 48]);
end;

{ France: two characters of key and the nine digits of the SIREN, that has its own check digit
  (but not when it begins with 000). The key is two digits, or has letters: then it follows another rule. }
function FrenchRight(const Number: string): Boolean;
const
  Alphabet = '0123456789ABCDEFGHJKLMNPQRSTUVWXYZ';
var
  First, Second, Check: Int;
  Siren: string;
begin
  First := Pos(Copy(Number, 0, 1), Alphabet);
  Second := Pos(Copy(Number, 1, 1), Alphabet);
  if (First < 0) or (Second < 0) then
    Exit(False);
  Siren := Copy(Number, 2, 9);
  if (Copy(Siren, 0, 3) <> '000') and not LuhnCheckDigit().IsValid(Siren) then
    Exit(False);
  if (First < 10) and (Second < 10) then
    Exit(First * 10 + Second = Remainder(Siren + '12', 97));
  if First < 10 then
    Check := First * 24 + Second - 10
  else
    Check := First * 34 + Second - 100;
  Result := (Remainder(Siren, 11) + 1 + Check div 11) mod 11 = Check mod 11;
end;

{ Ireland: seven digits and a letter computed from them, and sometimes a second letter that counts too.
  The old numbers have a letter, + or * in the second place. }
function IrishRight(const Number: string): Boolean;
const
  Alphabet = 'WABCDEFGHIJKLMNOPQRSTUV';
var
  Digits: string;
  Sum, Index, Extra: Int;
begin
  Extra := 0;
  if ValidatorIsDigits(Copy(Number, 0, 7)) then
  begin
    Digits := Copy(Number, 0, 7);
    if Length(Number) = 9 then
    begin
      Extra := Pos(Copy(Number, 8, 1), Alphabet);
      if Extra < 0 then
        Exit(False);
    end;
  end
  else
    Digits := '0' + Copy(Number, 2, 5) + Copy(Number, 0, 1);
  Sum := 9 * Extra;
  for Index := 0 to 6 do
    Sum := Sum + (8 - Index) * DigitAt(Digits, Index);
  Result := Number[7] = Alphabet[Sum mod 23];
end;

{ Lithuania: nine digits (a company, the eighth is 1) or twelve (the eleventh is 1). }
function LithuanianRight(const Number: string): Boolean;
var
  Sum, Index, Check, Count: Int;
begin
  Count := Length(Number) - 1;
  if Number[Count - 1] <> 49 then
    Exit(False);
  Sum := 0;
  for Index := 0 to Count - 1 do
    Sum := Sum + (1 + Index mod 9) * DigitAt(Number, Index);
  Check := Sum mod 11;
  if Check = 10 then
  begin
    Sum := 0;
    for Index := 0 to Count - 1 do
      Sum := Sum + (1 + (Index + 2) mod 9) * DigitAt(Number, Index);
    Check := Sum mod 11;
  end;
  Result := Check mod 10 = DigitAt(Number, Count);
end;

{ Latvia: a company (the first digit above 3), or a person: the date of birth, unless it begins with 32. }
function LatvianRight(const Number: string): Boolean;
begin
  if Number[0] > 51 then
    Exit(WeightedSum(Number, 0, '9,1,4,8,3,10,2,5,7,6,1') mod 11 = 3);
  if (Copy(Number, 0, 2) <> '32') and not DateExists(1800 + DigitAt(Number, 6) * 100 + ValidatorToInt(Copy(Number, 4, 2)),
    ValidatorToInt(Copy(Number, 2, 2)), ValidatorToInt(Copy(Number, 0, 2))) then
    Exit(False);
  Result := ((1 + WeightedSum(Number, 0, '10,5,8,4,2,1,6,3,7,9')) mod 11) mod 10 = DigitAt(Number, 10);
end;

{ The Netherlands: nine digits, B, two digits. The nine digits have the check of the citizen number,
  or the whole number with NL in front leaves 1 modulo 97 (the numbers given since 2020). }
function DutchRight(const Number: string): Boolean;
var
  Sum, Index: Int;
begin
  if (Copy(Number, 0, 9) = '000000000') or (Copy(Number, 10, 2) = '00') then
    Exit(False);
  Sum := -DigitAt(Number, 8);
  for Index := 0 to 7 do
    Sum := Sum + (9 - Index) * DigitAt(Number, Index);
  if Sum mod 11 = 0 then
    Exit(True);
  { N is 23, L is 21, B is 11 }
  Result := Remainder('2321' + Copy(Number, 0, 9) + '11' + Copy(Number, 10, 2), 97) = 1;
end;

{ Romania: from two to ten digits, the last computed from the others, counted from the right. }
function RomanianRight(const Number: string): Boolean;
var
  Body: string;
begin
  if Number[0] = 48 then
    Exit(False);
  Body := Copy(Number, 0, Length(Number) - 1);
  while Length(Body) < 9 do
    Body := '0' + Body;
  Result := ((10 * WeightedSum(Body, 0, '7,5,3,2,1,7,5,3,2')) mod 11) mod 10 = DigitAt(Number, Length(Number) - 1);
end;

{ Northern Ireland, as the United Kingdom: nine digits (or twelve, with a branch), GD and HA for the offices of the state. }
function NorthernIrishRight(const Number: string): Boolean;
var
  Sum, Office: Int;
begin
  if ValidatorIsLetter(Number[0]) then
  begin
    Office := ValidatorToInt(Copy(Number, 2, 3));
    Exit(((Number[0] = 71) and (Office < 500)) or ((Number[0] = 72) and (Office >= 500)));
  end;
  Sum := WeightedSum(Number, 0, '8,7,6,5,4,3,2,10,1') mod 97;
  if ValidatorToInt(Copy(Number, 0, 3)) >= 100 then
    Result := (Sum = 0) or (Sum = 42) or (Sum = 55)
  else
    Result := Sum = 0;
end;

{ The fault of a number of the right shape. }
function CheckFault(const Country, Number: string): string;
var
  Sum, Check, Index, Digit: Int;
  Right: Boolean;
begin
  Right := True;
  if Country = 'IT' then
    Exit(ItalianVatFault(Number))
  else if Country = 'DE' then
    Right := (Number[0] <> 48) and (Mod1110(Number, 8) = DigitAt(Number, 8))
  else if Country = 'HR' then
    Right := Mod1110(Number, 10) = DigitAt(Number, 10)
  else if Country = 'BE' then
  begin
    if (Number[0] <> 48) and (Number[0] <> 49) then
      Exit(FaultInvalid);
    Right := 97 - ValidatorToInt(Copy(Number, 0, 8)) mod 97 = ValidatorToInt(Copy(Number, 8, 2));
  end
  else if Country = 'LU' then
    Right := ValidatorToInt(Copy(Number, 0, 6)) mod 89 = ValidatorToInt(Copy(Number, 6, 2))
  else if Country = 'DK' then
    Right := (Number[0] <> 48) and (WeightedSum(Number, 0, '2,7,6,5,4,3,2,1') mod 11 = 0)
  else if Country = 'FI' then
  begin
    Sum := WeightedSum(Number, 0, '7,9,10,5,8,4,2') mod 11;
    if Sum = 0 then
      Check := 0
    else
      Check := 11 - Sum;
    Right := Check = DigitAt(Number, 7);
  end
  else if Country = 'PL' then
    Right := WeightedSum(Number, 0, '6,5,7,2,3,4,5,6,7') mod 11 = DigitAt(Number, 9)
  else if Country = 'PT' then
  begin
    Check := 11 - WeightedSum(Number, 0, '9,8,7,6,5,4,3,2') mod 11;
    if Check >= 10 then
      Check := 0;
    Right := (Number[0] <> 48) and (Check = DigitAt(Number, 8));
  end
  else if Country = 'SI' then
  begin
    Check := 11 - WeightedSum(Number, 0, '8,7,6,5,4,3,2') mod 11;
    if Check = 10 then
      Check := 0;
    Right := (Number[0] <> 48) and (Check = DigitAt(Number, 7));
  end
  else if Country = 'EL' then
    Right := (WeightedSum(Number, 0, '256,128,64,32,16,8,4,2') mod 11) mod 10 = DigitAt(Number, 8)
  else if Country = 'EE' then
    Right := (10 - WeightedSum(Number, 0, '3,7,1,3,7,1,3,7') mod 10) mod 10 = DigitAt(Number, 8)
  else if Country = 'HU' then
    Right := (10 - WeightedSum(Number, 0, '9,7,3,1,9,7,3') mod 10) mod 10 = DigitAt(Number, 7)
  else if Country = 'MT' then
    Right := (Number[0] <> 48) and (WeightedSum(Number, 0, '3,4,6,7,8,9,10,1') mod 37 = 0)
  else if Country = 'BG' then
    Right := BulgarianRight(Number)
  else if Country = 'CY' then
    Right := CypriotRight(Number)
  else if Country = 'CZ' then
    Right := CzechRight(Number)
  else if Country = 'ES' then
    Right := SpanishRight(Number)
  else if Country = 'FR' then
    Right := FrenchRight(Number)
  else if Country = 'IE' then
    Right := IrishRight(Number)
  else if Country = 'LT' then
    Right := LithuanianRight(Number)
  else if Country = 'LV' then
    Right := LatvianRight(Number)
  else if Country = 'NL' then
    Right := DutchRight(Number)
  else if Country = 'RO' then
    Right := RomanianRight(Number)
  else if Country = 'SE' then
    Right := (Copy(Number, 10, 2) = '01') and LuhnCheckDigit().IsValid(Copy(Number, 0, 10))
  else if Country = 'SK' then
    Right := SlovakRight(Number)
  else if Country = 'XI' then
    Right := NorthernIrishRight(Number)
  else if Country = 'AT' then
  begin
    { the digits after the U: those in the even places doubled, as in Luhn }
    Sum := 0;
    for Index := 1 to 7 do
    begin
      Digit := DigitAt(Number, Index);
      if Index mod 2 = 0 then
      begin
        Digit := Digit * 2;
        if Digit > 9 then
          Digit := Digit - 9;
      end;
      Sum := Sum + Digit;
    end;
    Right := (10 - (Sum + 4) mod 10) mod 10 = DigitAt(Number, 8);
  end;
  if Right then
    Result := FaultNone
  else
    Result := FaultCheckDigit;
end;

constructor TEuVatValidator.Create(const ADefaultCountry: string);
begin
  inherited Create('euvat');
  if (ADefaultCountry <> '') and (ShapesOf(ADefaultCountry) = '') then
    raise Exception.Create('TEuVatValidator: "' + ADefaultCountry + '" is not a prefix of the Union');
  FDefaultCountry := ADefaultCountry;
end;

function TEuVatValidator.HasCountry(const Country: string): Boolean;
begin
  Result := ShapesOf(ValidatorUpper(Country)) <> '';
end;

function TEuVatValidator.Validate(const Text: string; out Value: string): string;
var
  Trimmed, Code, Country, Number, List: string;
  Index: Int;
begin
  Value := '';
  Trimmed := ValidatorUpper(ValidatorTrim(Text));
  if Trimmed = '' then
    Exit(FaultEmpty);
  if not ValidatorWithoutSeparators(Trimmed, ' .-', Code) then
    Exit(FaultFormat);
  for Index := 0 to Length(Code) - 1 do
    if not (ValidatorIsDigit(Code[Index]) or ValidatorIsLetter(Code[Index]) or (Code[Index] = 43) or (Code[Index] = 42)) then
      Exit(FaultFormat);
  { without the two letters: a number of the default country, when it has its shape }
  if (FDefaultCountry <> '') and MatchesAnyShape(ShapesOf(FDefaultCountry), Code) then
  begin
    Country := FDefaultCountry;
    Number := Code;
  end
  else
  begin
    Country := Copy(Code, 0, 2);
    Number := Copy(Code, 2, Length(Code) - 2);
  end;
  List := ShapesOf(Country);
  if List = '' then
    Exit(FaultCountry);
  if not MatchesAnyShape(List, Number) then
    Exit(FaultFormat);
  if ValidatorHasWord(EuVatCheckedCountries, Country) then
  begin
    Result := CheckFault(Country, Number);
    if Result <> FaultNone then
      Exit;
  end;
  Value := Country + Number;
  Result := FaultNone;
end;

function EuVatValidator: TEuVatValidator;
begin
  Result := GEuVat;
end;

function EuVatItalianValidator: TEuVatValidator;
begin
  Result := GEuVatItalian;
end;

initialization
  GEuVat := TEuVatValidator.Create('');
  GEuVatItalian := TEuVatValidator.Create('IT');

end.
