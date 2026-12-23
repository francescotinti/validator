(* The VAT numbers of the European Union, as the VIES service writes them: two letters of the country
   and what the country decided ("IT00743110157", "DE136695976", "NL004495445B01"). *)
unit validator.eu;

interface

uses
  SysUtils, Generics.Collections, validator.core, validator.checkdigit, validator.it;

type
  (* Spaces, dots and dashes between the parts are taken away, small letters accepted; the value is
     the two letters and the number, in capitals and with nothing in between.

     For every country it knows the shape of the number. For the countries of EuVatCheckedCountries
     it also computes the check digits; for the others a number of the right shape is accepted. The
     prefixes are those of VIES: EL for Greece, XI for Northern Ireland.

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
  { the countries whose check digits are computed }
  EuVatCheckedCountries = 'AT BE DE DK EE EL FI HR HU IT LU MT PL PT SI';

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

{ The fault of a number of the right shape, for the countries whose check digits are computed. }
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
