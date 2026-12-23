(* Check digits: the last character of a code, computed from the others, that catches a typing mistake.

   A TCheckDigit says whether a whole code (check digit included) is right, and computes the check
   digit of a code that does not have it yet. The routines are the ones of Apache Commons Validator
   (org.apache.commons.validator.routines.checkdigit); the code is not.

   An object of these classes has no state that changes after its creation: one instance can be used
   by any number of threads. The functions at the end (LuhnCheckDigit() and the others) give one
   shared instance each. *)
unit validator.checkdigit;

interface

uses
  SysUtils;

type
  TCheckDigit = class
  public
    { True when Code, check digit included, is right. An empty code is wrong. }
    function IsValid(const Code: string): Boolean; virtual;
    { The check digit of Code, which does not have it yet. False when Code cannot have one
      (empty, a character that is not allowed). }
    function Calculate(const Code: string; out Digit: string): Boolean; virtual;
  end;

  { The common shape: every character becomes a number, each number is weighted by its position,
    and the sum must be a multiple of the modulus. Positions are counted from 1: LeftPos from the
    left, RightPos from the right (the check digit is at RightPos 1). }
  TModulusCheckDigit = class(TCheckDigit)
  private
    FModulus: Int;
  protected
    function ToInt(Character, LeftPos, RightPos: Int; out Value: Int): Boolean; virtual;
    function ToCheckDigit(Value: Int; out Digit: string): Boolean; virtual;
    function WeightedValue(Value, LeftPos, RightPos: Int): Int; virtual;
    function CalculateModulus(const Code: string; IncludesCheckDigit: Boolean; out Remainder: Int): Boolean; virtual;
  public
    constructor Create(AModulus: Int);
    function IsValid(const Code: string): Boolean; override;
    function Calculate(const Code: string; out Digit: string): Boolean; override;
    property Modulus: Int read FModulus;
  end;

  { Luhn, modulus 10: payment cards, IMEI. }
  TLuhnCheckDigit = class(TModulusCheckDigit)
  protected
    function WeightedValue(Value, LeftPos, RightPos: Int): Int; override;
  public
    constructor Create;
  end;

  { EAN-13, and with it UPC, ISBN-13 and the other GS1 numbers of any length. }
  TEan13CheckDigit = class(TModulusCheckDigit)
  protected
    function WeightedValue(Value, LeftPos, RightPos: Int): Int; override;
  public
    constructor Create;
  end;

  { ISBN-10, modulus 11: the check digit can be X. }
  TIsbn10CheckDigit = class(TModulusCheckDigit)
  protected
    function ToInt(Character, LeftPos, RightPos: Int; out Value: Int): Boolean; override;
    function ToCheckDigit(Value: Int; out Digit: string): Boolean; override;
    function WeightedValue(Value, LeftPos, RightPos: Int): Int; override;
  public
    constructor Create;
  end;

  { ISBN of either length: ten characters as ISBN-10, thirteen as EAN-13. Calculate wants nine or twelve. }
  TIsbnCheckDigit = class(TCheckDigit)
  public
    function IsValid(const Code: string): Boolean; override;
    function Calculate(const Code: string; out Digit: string): Boolean; override;
  end;

  { ISSN, modulus 11, eight characters: the check digit can be X. }
  TIssnCheckDigit = class(TModulusCheckDigit)
  protected
    function ToInt(Character, LeftPos, RightPos: Int; out Value: Int): Boolean; override;
    function ToCheckDigit(Value: Int; out Digit: string): Boolean; override;
    function WeightedValue(Value, LeftPos, RightPos: Int): Int; override;
  public
    constructor Create;
  end;

  { ABA routing transit number (banks of the United States), nine digits. }
  TAbaCheckDigit = class(TModulusCheckDigit)
  protected
    function WeightedValue(Value, LeftPos, RightPos: Int): Int; override;
  public
    constructor Create;
  end;

  { CUSIP (securities of North America): letters and digits, the check digit is a digit. }
  TCusipCheckDigit = class(TModulusCheckDigit)
  protected
    function ToInt(Character, LeftPos, RightPos: Int; out Value: Int): Boolean; override;
    function WeightedValue(Value, LeftPos, RightPos: Int): Int; override;
  public
    constructor Create;
  end;

  { SEDOL (securities of the United Kingdom), seven characters: the check digit is a digit. }
  TSedolCheckDigit = class(TModulusCheckDigit)
  protected
    function ToInt(Character, LeftPos, RightPos: Int; out Value: Int): Boolean; override;
    function WeightedValue(Value, LeftPos, RightPos: Int): Int; override;
    function CalculateModulus(const Code: string; IncludesCheckDigit: Boolean; out Remainder: Int): Boolean; override;
  public
    constructor Create;
  end;

  { ISIN (securities, ISO 6166): letters become two digits each, then Luhn. }
  TIsinCheckDigit = class(TModulusCheckDigit)
  protected
    function WeightedValue(Value, LeftPos, RightPos: Int): Int; override;
    function CalculateModulus(const Code: string; IncludesCheckDigit: Boolean; out Remainder: Int): Boolean; override;
  public
    constructor Create;
  end;

  { IBAN (ISO 13616), modulus 97: the two check digits are the third and fourth characters.
    Calculate wants the whole code with anything in their place (two zeros, say) and gives both. }
  TIbanCheckDigit = class(TCheckDigit)
  private
    function Remainder(const Code: string; out Value: Int): Boolean;
  public
    function IsValid(const Code: string): Boolean; override;
    function Calculate(const Code: string; out Digit: string): Boolean; override;
  end;

  { Verhoeff: digits only, any length; catches every single wrong digit and every swap of two neighbours. }
  TVerhoeffCheckDigit = class(TCheckDigit)
  private
    function Checksum(const Code: string; IncludesCheckDigit: Boolean; out Value: Int): Boolean;
  public
    function IsValid(const Code: string): Boolean; override;
    function Calculate(const Code: string; out Digit: string): Boolean; override;
  end;

{ One shared instance of each. }
function LuhnCheckDigit: TCheckDigit;
function Ean13CheckDigit: TCheckDigit;
function Isbn10CheckDigit: TCheckDigit;
function IsbnCheckDigit: TCheckDigit;
function IssnCheckDigit: TCheckDigit;
function AbaCheckDigit: TCheckDigit;
function CusipCheckDigit: TCheckDigit;
function SedolCheckDigit: TCheckDigit;
function IsinCheckDigit: TCheckDigit;
function IbanCheckDigit: TCheckDigit;
function VerhoeffCheckDigit: TCheckDigit;

{ The value of a digit or of a letter of either case (A is 10, Z is 35); -1 for anything else. }
function CheckDigitValueOf(Character: Int): Int;

implementation

const
  ByteZero = 48;
  ByteUpperX = 88;
  { Verhoeff: the multiplication table of the dihedral group D5, the permutations by position, the inverses }
  VerhoeffProduct = '0123456789' + '1234067895' + '2340178956' + '3401289567' + '4012395678'
    + '5987604321' + '6598710432' + '7659821043' + '8765932104' + '9876543210';
  VerhoeffPermutation = '0123456789' + '1576283094' + '5803796142' + '8916043527'
    + '9453126870' + '4286573901' + '2793806415' + '7046913825';
  VerhoeffInverse = '0432156789';
  SedolWeights = '1317391';
  AbaWeights = '317';

var
  GLuhn, GEan13, GIsbn10, GIsbn, GIssn, GAba, GCusip, GSedol, GIsin, GIban, GVerhoeff: TCheckDigit;

function CheckDigitValueOf(Character: Int): Int;
begin
  if (Character >= 48) and (Character <= 57) then
    Result := Character - 48
  else if (Character >= 65) and (Character <= 90) then
    Result := Character - 55
  else if (Character >= 97) and (Character <= 122) then
    Result := Character - 87
  else
    Result := -1;
end;

function SumOfDigits(Number: Int): Int;
var
  Rest: Int;
begin
  Result := 0;
  Rest := Number;
  while Rest > 0 do
  begin
    Result := Result + Rest mod 10;
    Rest := Rest div 10;
  end;
end;

function TableDigit(const Table: string; Index: Int): Int;
begin
  Result := Table[Index] - ByteZero;
end;

{ TCheckDigit }

function TCheckDigit.IsValid(const Code: string): Boolean;
begin
  Result := False;
end;

function TCheckDigit.Calculate(const Code: string; out Digit: string): Boolean;
begin
  Digit := '';
  Result := False;
end;

{ TModulusCheckDigit }

constructor TModulusCheckDigit.Create(AModulus: Int);
begin
  inherited Create();
  FModulus := AModulus;
end;

function TModulusCheckDigit.ToInt(Character, LeftPos, RightPos: Int; out Value: Int): Boolean;
begin
  Value := Character - ByteZero;
  Result := (Value >= 0) and (Value <= 9);
end;

function TModulusCheckDigit.ToCheckDigit(Value: Int; out Digit: string): Boolean;
begin
  Result := (Value >= 0) and (Value <= 9);
  if Result then
    Digit := IntToStr(Value)
  else
    Digit := '';
end;

function TModulusCheckDigit.WeightedValue(Value, LeftPos, RightPos: Int): Int;
begin
  Result := Value;
end;

function TModulusCheckDigit.CalculateModulus(const Code: string; IncludesCheckDigit: Boolean;
  out Remainder: Int): Boolean;
var
  Index, FullLength, Value, Total: Int;
begin
  Result := False;
  Remainder := 0;
  FullLength := Length(Code);
  if not IncludesCheckDigit then
    FullLength := FullLength + 1;
  Total := 0;
  for Index := 0 to Length(Code) - 1 do
  begin
    if not ToInt(Code[Index], Index + 1, FullLength - Index, Value) then
      Exit;
    Total := Total + WeightedValue(Value, Index + 1, FullLength - Index);
  end;
  { all zeros: the sum says nothing }
  if Total = 0 then
    Exit;
  Remainder := Total mod FModulus;
  Result := True;
end;

function TModulusCheckDigit.IsValid(const Code: string): Boolean;
var
  Remainder: Int;
begin
  Result := (Code <> '') and CalculateModulus(Code, True, Remainder) and (Remainder = 0);
end;

function TModulusCheckDigit.Calculate(const Code: string; out Digit: string): Boolean;
var
  Remainder: Int;
begin
  Digit := '';
  Result := (Code <> '') and CalculateModulus(Code, False, Remainder)
    and ToCheckDigit((FModulus - Remainder) mod FModulus, Digit);
end;

{ TLuhnCheckDigit }

constructor TLuhnCheckDigit.Create;
begin
  inherited Create(10);
end;

function TLuhnCheckDigit.WeightedValue(Value, LeftPos, RightPos: Int): Int;
begin
  if RightPos mod 2 = 0 then
    Result := Value * 2
  else
    Result := Value;
  if Result > 9 then
    Result := Result - 9;
end;

{ TEan13CheckDigit }

constructor TEan13CheckDigit.Create;
begin
  inherited Create(10);
end;

function TEan13CheckDigit.WeightedValue(Value, LeftPos, RightPos: Int): Int;
begin
  if RightPos mod 2 = 0 then
    Result := Value * 3
  else
    Result := Value;
end;

{ TIsbn10CheckDigit }

constructor TIsbn10CheckDigit.Create;
begin
  inherited Create(11);
end;

function TIsbn10CheckDigit.ToInt(Character, LeftPos, RightPos: Int; out Value: Int): Boolean;
begin
  if (RightPos = 1) and (Character = ByteUpperX) then
  begin
    Value := 10;
    Exit(True);
  end;
  Result := inherited ToInt(Character, LeftPos, RightPos, Value);
end;

function TIsbn10CheckDigit.ToCheckDigit(Value: Int; out Digit: string): Boolean;
begin
  if Value = 10 then
  begin
    Digit := 'X';
    Exit(True);
  end;
  Result := inherited ToCheckDigit(Value, Digit);
end;

function TIsbn10CheckDigit.WeightedValue(Value, LeftPos, RightPos: Int): Int;
begin
  Result := Value * RightPos;
end;

{ TIsbnCheckDigit }

function TIsbnCheckDigit.IsValid(const Code: string): Boolean;
begin
  if Length(Code) = 10 then
    Result := Isbn10CheckDigit().IsValid(Code)
  else if Length(Code) = 13 then
    Result := Ean13CheckDigit().IsValid(Code)
  else
    Result := False;
end;

function TIsbnCheckDigit.Calculate(const Code: string; out Digit: string): Boolean;
begin
  Digit := '';
  if Length(Code) = 9 then
    Result := Isbn10CheckDigit().Calculate(Code, Digit)
  else if Length(Code) = 12 then
    Result := Ean13CheckDigit().Calculate(Code, Digit)
  else
    Result := False;
end;

{ TIssnCheckDigit }

constructor TIssnCheckDigit.Create;
begin
  inherited Create(11);
end;

function TIssnCheckDigit.ToInt(Character, LeftPos, RightPos: Int; out Value: Int): Boolean;
begin
  if (RightPos = 1) and (Character = ByteUpperX) then
  begin
    Value := 10;
    Exit(True);
  end;
  Result := inherited ToInt(Character, LeftPos, RightPos, Value);
end;

function TIssnCheckDigit.ToCheckDigit(Value: Int; out Digit: string): Boolean;
begin
  if Value = 10 then
  begin
    Digit := 'X';
    Exit(True);
  end;
  Result := inherited ToCheckDigit(Value, Digit);
end;

function TIssnCheckDigit.WeightedValue(Value, LeftPos, RightPos: Int): Int;
begin
  Result := Value * (9 - LeftPos);
end;

{ TAbaCheckDigit }

constructor TAbaCheckDigit.Create;
begin
  inherited Create(10);
end;

function TAbaCheckDigit.WeightedValue(Value, LeftPos, RightPos: Int): Int;
begin
  Result := Value * TableDigit(AbaWeights, RightPos mod 3);
end;

{ TCusipCheckDigit }

constructor TCusipCheckDigit.Create;
begin
  inherited Create(10);
end;

function TCusipCheckDigit.ToInt(Character, LeftPos, RightPos: Int; out Value: Int): Boolean;
begin
  Value := CheckDigitValueOf(Character);
  if RightPos = 1 then
    Result := (Value >= 0) and (Value <= 9)
  else
    Result := Value >= 0;
end;

function TCusipCheckDigit.WeightedValue(Value, LeftPos, RightPos: Int): Int;
begin
  if RightPos mod 2 = 0 then
    Result := SumOfDigits(Value * 2)
  else
    Result := SumOfDigits(Value);
end;

{ TSedolCheckDigit }

constructor TSedolCheckDigit.Create;
begin
  inherited Create(10);
end;

function TSedolCheckDigit.CalculateModulus(const Code: string; IncludesCheckDigit: Boolean;
  out Remainder: Int): Boolean;
begin
  Remainder := 0;
  { seven characters with the check digit, six without }
  if (Length(Code) > 7) or ((Length(Code) > 6) and not IncludesCheckDigit) then
    Exit(False);
  Result := inherited CalculateModulus(Code, IncludesCheckDigit, Remainder);
end;

function TSedolCheckDigit.ToInt(Character, LeftPos, RightPos: Int; out Value: Int): Boolean;
begin
  Value := CheckDigitValueOf(Character);
  if LeftPos = 7 then
    Result := (Value >= 0) and (Value <= 9)
  else
    Result := Value >= 0;
end;

function TSedolCheckDigit.WeightedValue(Value, LeftPos, RightPos: Int): Int;
begin
  Result := Value * TableDigit(SedolWeights, LeftPos - 1);
end;

{ TIsinCheckDigit }

constructor TIsinCheckDigit.Create;
begin
  inherited Create(10);
end;

function TIsinCheckDigit.CalculateModulus(const Code: string; IncludesCheckDigit: Boolean;
  out Remainder: Int): Boolean;
var
  Index, Value: Int;
  Digits: string;
begin
  Remainder := 0;
  if IncludesCheckDigit and (Code <> '') and (CheckDigitValueOf(Code[Length(Code) - 1]) > 9) then
    Exit(False);
  Digits := '';
  for Index := 0 to Length(Code) - 1 do
  begin
    Value := CheckDigitValueOf(Code[Index]);
    if Value < 0 then
      Exit(False);
    Digits := Digits + IntToStr(Value);
  end;
  Result := inherited CalculateModulus(Digits, IncludesCheckDigit, Remainder);
end;

function TIsinCheckDigit.WeightedValue(Value, LeftPos, RightPos: Int): Int;
begin
  if RightPos mod 2 = 0 then
    Result := SumOfDigits(Value * 2)
  else
    Result := Value;
end;

{ TIbanCheckDigit }

function TIbanCheckDigit.Remainder(const Code: string; out Value: Int): Boolean;
var
  Index, Position, Digit: Int;
  Total: Int64;
begin
  Value := 0;
  Total := 0;
  { the first four characters go to the end }
  for Index := 0 to Length(Code) - 1 do
  begin
    Position := (Index + 4) mod Length(Code);
    Digit := CheckDigitValueOf(Code[Position]);
    if Digit < 0 then
      Exit(False);
    if Digit > 9 then
      Total := Total * 100 + Digit
    else
      Total := Total * 10 + Digit;
    if Total > 999999999 then
      Total := Total mod 97;
  end;
  Value := Int(Total mod 97);
  Result := True;
end;

function TIbanCheckDigit.IsValid(const Code: string): Boolean;
var
  Value: Int;
  Check: string;
begin
  Result := False;
  if Length(Code) < 5 then
    Exit;
  Check := Copy(Code, 2, 2);
  { the three values the computation can never give }
  if (Check = '00') or (Check = '01') or (Check = '99') then
    Exit;
  Result := Remainder(Code, Value) and (Value = 1);
end;

function TIbanCheckDigit.Calculate(const Code: string; out Digit: string): Boolean;
var
  Value: Int;
begin
  Digit := '';
  if Length(Code) < 5 then
    Exit(False);
  if not Remainder(Copy(Code, 0, 2) + '00' + Copy(Code, 4, Length(Code) - 4), Value) then
    Exit(False);
  Value := 98 - Value;
  if Value < 10 then
    Digit := '0' + IntToStr(Value)
  else
    Digit := IntToStr(Value);
  Result := True;
end;

{ TVerhoeffCheckDigit }

function TVerhoeffCheckDigit.Checksum(const Code: string; IncludesCheckDigit: Boolean; out Value: Int): Boolean;
var
  Index, Digit, Place: Int;
begin
  Value := 0;
  for Index := 0 to Length(Code) - 1 do
  begin
    Digit := Code[Length(Code) - 1 - Index] - ByteZero;
    if (Digit < 0) or (Digit > 9) then
      Exit(False);
    Place := Index;
    if not IncludesCheckDigit then
      Place := Index + 1;
    Value := TableDigit(VerhoeffProduct, Value * 10 + TableDigit(VerhoeffPermutation, (Place mod 8) * 10 + Digit));
  end;
  Result := True;
end;

function TVerhoeffCheckDigit.IsValid(const Code: string): Boolean;
var
  Value: Int;
begin
  Result := (Code <> '') and Checksum(Code, True, Value) and (Value = 0);
end;

function TVerhoeffCheckDigit.Calculate(const Code: string; out Digit: string): Boolean;
var
  Value: Int;
begin
  Digit := '';
  Result := (Code <> '') and Checksum(Code, False, Value);
  if Result then
    Digit := IntToStr(TableDigit(VerhoeffInverse, Value));
end;

function LuhnCheckDigit: TCheckDigit;
begin
  Result := GLuhn;
end;

function Ean13CheckDigit: TCheckDigit;
begin
  Result := GEan13;
end;

function Isbn10CheckDigit: TCheckDigit;
begin
  Result := GIsbn10;
end;

function IsbnCheckDigit: TCheckDigit;
begin
  Result := GIsbn;
end;

function IssnCheckDigit: TCheckDigit;
begin
  Result := GIssn;
end;

function AbaCheckDigit: TCheckDigit;
begin
  Result := GAba;
end;

function CusipCheckDigit: TCheckDigit;
begin
  Result := GCusip;
end;

function SedolCheckDigit: TCheckDigit;
begin
  Result := GSedol;
end;

function IsinCheckDigit: TCheckDigit;
begin
  Result := GIsin;
end;

function IbanCheckDigit: TCheckDigit;
begin
  Result := GIban;
end;

function VerhoeffCheckDigit: TCheckDigit;
begin
  Result := GVerhoeff;
end;

initialization
  GLuhn := TLuhnCheckDigit.Create();
  GEan13 := TEan13CheckDigit.Create();
  GIsbn10 := TIsbn10CheckDigit.Create();
  GIsbn := TIsbnCheckDigit.Create();
  GIssn := TIssnCheckDigit.Create();
  GAba := TAbaCheckDigit.Create();
  GCusip := TCusipCheckDigit.Create();
  GSedol := TSedolCheckDigit.Create();
  GIsin := TIsinCheckDigit.Create();
  GIban := TIbanCheckDigit.Create();
  GVerhoeff := TVerhoeffCheckDigit.Create();

end.
