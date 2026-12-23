(* Payment card numbers: digits, the Luhn check digit, and the brand that the first digits say. *)
unit validator.creditcard;

interface

uses
  SysUtils, Generics.Collections, validator.core, validator.checkdigit;

const
  { the brands it knows, by the names to give to the constructor }
  CardBrands = 'amex visa mastercard discover diners jcb';
  { instead of the brands: any number from 12 to 19 digits with a right check digit }
  CardAnyBrand = 'any';

type
  { "4111 1111 1111 1111", "4111-1111-1111-1111", "4111111111111111": one space or one dash between
    the groups, or nothing. The value is the digits alone. The faults, in order: 'format', 'length'
    (not from 12 to 19 digits), 'checkdigit', 'brand' (not one of the accepted brands, or not the
    length of its brand).

    It says that a number is written right, not that the card exists or can pay. }
  TCreditCardValidator = class(TValidator)
  private
    FRules: TList<String>;
    FAny: Boolean;
  public
    { ABrands: names from CardBrands divided by spaces, '' for all of them, or CardAnyBrand.
      Raises for a name that is not there. }
    constructor Create(const ABrands: string);
    function Validate(const Text: string; out Value: string): string; override;
    { The accepted brand of a number, digits only: 'visa'. '' when none accepts it; the check digit is not looked at. }
    function BrandOf(const Number: string): string;
  end;

{ Shared instance: every known brand. }
function CreditCardValidator: TCreditCardValidator;

implementation

const
  { name:lengths:first digits; a-b is a range, of lengths or of first digits }
  BrandRules = 'amex:15:34,37 visa:13,16,19:4 mastercard:16:51-55,2221-2720 discover:16-19:6011,644-649,65 '
    + 'diners:14:300-305,3095,36,38-39 jcb:16-19:3528-3589';

var
  GCard: TCreditCardValidator;

constructor TCreditCardValidator.Create(const ABrands: string);
var
  Wanted, Rules: TList<String>;
  Index, RuleIndex: Int;
  Found: Boolean;
begin
  inherited Create('creditcard');
  FRules := TList<String>.Create();
  FAny := ABrands = CardAnyBrand;
  if FAny then
    Exit;
  Rules := ValidatorSplit(BrandRules, 32);
  if ABrands = '' then
    Wanted := ValidatorSplit(CardBrands, 32)
  else
    Wanted := ValidatorSplit(ABrands, 32);
  for Index := 0 to Wanted.Count - 1 do
  begin
    Found := False;
    for RuleIndex := 0 to Rules.Count - 1 do
      if Copy(Rules[RuleIndex], 0, Length(Wanted[Index]) + 1) = Wanted[Index] + ':' then
      begin
        FRules.Add(Rules[RuleIndex]);
        Found := True;
      end;
    if not Found then
      raise Exception.Create('TCreditCardValidator: unknown brand "' + Wanted[Index] + '"');
  end;
end;

{ True when Number is in one of the items of List ("16", "16-19"): as a number for the lengths,
  by its first digits otherwise. }
function InItems(const List, Number: string; ByPrefix: Boolean): Boolean;
var
  Items: TList<String>;
  Index, Dash, Low, High, Mine: Int;
  Item, LowText: string;
begin
  Result := False;
  Items := ValidatorSplit(List, 44);
  for Index := 0 to Items.Count - 1 do
  begin
    Item := Items[Index];
    Dash := Pos('-', Item);
    if Dash < 0 then
    begin
      LowText := Item;
      Low := ValidatorToInt(Item);
      High := Low;
    end
    else
    begin
      LowText := Copy(Item, 0, Dash);
      Low := ValidatorToInt(LowText);
      High := ValidatorToInt(Copy(Item, Dash + 1, Length(Item) - Dash - 1));
    end;
    if ByPrefix then
      Mine := ValidatorToInt(Copy(Number, 0, Length(LowText)))
    else
      Mine := Length(Number);
    if (Mine >= Low) and (Mine <= High) then
      Exit(True);
  end;
end;

function TCreditCardValidator.BrandOf(const Number: string): string;
var
  Index: Int;
  Parts: TList<String>;
begin
  Result := '';
  if not ValidatorIsDigits(Number) then
    Exit;
  for Index := 0 to FRules.Count - 1 do
  begin
    Parts := ValidatorSplit(FRules[Index], 58);
    if InItems(Parts[1], Number, False) and InItems(Parts[2], Number, True) then
      Exit(Parts[0]);
  end;
end;

function TCreditCardValidator.Validate(const Text: string; out Value: string): string;
var
  Code, Trimmed: string;
begin
  Value := '';
  Trimmed := ValidatorTrim(Text);
  if Trimmed = '' then
    Exit(FaultEmpty);
  if not ValidatorWithoutSeparators(Trimmed, ' -', Code) or not ValidatorIsDigits(Code) then
    Exit(FaultFormat);
  if (Length(Code) < 12) or (Length(Code) > 19) then
    Exit(FaultLength);
  if not LuhnCheckDigit().IsValid(Code) then
    Exit(FaultCheckDigit);
  if not FAny and (BrandOf(Code) = '') then
    Exit(FaultBrand);
  Value := Code;
  Result := FaultNone;
end;

function CreditCardValidator: TCreditCardValidator;
begin
  Result := GCard;
end;

initialization
  GCard := TCreditCardValidator.Create('');

end.
