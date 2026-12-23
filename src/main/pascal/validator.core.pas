(* What every validator has in common.

   A validator takes a text as a person wrote it and answers with a fault: '' when the text is right,
   otherwise a short code that never changes ('format', 'checkdigit'...), which the program turns into
   a message in its own language. When the text is right it also gives the value in its canonical
   form (no separators, capitals), the one to keep.

   An object of these classes does not change after its creation: one instance can be used by any
   number of threads. *)
unit validator.core;

interface

uses
  SysUtils, Generics.Collections;

const
  FaultNone = '';
  { nothing to check: whether a value is required is not the validator's business }
  FaultEmpty = 'empty';
  { a character that cannot be there, a separator in the wrong place }
  FaultFormat = 'format';
  FaultLength = 'length';
  FaultCheckDigit = 'checkdigit';
  { a country that does not exist, or does not have this kind of code }
  FaultCountry = 'country';
  { a payment card of a brand that is not accepted }
  FaultBrand = 'brand';
  { the part before the @ of an e-mail address }
  FaultLocalPart = 'local';
  { a host name that cannot be one }
  FaultHost = 'host';
  { a name whose last part is not a top-level domain in use }
  FaultTld = 'tld';
  { a URL without a scheme, or with one that is not accepted }
  FaultScheme = 'scheme';
  FaultPort = 'port';
  { smaller than the smallest accepted value, larger than the largest }
  FaultMin = 'min';
  FaultMax = 'max';
  { decimals where a whole number is wanted, or more decimals than accepted }
  FaultFraction = 'fraction';
  { written in the right shape, but it does not exist: the 31st of February, 25 o'clock }
  FaultInvalid = 'invalid';
  FaultUnsupported = 'unsupported';

type
  TValidator = class
  private
    FName: string;
  public
    constructor Create(const AName: string);
    { The fault of Text, '' when it is right; Value is then its canonical form, otherwise ''. }
    function Validate(const Text: string; out Value: string): string; virtual;
    function Check(const Text: string): string;
    function IsValid(const Text: string): Boolean;
    { what it checks, in one lowercase word ('iban', 'isbn'): with the fault it makes the key of a message }
    property Name: string read FName;
  end;

{ Without the spaces, tabs and line ends around. }
function ValidatorTrim(const Text: string): string;
{ The letters a-z as capitals; nothing else changes. }
function ValidatorUpper(const Text: string): string;
function ValidatorIsDigits(const Text: string): Boolean;
function ValidatorIsLetter(Character: Int): Boolean;
function ValidatorIsDigit(Character: Int): Boolean;
{ The number written in Text, digits only and at most nine of them; -1 otherwise. }
function ValidatorToInt(const Text: string): Int;
{ Text without its separators (each character of Separators is one). False when a separator is at
  the start, at the end or next to another one: "1234 5678" yes, "1234  5678" no. }
function ValidatorWithoutSeparators(const Text, Separators: string; out Compact: string): Boolean;
{ The pieces of Text between one Separator and the next; empty pieces are kept. }
function ValidatorSplit(const Text: string; Separator: Int): TList<String>;
{ True when Word is one of the words of List, which are divided by one space. }
function ValidatorHasWord(const List, Word: string): Boolean;

implementation

constructor TValidator.Create(const AName: string);
begin
  inherited Create();
  FName := AName;
end;

function TValidator.Validate(const Text: string; out Value: string): string;
begin
  Value := '';
  Result := FaultUnsupported;
end;

function TValidator.Check(const Text: string): string;
var
  Value: string;
begin
  Result := Validate(Text, Value);
end;

function TValidator.IsValid(const Text: string): Boolean;
var
  Value: string;
begin
  Result := Validate(Text, Value) = FaultNone;
end;

function ValidatorTrim(const Text: string): string;
var
  First, Last: Int;
begin
  First := 0;
  Last := Length(Text) - 1;
  while (First <= Last) and (Text[First] <= 32) do
    First := First + 1;
  while (Last >= First) and (Text[Last] <= 32) do
    Last := Last - 1;
  Result := Copy(Text, First, Last - First + 1);
end;

function ValidatorUpper(const Text: string): string;
var
  Index: Int;
begin
  Result := '';
  for Index := 0 to Length(Text) - 1 do
    if (Text[Index] >= 97) and (Text[Index] <= 122) then
      Result := Result + Chr(Text[Index] - 32)
    else
      Result := Result + Copy(Text, Index, 1);
end;

function ValidatorIsDigit(Character: Int): Boolean;
begin
  Result := (Character >= 48) and (Character <= 57);
end;

function ValidatorIsLetter(Character: Int): Boolean;
begin
  Result := ((Character >= 65) and (Character <= 90)) or ((Character >= 97) and (Character <= 122));
end;

function ValidatorIsDigits(const Text: string): Boolean;
var
  Index: Int;
begin
  Result := Text <> '';
  for Index := 0 to Length(Text) - 1 do
    if not ValidatorIsDigit(Text[Index]) then
      Exit(False);
end;

function ValidatorToInt(const Text: string): Int;
var
  Index: Int;
begin
  if (Length(Text) > 9) or not ValidatorIsDigits(Text) then
    Exit(-1);
  Result := 0;
  for Index := 0 to Length(Text) - 1 do
    Result := Result * 10 + (Text[Index] - 48);
end;

function ValidatorWithoutSeparators(const Text, Separators: string; out Compact: string): Boolean;
var
  Index: Int;
  AfterSeparator: Boolean;
begin
  Compact := '';
  { as if a separator came before the start: one at the start is refused }
  AfterSeparator := True;
  for Index := 0 to Length(Text) - 1 do
    if Pos(Copy(Text, Index, 1), Separators) >= 0 then
    begin
      if AfterSeparator then
      begin
        Compact := '';
        Exit(False);
      end;
      AfterSeparator := True;
    end
    else
    begin
      Compact := Compact + Copy(Text, Index, 1);
      AfterSeparator := False;
    end;
  Result := not AfterSeparator;
  if not Result then
    Compact := '';
end;

function ValidatorSplit(const Text: string; Separator: Int): TList<String>;
var
  Index, Start: Int;
begin
  Result := TList<String>.Create();
  Start := 0;
  for Index := 0 to Length(Text) - 1 do
    if Text[Index] = Separator then
    begin
      Result.Add(Copy(Text, Start, Index - Start));
      Start := Index + 1;
    end;
  Result.Add(Copy(Text, Start, Length(Text) - Start));
end;

function ValidatorHasWord(const List, Word: string): Boolean;
begin
  Result := (Word <> '') and (Pos(' ', Word) < 0) and (Pos(' ' + Word + ' ', ' ' + List + ' ') >= 0);
end;

end.
